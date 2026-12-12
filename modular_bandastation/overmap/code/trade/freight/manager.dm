/// Keep freight camera selection inside the native per-mob click-interception chain.
/datum/click_intercept/freight_manager
	var/datum/weakref/program_ref
	var/datum/weakref/previous_intercept_ref

/datum/click_intercept/freight_manager/New(datum/computer_file/program/freight_manager/program)
	program_ref = WEAKREF(program)
	return ..()

/datum/click_intercept/freight_manager/proc/set_previous(datum/click_intercept/previous)
	previous_intercept_ref = previous && previous != src ? WEAKREF(previous) : null

/datum/click_intercept/freight_manager/proc/restore_on(mob/user)
	if(user?.click_intercept == src)
		user.click_intercept = previous_intercept_ref?.resolve()
	previous_intercept_ref = null

/datum/click_intercept/freight_manager/Destroy()
	program_ref = null
	previous_intercept_ref = null
	return ..()

/datum/click_intercept/freight_manager/proc/InterceptClickOn(mob/user, params, atom/target)
	var/datum/click_intercept/previous = previous_intercept_ref?.resolve()
	if(previous && previous != src && call(previous, "InterceptClickOn")(user, params, target))
		return TRUE
	var/datum/computer_file/program/freight_manager/program = program_ref?.resolve()
	return program?.on_map_click(user, params, target)

/// Only these pages need current camera/selection state.
/proc/overmap_freight_manager_camera_page(page)
	return page in list("overview", "offers", "manifest", "camera")

/// Server-side allowlist for page subscriptions; permissions still gate every operation.
/proc/overmap_freight_manager_page_allowed(page, can_view_finance, can_manage_access)
	if(!istext(page))
		return FALSE
	switch(page)
		if("overview", "offers", "manifest", "camera", "reputation", "reviews")
			return TRUE
		if("finance")
			return can_view_finance
		if("access")
			return can_manage_access
	return FALSE

/datum/mind
	/// Last known freight hull. Updated on session bind and cleared when the user leaves it.
	var/datum/weakref/freight_hull_ref
	/// Active Freight Manager program, used for notifications without scanning PDA inventories.
	var/datum/weakref/freight_manager_program_ref

/proc/overmap_freight_user_on_hull(mob/living/user, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(user) || QDELETED(hull))
		return FALSE
	var/turf/user_turf = get_turf(user)
	return user_turf && hull.overmap_ship?.is_registered() && hull.contains_deck(user_turf.z) && hull.shuttle_areas[get_area(user_turf)]

/// Resolve the hull once on initial bind or explicit refresh; ordinary session checks use the mind weakref.
/proc/overmap_freight_hull_for_user(mob/living/user, force_resolve = FALSE)
	if(QDELETED(user) || !user.mind)
		return null
	var/obj/docking_port/mobile/overmap_ship/hull = user.mind.freight_hull_ref?.resolve()
	if(!QDELETED(hull) && overmap_freight_user_on_hull(user, hull) && overmap_freight_crew_member(user.mind, hull))
		return hull
	user.mind.freight_hull_ref = null
	if(!force_resolve)
		return null
	hull = user.mind.away_mission_ship?.resolve()
	if(QDELETED(hull))
		var/obj/docking_port/mobile/containing_port = SSshuttle.get_containing_shuttle(user)
		if(!istype(containing_port, /obj/docking_port/mobile/overmap_ship))
			return null
		hull = containing_port
	if(!overmap_freight_user_on_hull(user, hull) || !overmap_freight_crew_member(user.mind, hull))
		return null
	user.mind.freight_hull_ref = WEAKREF(hull)
	return hull

/// PDA application for the ship-owned freight service. The camera remains an interface adapter;
/// all contract, permission and settlement operations execute on /datum/overmap/ship.
/datum/computer_file/program/freight_manager
	filename = "freight_manager"
	filedesc = "Корабельная логистика"
	extended_desc = "Управление контрактами, грузовой камерой, репутацией и финансами корабля."
	downloader_category = PROGRAM_CATEGORY_SUPPLY
	program_flags = PROGRAM_ON_NTNET_STORE
	can_run_on_flags = PROGRAM_ALL
	size = 2
	tgui_id = "NtosFreightManager"
	program_icon = "truck"
	alert_able = TRUE
	always_update_ui = TRUE

	var/atom/movable/screen/map_view/camera/cam_screen
	var/datum/weakref/viewer_ref
	var/datum/weakref/map_window_ref
	var/datum/weakref/map_client_ref
	var/datum/click_intercept/freight_manager/map_click_intercept
	var/next_camera_refresh = 0
	var/active_page = "overview"
	var/datum/weakref/ship_ref
	/// Prevent repeated identical UI refreshes while waiting for a valid ship session.
	var/session_missing = FALSE
	var/datum/weakref/camera_ref
	var/datum/weakref/selected_turf_ref
	var/datum/freight_operation_session/freight_session
	var/datum/freight_operation_session/manual_freight_session
	var/selected_z
	var/list/visible_decks = list()

/datum/computer_file/program/freight_manager/on_install(datum/computer_file/source, obj/item/modular_computer/computer_installing, mob/user)
	. = ..()
	QDEL_NULL(cam_screen)
	cam_screen = new
	cam_screen.generate_view("freight_camera_[REF(src)]_map")

/datum/computer_file/program/freight_manager/Destroy()
	clear_mind_program_ref(viewer_ref?.resolve())
	release_camera_session()
	QDEL_NULL(cam_screen)
	return ..()

/datum/computer_file/program/freight_manager/proc/release_camera_session(preserve_ship = FALSE, preserve_viewer = FALSE)
	var/mob/living/viewer = viewer_ref?.resolve()
	map_click_intercept?.restore_on(viewer)
	QDEL_NULL(map_click_intercept)
	var/datum/tgui_window/map_window = map_window_ref?.resolve()
	if(map_window && cam_screen)
		cam_screen.UnregisterSignal(map_window, COMSIG_TGUI_WINDOW_VISIBLE)
	var/client/map_client = map_client_ref?.resolve()
	cam_screen?.hide_from_client(map_client)
	map_window_ref = null
	map_client_ref = null
	next_camera_refresh = 0
	active_page = "overview"
	cam_screen?.set_display(null)
	QDEL_NULL(freight_session)
	QDEL_NULL(manual_freight_session)
	if(!preserve_viewer)
		viewer_ref = null
	if(!preserve_ship)
		ship_ref = null
	camera_ref = null
	selected_turf_ref = null
	selected_z = null
	visible_decks.Cut()

/datum/computer_file/program/freight_manager/proc/bind_camera_session(mob/living/user, force_resolve = FALSE)
	var/mob/living/current_viewer = viewer_ref?.resolve()
	if(current_viewer && current_viewer != user)
		return FALSE

	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(user, force_resolve)
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(!ship || (ship_ref && ship_ref.resolve() != ship) || !ship.freight_has_permission(user.mind, "VIEW"))
		return FALSE
	var/turf/device_tile = get_turf(computer)
	if(!device_tile || !hull.contains_deck(device_tile.z) || !hull.shuttle_areas[get_area(device_tile)])
		return FALSE
	var/list/available_decks = ship.get_freight_camera_decks("freight")
	var/selected_deck
	var/obj/machinery/camera/freight_contract/camera
	if(length(available_decks))
		selected_deck = (selected_z in available_decks) ? selected_z : (hull.z in available_decks ? hull.z : available_decks[1])
		camera = ship.get_freight_camera_for_deck("freight", selected_deck)

	if(camera && active_page == "camera")
		if(!map_click_intercept || QDELETED(map_click_intercept))
			map_click_intercept = new(src)
		if(user.click_intercept != map_click_intercept)
			map_click_intercept.set_previous(user.click_intercept)
			user.click_intercept = map_click_intercept
	else
		map_click_intercept?.restore_on(user)
	if(current_viewer == user && camera_ref?.resolve() != camera)
		QDEL_NULL(freight_session)
		selected_turf_ref = null

	user.mind.freight_hull_ref = WEAKREF(hull)
	user.mind.freight_manager_program_ref = WEAKREF(src)
	viewer_ref = WEAKREF(user)
	ship_ref = WEAKREF(ship)
	if(!manual_freight_session || manual_freight_session.ship_ref?.resolve() != ship || manual_freight_session.user_ref?.resolve() != user)
		QDEL_NULL(manual_freight_session)
		manual_freight_session = new(user, ship, null, TRUE, src)
	camera_ref = camera ? WEAKREF(camera) : null
	if(!camera)
		QDEL_NULL(freight_session)
		selected_turf_ref = null
	else if(!freight_session || freight_session.ship_ref?.resolve() != ship || freight_session.camera_ref?.resolve() != camera || freight_session.user_ref?.resolve() != user)
		QDEL_NULL(freight_session)
		freight_session = new(user, ship, camera, TRUE, src)
	selected_z = selected_deck
	visible_decks = available_decks.Copy()
	return TRUE

/// Validate against the bound hull directly. No global shuttle search is allowed from process_tick.
/datum/computer_file/program/freight_manager/proc/application_session_valid(mob/user)
	if(!isliving(user) || QDELETED(src) || QDELETED(user) || QDELETED(user.mind) || !user.client || viewer_ref?.resolve() != user || QDELETED(computer) || !computer.enabled || computer.active_program != src)
		return FALSE
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	var/turf/device_tile = get_turf(computer)
	if(!ship || QDELETED(hull) || !overmap_freight_user_on_hull(living_user, hull) || !ship.freight_has_permission(user.mind, "VIEW") || !device_tile || !hull.contains_deck(device_tile.z) || !hull.shuttle_areas[get_area(device_tile)])
		if(living_user.mind?.freight_hull_ref?.resolve() == hull)
			living_user.mind.freight_hull_ref = null
		return FALSE
	living_user.mind.freight_hull_ref = WEAKREF(hull)
	return TRUE

/datum/computer_file/program/freight_manager/proc/camera_session_valid(mob/user)
	if(!application_session_valid(user))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	return camera?.can_use() && camera.cargo_link == "freight" && camera.z == selected_z && (selected_z in visible_decks) && ship.get_freight_camera_for_deck("freight", selected_z) == camera && freight_session?.is_valid(user, null, FALSE)

/datum/computer_file/program/freight_manager/on_start(mob/living/user)
	// Opening the app is independent of ship location; ship context is required only for data/actions.
	if(user?.mind)
		user.mind.freight_manager_program_ref = WEAKREF(src)
	return ..()

/datum/computer_file/program/freight_manager/proc/clear_mind_program_ref(mob/user)
	if(user?.mind?.freight_manager_program_ref?.resolve() == src)
		user.mind.freight_manager_program_ref = null

/datum/computer_file/program/freight_manager/ui_interact(mob/user, datum/tgui/ui)
	if(!isliving(user))
		if(ui?.window)
			ui.close()
		return
	var/mob/living/living_user = user
	if(living_user.mind)
		living_user.mind.freight_manager_program_ref = WEAKREF(src)
	if(!bind_camera_session(living_user, TRUE) || !application_session_valid(living_user))
		// Keep the UI alive; use the explicit refresh action to resolve a ship when opened off-board.
		release_camera_session()
		viewer_ref = WEAKREF(living_user)
		session_missing = TRUE
		return
	session_missing = FALSE
	if(active_page == "camera")
		update_camera_screen()
	if(!cam_screen || !ui?.window)
		return
	var/datum/tgui_window/previous_window = map_window_ref?.resolve()
	var/client/previous_client = map_client_ref?.resolve()
	if(previous_window != ui.window || previous_client != user.client)
		if(previous_window)
			cam_screen.UnregisterSignal(previous_window, COMSIG_TGUI_WINDOW_VISIBLE)
		if(previous_client)
			cam_screen.hide_from_client(previous_client)
		map_window_ref = WEAKREF(ui.window)
		map_client_ref = WEAKREF(user.client)
		cam_screen.display_to(user, ui.window)

/datum/computer_file/program/freight_manager/ui_static_data(mob/user)
	return list("mapRef" = cam_screen?.assigned_map)

/datum/computer_file/program/freight_manager/ui_data(mob/user)
	if(!application_session_valid(user))
		return list("missing" = TRUE, "reason" = "Поднимитесь на борт своего корабля и обновите подключение. Если связи нет, уточните у капитана права просмотра. На узле для сдачи используйте Alt+ЛКМ по торговому терминалу.")
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	var/list/permissions = ship.freight_permissions_for(living_user.mind)
	var/can_accept = ship.freight_has_permission(living_user.mind, "ACCEPT")
	var/can_deliver = ship.freight_has_permission(living_user.mind, "DELIVER")
	var/can_view_finance = ship.freight_has_permission(living_user.mind, "FINANCE_VIEW")
	var/can_manage_access = ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS")
	var/quartermaster_restricted = overmap_freight_is_station_quartermaster(living_user.mind, hull)
	if(!overmap_freight_manager_page_allowed(active_page, can_view_finance, can_manage_access))
		active_page = "overview"

	var/camera_available = overmap_freight_manager_camera_page(active_page) && camera_session_valid(user)
	var/turf/selected_turf = camera_available ? selected_turf_ref?.resolve() : null
	var/list/decks = active_page == "camera" ? visible_decks.Copy() : list()
	var/show_nodes = active_page == "overview" || active_page == "offers"
	var/source_name = (show_nodes || active_page == "manifest") ? ship.freight_current_outpost() : null
	var/list/nodes = show_nodes ? ship.freight_trade_nodes(computer, quartermaster_restricted) : list()
	if(active_page == "offers")
		var/sight_tiles = camera_available ? overmap_freight_camera_view(camera) : null
		var/turf/manual_spawn = source_name && can_accept ? ship.manual_freight_spawn_tile(FREIGHT_KIND_CRATE) : null
		var/turf/passenger_spawn = source_name && can_accept ? ship.manual_freight_spawn_tile(FREIGHT_KIND_PASSENGER) : null
		var/has_capacity = ship.active_freight_contract_count() + length(ship.freight_reservations) < FREIGHT_MAX_ACTIVE_CONTRACTS
		for(var/list/node as anything in nodes)
			var/list/node_offers = node["offers"]
			for(var/list/offer as anything in node_offers)
				var/ready = FALSE
				if(node["current"] && source_name == node["name"] && can_accept && has_capacity && world.time >= ship.freight_next_offer)
					ready = offer["kind"] == FREIGHT_KIND_HEAVY ? (selected_turf && overmap_freight_placement_clear(selected_turf, offer["kind"], hull, camera, sight_tiles = sight_tiles) && !ship.freight_tile_reserved(selected_turf, offer["kind"])) : (offer["kind"] == FREIGHT_KIND_PASSENGER ? !!passenger_spawn : !!manual_spawn)
				if(offer["kind"] == FREIGHT_KIND_PASSENGER && (ship.freight_pending || world.time < ship.freight_passenger_retry_at))
					ready = FALSE
				offer["ready"] = ready
			node["offerCount"] = length(node_offers)

	var/list/contracts = active_page == "manifest" ? ship.freight_manifest(selected_turf, source_name, can_deliver) : list()
	var/manifest_count = 0
	if(active_page == "overview")
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(!contract.accepting)
				manifest_count++
	var/list/finance
	if(can_view_finance)
		if(active_page == "finance")
			finance = ship.freight_finance_data(living_user.mind)
		else if(active_page == "overview")
			var/datum/bank_account/remote/account = ship.get_freight_account()
			finance = list("balance" = account ? account.account_balance : 0, "debt" = account ? account.account_debt : 0, "history" = list())
	var/list/access = can_manage_access && (active_page == "access" || active_page == "finance") ? ship.freight_access_data(living_user.mind) : null
	return list(
		"missing" = FALSE,
		"page" = active_page,
		"mapRef" = cam_screen?.assigned_map,
		"ship" = hull.name,
		"camera" = camera_available ? camera.name : null,
		"cameraAvailable" = !!camera_available,
		"decks" = decks,
		"selectedDeck" = selected_z,
		"selectedTile" = selected_turf ? "X [selected_turf.x] · Y [selected_turf.y] · Z [selected_turf.z]" : null,
		"tile" = selected_turf ? "[selected_turf.x], [selected_turf.y], [selected_turf.z]" : null,
		"outpost" = source_name,
		"connectionStatus" = length(nodes) ? "Связь установлена: [length(nodes)] торговых узлов" : "Нет торговых узлов в радиусе связи",
		"permissions" = permissions,
		"canAccept" = can_accept,
		"canDeliver" = can_deliver,
		"quartermasterRestricted" = quartermaster_restricted,
		"canViewFinance" = can_view_finance,
		"canManageAccess" = can_manage_access,
		"activeCount" = ship.active_freight_contract_count(),
		"reservedCount" = length(ship.freight_reservations),
		"limit" = FREIGHT_MAX_ACTIVE_CONTRACTS,
		"pending" = !!ship.freight_pending,
		"cooldown" = max(0, ceil((ship.freight_next_offer - world.time) / (1 SECONDS))),
		"passengerCooldown" = max(0, ceil((ship.freight_passenger_retry_at - world.time) / (1 SECONDS))),
		"nodes" = nodes,
		"contracts" = contracts,
		"manifestCount" = manifest_count,
		"reviews" = active_page == "reviews" ? ship.freight_review_data(living_user.mind) : list(),
		"reputation" = active_page == "reputation" ? ship.freight_reputation_data() : list(),
		"finance" = finance,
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
		release_camera_session(FALSE, TRUE)
		if(!bind_camera_session(living_user, TRUE) || !application_session_valid(living_user))
			release_camera_session(TRUE, TRUE)
			session_missing = TRUE
			SStgui.update_uis(computer)
			return FALSE
		session_missing = FALSE
		SStgui.update_uis(computer)
		return TRUE
	if(!application_session_valid(living_user))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/turf/selected_turf = selected_turf_ref?.resolve()
	switch(action)
		if("select_page")
			var/requested_page = params["page"]
			if(!overmap_freight_manager_page_allowed(requested_page, ship.freight_has_permission(living_user.mind, "FINANCE_VIEW"), ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS")))
				return FALSE
			active_page = requested_page
			if(overmap_freight_manager_camera_page(active_page) && !bind_camera_session(living_user))
				kill_program(living_user)
				return FALSE
			if(active_page == "camera")
				update_camera_screen()
			else
				map_click_intercept?.restore_on(living_user)
				cam_screen?.set_display(null)
			SStgui.update_uis(computer)
			return TRUE
		if("select_deck")
			if(active_page != "camera")
				return FALSE
			var/requested_z = params["z"]
			if(!isnum(requested_z))
				requested_z = text2num(requested_z)
			if(!(requested_z in visible_decks))
				return FALSE
			var/obj/machinery/camera/freight_contract/camera = ship?.get_freight_camera_for_deck("freight", requested_z)
			if(!camera)
				return FALSE
			selected_z = requested_z
			camera_ref = WEAKREF(camera)
			QDEL_NULL(freight_session)
			freight_session = new(living_user, ship, camera, TRUE, src)
			selected_turf_ref = null
			update_camera_screen()
			SStgui.update_uis(computer)
			return TRUE
		if("clear_selection")
			selected_turf_ref = null
			SStgui.update_uis(computer)
			return TRUE
		if("accept")
			if(!istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "ACCEPT"))
				return FALSE
			var/source_name = ship.freight_current_outpost()
			if(!source_name)
				return FALSE
			for(var/list/offer as anything in ship.visible_freight_offers(source_name, ship.freight_routes(source_name), overmap_freight_is_station_quartermaster(living_user.mind, ship.port)))
				if(offer["id"] == params["id"] && offer["kind"] != FREIGHT_KIND_HEAVY)
					if(!manual_freight_session?.is_valid(living_user, null, TRUE, "ACCEPT", TRUE))
						return FALSE
					INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, accept_freight_offer), manual_freight_session, params["id"], null)
					return TRUE
			if(!camera_session_valid(living_user) || !selected_turf || params["tile"] != "[selected_turf.x], [selected_turf.y], [selected_turf.z]" || !istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "ACCEPT") || !freight_session?.is_valid(living_user, selected_turf, TRUE))
				return FALSE
			INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, accept_freight_offer), freight_session, params["id"], selected_turf)
			return TRUE
		if("deliver")
			if(!camera_session_valid(living_user) || !selected_turf || params["tile"] != "[selected_turf.x], [selected_turf.y], [selected_turf.z]" || !istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "DELIVER") || !freight_session?.is_valid(living_user, selected_turf, TRUE))
				return FALSE
			INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, deliver_freight_contract), freight_session, params["id"], selected_turf)
			return TRUE
		if("pay_bonus")
			if(!ship.freight_is_captain(living_user.mind))
				return FALSE
			if(!ship.pay_freight_bonus(living_user.mind, params["member"], params["amount"]))
				to_chat(living_user, span_warning("Премия не выплачена. Проверьте баланс и личный счёт получателя."))
			SStgui.update_uis(computer)
			return TRUE
		if("set_access")
			var/list/requested_permissions = params["permissions"]
			if(!ship || !ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS") || !istext(params["member"]) || !islist(requested_permissions))
				return FALSE
			if(!ship.set_freight_access(living_user.mind, params["member"], requested_permissions))
				return FALSE
			SStgui.update_uis(computer)
			return TRUE
	return FALSE

/datum/computer_file/program/freight_manager/ui_close(mob/user)
	clear_mind_program_ref(user)
	if(viewer_ref?.resolve() == user)
		release_camera_session()
	session_missing = FALSE
	return ..()

/datum/computer_file/program/freight_manager/background_program(mob/user)
	clear_mind_program_ref(user)
	release_camera_session()
	session_missing = FALSE
	return ..()

/datum/computer_file/program/freight_manager/kill_program(mob/user)
	clear_mind_program_ref(user)
	release_camera_session()
	session_missing = FALSE
	return ..()

/datum/computer_file/program/freight_manager/process_tick(seconds_per_tick)
	. = ..()
	var/mob/living/viewer = viewer_ref?.resolve()
	if(!viewer)
		return .
	if(!viewer.client)
		release_camera_session()
		session_missing = FALSE
		return .
	if(!application_session_valid(viewer))
		if(!session_missing)
			// Preserve the bound ship and viewer; membership checks are O(1) until the user returns or refreshes.
			release_camera_session(TRUE, TRUE)
			session_missing = TRUE
			SStgui.update_uis(computer)
		return .
	if(session_missing)
		if(!bind_camera_session(viewer))
			return .
		session_missing = FALSE
		SStgui.update_uis(computer)
	// A broken or missing camera must cancel cargo actions, but not disable access and finance.
	if(world.time < next_camera_refresh)
		return .
	next_camera_refresh = world.time + (1 SECONDS)
	if(overmap_freight_manager_camera_page(active_page))
		if(!bind_camera_session(viewer))
			kill_program(viewer)
			return .
		if(active_page == "camera")
			update_camera_screen()
	SStgui.update_uis(computer)
	return .

/datum/computer_file/program/freight_manager/proc/update_camera_screen()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(!ship || !camera?.can_use() || QDELETED(hull) || camera.z != selected_z || ship.get_freight_camera_for_deck("freight", selected_z) != camera)
		selected_turf_ref = null
		QDEL_NULL(freight_session)
		cam_screen?.show_camera_static()
		cam_screen?.set_display(null)
		return

	var/sight_tiles = overmap_freight_camera_view(camera)
	var/list/display_turfs = list()
	var/area/camera_area = get_area(camera)
	for(var/turf/visible_turf in sight_tiles)
		var/area/visible_area = get_area(visible_turf)
		if(visible_turf.z != selected_z || visible_area != camera_area || !hull.contains_deck(visible_turf.z) || !hull.shuttle_areas[visible_area])
			continue
		display_turfs += visible_turf

	if(!length(display_turfs))
		selected_turf_ref = null
		cam_screen.show_camera_static()
		cam_screen.set_display(null)
		return
	else
		var/turf/selected_turf = selected_turf_ref?.resolve()
		if(selected_turf && !(selected_turf in display_turfs))
			selected_turf_ref = null
		var/list/bbox = get_bbox_of_atoms(display_turfs)
		var/size_x = bbox[3] - bbox[1] + 1
		var/size_y = bbox[4] - bbox[2] + 1
		cam_screen.show_camera(display_turfs, size_x, size_y)
	cam_screen.set_display(camera)

/// Accept only this map control, including BYOND's window-qualified form.
/proc/overmap_freight_map_control_matches(control_id, map_id)
	if(!istext(control_id) || !istext(map_id) || !length(control_id) || !length(map_id))
		return FALSE
	if(control_id == map_id)
		return TRUE
	return length(control_id) > length(map_id) && copytext(control_id, length(control_id) - length(map_id)) == ".[map_id]"

/// Select cargo tiles only when the click originates from the active freight camera's map.
/datum/computer_file/program/freight_manager/proc/on_map_click(mob/source, params, atom/target)
	if(active_page != "camera" || source != viewer_ref?.resolve() || !camera_session_valid(source))
		return FALSE
	var/list/click_params = params2list(params)
	if(!overmap_freight_map_control_matches(click_params["click-control"], cam_screen?.assigned_map))
		return FALSE
	var/turf/clicked_turf = get_turf(target)
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!clicked_turf || clicked_turf.z != selected_z || !overmap_freight_camera_covers(clicked_turf, ship?.port, camera, TRUE))
		return FALSE
	selected_turf_ref = WEAKREF(clicked_turf)
	SStgui.update_uis(computer)
	return TRUE

/// Standard command PDA for away-mission captains; access remains attached to their mind.
/obj/item/modular_computer/pda/crew/freight_command
	starting_programs = list(/datum/computer_file/program/freight_manager)

/// Preserve the Mule's original PDA styling and inherited setup.
/obj/item/modular_computer/pda/crew/mule/freight_command/Initialize(mapload)
	. = ..()
	if(!find_file_by_name("freight_manager"))
		var/datum/computer_file/program/freight_manager/program = new
		if(!store_file(program))
			qdel(program)
