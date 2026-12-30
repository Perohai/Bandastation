/datum/overmap/ship
	/// Per-deck camera cache shared by the PDA and deck-aware freight consoles.
	var/list/freight_camera_deck_refs = list()
	var/list/freight_camera_deck_scan_retry = list()
	var/list/freight_camera_deck_cache_until = list()
	/// The available-deck projection distinguishes an empty snapshot from an absent entry.
	var/list/freight_camera_available_decks = list()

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
			freight_camera_deck_scan_retry[cache_key] = world.time + FREIGHT_CAMERA_CACHE_TTL
			return null
		found = camera

	if(found)
		freight_camera_deck_refs[cache_key] = WEAKREF(found)
		freight_camera_deck_cache_until[cache_key] = world.time + FREIGHT_CAMERA_CACHE_TTL
		freight_camera_deck_scan_retry -= cache_key
	else
		freight_camera_deck_scan_retry[cache_key] = world.time + FREIGHT_CAMERA_CACHE_TTL
	return found

/// Return only decks with exactly one active freight camera for this hull and cargo link.
/datum/overmap/ship/proc/get_freight_camera_decks(cargo_link, fresh = FALSE)
	if(QDELETED(port) || !is_registered() || !istext(cargo_link) || !length(cargo_link))
		return list()

	var/list/snapshot = freight_camera_available_decks[cargo_link]
	var/datum/weakref/hull_ref = snapshot?["hull"]
	if(!fresh && snapshot && hull_ref?.resolve() == port && world.time < snapshot["until"])
		var/list/cached_decks = snapshot["decks"]
		var/valid = TRUE
		for(var/deck_z in cached_decks)
			var/cache_key = "[cargo_link]#[deck_z]"
			var/datum/weakref/camera_ref = freight_camera_deck_refs[cache_key]
			var/obj/machinery/camera/freight_contract/cached = camera_ref?.resolve()
			if(QDELETED(cached) || cached.z != deck_z || cached.cargo_link != cargo_link || !cached.can_use() || !overmap_freight_camera_belongs_to_hull(cached, port))
				valid = FALSE
				break
		if(valid)
			return cached_decks.Copy()

	var/list/by_deck = list()
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.cargo_link != cargo_link || !camera.can_use() || !overmap_freight_camera_belongs_to_hull(camera, port))
			continue
		var/cache_key = "[cargo_link]#[camera.z]"
		// Keep ambiguous decks in the snapshot even if a third camera is found.
		by_deck[cache_key] = (cache_key in by_deck) ? null : camera

	var/list/available_decks = list()
	for(var/cache_key in by_deck)
		var/obj/machinery/camera/freight_contract/camera = by_deck[cache_key]
		if(!camera)
			freight_camera_deck_refs -= cache_key
			freight_camera_deck_cache_until -= cache_key
			freight_camera_deck_scan_retry[cache_key] = world.time + FREIGHT_CAMERA_CACHE_TTL
			continue
		freight_camera_deck_refs[cache_key] = WEAKREF(camera)
		freight_camera_deck_cache_until[cache_key] = world.time + FREIGHT_CAMERA_CACHE_TTL
		freight_camera_deck_scan_retry -= cache_key
		available_decks += camera.z
	freight_camera_available_decks[cargo_link] = list(
		"hull" = WEAKREF(port),
		"until" = world.time + FREIGHT_CAMERA_CACHE_TTL,
		"decks" = available_decks.Copy(),
	)
	return available_decks

/// Resolve a single unambiguous deck for callers without a deck selector.
/datum/overmap/ship/proc/get_freight_camera(cargo_link)
	var/list/decks = get_freight_camera_decks(cargo_link)
	if(length(decks) == 1)
		return get_freight_camera_for_deck(cargo_link, decks[1])
	return null

/// Camera lookup is shared by the stationary console and the PDA Freight Manager.
/proc/overmap_freight_camera_belongs_to_hull(obj/machinery/camera/freight_contract/camera, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(camera) || QDELETED(hull))
		return FALSE
	var/turf/camera_turf = get_turf(camera)
	return camera_turf && hull.contains_deck(camera_turf.z) && hull.shuttle_areas[get_area(camera_turf)]

/// Map this camera and the console with the same cargo_link on each ship.
/// The runtime hull check prevents equal mapper keys from connecting two ships.
/obj/machinery/camera/freight_contract
	var/freight_cached_view
	var/turf/freight_cached_origin
	var/freight_cached_until = 0
	name = "камера грузового отсека"
	start_active = TRUE
	network = list("freight_contract")
	var/cargo_link = "freight"

/// Cached camera sight is shared by both interfaces; fresh validation always asks the camera again.
/proc/overmap_freight_camera_view(obj/machinery/camera/freight_contract/camera, fresh = FALSE)
	if(QDELETED(camera))
		return list()
	if(fresh)
		return camera.can_see()
	var/turf/origin = get_turf(camera)
	if(camera.freight_cached_origin != origin || world.time >= camera.freight_cached_until || isnull(camera.freight_cached_view))
		camera.freight_cached_view = camera.can_see()
		camera.freight_cached_origin = origin
		camera.freight_cached_until = world.time + FREIGHT_CAMERA_VIEW_CACHE_TTL
	return camera.freight_cached_view

/// The selected tile must belong to the ship, the camera's cargo area, and its current sight cone.
/proc/overmap_freight_camera_covers(turf/tile, obj/docking_port/mobile/overmap_ship/hull, obj/machinery/camera/freight_contract/camera, fresh = FALSE, sight_tiles)
	if(!tile || QDELETED(hull) || QDELETED(camera) || !camera.can_use() || !hull.contains_deck(tile.z) || !hull.shuttle_areas[get_area(tile)] || tile.z != camera.z || get_area(tile) != get_area(camera))
		return FALSE
	if(tile == get_turf(camera))
		return TRUE
	if(isnull(sight_tiles))
		sight_tiles = overmap_freight_camera_view(camera, fresh)
	return tile in sight_tiles

/// Validate the entire footprint, not only the anchor tile. Heavy containers occupy three horizontal tiles.
/proc/overmap_freight_placement_clear(turf/tile, kind, obj/docking_port/mobile/overmap_ship/hull, obj/machinery/camera/freight_contract/camera, fresh = FALSE, anchor_checked = FALSE, sight_tiles, atom/movable/except_payload)
	return isnull(overmap_freight_placement_issue(tile, kind, hull, camera, fresh, anchor_checked, sight_tiles, except_payload))

/// Use the same footprint and collision rules for the preview and the actual reservation.
/proc/overmap_freight_placement_issue(turf/tile, kind, obj/docking_port/mobile/overmap_ship/hull, obj/machinery/camera/freight_contract/camera, fresh = FALSE, anchor_checked = FALSE, sight_tiles, atom/movable/except_payload)
	if(!camera || !tile)
		return "Выберите в камере левую клетку площадки."
	if(isnull(sight_tiles))
		sight_tiles = overmap_freight_camera_view(camera, fresh)
	var/last = kind == FREIGHT_KIND_HEAVY ? 2 : 0
	for(var/offset in 0 to last)
		if(!offset && anchor_checked)
			continue
		var/turf/part = offset ? locate(tile.x + offset, tile.y, tile.z) : tile
		var/position = !offset ? "Выбранная клетка" : (offset == 1 ? "Средняя клетка" : "Правая клетка")
		if(!overmap_freight_camera_covers(part, hull, camera, fresh, sight_tiles))
			return "[position] за пределами обзора грузовой камеры."
		if(!overmap_freight_clear_tile(part, except_payload, allow_fixtures = TRUE))
			return "[position] занята или не подходит для погрузки."
	return null

/// Camera loading can share floor space with fixed wall, ceiling and underfloor equipment.
/proc/overmap_freight_clear_tile(turf/tile, atom/movable/except_payload, allow_fixtures = FALSE)
	var/static/list/fixtures = typecacheof(list(
		/obj/machinery/light,
		/obj/machinery/camera,
		/obj/machinery/airalarm,
		/obj/machinery/firealarm,
		/obj/machinery/power/apc,
		/obj/machinery/power/terminal,
		/obj/machinery/atmospherics/components/unary/vent_pump,
		/obj/machinery/atmospherics/components/unary/vent_scrubber,
		/obj/structure/sign,
	))
	if(!istype(tile, /turf/open/floor) || tile.density)
		return FALSE
	for(var/atom/movable/occupant as anything in tile)
		if(occupant == except_payload)
			continue
		if(istype(occupant, /mob/eye) || iseffect(occupant) || isobserver(occupant) || istype(occupant, /obj/structure/cable) || (istype(occupant, /obj/machinery/atmospherics/pipe) && !occupant.density))
			continue
		if(allow_fixtures && !occupant.density && occupant.anchored && is_type_in_typecache(occupant, fixtures))
			continue
		if(ismob(occupant) || isobj(occupant))
			return FALSE
	// Multi-tile objects can overlap this turf without having their loc here.
	for(var/obj/structure/shipping_container/container in range(2, tile))
		if(container != except_payload && (tile in container.locs))
			return FALSE
	return TRUE
