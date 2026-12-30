/// Server-side allowlist for page subscriptions; permissions still gate every operation.
/proc/overmap_freight_manager_page_allowed(page, can_manage_access)
	if(!istext(page))
		return FALSE
	switch(page)
		if("overview", "offers", "manifest", "camera", "reputation", "reviews")
			return TRUE
		if("access")
			return can_manage_access
	return FALSE

/datum/mind
	/// Crew-owned freight hull, independent of the body's physical location.
	var/datum/weakref/freight_hull_ref
	/// Active Freight Manager program; this reference belongs to its UI session.
	var/datum/weakref/freight_manager_program_ref
	/// Last verified notification endpoint, independent of the active application.
	var/datum/weakref/freight_notification_program_ref

/proc/overmap_freight_user_on_hull(mob/living/user, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(user) || QDELETED(hull))
		return FALSE
	var/turf/user_turf = get_turf(user)
	return user_turf && hull.overmap_ship?.is_registered() && hull.contains_deck(user_turf.z) && hull.shuttle_areas[get_area(user_turf)]

/// Away crews resolve their assigned hull.
/// Location and carried ID cards are never evidence of crew membership.
/proc/overmap_freight_hull_for_user(mob/living/user)
	if(QDELETED(user) || QDELETED(user.mind))
		return null
	var/datum/mind/crew_mind = user.mind
	var/obj/docking_port/mobile/overmap_ship/hull = crew_mind.away_mission_ship?.resolve()
	if(crew_mind.away_mission_ship)
		if(!QDELETED(hull) && hull.overmap_ship?.is_registered() && overmap_freight_crew_member(crew_mind, hull))
			crew_mind.freight_hull_ref = WEAKREF(hull)
			return hull
		crew_mind.freight_hull_ref = null
		return null
	hull = crew_mind.freight_hull_ref?.resolve()
	if(!QDELETED(hull) && hull.overmap_ship?.is_registered() && overmap_freight_crew_member(crew_mind, hull))
		return hull
	crew_mind.freight_hull_ref = null
	return null

/// PDA application for the ship-owned freight service. The camera remains an interface adapter;
/// all contract, permission and settlement operations execute on /datum/overmap/ship.
/datum/computer_file/program/freight_manager
	filename = "freight_manager"
	filedesc = "Корабельная логистика"
	extended_desc = "Управление контрактами, грузовой камерой, репутацией и доступом экипажа."
	downloader_category = PROGRAM_CATEGORY_SUPPLY
	program_flags = PROGRAM_ON_NTNET_STORE
	can_run_on_flags = PROGRAM_ALL
	size = 2
	tgui_id = "NtosFreightManager"
	program_icon = "truck"
	alert_able = TRUE
	always_update_ui = TRUE

	var/datum/weakref/viewer_ref
	var/refresh_queued = FALSE
	var/refresh_needed = FALSE
	/// Permissions of coalesced events, rechecked at delivery rather than retained as authorization.
	var/list/freight_alert_requirements = list()
	var/datum/weakref/notification_mind_ref
	var/datum/weakref/notification_ship_ref
	var/datum/weakref/notification_device_ref
	var/active_page = "overview"
	var/datum/weakref/ship_ref
	/// The mapped native console owns the remote eye and operation session.
	var/datum/weakref/native_console_ref
	var/datum/freight_operation_session/manual_freight_session
	var/list/visible_decks = list()

/datum/computer_file/program/freight_manager/Destroy()
	clear_notification_binding()
	clear_mind_program_ref(viewer_ref?.resolve())
	release_application_session()
	return ..()

/// Release only the console borrowed by this application.
/datum/computer_file/program/freight_manager/proc/close_native_camera()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = native_console_ref?.resolve()
	if(console?.pda_program_ref?.resolve() == src)
		console.unset_machine()
	native_console_ref = null

/datum/computer_file/program/freight_manager/proc/release_application_session()
	close_native_camera()
	QDEL_NULL(manual_freight_session)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(ship)
		UnregisterSignal(ship, COMSIG_QDELETING)
	clear_mind_program_ref(viewer_ref?.resolve())
	viewer_ref = null
	ship_ref = null
	visible_decks.Cut()

/datum/computer_file/program/freight_manager/proc/bind_application_session(mob/living/user)
	release_application_session()
	viewer_ref = WEAKREF(user)
	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(user)
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(!ship || !ship.freight_has_permission(user.mind, "VIEW"))
		return FALSE
	user.mind.freight_manager_program_ref = WEAKREF(src)
	bind_notification_recipient(user, ship)
	ship_ref = WEAKREF(ship)
	RegisterSignal(ship, COMSIG_QDELETING, PROC_REF(bound_ship_deleted))
	if(active_page == "camera")
		visible_decks = ship.get_freight_camera_decks("freight")
	return TRUE

/datum/computer_file/program/freight_manager/proc/bound_ship_deleted(datum/overmap/ship/source)
	SIGNAL_HANDLER
	close_native_camera()
	QDEL_NULL(manual_freight_session)
	ship_ref = null
	visible_decks.Cut()
	UnregisterSignal(source, COMSIG_QDELETING)
	queue_freight_refresh()

/// Notification delivery owns no UI session and never follows a device outside the recipient's inventory.
/datum/computer_file/program/freight_manager/proc/notification_device_valid(mob/living/user, datum/overmap/ship/ship)
	if(QDELETED(src) || QDELETED(user) || !istype(user) || QDELETED(user.mind) || user.mind.current != user || user.stat == DEAD || QDELETED(ship) || !ship.is_registered() || QDELETED(computer))
		return FALSE
	if(!(src in computer.stored_files) || !ship.freight_has_permission(user.mind, "VIEW"))
		return FALSE
	// A PDA in a bag is carried; a PDA belonging to another enclosed mob is not.
	var/atom/holder = computer.loc
	while(ismovable(holder) && !ismob(holder))
		holder = holder.loc
	return holder == user

/datum/computer_file/program/freight_manager/proc/notification_binding_valid(datum/overmap/ship/ship, datum/mind/recipient)
	return !QDELETED(recipient) && notification_mind_ref?.resolve() == recipient && notification_ship_ref?.resolve() == ship && notification_device_ref?.resolve() == computer && notification_device_valid(recipient.current, ship)

/datum/computer_file/program/freight_manager/proc/clear_notification_binding()
	var/datum/mind/recipient = notification_mind_ref?.resolve()
	if(recipient && IS_WEAKREF_OF(src, recipient.freight_notification_program_ref))
		recipient.freight_notification_program_ref = null
	notification_mind_ref = null
	notification_ship_ref = null
	notification_device_ref = null
	freight_alert_requirements.Cut()
	alert_pending = FALSE

/// The last accessible installed program is a lookup hint, not a permission grant.
/datum/computer_file/program/freight_manager/proc/bind_notification_recipient(mob/living/user, datum/overmap/ship/ship)
	if(!notification_device_valid(user, ship))
		return FALSE
	var/datum/mind/recipient = user.mind
	if(!notification_binding_valid(ship, recipient))
		clear_notification_binding()
	var/datum/computer_file/program/freight_manager/previous = recipient.freight_notification_program_ref?.resolve()
	if(previous && previous != src && previous.notification_mind_ref?.resolve() == recipient)
		previous.clear_notification_binding()
	notification_mind_ref = WEAKREF(recipient)
	notification_ship_ref = WEAKREF(ship)
	notification_device_ref = WEAKREF(computer)
	recipient.freight_notification_program_ref = WEAKREF(src)
	return TRUE

/datum/computer_file/program/freight_manager/on_install(datum/computer_file/source, obj/item/modular_computer/computer_installing, mob/user)
	. = ..()
	if(isliving(user))
		var/mob/living/recipient = user
		var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(recipient)
		bind_notification_recipient(recipient, hull?.overmap_ship)

/// Camera discovery is explicit; the mapped console is shared by local and PDA operators.
/datum/computer_file/program/freight_manager/proc/activate_native_camera(mob/living/user, deck_z)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	if(!overmap_freight_user_on_hull(user, hull))
		to_chat(user, span_warning("Для управления грузовой камерой необходимо находиться на борту своего корабля."))
		return FALSE
	if(!application_session_valid(user) || !isnum(deck_z) || (!ship.freight_has_permission(user.mind, "ACCEPT") && !ship.freight_has_permission(user.mind, "DELIVER")))
		return FALSE
	var/obj/machinery/camera/freight_contract/camera = ship.get_freight_camera_for_deck("freight", deck_z, TRUE)
	if(!camera)
		to_chat(user, span_warning("Грузовая камера недоступна. Обновите список камер."))
		return FALSE
	close_native_camera()
	if(user.remote_control || user.client?.eye != user)
		to_chat(user, span_warning("Сначала завершите текущий режим удалённого управления."))
		return FALSE
	for(var/obj/machinery/computer/camera_advanced/freight_contract/console as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/camera_advanced/freight_contract))
		if(console.cargo_link != camera.cargo_link || !console.hull_contains(console, hull) || !console.is_operational || console.panel_open || console.freight_session || console.current_user)
			continue
		native_console_ref = WEAKREF(console)
		if(console.open_pda_camera(user, ship, camera, src))
			return TRUE
		native_console_ref = null
	to_chat(user, span_warning("Нет свободной исправной транспортной консоли на корабле."))
	return FALSE

/// The only passive authorization is current identity, a live ship, and crew VIEW access.
/// No turf, shuttle area, device position, camera or physical containment lookup.
/datum/computer_file/program/freight_manager/proc/application_session_valid(mob/user)
	if(!isliving(user) || QDELETED(src) || QDELETED(user) || QDELETED(user.mind) || user.mind.current != user || !user.client || viewer_ref?.resolve() != user || QDELETED(computer) || !computer.enabled || computer.active_program != src)
		return FALSE
	var/mob/living/operator = user
	if(operator.incapacitated)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	return !QDELETED(ship) && ship.is_registered() && !QDELETED(hull) && hull.overmap_ship == ship && overmap_freight_crew_member(user.mind, hull) && ship.freight_has_permission(user.mind, "VIEW")

/datum/computer_file/program/freight_manager/on_start(mob/living/user)
	if(isliving(user))
		bind_application_session(user)
	return ..()

/datum/computer_file/program/freight_manager/proc/clear_mind_program_ref(mob/user)
	if(user?.mind?.freight_manager_program_ref?.resolve() == src)
		user.mind.freight_manager_program_ref = null

/datum/computer_file/program/freight_manager/ui_interact(mob/user, datum/tgui/ui)
	if(!isliving(user))
		if(ui?.window)
			ui.close()
		return
	// Bind on a fresh window, after the previous viewer released the session, or when
	// another holder opens the same PDA. Ordinary updates for an already bound viewer
	// never rediscover a hull or touch a camera.
	var/mob/current_viewer = viewer_ref?.resolve()
	if(current_viewer != user && (!current_viewer || !ui?.initialized))
		var/mob/living/living_user = user
		bind_application_session(living_user)
	ui?.watch_ship_updates(ship_ref?.resolve(), "freight", active_page == "manifest")

/// UI signals carry no data. Each window rechecks the current viewer on delivery.
/datum/overmap/ship/proc/ship_ui_changed(scope)
	if(scope != "bank")
		freight_manager_views = null
	SEND_SIGNAL(src, COMSIG_OVERMAP_SHIP_UI_CHANGED, scope)

/datum/tgui
	var/datum/weakref/watched_ship
	var/ship_ui_scope
	var/ship_ui_timer
	var/ship_ui_pending = FALSE

/// Keep normal TGUI status checks. Only rebuild data on a change or a bounded fallback.
/datum/tgui/proc/watch_ship_updates(datum/overmap/ship/ship, scope, showing_manifest = FALSE)
	// A user action may already have refreshed this window before the queued event.
	ship_ui_pending = FALSE
	var/datum/overmap/ship/previous = watched_ship?.resolve()
	if(previous && previous != ship)
		UnregisterSignal(previous, COMSIG_OVERMAP_SHIP_UI_CHANGED)
	if(!ship)
		watched_ship = null
		ship_ui_scope = null
		set_autoupdate(TRUE)
		if(ship_ui_timer)
			deltimer(ship_ui_timer)
			ship_ui_timer = null
		return
	if(previous != ship)
		watched_ship = WEAKREF(ship)
		RegisterSignal(ship, COMSIG_OVERMAP_SHIP_UI_CHANGED, PROC_REF(on_ship_ui_change))
	ship_ui_scope = scope
	set_autoupdate(FALSE)
	schedule_ship_fallback(ship, showing_manifest)

/datum/tgui/proc/schedule_ship_fallback(datum/overmap/ship/ship, showing_manifest = FALSE)
	// Power, obstructions, external transfers and crew status can change outside logistics.
	var/delay = 5 SECONDS
	if(ship_ui_scope == "freight")
		if(interface == "FreightContracts")
			delay = 2 SECONDS
		var/shows_deadline = showing_manifest && ship.active_freight_contract_count()
		if(shows_deadline || world.time < ship.freight_next_offer || world.time < ship.freight_passenger_retry_at)
			delay = 1 SECONDS
	// Opening the manifest or accepting an order can shorten an existing idle timer.
	if(ship_ui_timer)
		if(timeleft(ship_ui_timer) <= delay)
			return
		deltimer(ship_ui_timer)
	ship_ui_timer = addtimer(CALLBACK(src, PROC_REF(refresh_ship_window)), delay, TIMER_STOPPABLE)

/datum/tgui/proc/on_ship_ui_change(datum/overmap/ship/source, scope)
	SIGNAL_HANDLER
	if(autoupdate || ship_ui_pending || (scope && scope != ship_ui_scope))
		return
	ship_ui_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(refresh_ship_window), TRUE), world.tick_lag)

/datum/tgui/proc/refresh_ship_window(from_event = FALSE)
	if(from_event)
		if(!ship_ui_pending)
			return
		ship_ui_pending = FALSE
		if(ship_ui_timer)
			deltimer(ship_ui_timer)
	ship_ui_timer = null
	if(closing || autoupdate)
		watch_ship_updates(null)
		return
	var/datum/overmap/ship/ship = watched_ship?.resolve()
	if(!ship)
		watch_ship_updates(null)
	process(0, TRUE)
	// Disabled windows skip ui_interact but must still recover when enabled.
	if(!QDELETED(src) && !autoupdate && !ship_ui_timer && !QDELETED(ship))
		schedule_ship_fallback(ship)

/datum/overmap/ship
	var/list/freight_manager_views
	var/freight_manager_tick = -1

/// Share read-only display rows within one UI tick. Acceptance always checks live state.
/datum/overmap/ship/proc/freight_manager_nodes(include_offers, can_accept, source_name, active_count)
	if(freight_manager_tick != world.time || !freight_manager_views)
		freight_manager_views = list()
		freight_manager_tick = world.time
	var/limit = freight_active_contract_limit()
	var/key = "[include_offers]#[include_offers && can_accept]#[source_name]#[active_count]#[length(freight_reservations)]#[limit]"
	if(freight_manager_views[key])
		return freight_manager_views[key]
	var/list/nodes = freight_trade_nodes(port, include_offers)
	if(include_offers)
		var/has_capacity = active_count + length(freight_reservations) < limit
		for(var/list/node as anything in nodes)
			var/list/node_offers = node["offers"]
			for(var/list/offer as anything in node_offers)
				var/ready = FALSE
				if(node["current"] && source_name == node["name"] && can_accept && has_capacity && world.time >= freight_next_offer)
					if(offer["kind"] == FREIGHT_KIND_HEAVY)
						offer["placementIssue"] = "Активируйте грузовую камеру и примите заказ в штатной консоли."
					else
						// The physical spawn tile and atmosphere are validated only at acceptance.
						ready = TRUE
				if(offer["kind"] == FREIGHT_KIND_PASSENGER && (freight_pending || world.time < freight_passenger_retry_at))
					ready = FALSE
				offer["ready"] = ready

	LAZYSET(freight_manager_views, key, nodes)
	return nodes

/datum/computer_file/program/freight_manager/ui_data(mob/user)
	// A normal TGUI action may already have delivered the pending state.
	if(user == viewer_ref?.resolve())
		refresh_needed = FALSE
	if(!application_session_valid(user))
		return list("missing" = TRUE, "reason" = "Корабль недоступен или отсутствует право просмотра. Проверьте назначение в экипаж и разрешения у капитана, затем обновите подключение.")
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship.port
	var/list/permissions = ship.freight_permissions_for(living_user.mind)
	var/can_accept = ("ACCEPT" in permissions)
	var/can_deliver = ("DELIVER" in permissions)
	var/can_manage_access = ("MANAGE_ACCESS" in permissions)
	var/carrier = !!hull?.freight_carrier
	if((!carrier && active_page == "offers") || !overmap_freight_manager_page_allowed(active_page, can_manage_access))
		active_page = "overview"

	var/list/decks = active_page == "camera" ? visible_decks.Copy() : list()
	var/show_nodes = active_page == "overview" || active_page == "offers"
	var/source_name = (show_nodes || active_page == "manifest") ? ship.freight_current_outpost() : null
	var/active_count = ship.active_freight_contract_count()
	var/active_limit = ship.freight_active_contract_limit()
	var/list/nodes = show_nodes ? ship.freight_manager_nodes(active_page == "offers", can_accept, source_name, active_count) : list()
	var/list/contracts = active_page == "manifest" ? ship.freight_manifest(null, source_name, can_deliver, FALSE) : list()
	var/manifest_count = 0
	if(active_page == "overview")
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(contract.accepting)
				continue
			var/obj/structure/closet/crate/freight_contract/crate = contract.payload_ref?.resolve()
			if(contract.status == FREIGHT_CONTRACT_FAILED && istype(crate) && crate.freight_late_delivery)
				continue
			manifest_count++
		for(var/datum/weakref/crate_ref as anything in ship.freight_late_crates)
			var/obj/structure/closet/crate/freight_contract/crate = crate_ref?.resolve()
			var/datum/weakref/owner = crate?.freight_late_delivery?["ship"]
			if(owner?.resolve() == ship)
				manifest_count++
	var/list/access = can_manage_access && active_page == "access" ? ship.freight_access_data(living_user.mind) : null
	if(access && active_page == "access" && computer.alt_stored_id)
		var/obj/item/card/id/card = computer.alt_stored_id
		access["guestCard"] = list("id" = REF(card), "name" = card.name, "granted" = !!card.freight_guest_pass, "full" = card.freight_pass_hull?.resolve() == ship.port)
	return list(
		"missing" = FALSE,
		"page" = active_page,
		"ship" = hull.name,
		"decks" = decks,
		"outpost" = source_name,
		"connectionStatus" = length(nodes) ? "Связь установлена: [length(nodes)] торговых узлов" : "Нет торговых узлов в радиусе связи",
		"permissions" = permissions - FREIGHT_BANK_PERMISSIONS,
		"canAccept" = can_accept,
		"onHull" = overmap_freight_user_on_hull(living_user, ship.port),
		"canDeliver" = can_deliver,
		"carrier" = carrier,
		"canManageAccess" = can_manage_access,
		"activeCount" = active_count,
		"reservedCount" = length(ship.freight_reservations),
		"limit" = active_limit,
		"pending" = !!ship.freight_pending,
		"cooldown" = max(0, ceil((ship.freight_next_offer - world.time) / (1 SECONDS))),
		"passengerCooldown" = max(0, ceil((ship.freight_passenger_retry_at - world.time) / (1 SECONDS))),
		"nodes" = nodes,
		"contracts" = contracts,
		"manifestCount" = manifest_count,
		"ashore" = active_page == "overview" ? ship.freight_ashore() : list(),
		"reviews" = active_page == "reviews" ? ship.freight_review_data(living_user.mind) : list(),
		"reputation" = active_page == "reputation" ? ship.freight_reputation_data() : list(),
		"progress" = active_page == "reputation" ? ship.freight_reputation_progress_data() : null,
		"access" = access,
	)

/datum/computer_file/program/freight_manager/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(!isliving(ui.user))
		return FALSE
	var/mob/living/living_user = ui.user
	if(action == "refresh_connection")
		bind_application_session(living_user)
		return TRUE
	if(!application_session_valid(living_user))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	switch(action)
		if("select_page")
			var/requested_page = params["page"]
			if((requested_page == "offers" && !ship.port?.freight_carrier) || !overmap_freight_manager_page_allowed(requested_page, ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS")))
				return FALSE
			if(requested_page != "camera")
				close_native_camera()
			active_page = requested_page
			if(active_page == "camera")
				visible_decks = ship.get_freight_camera_decks("freight")
			return TRUE
		if("refresh_cameras")
			if(active_page != "camera")
				return FALSE
			visible_decks = ship.get_freight_camera_decks("freight", TRUE)
			return TRUE
		if("activate_camera")
			if(active_page != "camera")
				return FALSE
			return activate_native_camera(living_user, params["z"])
		if("accept")
			if(!istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "ACCEPT"))
				return FALSE
			var/source_name = ship.freight_current_outpost()
			if(!source_name)
				return FALSE
			for(var/list/offer as anything in ship.visible_freight_offers(source_name, ship.freight_routes(source_name)))
				if(offer["id"] != params["id"] || offer["kind"] == FREIGHT_KIND_HEAVY)
					continue
				if(!overmap_freight_user_on_hull(living_user, ship.port))
					to_chat(living_user, span_warning("Для принятия груза или пассажира необходимо находиться на борту своего корабля."))
					return FALSE
				if(!manual_freight_session)
					manual_freight_session = new(living_user, ship, null, TRUE, src)
				if(!manual_freight_session.is_valid(living_user, null, TRUE, "ACCEPT", TRUE))
					return FALSE
				INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, accept_freight_offer), manual_freight_session, params["id"], null)
				return TRUE
			return FALSE
		if("guest_pass")
			if(!change_guest_pass(living_user, ship, params["card"], params["grant"]))
				to_chat(living_user, span_warning("Проверьте карту в дополнительном слоте и права капитана."))
			return TRUE
		if("ship_pass")
			if(!change_ship_pass(living_user, ship, params["card"], params["grant"]))
				to_chat(living_user, span_warning("Проверьте карту в дополнительном слоте, права капитана и собственную ID-карту."))
			return TRUE
		if("set_access")
			var/list/requested_permissions = params["permissions"]
			if(!ship || !ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS") || !istext(params["member"]) || !islist(requested_permissions))
				return FALSE
			if(!ship.set_ship_permissions(living_user.mind, params["member"], requested_permissions, FALSE))
				return FALSE
			return TRUE
	return FALSE

/datum/computer_file/program/freight_manager/ui_close(mob/user)
	if(viewer_ref?.resolve() == user)
		release_application_session()
	return ..()

/datum/computer_file/program/freight_manager/background_program(mob/user)
	release_application_session()
	return ..()

/datum/computer_file/program/freight_manager/kill_program(mob/user)
	release_application_session()
	return ..()

/// Queue only the generic device alert; dispatch permissions are checked again on flush.
/datum/computer_file/program/freight_manager/proc/queue_freight_alert(datum/overmap/ship/ship, datum/mind/recipient, required_permission, crew_scope)
	if(!notification_binding_valid(ship, recipient) || !recipient.current?.client || !computer.enabled || !ship.freight_notification_allowed(recipient, required_permission, crew_scope))
		return FALSE
	freight_alert_requirements["[required_permission]#[crew_scope]"] = list("permission" = required_permission, "scope" = crew_scope)
	queue_freight_refresh()
	return TRUE

/// Merge out-of-band events for this device. Ordinary actions already refresh through TGUI.
/datum/computer_file/program/freight_manager/proc/queue_freight_refresh()
	refresh_needed = TRUE
	if(refresh_queued)
		return
	refresh_queued = TRUE
	addtimer(CALLBACK(src, PROC_REF(flush_freight_refresh)), world.tick_lag)

/datum/computer_file/program/freight_manager/proc/flush_freight_refresh()
	refresh_queued = FALSE
	var/list/requirements = freight_alert_requirements
	freight_alert_requirements = list()
	if(length(requirements))
		var/datum/mind/recipient = notification_mind_ref?.resolve()
		var/datum/overmap/ship/ship = notification_ship_ref?.resolve()
		if(!notification_binding_valid(ship, recipient))
			clear_notification_binding()
		else if(recipient.current?.client && computer.enabled)
			for(var/key in requirements)
				var/list/requirement = requirements[key]
				if(!ship.freight_notification_allowed(recipient, requirement["permission"], requirement["scope"]))
					continue
				// Highlighting follows the standard program convention even when sound is muted.
				alert_pending = TRUE
				computer.alert_call(src, "Новое событие корабельной логистики.")
				break
	// A closed or background application receives the alert without opening any window.
	// Active windows must also refresh when an access change denies their current viewer.
	if(refresh_needed && !QDELETED(computer) && computer.enabled && computer.active_program == src && viewer_ref?.resolve())
		SStgui.update_uis(computer)

/// Patrol crew use a dedicated non-carrier preset; the ship bank is installed on assignment when the hull enables it.
/obj/item/modular_computer/pda/crew/patrol

/// Standard command PDA for away-mission captains; access remains attached to their mind.
/obj/item/modular_computer/pda/crew/freight_command
	starting_programs = list(/datum/computer_file/program/freight_manager)

/obj/item/modular_computer/pda/crew/freight_command/Initialize(mapload)
	. = ..()
	ADD_TRAIT(src, TRAIT_MODPC_TWO_ID_SLOTS, INNATE_TRAIT)

/// Preserve the Mule's original PDA styling and inherited setup.
/obj/item/modular_computer/pda/crew/mule/freight_command/Initialize(mapload)
	. = ..()
	ADD_TRAIT(src, TRAIT_MODPC_TWO_ID_SLOTS, INNATE_TRAIT)
	if(!find_file_by_name("freight_manager"))
		var/datum/computer_file/program/freight_manager/program = new
		if(!store_file(program))
			qdel(program)
