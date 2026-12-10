/datum/overmap/ship
	/// Per-deck camera cache shared by the PDA and deck-aware freight consoles.
	var/list/freight_camera_deck_refs = list()
	var/list/freight_camera_deck_scan_retry = list()

/// Resolve the unique freight camera for one physical deck.
/// Multiple cameras with the same link on the same deck are treated as ambiguous.
/datum/overmap/ship/proc/get_freight_camera_for_deck(cargo_link, deck_z)
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	if(QDELETED(port) || !is_registered() || !istext(cargo_link) || !length(cargo_link) || !isnum(deck_z) || !port.contains_deck(deck_z))
		return null

	var/cache_key = "[cargo_link]#[deck_z]"
	var/datum/weakref/camera_ref = freight_camera_deck_refs[cache_key]
	var/obj/machinery/camera/freight_contract/cached_camera = camera_ref?.resolve()
	if(cached_camera && cached_camera.z == deck_z && cached_camera.can_use() && cached_camera.cargo_link == cargo_link && overmap_freight_camera_belongs_to_hull(cached_camera, port))
		return cached_camera

	freight_camera_deck_refs -= cache_key
	if(world.time < freight_camera_deck_scan_retry[cache_key])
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

/// Camera lookup is shared by the stationary console and the PDA prototype.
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

/// Camera and click-selection proof of concept for the approved Freight Manager design.
/// This is deliberately read-only: it proves that a PDA ByondUi map can expose the real cargo view
/// and that a click on a visible turf reaches the server. Contract placement remains in FreightContracts.
/datum/computer_file/program/freight_camera_prototype
	filename = "freight_camera_test"
	filedesc = "Грузовая камера · тест"
	extended_desc = "Технический прототип встроенной грузовой камеры транспортных контрактов."
	downloader_category = PROGRAM_CATEGORY_SUPPLY
	program_flags = PROGRAM_ON_NTNET_STORE
	can_run_on_flags = PROGRAM_PDA
	size = 2
	tgui_id = "NtosFreightCameraPrototype"
	program_icon = "truck"

	var/atom/movable/screen/map_view/camera/cam_screen
	var/datum/weakref/viewer_ref
	var/datum/weakref/ship_ref
	var/datum/weakref/camera_ref
	var/datum/weakref/selected_turf_ref
	var/datum/freight_operation_session/freight_session
	var/selected_z
	var/list/visible_decks = list()

/datum/computer_file/program/freight_camera_prototype/on_install(datum/computer_file/source, obj/item/modular_computer/computer_installing, mob/user)
	. = ..()
	cam_screen = new
	cam_screen.generate_view("freight_camera_[REF(src)]_map")

/datum/computer_file/program/freight_camera_prototype/Destroy()
	release_camera_session()
	QDEL_NULL(cam_screen)
	return ..()

/datum/computer_file/program/freight_camera_prototype/proc/release_camera_session()
	var/mob/living/viewer = viewer_ref?.resolve()
	if(viewer)
		UnregisterSignal(viewer, COMSIG_MOB_CLICKON)
		cam_screen?.hide_from(viewer)
	cam_screen?.set_display(null)
	QDEL_NULL(freight_session)
	viewer_ref = null
	ship_ref = null
	camera_ref = null
	selected_turf_ref = null
	selected_z = null
	visible_decks.Cut()

/datum/computer_file/program/freight_camera_prototype/proc/bind_camera_session(mob/living/user)
	var/mob/living/current_viewer = viewer_ref?.resolve()
	if(current_viewer && current_viewer != user)
		return FALSE

	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(user)
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/list/available_decks = ship?.get_freight_camera_decks("freight")
	if(!ship || !length(available_decks))
		return FALSE

	var/selected_deck = selected_z in available_decks ? selected_z : (hull.z in available_decks ? hull.z : available_decks[1])
	var/obj/machinery/camera/freight_contract/camera = ship.get_freight_camera_for_deck("freight", selected_deck)
	if(!camera)
		return FALSE

	var/register_click_signal = current_viewer != user
	if(current_viewer == user && (ship_ref?.resolve() != ship || camera_ref?.resolve() != camera))
		release_camera_session()
		register_click_signal = TRUE

	viewer_ref = WEAKREF(user)
	ship_ref = WEAKREF(ship)
	camera_ref = WEAKREF(camera)
	if(!freight_session || freight_session.ship_ref?.resolve() != ship || freight_session.camera_ref?.resolve() != camera || freight_session.user_ref?.resolve() != user)
		QDEL_NULL(freight_session)
		freight_session = new(user, ship, camera, TRUE)
	selected_z = selected_deck
	visible_decks = available_decks.Copy()
	if(register_click_signal)
		RegisterSignal(user, COMSIG_MOB_CLICKON, PROC_REF(on_map_click))
	return TRUE

/datum/computer_file/program/freight_camera_prototype/proc/camera_session_valid(mob/user)
	if(!isliving(user) || QDELETED(src) || QDELETED(user) || !user.client || viewer_ref?.resolve() != user)
		return FALSE
	var/mob/living/living_user = user
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = overmap_freight_hull_for_user(living_user)
	return ship && ship.is_registered() && hull == ship.port && camera?.can_use() && camera.cargo_link == "freight" && camera.z == selected_z && (selected_z in visible_decks) && ship.get_freight_camera_for_deck("freight", selected_z) == camera && freight_session?.is_valid(user, null, FALSE)

/datum/computer_file/program/freight_camera_prototype/on_start(mob/living/user)
	if(!..())
		return FALSE
	if(!bind_camera_session(user))
		to_chat(user, span_warning("Грузовая камера недоступна: требуется находиться на зарегистрированном корабле в составе экипажа."))
		return FALSE
	return TRUE

/datum/computer_file/program/freight_camera_prototype/ui_interact(mob/user, datum/tgui/ui)
	if(!isliving(user))
		ui?.close()
		return
	var/mob/living/living_user = user
	if(!bind_camera_session(living_user) || !camera_session_valid(living_user))
		ui?.close()
		return
	update_camera_screen()
	cam_screen.display_to(user, ui.window)

/datum/computer_file/program/freight_camera_prototype/ui_static_data(mob/user)
	return list("mapRef" = cam_screen?.assigned_map)

/datum/computer_file/program/freight_camera_prototype/ui_data(mob/user)
	if(!isliving(user) || !camera_session_valid(user))
		return list("missing" = TRUE, "reason" = "Нет действующей привязки к грузовой камере корабля.")
	var/datum/overmap/ship/ship = ship_ref.resolve()
	var/obj/machinery/camera/freight_contract/camera = camera_ref.resolve()
	var/turf/selected_turf = selected_turf_ref?.resolve()
	var/list/decks = list()
	for(var/z_level in visible_decks)
		decks += list(z_level)
	return list(
		"missing" = FALSE,
		"ship" = ship.port.name,
		"camera" = camera.name,
		"decks" = decks,
		"selectedDeck" = selected_z,
		"selectedTile" = selected_turf ? "X [selected_turf.x] · Y [selected_turf.y] · Z [selected_turf.z]" : null,
	)

/datum/computer_file/program/freight_camera_prototype/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(!isliving(ui.user))
		return FALSE
	var/mob/living/living_user = ui.user
	if(!camera_session_valid(living_user))
		return FALSE

	switch(action)
		if("select_deck")
			var/requested_z = params["z"]
			if(!isnum(requested_z))
				requested_z = text2num(requested_z)
			if(!(requested_z in visible_decks))
				return FALSE
			var/datum/overmap/ship/ship = ship_ref?.resolve()
			var/obj/machinery/camera/freight_contract/camera = ship?.get_freight_camera_for_deck("freight", requested_z)
			if(!camera)
				return FALSE
			selected_z = requested_z
			camera_ref = WEAKREF(camera)
			QDEL_NULL(freight_session)
			freight_session = new(living_user, ship, camera, TRUE)
			selected_turf_ref = null
			update_camera_screen()
			SStgui.update_uis(src)
			return TRUE
		if("clear_selection")
			selected_turf_ref = null
			SStgui.update_uis(src)
			return TRUE

/datum/computer_file/program/freight_camera_prototype/ui_close(mob/user)
	if(viewer_ref?.resolve() == user)
		release_camera_session()
	return ..()

/datum/computer_file/program/freight_camera_prototype/background_program(mob/user)
	release_camera_session()
	return ..()

/datum/computer_file/program/freight_camera_prototype/kill_program(mob/user)
	var/mob/living/viewer = viewer_ref?.resolve()
	if(viewer)
		release_camera_session()
	return ..()

/datum/computer_file/program/freight_camera_prototype/process_tick(seconds_per_tick)
	. = ..()
	var/mob/living/viewer = viewer_ref?.resolve()
	if(!viewer)
		return .
	if(!camera_session_valid(viewer))
		kill_program(viewer)
		return .
	if(computer?.active_program != src)
		return .
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(!camera || camera.freight_cached_origin != get_turf(camera) || world.time >= camera.freight_cached_until)
		update_camera_screen()
		SStgui.update_uis(src)
	return .

/datum/computer_file/program/freight_camera_prototype/proc/update_camera_screen()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(!ship || !camera?.can_use() || QDELETED(hull) || camera.z != selected_z || ship.get_freight_camera_for_deck("freight", selected_z) != camera)
		cam_screen?.show_camera_static()
		cam_screen?.set_display(camera)
		return

	var/turf/camera_turf = get_turf(camera)
	if(camera.freight_cached_origin != camera_turf || world.time >= camera.freight_cached_until || !islist(camera.freight_cached_view))
		camera.freight_cached_view = camera.can_see()
		camera.freight_cached_origin = camera_turf
		camera.freight_cached_until = world.time + (1 SECONDS)

	var/list/sight_tiles = camera.freight_cached_view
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
	else
		var/turf/selected_turf = selected_turf_ref?.resolve()
		if(selected_turf && !(selected_turf in display_turfs))
			selected_turf_ref = null
		var/list/bbox = get_bbox_of_atoms(display_turfs)
		var/size_x = bbox[3] - bbox[1] + 1
		var/size_y = bbox[4] - bbox[2] + 1
		cam_screen.show_camera(display_turfs, size_x, size_y)
	cam_screen.set_display(camera)

/datum/computer_file/program/freight_camera_prototype/proc/on_map_click(mob/source, atom/target, list/modifiers)
	SIGNAL_HANDLER
	if(source != viewer_ref?.resolve() || !isliving(source))
		return
	var/mob/living/living_source = source
	if(!camera_session_valid(living_source))
		return
	var/turf/clicked_turf = get_turf(target)
	if(!clicked_turf)
		return
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(!camera?.can_use())
		return
	var/list/fresh_sight = camera.can_see()
	if(!length(fresh_sight & list(clicked_turf)))
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	if(!overmap_freight_camera_belongs_to_hull(camera, hull) || get_area(clicked_turf) != get_area(camera))
		return COMSIG_MOB_CANCEL_CLICKON
	if(clicked_turf.z != selected_z)
		return COMSIG_MOB_CANCEL_CLICKON
	selected_turf_ref = WEAKREF(clicked_turf)
	SStgui.update_uis(src)
	return COMSIG_MOB_CANCEL_CLICKON
