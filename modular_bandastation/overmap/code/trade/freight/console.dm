/// The native console has one exclusive operator session; boarding uses its own presentation.
/proc/overmap_freight_console_page_allowed(page, carrier)
	return page == "manifest" || (carrier && page == "offers")

/obj/item/circuitboard/computer/freight_contract
	name = "freight contract console"
	build_path = /obj/machinery/computer/camera_advanced/freight_contract

/obj/machinery/computer/camera_advanced/freight_contract
	name = "консоль транспортных контрактов"
	desc = "Приём заказов на перевозку грузов и пассажиров между торговыми узлами."
	icon_screen = "supply"
	icon_keyboard = "security_key"
	circuit = /obj/item/circuitboard/computer/freight_contract
	networks = list("freight_contract")
	jump_action = null
	move_up_action = null
	move_down_action = null
	add_usb_port = FALSE
	var/cargo_link = "freight"
	/// Weak links are revalidated on every use; outpost consoles resolve the ship currently docked here.
	var/datum/weakref/linked_hull_ref
	var/datum/weakref/session_hull_ref
	var/datum/weakref/session_camera_ref
	var/datum/weakref/boarding_ref
	/// A PDA borrows this mapped console; no separate eye or map is created.
	var/datum/weakref/pda_program_ref
	var/session_generation = 0
	var/active_freight_page = "offers"
	var/camera_mode = FALSE
	var/datum/freight_operation_session/freight_session
	var/datum/freight_reputation_view/reputation_view

/obj/machinery/computer/camera_advanced/freight_contract/Destroy()
	QDEL_NULL(freight_session)
	QDEL_NULL(reputation_view)
	return ..()

/obj/machinery/computer/camera_advanced/freight_contract/Initialize(mapload)
	. = ..()
	actions += new /datum/action/innate/freight_contract_offer(src)
	actions += new /datum/action/innate/freight_contract_delivery(src)
	actions += new /datum/action/innate/freight_reputation(src)

/obj/machinery/computer/camera_advanced/freight_contract/proc/hull_docked_at_this_outpost(obj/docking_port/mobile/overmap_ship/hull)
	if(!istype(hull) || QDELETED(hull) || !hull.overmap_ship?.is_registered())
		return FALSE
	var/datum/overmap/navigation/space/navigation = hull.overmap_ship.navigation
	if(navigation?.vessel != hull || !overmap_freight_physical_dock(navigation) || navigation.docked.berth.z != z)
		return FALSE
	var/datum/overmap/sector/space/sector = navigation.sector
	return istype(sector) && overmap_freight_is_corporation(sector.trade_outpost_names?["[z]"])

/obj/machinery/computer/camera_advanced/freight_contract/proc/hull_contains(atom/position, obj/docking_port/mobile/overmap_ship/hull)
	var/turf/tile = get_turf(position)
	return tile && hull && hull.contains_deck(tile.z) && hull.shuttle_areas[get_area(tile)]

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_hull(mob/living/user)
	RETURN_TYPE(/obj/docking_port/mobile/overmap_ship)
	if(session_hull_ref)
		var/obj/docking_port/mobile/overmap_ship/pinned = session_hull_ref.resolve()
		if(pinned?.overmap_ship?.is_registered() && (hull_contains(src, pinned) || hull_docked_at_this_outpost(pinned)))
			return pinned
		return null
	var/obj/docking_port/mobile/overmap_ship/local_hull = linked_hull_ref?.resolve()
	if(local_hull?.overmap_ship?.is_registered() && hull_contains(src, local_hull))
		return local_hull
	linked_hull_ref = null
	// Only acquisition uses the linear native containment lookup; never rebind an active session.
	local_hull = SSshuttle.get_containing_shuttle(src)
	if(istype(local_hull) && local_hull.overmap_ship?.is_registered() && hull_contains(src, local_hull))
		linked_hull_ref = WEAKREF(local_hull)
		return local_hull
	if(!user?.mind)
		return null
	var/obj/docking_port/mobile/overmap_ship/crew_hull = user.mind.away_mission_ship?.resolve()
	if(crew_hull)
		return hull_docked_at_this_outpost(crew_hull) ? crew_hull : null
	var/obj/docking_port/mobile/overmap_ship/found
	// Typed iteration filters ordinary shuttles; never cast heterogeneous entries with as anything.
	for(var/obj/docking_port/mobile/overmap_ship/candidate in SSshuttle.mobile_docking_ports)
		if(!overmap_freight_crew_member(user.mind, candidate) || !hull_docked_at_this_outpost(candidate))
			continue
		if(found)
			return null
		found = candidate
	return found

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_cargo_camera(obj/docking_port/mobile/overmap_ship/hull = get_hull(), fresh = FALSE)
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	if(boarding_ref)
		hull = boarding_receiver(hull)
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(!ship || !cargo_link || !ship.is_registered())
		return null
	if(session_camera_ref)
		var/obj/machinery/camera/freight_contract/pinned = session_camera_ref.resolve()
		return pinned?.can_use() && pinned.cargo_link == cargo_link && hull_contains(pinned, hull) && ship.get_freight_camera_for_deck(cargo_link, pinned.z, fresh) == pinned ? pinned : null

	// A ship may have one freight camera per deck. A local console prefers its own deck;
	// an outpost console uses the hull's primary deck and then the first valid camera deck.
	var/turf/console_turf = get_turf(src)
	var/deck_z = hull_contains(src, hull) ? console_turf.z : hull.z
	var/obj/machinery/camera/freight_contract/camera = ship.get_freight_camera_for_deck(cargo_link, deck_z, fresh)
	if(camera)
		return camera
	var/list/available_decks = ship.get_freight_camera_decks(cargo_link, fresh)
	if(!length(available_decks))
		return null
	return ship.get_freight_camera_for_deck(cargo_link, available_decks[1], fresh)

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_access(mob/living/user, obj/docking_port/mobile/overmap_ship/hull)
	return istype(user) && user.client && Adjacent(user) && !panel_open && can_interact(user) && (!issilicon(user) || HAS_SILICON_ACCESS(user)) && overmap_freight_crew_member(user.mind, hull)

/obj/machinery/computer/camera_advanced/freight_contract/can_use(mob/living/user)
	if(boarding_ref)
		return base_session_valid(user)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull(user)
	return operator_access(user, hull) && hull.overmap_ship?.freight_has_permission(user.mind, "VIEW")

/obj/machinery/computer/camera_advanced/freight_contract/process()
	if(!camera_mode)
		var/mob/living/operator = freight_session?.user_ref?.resolve()
		if(!base_session_valid(operator))
			unset_machine()
			return PROCESS_KILL
		return
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!session_valid(current_user, hull, camera) || !camera_covers(get_turf(eyeobj), hull, camera))
		unset_machine()
		return PROCESS_KILL

/obj/machinery/computer/camera_advanced/freight_contract/CreateEye()
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera()
	if(!camera)
		return FALSE
	eyeobj = new /mob/eye/camera/remote/freight_contract(get_turf(camera), src)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/attack_hand(mob/user, list/modifiers)
	if(current_user && !session_valid(current_user))
		unset_machine()
	if(!isliving(user))
		return
	var/mob/living/operator = user
	if(freight_session)
		var/mob/living/active_operator = freight_session.user_ref?.resolve()
		if(!ui_session_valid(active_operator))
			unset_machine()
		else
			if(active_operator != operator)
				balloon_alert(operator, "консоль занята")
				return
			ui_interact(operator)
			return
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull(operator)
	if(!operator_access(operator, hull) || !hull.overmap_ship?.freight_has_permission(operator.mind, "VIEW"))
		var/datum/overmap/ship_docking/boarding/link = hull?.overmap_ship?.navigation?.ship_docking
		if(!istype(link) || !boarding_access(operator, hull, link))
			balloon_alert(operator, "нет доступа к логистике")
			return
		boarding_ref = WEAKREF(link)
	session_hull_ref = WEAKREF(hull)
	session_camera_ref = null
	session_generation++
	active_freight_page = "offers"
	camera_mode = FALSE
	QDEL_NULL(freight_session)
	freight_session = new(operator, hull.overmap_ship, null, FALSE, src)
	begin_processing()
	ui_interact(operator)

/obj/machinery/computer/camera_advanced/freight_contract/proc/base_session_valid(mob/living/user)
	var/obj/docking_port/mobile/overmap_ship/hull = session_hull_ref?.resolve()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(pda_program_ref)
		var/datum/computer_file/program/freight_manager/program = pda_program_ref.resolve()
		return !QDELETED(src) && is_operational && !panel_open && !QDELETED(program) && program.native_console_ref?.resolve() == src && program.ship_ref?.resolve() == ship && program.application_session_valid(user) && freight_session?.user_ref?.resolve() == user && freight_session.ship_ref?.resolve() == ship && hull_contains(src, hull) && overmap_freight_user_on_hull(user, hull) && (ship.freight_has_permission(user.mind, "ACCEPT") || ship.freight_has_permission(user.mind, "DELIVER"))
	if(boarding_ref)
		return !QDELETED(user) && freight_session?.user_ref?.resolve() == user && freight_session.ship_ref?.resolve() == ship && boarding_access(user, hull, boarding_ref.resolve())
	return !QDELETED(src) && !QDELETED(user) && user.client && freight_session && freight_session.user_ref?.resolve() == user && ship?.is_registered() && (hull_contains(src, hull) || hull_docked_at_this_outpost(hull)) && freight_session.ship_ref?.resolve() == ship && operator_access(user, hull) && ship.freight_has_permission(user.mind, "VIEW")

/obj/machinery/computer/camera_advanced/freight_contract/proc/ui_session_valid(mob/living/user)
	return base_session_valid(user) && (!camera_mode || session_valid(user))

/// Use the mapped console's standard mode with a pinned camera and crew identity.
/obj/machinery/computer/camera_advanced/freight_contract/proc/open_pda_camera(mob/living/user, datum/overmap/ship/ship, obj/machinery/camera/freight_contract/camera, datum/computer_file/program/freight_manager/program)
	if(freight_session || current_user || QDELETED(program) || QDELETED(ship) || QDELETED(camera) || !is_operational || panel_open || !hull_contains(src, ship.port) || !overmap_freight_camera_belongs_to_hull(camera, ship.port) || camera.cargo_link != cargo_link)
		return FALSE
	pda_program_ref = WEAKREF(program)
	session_hull_ref = WEAKREF(ship.port)
	session_camera_ref = WEAKREF(camera)
	session_generation++
	active_freight_page = "offers"
	freight_session = new(user, ship, null, TRUE, src)
	if(!open_camera_session(user))
		unset_machine()
		return FALSE
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/open_camera_session(mob/living/user)
	if(camera_mode || !base_session_valid(user))
		return FALSE
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull(user)
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull, TRUE)
	if(!camera)
		balloon_alert(user, "грузовая камера недоступна")
		return FALSE
	session_camera_ref = WEAKREF(camera)
	session_generation++
	QDEL_NULL(freight_session)
	freight_session = new(user, hull.overmap_ship, camera, !!pda_program_ref, src)
	camera_mode = TRUE
	if(!eyeobj)
		if(!CreateEye())
			unset_machine()
			return FALSE
		SEND_SIGNAL(src, COMSIG_ADVANCED_CAMERA_EYE_CREATED, eyeobj)
	eyeobj.setLoc(get_turf(camera), TRUE)
	give_eye_control(user)
	if(!session_valid(user))
		unset_machine()
		return FALSE
	ui_interact(user)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/return_to_menu(mob/living/user)
	if(!camera_mode || current_user != user || !base_session_valid(user))
		return FALSE
	if(boarding_ref || pda_program_ref)
		remove_eye_control(user)
		return TRUE
	var/obj/docking_port/mobile/overmap_ship/hull = session_hull_ref?.resolve()
	remove_eye_control(user)
	if(QDELETED(hull) || !operator_access(user, hull) || !hull.overmap_ship?.freight_has_permission(user.mind, "VIEW"))
		return FALSE
	session_hull_ref = WEAKREF(hull)
	session_camera_ref = null
	session_generation++
	camera_mode = FALSE
	freight_session = new(user, hull.overmap_ship, null, FALSE, src)
	begin_processing()
	ui_interact(user)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_cached_camera_view(obj/machinery/camera/freight_contract/camera)
	return overmap_freight_camera_view(camera)

/obj/machinery/computer/camera_advanced/freight_contract/proc/camera_covers(turf/tile, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE, sight_tiles)
	if(boarding_ref)
		hull = boarding_receiver(hull)
	return overmap_freight_camera_covers(tile, hull, camera, fresh, sight_tiles)

/mob/eye/camera/remote/freight_contract
	visible_to_user = TRUE

/mob/eye/camera/remote/freight_contract/setLoc(turf/destination, force_update = FALSE)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = origin_ref?.resolve()
	if(!console?.camera_covers(destination))
		return
	return ..()

/mob/eye/camera/remote/freight_contract/can_z_move(direction, turf/start, turf/destination, z_move_flags = NONE, mob/living/rider)
	return FALSE

/obj/machinery/computer/camera_advanced/freight_contract/proc/placement_clear(turf/tile, kind, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE, anchor_checked = FALSE, sight_tiles, atom/movable/except_payload)
	return overmap_freight_placement_clear(tile, kind, hull, camera, fresh, anchor_checked, sight_tiles, except_payload)

/obj/machinery/computer/camera_advanced/freight_contract/proc/session_valid(mob/living/user, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull))
	return camera_mode && base_session_valid(user) && !QDELETED(eyeobj) && session_camera_ref && current_user == user && user.client?.eye == eyeobj && user.remote_control == eyeobj && !!camera

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_valid(mob/living/user, turf/tile, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE)
	return session_valid(user, hull, camera) && get_turf(eyeobj) == tile && camera_covers(tile, hull, camera, fresh)

/// A weak cache avoids scanning every trade core on each TGUI refresh.
/obj/machinery/computer/camera_advanced/freight_contract/proc/current_outpost(datum/overmap/navigation/space/navigation)
	var/datum/overmap/ship/ship = navigation?.vessel?.overmap_ship
	if(!ship || ship.navigation != navigation)
		return null
	return ship.freight_current_outpost()

/obj/machinery/computer/camera_advanced/freight_contract/proc/choose_contract(mob/living/user, offer_id, turf/tile, requested_generation)
	if(boarding_ref || (!isnull(requested_generation) && requested_generation != session_generation))
		return FALSE
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!ship || !istext(offer_id) || !operator_valid(user, tile, hull, camera, TRUE) || !freight_session?.is_valid(user, tile, TRUE))
		return FALSE
	INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, accept_freight_offer), freight_session, offer_id, tile)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/deliver_contract(mob/living/user, contract_id, turf/selected_tile, requested_generation)
	if(boarding_ref || (!isnull(requested_generation) && requested_generation != session_generation))
		return FALSE
	var/turf/tile = selected_tile ? selected_tile : get_turf(eyeobj)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!ship || !operator_valid(user, tile, hull, camera, TRUE) || !freight_session?.is_valid(user, tile, TRUE))
		return FALSE
	// The native camera action selects by eye position. TGUI supplies an explicit contract ID.
	if(isnull(contract_id) && isnull(requested_generation))
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(contract.status != FREIGHT_CONTRACT_ACTIVE || contract.manual_transport || contract.accepting || contract.settling)
				continue
			if(!freight_payload_at(contract.payload_ref?.resolve(), tile))
				continue
			if(contract_id)
				to_chat(user, span_warning("На клетке несколько грузов. Выберите контракт в манифесте."))
				return FALSE
			contract_id = REF(contract)
		if(!contract_id)
			to_chat(user, span_warning("Наведите камеру на контейнер с активным контрактом."))
			return FALSE
	INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, deliver_freight_contract), freight_session, contract_id, tile)
	return TRUE

/datum/action/innate/freight_contract_offer
	name = "Транспортные контракты"
	button_icon = 'modular_bandastation/overmap/icons/freight_actions.dmi'
	button_icon_state = "contracts"

/datum/action/innate/freight_contract_offer/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.ui_interact(owner)

/datum/action/innate/freight_contract_delivery
	name = "Сдать контейнер под камерой"
	button_icon = 'modular_bandastation/overmap/icons/freight_actions.dmi'
	button_icon_state = "deliver"

/datum/action/innate/freight_contract_delivery/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.deliver_contract(owner)

/datum/action/innate/freight_reputation
	name = "Репутация корпораций"
	button_icon = 'modular_bandastation/overmap/icons/freight_actions.dmi'
	button_icon_state = "reputation"

/datum/action/innate/freight_reputation/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.open_reputation(owner)

/obj/machinery/computer/camera_advanced/freight_contract/ui_status(mob/user, datum/ui_state/state)
	if(!isliving(user) || !ui_session_valid(user))
		return UI_CLOSE
	return UI_INTERACTIVE

/obj/machinery/computer/camera_advanced/freight_contract/ui_interact(mob/user, datum/tgui/ui)
	if(ui_status(user, ui_state(user)) != UI_INTERACTIVE)
		return
	. = ..()
	if(!open_freight_window(user, "FreightContracts", "Транспортные контракты") && !camera_mode)
		unset_machine()

/obj/machinery/computer/camera_advanced/freight_contract/ui_close(mob/user)
	. = ..()
	// In camera mode the HUD actions still own the session and can reopen the window.
	// In ordinary mode the contract window is the session's owner.
	if(!camera_mode && freight_session?.user_ref?.resolve() == user)
		unset_machine()

/// The cargo console owns only its contract window; reputation uses a separate datum.
/obj/machinery/computer/camera_advanced/freight_contract/proc/open_freight_window(mob/user, interface, title)
	if(ui_status(user, ui_state(user)) < UI_UPDATE)
		return null
	var/datum/tgui/ui
	for(var/datum/tgui/open_ui as anything in open_uis)
		if(QDELETED(open_ui) || open_ui.user != user || open_ui.interface != interface)
			continue
		ui = open_ui
		break
	if(ui)
		ui.process_status()
		if(ui.status <= UI_CLOSE)
			ui.close()
			ui = null
		else
			ui.watch_ship_updates(camera_mode || boarding_ref ? null : get_hull()?.overmap_ship, "freight", active_freight_page == "manifest" || !get_hull()?.freight_carrier)
			ui.send_update()
			return ui
	ui = new(user, src, interface, title)
	ui.window_key = "[REF(src)]-[interface]"
	ui.watch_ship_updates(camera_mode || boarding_ref ? null : get_hull()?.overmap_ship, "freight", active_freight_page == "manifest" || !get_hull()?.freight_carrier)
	if(!ui.open())
		qdel(ui)
		return null
	return ui

/obj/machinery/computer/camera_advanced/freight_contract/ui_data(mob/user)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	var/camera_active = camera_mode && session_valid(user, hull, camera)
	var/turf/tile = camera_active ? get_turf(eyeobj) : null
	if(boarding_ref)
		if(!base_session_valid(user))
			return list()
		return boarding_manifest(hull, camera, tile, user)
	var/list/context = ship?.manual_freight_context()
	var/source_name = context?["outpost"]
	var/obj/machinery/computer/trade_hub/terminal = context?["terminal"]
	var/list/offers = list()
	var/list/contracts = list()
	var/active_count = 0
	var/active_limit = ship ? ship.freight_active_contract_limit() : FREIGHT_BASE_ACTIVE_CONTRACTS
	var/list/permissions = ship && base_session_valid(user) ? ship.freight_permissions_for(user.mind) : list()
	var/can_view = ("VIEW" in permissions)
	var/can_accept = can_view && ("ACCEPT" in permissions)
	var/can_deliver = can_view && ("DELIVER" in permissions)
	var/carrier = !!hull?.freight_carrier
	var/page = carrier && active_freight_page == "offers" ? "offers" : "manifest"
	if(can_view)
		active_count = ship.active_freight_contract_count()
		if(carrier && source_name)
			var/list/routes = ship.freight_routes(source_name)
			if(page == "offers")
				var/list/board_offers = ship.visible_freight_offers(source_name, routes)
				if(length(board_offers))
					var/list/projection = ship.freight_offer_projection()
					var/placement_issue
					var/clear_heavy
					var/manual_ready
					var/passenger_ready
					var/available = can_accept && world.time >= ship.freight_next_offer && active_count + length(ship.freight_reservations) < active_limit
					for(var/list/offer as anything in board_offers)
						var/kind = offer["kind"]
						if(available && kind == FREIGHT_KIND_HEAVY && camera_active && isnull(clear_heavy))
							placement_issue = overmap_freight_placement_issue(tile, FREIGHT_KIND_HEAVY, hull, camera)
							if(!placement_issue && ship.freight_tile_reserved(tile, FREIGHT_KIND_HEAVY))
								placement_issue = "Площадка уже зарезервирована."
							clear_heavy = !placement_issue
						else if(available && kind == FREIGHT_KIND_PASSENGER && isnull(passenger_ready))
							passenger_ready = !ship.freight_pending && world.time >= ship.freight_passenger_retry_at && !!ship.manual_freight_spawn_tile(kind, terminal)
						else if(available && kind != FREIGHT_KIND_PASSENGER && kind != FREIGHT_KIND_HEAVY && isnull(manual_ready))
							manual_ready = !!ship.manual_freight_spawn_tile(FREIGHT_KIND_CRATE, terminal)
						var/list/public_offer = ship.public_freight_offer(offer, projection["route_destinations"])
						if(kind == FREIGHT_KIND_HEAVY)
							public_offer["placementIssue"] = placement_issue
						public_offer["ready"] = !!(kind == FREIGHT_KIND_HEAVY ? clear_heavy : (kind == FREIGHT_KIND_PASSENGER ? passenger_ready : manual_ready))
						offers += list(public_offer)
			else
				// Keep offer refill and expiry semantics independent of the visible tab.
				ship.freight_board(source_name, routes)
		if(page == "manifest")
			var/manual_console_available = !QDELETED(user) && user.Adjacent(src) && user.can_perform_action(src)
			contracts = ship.freight_manifest(camera_active ? tile : null, source_name, can_deliver, manual_console_available)
	return list(
		"page" = page,
		"generation" = session_generation,
		"canAccept" = can_accept,
		"canDeliver" = can_deliver,
		"carrier" = carrier,
		"outpost" = can_view ? source_name : null,
		"cameraMode" = camera_active,
		"cameraAvailable" = !!camera,
		"tile" = camera_active && tile ? "[tile.x], [tile.y]" : null,
		"pending" = can_view && !!ship?.freight_pending,
		"cooldown" = can_view ? max(0, ceil((ship.freight_next_offer - world.time) / (1 SECONDS))) : 0,
		"limit" = active_limit,
		"active_count" = active_count,
		"reserved_count" = can_view ? length(ship.freight_reservations) : 0,
		"passenger_cooldown" = can_view ? max(0, ceil((ship.freight_passenger_retry_at - world.time) / (1 SECONDS))) : 0,
		"offers" = offers,
		"contracts" = contracts,
	)

/// Reputation has its own TGUI source: it never builds offers or scans cargo tiles.
/datum/freight_reputation_view
	var/datum/weakref/console_ref

/datum/freight_reputation_view/New(obj/machinery/computer/camera_advanced/freight_contract/console)
	. = ..()
	console_ref = WEAKREF(console)

/datum/freight_reputation_view/Destroy()
	SStgui.close_uis(src)
	console_ref = null
	return ..()

/datum/freight_reputation_view/ui_host(mob/user)
	return console_ref?.resolve()

/datum/freight_reputation_view/ui_state(mob/user)
	return GLOB.always_state

/datum/freight_reputation_view/ui_status(mob/user, datum/ui_state/state)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = console?.get_hull()
	return console?.ui_session_valid(user) && hull.overmap_ship.freight_has_permission(user.mind, "VIEW") ? UI_INTERACTIVE : UI_CLOSE

/datum/freight_reputation_view/ui_interact(mob/user, datum/tgui/ui)
	if(ui_status(user) != UI_INTERACTIVE)
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "FreightReputation", "Репутация корпораций")
		if(!ui.open())
			qdel(ui)
			return
	var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = console?.get_hull()
	ui.watch_ship_updates(hull?.overmap_ship, "freight")

/datum/freight_reputation_view/ui_data(mob/user)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = console?.get_hull()
	if(!console || !console.ui_session_valid(user) || !hull.overmap_ship.freight_has_permission(user.mind, "VIEW"))
		return list("reputation" = list())
	var/datum/overmap/ship/ship = hull.overmap_ship
	return list("reputation" = ship.freight_reputation_data(), "progress" = ship.freight_reputation_progress_data())

/obj/machinery/computer/camera_advanced/freight_contract/proc/open_reputation(mob/user)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	if(!ui_session_valid(user) || !hull.overmap_ship.freight_has_permission(user.mind, "VIEW"))
		return
	if(!reputation_view)
		reputation_view = new(src)
	reputation_view.ui_interact(user)

/obj/machinery/computer/camera_advanced/freight_contract/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(..())
		return TRUE
	var/mob/living/user = ui.user
	if(!base_session_valid(user))
		return FALSE
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(boarding_ref)
		switch(action)
			if("open_camera")
				return open_camera_session(user)
			if("close_camera")
				return return_to_menu(user)
			if("redirect")
				if(!redirect_shipment(user, hull, params))
					balloon_alert(user, "перенос невозможен")
				return TRUE
		return FALSE
	if(!ship?.freight_has_permission(user.mind, "VIEW"))
		return FALSE
	switch(action)
		if("select_page")
			var/page = params["page"]
			if(params["generation"] != session_generation || !overmap_freight_console_page_allowed(page, hull.freight_carrier))
				return FALSE
			active_freight_page = page
			ui.watch_ship_updates(camera_mode ? null : ship, "freight", page == "manifest")
			return TRUE
		if("open_camera")
			return open_camera_session(user)
		if("close_camera")
			return return_to_menu(user)
		if("accept")
			if(!hull?.freight_carrier || !istext(params["id"]))
				return TRUE
			var/list/selected_offer
			var/source_name = ship.freight_current_outpost(TRUE)
			for(var/list/offer as anything in ship.visible_freight_offers(source_name, ship.freight_routes(source_name)))
				if(offer["id"] == params["id"])
					selected_offer = offer
					break
			if(!selected_offer)
				return TRUE
			if(selected_offer["kind"] == FREIGHT_KIND_HEAVY)
				var/turf/tile = get_turf(eyeobj)
				if(!camera_mode || !operator_valid(user, tile, hull, get_cargo_camera(hull), TRUE) || params["tile"] != "[tile.x], [tile.y]")
					return TRUE
				INVOKE_ASYNC(src, PROC_REF(choose_contract), user, params["id"], tile, session_generation)
			else
				if(!freight_session?.is_valid(user, null, TRUE, "ACCEPT", TRUE))
					return FALSE
				INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, accept_freight_offer), freight_session, params["id"], null)
			return TRUE
		if("deliver")
			var/turf/tile = get_turf(eyeobj)
			if(!camera_mode || !tile || !istext(params["id"]) || params["tile"] != "[tile.x], [tile.y]")
				return TRUE
			INVOKE_ASYNC(src, PROC_REF(deliver_contract), user, params["id"], tile, session_generation)
			return TRUE
		if("deliver_nearby")
			if(!istext(params["id"]) || !freight_session?.is_valid(user, null, TRUE, "DELIVER", TRUE))
				return FALSE
			var/datum/overmap_freight_contract/selected_contract
			for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
				if(REF(contract) == params["id"])
					selected_contract = contract
					break
			if(QDELETED(selected_contract) || !selected_contract.terminal_handoff_allowed)
				return FALSE
			INVOKE_ASYNC(ship, TYPE_PROC_REF(/datum/overmap/ship, deliver_manual_freight), user, selected_contract, null, src)
			return TRUE
		if("reputation")
			open_reputation(user)
			return TRUE
	return FALSE

/obj/machinery/computer/camera_advanced/freight_contract/GrantActions(mob/living/user)
	. = ..()
	RegisterSignal(user, COMSIG_MOB_CTRL_CLICKED, PROC_REF(select_freight_tile))
	RegisterSignal(user, COMSIG_MOB_LOGOUT, PROC_REF(operator_logout))
	if(pda_program_ref)
		RegisterSignal(user, COMSIG_MOVABLE_MOVED, PROC_REF(pda_operator_moved))

/obj/machinery/computer/camera_advanced/freight_contract/proc/pda_operator_moved(mob/living/user)
	SIGNAL_HANDLER
	if(pda_program_ref && !overmap_freight_user_on_hull(user, session_hull_ref?.resolve()))
		unset_machine()

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_logout(mob/living/user)
	SIGNAL_HANDLER
	unset_machine()

/obj/machinery/computer/camera_advanced/freight_contract/unset_machine()
	boarding_ref = null
	if(current_user)
		remove_eye_control(current_user)
	else
		pda_program_ref = null
		QDEL_NULL(freight_session)
		session_hull_ref = null
		session_camera_ref = null
		session_generation++
		active_freight_page = "offers"
		camera_mode = FALSE
		SStgui.close_uis(src)
		QDEL_NULL(reputation_view)
	end_processing()

/obj/machinery/computer/camera_advanced/freight_contract/remove_eye_control(mob/living/user)
	if(user != current_user)
		return
	boarding_ref = null
	if(user)
		UnregisterSignal(user, list(COMSIG_MOB_CTRL_CLICKED, COMSIG_MOB_LOGOUT))
		if(pda_program_ref)
			UnregisterSignal(user, COMSIG_MOVABLE_MOVED)
		for(var/datum/action/action as anything in actions)
			action.Remove(user)
	pda_program_ref = null
	if(!QDELETED(eyeobj))
		eyeobj.assign_user(null)
	if(user && user.remote_control == eyeobj)
		user.remote_control = null
	if(user?.client && should_supress_view_changes)
		user.client.view_size.unsupress()
	current_user = null
	camera_mode = FALSE
	QDEL_NULL(freight_session)
	session_hull_ref = null
	session_camera_ref = null
	session_generation++
	active_freight_page = "offers"
	SStgui.close_uis(src)
	QDEL_NULL(reputation_view)
	end_processing()

/obj/machinery/computer/camera_advanced/freight_contract/proc/select_freight_tile(mob/living/user, atom/target)
	SIGNAL_HANDLER
	if(operator_valid(user, get_turf(eyeobj)))
		var/turf/tile = get_turf(target)
		if(camera_covers(tile))
			eyeobj.setLoc(tile, TRUE)
	return COMSIG_MOB_CANCEL_CLICKON

/// Only the attacking hull of the same physically latched pair can receive cargo.
/obj/machinery/computer/camera_advanced/freight_contract/proc/boarding_receiver(obj/docking_port/mobile/overmap_ship/victim, datum/overmap/ship_docking/boarding/link = boarding_ref?.resolve())
	RETURN_TYPE(/obj/docking_port/mobile/overmap_ship)
	if(QDELETED(victim) || !istype(link) || !link.flush || link.closing || link.joining || link.release_helm || QDELETED(link.collar) || !link.holds_pair())
		return null
	if(link.second.vessel != victim || victim.overmap_ship?.navigation != link.second || !hull_contains(src, victim) || !link.first.vessel?.overmap_ship?.is_registered())
		return null
	return link.first.vessel

/obj/machinery/computer/camera_advanced/freight_contract/proc/boarding_access(mob/living/user, obj/docking_port/mobile/overmap_ship/victim, datum/overmap/ship_docking/boarding/link, required_permission = "VIEW")
	var/obj/docking_port/mobile/overmap_ship/receiver = boarding_receiver(victim, link)
	return receiver && is_operational && hull_contains(user, victim) && operator_access(user, receiver) \
		&& receiver.overmap_ship.freight_has_permission(user.mind, "VIEW") \
		&& receiver.overmap_ship.freight_has_permission(user.mind, required_permission)

/obj/machinery/computer/camera_advanced/freight_contract/proc/boarding_manifest(obj/docking_port/mobile/overmap_ship/victim, obj/machinery/camera/freight_contract/camera, turf/tile, mob/living/user)
	var/obj/docking_port/mobile/overmap_ship/receiver = boarding_receiver(victim)
	var/datum/overmap/ship/ship = receiver.overmap_ship
	var/list/items = list()
	var/list/space = list()
	var/capacity = receiver.has_ship_bank() && ship.active_freight_contract_count() + length(ship.freight_reservations) < ship.freight_active_contract_limit()
	var/can_redirect = ship.freight_has_permission(user?.mind, "DELIVER")
	for(var/datum/overmap_freight_contract/job as anything in victim.overmap_ship.freight_contracts)
		if(!job.can_redirect(victim))
			continue
		if(isnull(space[job.kind]))
			space[job.kind] = capacity && tile && !ship.freight_tile_reserved(tile, job.kind) && overmap_freight_placement_clear(tile, job.kind, receiver, camera)
		items += list(list("id" = REF(job), "number" = job.operation_id, "name" = job.payload_name, "kind" = job.kind, "price" = job.resale_price(), "ready" = !!space[job.kind]))
	return list("boarding" = receiver.name, "items" = items, "capacity" = capacity, "canRedirect" = can_redirect, "cameraMode" = !!tile, "cameraAvailable" = !!camera, "tile" = tile ? "[tile.x], [tile.y], [tile.z]" : null, "generation" = session_generation)

/obj/machinery/computer/camera_advanced/freight_contract/proc/redirect_shipment(mob/living/user, obj/docking_port/mobile/overmap_ship/victim, list/params)
	var/turf/tile = get_turf(eyeobj)
	if(!tile || params["generation"] != session_generation || params["tile"] != "[tile.x], [tile.y], [tile.z]" || !operator_valid(user, tile, fresh = TRUE))
		return FALSE
	var/datum/overmap/ship_docking/boarding/link = boarding_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/receiver = boarding_receiver(victim, link)
	var/datum/overmap/ship/ship = receiver?.overmap_ship
	if(!ship || !ship.get_freight_account() || !boarding_access(user, victim, link, "DELIVER") || ship.active_freight_contract_count() + length(ship.freight_reservations) >= ship.freight_active_contract_limit())
		return FALSE
	for(var/datum/overmap_freight_contract/job as anything in victim.overmap_ship.freight_contracts)
		if(REF(job) != params["id"] || !job.can_redirect(victim))
			continue
		if(ship.freight_tile_reserved(tile, job.kind) || !overmap_freight_placement_clear(tile, job.kind, receiver, get_cargo_camera(victim), TRUE) || !job.check_validity())
			return FALSE
		if(!boarding_access(user, victim, link, "DELIVER"))
			return FALSE
		var/atom/movable/payload = job.payload_ref.resolve()
		var/turf/origin = get_turf(payload)
		job.settling = TRUE
		job.handing_off = TRUE
		var/exception/problem
		try
			payload.forceMove(tile)
		catch(var/exception/error)
			problem = error
		job.handing_off = FALSE
		job.settling = FALSE
		if(problem || QDELETED(payload) || payload.loc != tile || !freight_payload_on_hull(payload, receiver) || !boarding_access(user, victim, link, "DELIVER") || job.status != FREIGHT_CONTRACT_ACTIVE)
			if(!QDELETED(payload) && payload.loc == tile)
				payload.forceMove(origin)
			if(!QDELETED(job))
				job.check_validity()
			if(problem)
				throw problem
			return FALSE
		var/pending_incident = job.incident
		var/pending_roll = job.incident_roll_pending
		job.fail("Груз перенаправлен с бортовой консоли при абордаже", FALSE)
		job.payload_ref = null
		if(job.shipment_name)
			payload.name = "[initial(payload.name)]: [job.shipment_name] (перенаправлено)"
		var/datum/overmap_freight_contract/lot = new(ship, ship.navigation.sector, job.source_name, "Любой торговый узел", job.kind, job.resale_price(), payload, deferred = TRUE)
		lot.seized = TRUE
		lot.accepting = FALSE
		lot.deadline = INFINITY
		lot.shipment_name = job.shipment_name
		lot.flight_remaining = job.flight_remaining
		lot.incident_report = job.incident_report
		lot.incident = pending_incident
		lot.incident_roll_pending = pending_roll
		lot.freight_waybill_number = job.freight_waybill_number
		lot.freight_original_operation = job.freight_original_operation ? job.freight_original_operation : job.operation_id
		lot.freight_seal_code = job.freight_seal_code
		lot.freight_expected_fields = job.freight_expected_fields?.Copy()
		lot.schedule_audit()
		to_chat(user, span_notice("Перенос завершён. Партия [lot.operation_id] внесена в манифест [receiver.name]."))
		ship.notify_freight_crew("В трюм поступил [lot.payload_name]. Выкуп на любом торговом узле — [lot.reward] кр.", dispatch = TRUE)
		log_game("[key_name(user)] redirected [job.operation_id] from [victim.name] to [receiver.name] as [lot.operation_id].")
		return TRUE
	return FALSE
