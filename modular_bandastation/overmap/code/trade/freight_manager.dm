/datum/overmap/ship
	/// Per-deck camera cache shared by the PDA and deck-aware freight consoles.
	var/list/freight_camera_deck_refs = list()
	var/list/freight_camera_deck_scan_retry = list()
	var/list/freight_camera_deck_cache_until = list()

/// Resolve the unique freight camera for one physical deck.
/// Multiple cameras with the same link on the same deck are treated as ambiguous.
/datum/overmap/ship/proc/get_freight_camera_for_deck(cargo_link, deck_z, fresh = FALSE)
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	if(QDELETED(port) || !is_registered() || !istext(cargo_link) || !length(cargo_link) || !isnum(deck_z) || !port.contains_deck(deck_z))
		return null

	var/cache_key = "[cargo_link]#[deck_z]"
	var/datum/weakref/camera_ref = freight_camera_deck_refs[cache_key]
	var/obj/machinery/camera/freight_contract/cached_camera = camera_ref?.resolve()
	if(!fresh && world.time < freight_camera_deck_cache_until[cache_key] && cached_camera && cached_camera.z == deck_z && cached_camera.can_use() && cached_camera.cargo_link == cargo_link && overmap_freight_camera_belongs_to_hull(cached_camera, port))
		return cached_camera

	freight_camera_deck_refs -= cache_key
	if(!fresh && world.time < freight_camera_deck_scan_retry[cache_key])
		return null

	var/obj/machinery/camera/freight_contract/found
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.z != deck_z || camera.cargo_link != cargo_link || !camera.can_use() || !overmap_freight_camera_belongs_to_hull(camera, port))
			continue
		if(found)
			freight_camera_deck_scan_retry[cache_key] = world.time + (2 SECONDS)
			return null
		found = camera

	if(found)
		freight_camera_deck_refs[cache_key] = WEAKREF(found)
		freight_camera_deck_cache_until[cache_key] = world.time + (2 SECONDS)
		freight_camera_deck_scan_retry -= cache_key
	else
		freight_camera_deck_scan_retry[cache_key] = world.time + (2 SECONDS)
	return found

/// Return only decks with exactly one active freight camera for this hull and cargo link.
/datum/overmap/ship/proc/get_freight_camera_decks(cargo_link)
	if(QDELETED(port) || !is_registered() || !istext(cargo_link) || !length(cargo_link))
		return list()

	var/list/candidate_decks = list()
	var/list/duplicate_decks = list()
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.cargo_link != cargo_link || !camera.can_use() || !overmap_freight_camera_belongs_to_hull(camera, port))
			continue
		if(camera.z in candidate_decks)
			duplicate_decks |= camera.z
		else
			candidate_decks += camera.z

	var/list/available_decks = list()
	for(var/deck_z in candidate_decks)
		if(deck_z in duplicate_decks)
			var/cache_key = "[cargo_link]#[deck_z]"
			freight_camera_deck_refs -= cache_key
			freight_camera_deck_cache_until -= cache_key
			continue
		if(get_freight_camera_for_deck(cargo_link, deck_z))
			available_decks += deck_z
	return available_decks

/// Shared lookup for the single mapped freight camera associated with a hull and cargo link.
/// The weak cache avoids rescanning the machine registry during ordinary PDA and console refreshes.
/datum/overmap/ship/proc/get_freight_camera(cargo_link)
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	if(QDELETED(port) || !is_registered() || !istext(cargo_link) || !length(cargo_link))
		return null

	var/datum/weakref/camera_ref = freight_camera_refs[cargo_link]
	var/obj/machinery/camera/freight_contract/cached_camera = camera_ref?.resolve()
	if(cached_camera && cached_camera.can_use() && cached_camera.cargo_link == cargo_link && overmap_freight_camera_belongs_to_hull(cached_camera, port))
		return cached_camera

	freight_camera_refs -= cargo_link
	if(world.time < freight_camera_scan_retry[cargo_link])
		return null

	var/obj/machinery/camera/freight_contract/found
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.cargo_link != cargo_link || !camera.can_use() || !overmap_freight_camera_belongs_to_hull(camera, port))
			continue
		if(found)
			freight_camera_scan_retry[cargo_link] = world.time + (2 SECONDS)
			return null
		found = camera

	if(found)
		freight_camera_refs[cargo_link] = WEAKREF(found)
		freight_camera_scan_retry -= cargo_link
	else
		freight_camera_scan_retry[cargo_link] = world.time + (2 SECONDS)
	return found

/// Camera lookup is shared by the stationary console and the PDA Freight Manager.
/proc/overmap_freight_camera_belongs_to_hull(obj/machinery/camera/freight_contract/camera, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(camera) || QDELETED(hull))
		return FALSE
	var/turf/camera_turf = get_turf(camera)
	return camera_turf && hull.contains_deck(camera_turf.z) && hull.shuttle_areas[get_area(camera_turf)]

/// Resolve the registered ship carrying the user without scanning all world objects.
/// Away-mission crew use their authoritative assignment; Cargo S uses the native containment API.
/proc/overmap_freight_hull_for_user(mob/living/user)
	if(QDELETED(user) || !user.mind)
		return null

	var/obj/docking_port/mobile/overmap_ship/hull = user.mind.away_mission_ship?.resolve()
	if(!hull)
		var/obj/docking_port/mobile/containing_port = SSshuttle.get_containing_shuttle(user)
		if(!istype(containing_port, /obj/docking_port/mobile/overmap_ship))
			return null
		hull = containing_port

	var/turf/user_turf = get_turf(user)
	if(!user_turf || !hull.overmap_ship?.is_registered() || !hull.contains_deck(user_turf.z) || !hull.shuttle_areas[get_area(user_turf)])
		return null
	if(!overmap_freight_crew_member(user.mind, hull))
		return null
	return hull

/// PDA application for the ship-owned freight service. The camera remains an interface adapter;
/// all contract, permission and settlement operations execute on /datum/overmap/ship.
/datum/computer_file/program/freight_manager
	filename = "freight_manager"
	filedesc = "Корабельная логистика"
	extended_desc = "Управление контрактами, грузовой камерой, репутацией и финансами корабля."
	downloader_category = PROGRAM_CATEGORY_SUPPLY
	program_flags = PROGRAM_ON_NTNET_STORE
	can_run_on_flags = PROGRAM_PDA
	size = 2
	tgui_id = "NtosFreightManager"
	program_icon = "truck"
	alert_able = TRUE
	always_update_ui = TRUE

	var/atom/movable/screen/map_view/camera/cam_screen
	var/datum/weakref/viewer_ref
	var/datum/weakref/map_window_ref
	var/datum/weakref/map_client_ref
	var/next_camera_refresh = 0
	var/datum/weakref/ship_ref
	var/datum/weakref/camera_ref
	var/datum/weakref/selected_turf_ref
	var/datum/freight_operation_session/freight_session
	var/selected_z
	var/list/visible_decks = list()

/datum/computer_file/program/freight_manager/on_install(datum/computer_file/source, obj/item/modular_computer/computer_installing, mob/user)
	. = ..()
	QDEL_NULL(cam_screen)
	cam_screen = new
	cam_screen.generate_view("freight_camera_[REF(src)]_map")

/datum/computer_file/program/freight_manager/Destroy()
	release_camera_session()
	QDEL_NULL(cam_screen)
	return ..()

/datum/computer_file/program/freight_manager/proc/release_camera_session()
	var/mob/living/viewer = viewer_ref?.resolve()
	if(viewer)
		UnregisterSignal(viewer, COMSIG_MOB_MAP_CONTROL_CLICK)
	var/datum/tgui_window/map_window = map_window_ref?.resolve()
	if(map_window && cam_screen)
		cam_screen.UnregisterSignal(map_window, COMSIG_TGUI_WINDOW_VISIBLE)
	var/client/map_client = map_client_ref?.resolve()
	cam_screen?.hide_from_client(map_client)
	map_window_ref = null
	map_client_ref = null
	next_camera_refresh = 0
	cam_screen?.set_display(null)
	QDEL_NULL(freight_session)
	viewer_ref = null
	ship_ref = null
	camera_ref = null
	selected_turf_ref = null
	selected_z = null
	visible_decks.Cut()

/datum/computer_file/program/freight_manager/proc/bind_camera_session(mob/living/user)
	var/mob/living/current_viewer = viewer_ref?.resolve()
	if(current_viewer && current_viewer != user)
		return FALSE

	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(user)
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
		selected_deck = selected_z in available_decks ? selected_z : (hull.z in available_decks ? hull.z : available_decks[1])
		camera = ship.get_freight_camera_for_deck("freight", selected_deck)

	var/register_click_signal = current_viewer != user
	if(current_viewer == user && camera_ref?.resolve() != camera)
		QDEL_NULL(freight_session)
		selected_turf_ref = null

	viewer_ref = WEAKREF(user)
	ship_ref = WEAKREF(ship)
	camera_ref = camera ? WEAKREF(camera) : null
	if(!camera)
		QDEL_NULL(freight_session)
		selected_turf_ref = null
	else if(!freight_session || freight_session.ship_ref?.resolve() != ship || freight_session.camera_ref?.resolve() != camera || freight_session.user_ref?.resolve() != user)
		QDEL_NULL(freight_session)
		freight_session = new(user, ship, camera, TRUE, src)
	selected_z = selected_deck
	visible_decks = available_decks.Copy()
	if(register_click_signal)
		RegisterSignal(user, COMSIG_MOB_MAP_CONTROL_CLICK, PROC_REF(on_map_click))
	return TRUE

/// Viewing commercial data requires a live onboard user and device, not a working camera.
/datum/computer_file/program/freight_manager/proc/application_session_valid(mob/user)
	if(!isliving(user) || QDELETED(src) || QDELETED(user) || !user.client || viewer_ref?.resolve() != user || QDELETED(computer) || !computer.enabled || computer.active_program != src)
		return FALSE
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(living_user)
	var/turf/device_tile = get_turf(computer)
	return ship && hull && hull == ship.port && ship.freight_has_permission(user.mind, "VIEW") && device_tile && hull.contains_deck(device_tile.z) && hull.shuttle_areas[get_area(device_tile)]

/datum/computer_file/program/freight_manager/proc/camera_session_valid(mob/user)
	if(!application_session_valid(user))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	return camera?.can_use() && camera.cargo_link == "freight" && camera.z == selected_z && (selected_z in visible_decks) && ship.get_freight_camera_for_deck("freight", selected_z) == camera && freight_session?.is_valid(user, null, FALSE)

/datum/computer_file/program/freight_manager/on_start(mob/living/user)
	if(!..())
		return FALSE
	if(!bind_camera_session(user))
		to_chat(user, span_warning("Логистика недоступна: требуется находиться на корабле, иметь разрешение VIEW."))
		release_camera_session()
		return FALSE
	return TRUE

/datum/computer_file/program/freight_manager/ui_interact(mob/user, datum/tgui/ui)
	if(!isliving(user))
		ui?.close()
		return
	var/mob/living/living_user = user
	if(!bind_camera_session(living_user) || !application_session_valid(living_user))
		ui?.close()
		return
	update_camera_screen()
	if(!cam_screen || !ui?.window)
		return
	var/datum/tgui_window/previous_window = map_window_ref?.resolve()
	var/client/previous_client = map_client_ref?.resolve()
	if(previous_window != ui.window || previous_client != user.client)
		if(previous_window)
			cam_screen.UnregisterSignal(previous_window, COMSIG_TGUI_WINDOW_VISIBLE)
		if(previous_client && previous_client != user.client)
			cam_screen.hide_from_client(previous_client)
		map_window_ref = WEAKREF(ui.window)
		map_client_ref = WEAKREF(user.client)
		cam_screen.display_to(user, ui.window)

/datum/computer_file/program/freight_manager/ui_static_data(mob/user)
	return list("mapRef" = cam_screen?.assigned_map)

/datum/computer_file/program/freight_manager/ui_data(mob/user)
	if(!application_session_valid(user))
		return list("missing" = TRUE, "reason" = "Нет действующей сессии. Проверьте разрешение VIEW и положение на борту.")
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	var/camera_available = camera_session_valid(user)
	var/turf/selected_turf = camera_available ? selected_turf_ref?.resolve() : null
	var/list/decks = list()
	for(var/z_level in visible_decks)
		decks += list(z_level)

	var/list/permissions = ship.freight_permissions_for(living_user.mind)
	var/can_accept = ship.freight_has_permission(living_user.mind, "ACCEPT")
	var/can_deliver = ship.freight_has_permission(living_user.mind, "DELIVER")
	var/can_view_finance = ship.freight_has_permission(living_user.mind, "FINANCE_VIEW")
	var/can_manage_access = ship.freight_has_permission(living_user.mind, "MANAGE_ACCESS")
	var/source_name = ship.freight_current_outpost()
	var/sight_tiles = camera_available ? overmap_freight_camera_view(camera) : null
	var/list/nodes = ship.freight_trade_nodes(computer)
	for(var/list/node as anything in nodes)
		var/list/node_offers = node["offers"]
		for(var/list/offer as anything in node_offers)
			var/ready = FALSE
			if(node["current"] && source_name == node["name"] && can_accept && selected_turf && ship.active_freight_contract_count() + length(ship.freight_reservations) < 4 && world.time >= ship.freight_next_offer)
				ready = overmap_freight_placement_clear(selected_turf, offer["kind"], hull, camera, sight_tiles = sight_tiles) && !ship.freight_tile_reserved(selected_turf, offer["kind"])
			if(offer["kind"] == "passenger" && (ship.freight_pending || world.time < ship.freight_passenger_retry_at))
				ready = FALSE
			offer["ready"] = ready
		node["offerCount"] = length(node_offers)

	var/list/contracts = list()
	for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
		if(contract.accepting)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		var/selected = payload && selected_turf && freight_payload_at(payload, selected_turf)
		contracts += list(list(
			"id" = REF(contract),
			"name" = payload ? payload.name : contract.payload_name,
			"destination" = contract.destination_name,
			"source" = contract.source_name,
			"kind" = contract.kind,
			"reward" = contract.reward,
			"seconds" = max(0, ceil((contract.deadline - world.time) / (1 SECONDS))),
			"selected" = selected,
			"status" = contract.status,
			"failure_reason" = contract.failure_reason,
			"ready" = can_deliver && contract.status == "active" && selected && !contract.settling && source_name == contract.destination_name && contract.sector_ref?.resolve() == ship.navigation?.sector,
		))

	var/list/finance = can_view_finance ? ship.freight_finance_data(living_user.mind) : null
	var/list/access = can_manage_access ? ship.freight_access_data(living_user.mind) : null
	return list(
		"missing" = FALSE,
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
		"canViewFinance" = can_view_finance,
		"canManageAccess" = can_manage_access,
		"activeCount" = ship.active_freight_contract_count(),
		"reservedCount" = length(ship.freight_reservations),
		"limit" = 4,
		"pending" = !!ship.freight_pending,
		"cooldown" = max(0, ceil((ship.freight_next_offer - world.time) / (1 SECONDS))),
		"passengerCooldown" = max(0, ceil((ship.freight_passenger_retry_at - world.time) / (1 SECONDS))),
		"nodes" = nodes,
		"contracts" = contracts,
		"reputation" = ship.freight_reputation_data(),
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
	if(!application_session_valid(living_user))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/turf/selected_turf = selected_turf_ref?.resolve()
	switch(action)
		if("select_deck")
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
			if(!camera_session_valid(living_user) || !selected_turf || params["tile"] != "[selected_turf.x], [selected_turf.y], [selected_turf.z]" || !istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "ACCEPT") || !freight_session?.is_valid(living_user, selected_turf, TRUE))
				return FALSE
			INVOKE_ASYNC(ship, PROC_REF(accept_freight_offer), freight_session, params["id"], selected_turf)
			return TRUE
		if("deliver")
			if(!camera_session_valid(living_user) || !selected_turf || params["tile"] != "[selected_turf.x], [selected_turf.y], [selected_turf.z]" || !istext(params["id"]) || !ship.freight_has_permission(living_user.mind, "DELIVER") || !freight_session?.is_valid(living_user, selected_turf, TRUE))
				return FALSE
			INVOKE_ASYNC(ship, PROC_REF(deliver_freight_contract), freight_session, params["id"], selected_turf)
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
	if(viewer_ref?.resolve() == user)
		release_camera_session()
	return ..()

/datum/computer_file/program/freight_manager/background_program(mob/user)
	release_camera_session()
	return ..()

/datum/computer_file/program/freight_manager/kill_program(mob/user)
	release_camera_session()
	return ..()

/datum/computer_file/program/freight_manager/process_tick(seconds_per_tick)
	. = ..()
	var/mob/living/viewer = viewer_ref?.resolve()
	if(!viewer)
		return .
	if(!application_session_valid(viewer))
		kill_program(viewer)
		return .
	// A broken or missing camera must cancel cargo actions, but not disable access and finance.
	if(world.time < next_camera_refresh)
		return .
	next_camera_refresh = world.time + (1 SECONDS)
	if(!bind_camera_session(viewer))
		kill_program(viewer)
		return .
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

	var/turf/camera_turf = get_turf(camera)
	if(camera.freight_cached_origin != camera_turf || world.time >= camera.freight_cached_until || isnull(camera.freight_cached_view))
		camera.freight_cached_view = camera.can_see()
		camera.freight_cached_origin = camera_turf
		camera.freight_cached_until = world.time + (1 SECONDS)

	var/sight_tiles = camera.freight_cached_view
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

/// Do not consume ordinary world clicks. Only this program's native map control is accepted.
/proc/overmap_freight_map_control_matches(control, map_id)
	if(!istext(control) || !istext(map_id) || !length(map_id))
		return FALSE
	if(control == map_id)
		return TRUE
	var/list/control_parts = splittext(control, ".")
	return length(control_parts) > 1 && control_parts[length(control_parts)] == map_id

/datum/computer_file/program/freight_manager/proc/on_map_click(mob/source, atom/target, control, params)
	SIGNAL_HANDLER
	if(source != viewer_ref?.resolve() || !overmap_freight_map_control_matches(control, cam_screen?.assigned_map))
		return
	// Consume recognized map clicks even if selection is no longer authorized; never attack through this map.
	if(!camera_session_valid(source))
		return COMSIG_MOB_CANCEL_MAP_CONTROL_CLICK
	var/turf/clicked_turf = get_turf(target)
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(clicked_turf && clicked_turf.z == selected_z && overmap_freight_camera_covers(clicked_turf, ship?.port, camera, TRUE))
		selected_turf_ref = WEAKREF(clicked_turf)
		SStgui.update_uis(computer)
	return COMSIG_MOB_CANCEL_MAP_CONTROL_CLICK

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
