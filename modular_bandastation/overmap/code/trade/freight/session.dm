/// A short-lived capability issued by an interface after its own login/session checks.
/// The service revalidates the user, hull, camera and selected turf after every yield.
/datum/freight_operation_session
	var/datum/weakref/user_ref
	var/datum/weakref/ship_ref
	var/datum/weakref/camera_ref
	var/active = TRUE
	var/require_on_hull = FALSE
	var/cargo_link
	var/datum/weakref/console_ref
	var/datum/weakref/program_ref

/datum/freight_operation_session/New(mob/living/user, datum/overmap/ship/ship, obj/machinery/camera/freight_contract/camera, require_on_hull = FALSE, datum/interface_owner)
	. = ..()
	user_ref = WEAKREF(user)
	ship_ref = WEAKREF(ship)
	camera_ref = WEAKREF(camera)
	src.require_on_hull = require_on_hull
	cargo_link = camera?.cargo_link
	if(istype(interface_owner, /obj/machinery/computer/camera_advanced/freight_contract))
		console_ref = WEAKREF(interface_owner)
	else if(istype(interface_owner, /datum/computer_file/program/freight_manager))
		program_ref = WEAKREF(interface_owner)

/datum/freight_operation_session/proc/is_valid(mob/living/user, turf/tile, fresh = FALSE, permission = "VIEW", manual = FALSE)
	if(QDELETED(user) || !user.client || !is_authorized(user, tile, fresh, permission, manual))
		return FALSE
	if(console_ref)
		var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref.resolve()
		if(QDELETED(console) || console.freight_session != src || (manual ? !console.base_session_valid(user) : !console.session_valid(user)))
			return FALSE
	if(program_ref)
		var/datum/computer_file/program/freight_manager/program = program_ref.resolve()
		if(QDELETED(program) || (program.freight_session != src && (!manual || program.manual_freight_session != src)) || !program.application_session_valid(user))
			return FALSE
	return TRUE

/// Domain checks are independently testable without creating a real BYOND client.
/datum/freight_operation_session/proc/is_authorized(mob/living/user, turf/tile, fresh = FALSE, permission = "VIEW", manual = FALSE)
	if(QDELETED(src) || !active || QDELETED(user) || user_ref?.resolve() != user)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(QDELETED(ship) || !ship.is_registered() || QDELETED(hull) || hull.overmap_ship != ship || !overmap_freight_crew_member(user.mind, hull))
		return FALSE
	if(!ship.freight_has_permission(user.mind, "VIEW") || !ship.freight_has_permission(user.mind, permission))
		return FALSE
	if(require_on_hull)
		var/turf/user_turf = get_turf(user)
		if(!user_turf || !hull.contains_deck(user_turf.z) || !hull.shuttle_areas[get_area(user_turf)])
			return FALSE
	if(manual)
		return TRUE
	if(QDELETED(camera) || !camera.can_use() || camera.cargo_link != cargo_link || !overmap_freight_camera_belongs_to_hull(camera, hull))
		return FALSE
	if(fresh && ship.get_freight_camera_for_deck(cargo_link, camera.z, TRUE) != camera)
		return FALSE
	if(tile && !overmap_freight_camera_covers(tile, hull, camera, fresh))
		return FALSE
	return TRUE

/datum/freight_operation_session/proc/invalidate()
	active = FALSE
	user_ref = null
	ship_ref = null
	camera_ref = null
	console_ref = null
	program_ref = null

/datum/freight_operation_session/Destroy()
	invalidate()
	return ..()
