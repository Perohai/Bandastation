/** Two real hulls, airlocks and sector registrations on existing levels for voluntary docking regressions. */
/datum/unit_test/overmap_docking/ship_pair
	abstract_type = /datum/unit_test/overmap_docking/ship_pair
	standalone_fixture_berth = TRUE
	/// Peer hull on the existing unit-test level.
	var/obj/docking_port/mobile/overmap_ship/unit_test_docking/host_ship
	/// Navigation of the peer hull registered in the same sector as the guest.
	var/datum/overmap/navigation/space/host_navigation
	/// Shared real sector registry used by the voluntary docking checks.
	var/datum/overmap/sector/space/ship_sector
	/// Borrowed turf -> original type, baseturfs, area, flags and space destinations.
	var/list/borrowed_turfs = list()

/datum/unit_test/overmap_docking/ship_pair/Destroy()
	UnregisterSignal(ship, COMSIG_ATOM_AFTER_SHUTTLE_MOVE)
	// Delete navigation first so teardown cannot start another asynchronous hull return.
	qdel(navigation)
	qdel(ship, force = TRUE)
	qdel(host_navigation)
	qdel(host_ship, force = TRUE)
	qdel(ship_sector)
	host_navigation = null
	host_ship = null
	ship_sector = null
	for(var/turf/tile as anything in borrowed_turfs)
		var/list/original = borrowed_turfs[tile]
		tile = tile.ChangeTurf(original[1], original[2])
		tile.change_area(get_area(tile), original[3])
		tile.turf_flags = original[4]
		if(isopenturf(tile))
			var/turf/open/open_tile = tile
			open_tile.destination_x = original[5]
			open_tile.destination_y = original[6]
			open_tile.destination_z = original[7]
	borrowed_turfs.Cut()
	return ..()

/datum/unit_test/overmap_docking/ship_pair/New()
	..()
	var/host_z = run_loc_floor_bottom_left.z
	TEST_ASSERT_NOTEQUAL(ship.z, host_z, "The two hulls must start on separate physical levels")
	var/host_x = run_loc_floor_bottom_left.x + 12
	var/host_y = run_loc_floor_bottom_left.y + 12
	var/area/space/overmap_flight/host_exterior = new /area/space/overmap_flight/unit_test_docking
	var/area/shuttle/overmap_ship/host_area = new /area/shuttle/overmap_ship/unit_test_docking
	allocated += host_exterior
	allocated += host_area
	// This patch lies outside the unit-test room, on its already allocated level.
	for(var/turf/tile as anything in block(locate(host_x - 4, host_y - 4, host_z), locate(host_x + 5, host_y + 6, host_z)))
		var/turf/open/open_tile = isopenturf(tile) ? tile : null
		borrowed_turfs[tile] = list(tile.type, islist(tile.baseturfs) ? tile.baseturfs.Copy() : tile.baseturfs, get_area(tile), tile.turf_flags, open_tile?.destination_x, open_tile?.destination_y, open_tile?.destination_z)
		tile = tile.ChangeTurf(/turf/open/space)
		tile.change_area(get_area(tile), host_exterior)
		open_tile = tile
		open_tile.destination_x = 0
		open_tile.destination_y = 0
		open_tile.destination_z = 0
	for(var/turf/tile as anything in block(locate(host_x, host_y, host_z), locate(host_x + 1, host_y + 2, host_z)))
		tile = tile.ChangeTurf(/turf/open/floor/plating)
		tile.change_area(get_area(tile), host_area)
	host_ship = allocate(/obj/docking_port/mobile/overmap_ship/unit_test_docking, locate(host_x, host_y, host_z), list(host_area))
	host_ship.register()
	for(var/turf/tile as anything in host_ship.return_turfs())
		host_ship.underlying_areas_by_turf[tile] = host_exterior
	var/datum/overmap/ship/entity = allocate(/datum/overmap/ship, host_ship)
	entity.navigation = allocate(/datum/overmap/navigation/space, host_ship)
	host_navigation = entity.navigation
	host_navigation.exterior = host_exterior
	host_navigation.preparing = FALSE
	// Opposing outer airlocks give the real placement search a flush pairing.
	allocate(/obj/machinery/door/airlock, locate(ship.x + 1, ship.y + 1, ship.z))
	allocate(/obj/machinery/door/airlock, locate(host_x, host_y + 1, host_z))
	navigation.sites.Cut()
	navigation.selected_site_id = null
	navigation.prepared_site = null
	ship_sector = navigation.sector
	TEST_ASSERT(ship_sector.register(host_ship.shuttle_id, host_navigation), "The host must join the same sector registry")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The guest's real engine must start before docking")
	TEST_ASSERT(navigation.can_join_ship(host_navigation), "The real voluntary docking checks must accept the two free hulls")

/// Two real pilots compete for one berth. Deleting it during preflight must preserve the other pilot's grant.
/datum/unit_test/overmap_docking/berth_contention
	parent_type = /datum/unit_test/overmap_docking/ship_pair
	var/obj/docking_port/stationary/overmap_berth/other_port

/datum/unit_test/overmap_docking/berth_contention/Destroy()
	if(other_port)
		qdel(other_port, force = TRUE)
		other_port = null
	return ..()

/datum/unit_test/overmap_docking/berth_contention/Run()
	var/target_id = "traffic:two_berths"
	ship_sector.sites[site.id] = site
	TEST_ASSERT(ship_sector.register_docking_berth(site, target_id, "Test installation"), "Publish the first physical berth")
	var/datum/overmap/docking_service/service = site.docking_target.docking_service
	other_port = allocate(/obj/docking_port/stationary/overmap_berth, locate(bay.x - 5, bay.y + 1, bay.z))
	other_port.width = bay.width
	other_port.height = bay.height
	other_port.setDir(bay.dir)
	var/datum/overmap/site/space/other_site = allocate(/datum/overmap/site/space)
	other_site.id = "second_berth"
	other_site.physical_docking = TRUE
	other_site.berth = other_port
	other_site.sector_x = site.sector_x
	other_site.sector_y = site.sector_y
	ship_sector.sites[other_site.id] = other_site
	TEST_ASSERT(ship_sector.register_docking_berth(other_site, target_id, "Test installation"), "Publish the second berth for the same dispatcher")
	for(var/datum/overmap/navigation/space/pilot as anything in list(navigation, host_navigation))
		TEST_ASSERT(pilot.select_site(target_id) && pilot.request_station_docking(target_id), "Both pilots must be able to request the installation")
	var/datum/overmap/docking_request/first = navigation.get_station_docking_request()
	var/datum/overmap/docking_request/second = host_navigation.get_station_docking_request()
	TEST_ASSERT(service.respond(ship.shuttle_id, first.token, TRUE, site.id), "Grant the first pilot the requested berth")
	TEST_ASSERT(!service.respond(host_ship.shuttle_id, second.token, TRUE, site.id), "The competing pilot cannot take the first grant")
	TEST_ASSERT(service.respond(host_ship.shuttle_id, second.token, TRUE, other_site.id), "The dispatcher can assign the waiting ship its other berth")
	var/turf/start = get_turf(ship)
	ship.preflight_action = CALLBACK(src, PROC_REF(remove_first_port))
	TEST_ASSERT(!navigation.dock(instant = TRUE), "Removing the physical destination during preflight must reject takeoff")
	TEST_ASSERT(QDELETED(bay) && QDELETED(first), "Removing a mapped berth must cancel the corresponding assignment")
	TEST_ASSERT_EQUAL(get_turf(ship), start, "The interrupted hull must remain on its original turf")
	TEST_ASSERT(second.is_current(), "Removing the neighboring berth must leave this exact clearance valid")
	TEST_ASSERT(host_navigation.dock(instant = TRUE), "The second pilot must still be able to complete native docking")
	TEST_ASSERT_EQUAL(host_ship.get_docked(), other_port, "The surviving berth must physically receive the second ship")

/datum/unit_test/overmap_docking/berth_contention/proc/remove_first_port()
	qdel(bay, force = TRUE)

/// The host can disappear after takeoff while native movement still owns the guest's arrival berth.
/datum/unit_test/overmap_docking/lost_ship_peer
	parent_type = /datum/unit_test/overmap_docking/ship_pair
	/// A blocked flight berth must let the surviving crew retry when the obstruction is removed.
	var/block_home = FALSE
	var/obj/item/home_blocker

/datum/unit_test/overmap_docking/lost_ship_peer/blocked
	block_home = TRUE

/datum/unit_test/overmap_docking/lost_ship_peer/Run()
	var/obj/machinery/overmap_drop_launcher/launcher = allocate(__IMPLIED_TYPE__, get_turf(host_ship))
	launcher.connect_to_shuttle(FALSE, host_ship)
	TEST_ASSERT(launcher in host_ship.drop_launchers, "The peer must own its launcher before docking.")
	var/obj/machinery/ship_engine/thruster/directional/west/thruster = allocate(__IMPLIED_TYPE__, get_turf(host_ship))
	thruster.connect_to_shuttle(FALSE, host_ship)
	TEST_ASSERT(thruster in host_ship.thruster_list, "The peer must own its maneuvering thruster before docking.")
	RegisterSignal(ship, COMSIG_ATOM_AFTER_SHUTTLE_MOVE, PROC_REF(remove_peer))
	var/datum/overmap/ship_docking/link = allocate(/datum/overmap/ship_docking, navigation, host_navigation)
	TEST_ASSERT(!link.connect(instant = TRUE), "An arrival cannot finish after losing the other hull")
	TEST_ASSERT(QDELETED(host_navigation) && QDELETED(link), "The peer and its interrupted connection must have been released")
	if(block_home)
		var/datum/overmap/site/space/mooring = navigation.docked
		TEST_ASSERT(!QDELETED(home_blocker) && get_turf(home_blocker) == get_turf(navigation.flight_berth), "A blocked fallback must leave the obstruction untouched")
		TEST_ASSERT(mooring && mooring.berth_reservation?.ship == navigation, "A hull still alongside must retain an occupied mooring")
		qdel(home_blocker)
		TEST_ASSERT(navigation.depart(instant = TRUE), "The crew can retry native departure once its original berth is clear")
		TEST_ASSERT(QDELETED(mooring), "Departure must retire the orphaned mooring")
	TEST_ASSERT_EQUAL(ship.get_docked(), navigation.flight_berth, "The surviving guest must return to its physical flight berth")
	TEST_ASSERT(!navigation.ship_docking && !navigation.preparing && !navigation.relocating, "The surviving pilot must regain control")
	TEST_ASSERT(length(host_ship.underlying_areas_by_turf), "The peer must know which areas lie under its hull.")
	qdel(host_ship, force = TRUE)
	TEST_ASSERT(!length(host_ship.drop_launchers), "The deleted hull must release its launcher registry.")
	TEST_ASSERT(!length(host_ship.underlying_areas_by_turf), "The deleted hull must release its underlying areas.")
	TEST_ASSERT(!length(host_ship.thruster_list), "The deleted hull must release its maneuvering thruster registry.")

/datum/unit_test/overmap_docking/lost_ship_peer/proc/remove_peer(obj/docking_port/mobile/source)
	SIGNAL_HANDLER
	UnregisterSignal(source, COMSIG_ATOM_AFTER_SHUTTLE_MOVE)
	if(block_home)
		home_blocker = allocate(/obj/item/crowbar, get_turf(navigation.flight_berth))
	qdel(host_navigation)

/** A committed hatch-to-hatch arrival must retain both hulls when the engines stop during native movement. */
/datum/unit_test/overmap_docking/committed_ship_docking
	parent_type = /datum/unit_test/overmap_docking/ship_pair
	/// Ordinary item left in the vacated flight footprint during the native move.
	var/obj/item/flight_blocker
	/// Whether the shutdown executed inside the real native move.
	var/interrupted = FALSE

/datum/unit_test/overmap_docking/committed_ship_docking/Destroy()
	flight_blocker = null
	return ..()

/datum/unit_test/overmap_docking/committed_ship_docking/Run()
	var/starting_x = host_navigation.motion.sector_x
	ship_sector.place_ship(host_navigation, navigation.motion.sector_x + 150, host_navigation.motion.sector_y, host_navigation.motion.heading)
	TEST_ASSERT(navigation.can_join_ship(host_navigation), "A stationary peer on the helm ring must be in docking range")
	ship_sector.place_ship(host_navigation, host_navigation.motion.sector_x + 1, host_navigation.motion.sector_y, host_navigation.motion.heading)
	TEST_ASSERT(!navigation.can_join_ship(host_navigation), "A peer past the helm ring must be out of range")
	ship_sector.place_ship(host_navigation, starting_x, host_navigation.motion.sector_y, host_navigation.motion.heading)
	var/host_z = host_ship.z
	RegisterSignal(ship, COMSIG_ATOM_AFTER_SHUTTLE_MOVE, PROC_REF(stop_after_native_move))
	var/datum/overmap/ship_docking/link = allocate(/datum/overmap/ship_docking, navigation, host_navigation)
	var/result = link.connect(instant = TRUE)
	TEST_ASSERT(interrupted, "The shutdown must occur during actual native movement")
	TEST_ASSERT(!ship.engines_running, "The newer engine shutdown must remain effective")
	TEST_ASSERT_EQUAL(ship.z, host_z, "The guest must physically reach the host's level before completion is checked")
	TEST_ASSERT(!QDELETED(flight_blocker) && get_turf(flight_blocker) == get_turf(navigation.flight_berth), "The flight footprint blocker must remain intact and unmoved")
	TEST_ASSERT(result && !QDELETED(link), "A committed flush arrival must retain its pair despite the newer engine shutdown")
	TEST_ASSERT(link.flush && ship.get_docked() == link.anchor, "The retained pair must describe the actual committed native dock")
	TEST_ASSERT_EQUAL(navigation.ship_docking, link, "The guest must retain its occupied docking link")
	TEST_ASSERT_EQUAL(host_navigation.ship_docking, link, "The host must retain the same occupied docking link")
	TEST_ASSERT(!navigation.preparing && !host_navigation.preparing, "A completed arrival must release both preparation locks")
	TEST_ASSERT_EQUAL(length(link.collar?.floors), 1, "A voluntary pair must deploy a sealed native gangway")
	var/turf/passage = link.collar.floors[1]
	var/obj/item/crowbar/left_item = allocate(/obj/item/crowbar, passage)
	var/mob/living/carbon/human/left_passenger = allocate(/mob/living/carbon/human/consistent, passage)
	qdel(flight_blocker)
	flight_blocker = null
	var/obj/structure/cable/wire = allocate(/obj/structure/cable, get_turf(ship))
	var/datum/powernet/powernet = allocate(/datum/powernet)
	powernet.add_cable(wire)
	TEST_ASSERT(!navigation.relocate(navigation.flight_berth, CALLBACK(src, PROC_REF(veto_departure))), "A final movement interlock may still reject the departure")
	TEST_ASSERT(wire.powernet == powernet && !QDELETED(powernet), "A vetoed departure must leave the real ship powernet connected")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The stopped engine must be restartable after arrival")
	var/obj/machinery/door/airlock/host_hatch = link.collar.doors[2]
	TEST_ASSERT(host_hatch.open(), "The host's ordinary airlock must open onto the gangway")
	var/mob/living/carbon/human/consistent/hatch_passenger = allocate(/mob/living/carbon/human/consistent, get_turf(host_hatch))
	ADD_TRAIT(hatch_passenger, TRAIT_RESISTLOWPRESSURE, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT(link.release(navigation, instant = TRUE), "The ship must still depart with passengers in the doorway and on the gangway: [navigation.status]")
	TEST_ASSERT(host_hatch.density && !host_hatch.operating, "The occupied host hatch must seal before departure")
	TEST_ASSERT_EQUAL(hatch_passenger.loc, host_hatch.loc, "Departure must leave the hatch passenger in place")
	TEST_ASSERT_EQUAL(hatch_passenger.get_brute_loss(), 0, "Closing for departure must not crush the hatch passenger")
	TEST_ASSERT(isspaceturf(passage), "Departure must retract the gangway to space")
	TEST_ASSERT_EQUAL(get_turf(left_item), passage, "Departure must leave the item on its original cell")
	TEST_ASSERT_EQUAL(get_turf(left_passenger), passage, "Departure must leave the passenger on their original cell")
	TEST_ASSERT_EQUAL(ship.get_docked(), navigation.flight_berth, "Departure must physically return the guest to its flight berth")
	TEST_ASSERT_NULL(navigation.ship_docking, "Departure must release the guest's docking link")
	TEST_ASSERT_NULL(host_navigation.ship_docking, "Departure must release the host's docking link")

/datum/unit_test/overmap_docking/committed_ship_docking/proc/veto_departure()
	return FALSE

/** Reproduce an engineer's shutdown and an EVA item entering the footprint after the hull physically moved. */
/datum/unit_test/overmap_docking/committed_ship_docking/proc/stop_after_native_move(obj/docking_port/mobile/source, turf/old_tile)
	SIGNAL_HANDLER
	UnregisterSignal(source, COMSIG_ATOM_AFTER_SHUTTLE_MOVE)
	interrupted = navigation.relocating && navigation.set_engines_running(FALSE)
	flight_blocker = allocate(/obj/item, old_tile)

/** A helm request and acceptance join both hulls, then the timed cast-off returns the guest to flight. */
/datum/unit_test/overmap_docking/ship_release_flight
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/ship_release_flight/Run()
	var/obj/machinery/computer/overmap_navigation/console = allocate(/obj/machinery/computer/overmap_navigation, get_turf(ship))
	var/obj/machinery/computer/overmap_navigation/host_console = allocate(/obj/machinery/computer/overmap_navigation, get_turf(host_ship))
	console.vessel = ship
	host_console.vessel = host_ship
	navigation.observer.record_ship_observation(host_ship.shuttle_id, host_navigation, "signal")
	var/list/contact = navigation.observer.ship_observations[host_ship.shuttle_id]
	TEST_ASSERT_NOTNULL(contact, "The guest helm must know a crew-local contact for the host")
	TEST_ASSERT(console.navigation_command("ship_dock", contact["id"]), "The guest helm must be able to request docking")
	var/list/host_data = host_console.ui_data(null)
	var/token = host_data["docking_request"]?["token"]
	TEST_ASSERT_NOTNULL(token, "The host helm must show a reply token")
	TEST_ASSERT(!host_console.navigation_command("accept_ship_dock", token + 1), "An invalid reply token must be rejected")
	TEST_ASSERT(!navigation.ship_docking && !host_navigation.ship_docking, "An invalid reply must leave both hulls free")
	TEST_ASSERT(host_console.navigation_command("accept_ship_dock", token), "The host must still be able to accept the original request")
	var/datum/overmap/ship_docking/link = navigation.ship_docking
	TEST_ASSERT(link && host_navigation.ship_docking == link, "Accepting must reserve both hulls for the same manoeuvre")
	var/deadline = world.time + 10 SECONDS
	UNTIL(!isnull(link.hold_started) || QDELETED(link) || !navigation.preparing || world.time >= deadline)
	if(!QDELETED(link) && !isnull(link.hold_started))
		link.hold_started -= (20 SECONDS)
	deadline = world.time + 10 SECONDS
	UNTIL(QDELETED(link) || !navigation.preparing || world.time >= deadline)
	TEST_ASSERT(!QDELETED(link) && link.flush && !navigation.preparing && !host_navigation.preparing, "The accepted manoeuvre must complete and unlock both helms")
	var/obj/docking_port/stationary/pair_berth = ship.get_docked()
	TEST_ASSERT(pair_berth && pair_berth == link.anchor && ship.z == host_ship.z, "The guest must physically reach the temporary berth on the host's level")
	TEST_ASSERT_EQUAL(length(link.collar?.floors), 1, "The two exterior hatches must gain a connecting gangway")
	var/turf/gangway = link.collar.floors[1]
	var/list/gangway_coordinates = list(gangway.x, gangway.y, gangway.z)
	TEST_ASSERT(isfloorturf(gangway), "The connection must provide a walkable floor")

	var/started = world.time
	TEST_ASSERT(console.navigation_command("depart"), "The guest helm must be able to start casting off")
	sleep(1 SECONDS)
	var/early_thrust = navigation.commanded_thrust()
	var/still_moored = ship.get_docked() == pair_berth && hull_area.parallax_movedir == NONE
	sleep(2 SECONDS)
	var/thrust_increased = navigation.commanded_thrust() > early_thrust && early_thrust > 0
	deadline = started + 12 SECONDS
	UNTIL(ship.get_docked() == navigation.flight_berth || QDELETED(link) || world.time >= deadline)
	var/in_flight = navigation.preparing && navigation.berth_operation?.departing && ship.get_docked() == navigation.flight_berth
	var/list/data = console.ui_data(null)
	var/flight_x = navigation.motion.sector_x
	var/flight_y = navigation.motion.sector_y
	sleep(2 SECONDS)
	var/opening_distance = navigation.motion.sector_x != flight_x || navigation.motion.sector_y != flight_y
	var/moving_parallax = hull_area.space_flight_parallax?.resolve() == navigation.flight_parallax && navigation.flight_parallax
	if(navigation.berth_operation?.started)
		navigation.berth_operation.started -= (20 SECONDS)
	deadline = world.time + 10 SECONDS
	UNTIL(QDELETED(link) || world.time >= deadline)
	TEST_ASSERT(QDELETED(link), "The timed cast-off must complete before its deadline")
	TEST_ASSERT(!navigation.helm_engaged && navigation.motion.speed > 0, "The guest must coast with the helm disengaged after the cast-off")
	TEST_ASSERT(still_moored && thrust_increased, "Engine demand must rise while the physically coupled hull and its parallax remain still")
	TEST_ASSERT(in_flight && opening_distance && moving_parallax, "Physical release must precede the remaining automatic outward flight")
	TEST_ASSERT_EQUAL(data["approach"]?["duration"], 20, "The paired ship's pilot must see the complete twenty-second manoeuvre")
	TEST_ASSERT_EQUAL(data["approach"]?["site"], host_ship.name, "The departure display must identify the peer after physical separation")
	TEST_ASSERT_NULL(navigation.ship_docking, "Completion must clear the departing hull's pair")
	TEST_ASSERT_NULL(host_navigation.ship_docking, "Completion must clear the peer's pair")
	TEST_ASSERT(!navigation.preparing && !host_navigation.preparing && !navigation.berth_operation, "Completion must unlock both helms and release the departure operation")
	TEST_ASSERT(QDELETED(pair_berth) && isspaceturf(TURF_FROM_COORDS_LIST(gangway_coordinates)), "Departure must retire the temporary berth and restore vacuum under the gangway")

/** A late obstacle must preserve the physical pair and let the host retry release. */
/datum/unit_test/overmap_docking/ship_release_blocked
	parent_type = /datum/unit_test/overmap_docking/ship_pair
	/// Object introduced into the guest's flight berth during native preflight.
	var/obj/item/flight_blocker

/datum/unit_test/overmap_docking/ship_release_blocked/Run()
	var/turf/host_origin = get_turf(host_ship)
	var/obj/machinery/power/shuttle_engine/engine = allocate(/obj/machinery/power/shuttle_engine, host_origin)
	engine.anchored = TRUE
	engine.engine_state = initial(engine.engine_state)
	engine.connect_to_shuttle(TRUE, host_ship)
	TEST_ASSERT(host_navigation.set_engines_running(TRUE), "The host needs working propulsion to initiate release")
	var/datum/overmap/ship_docking/link = allocate(/datum/overmap/ship_docking, navigation, host_navigation)
	TEST_ASSERT(link.connect(instant = TRUE) && link.flush && length(link.collar?.floors) == 1, "The fixture must form a physical pair with a gangway")
	var/obj/docking_port/stationary/pair_berth = ship.get_docked()
	var/turf/gangway = link.collar.floors[1]
	var/turf/flight_anchor = get_turf(navigation.flight_berth)
	ship.preflight_action = CALLBACK(src, PROC_REF(block_flight_berth), flight_anchor)
	TEST_ASSERT(!host_navigation.depart(instant = TRUE), "An obstacle appearing during native preflight must reject release")
	TEST_ASSERT(flight_blocker && get_turf(flight_blocker) == flight_anchor, "Preflight must have placed the obstacle and left it untouched")
	TEST_ASSERT_EQUAL(ship.get_docked(), pair_berth, "A rejected release must leave the guest physically docked")
	TEST_ASSERT(navigation.ship_docking == link && host_navigation.ship_docking == link, "A rejected release must preserve the shared pair")
	TEST_ASSERT(isfloorturf(gangway), "A rejected release must leave the gangway in place")
	TEST_ASSERT(!navigation.preparing && !host_navigation.preparing && !host_navigation.berth_operation, "A rejected release must clear both preparation locks and its flight operation")

	QDEL_NULL(flight_blocker)
	TEST_ASSERT(host_navigation.depart(instant = TRUE), "The host must be able to retry once the guest's berth is clear")
	TEST_ASSERT_EQUAL(ship.get_docked(), navigation.flight_berth, "A host-initiated release must return the guest to its own berth")
	TEST_ASSERT_EQUAL(get_turf(host_ship), host_origin, "A host-initiated release must leave the host on its own level")
	TEST_ASSERT(!navigation.ship_docking && !host_navigation.ship_docking, "A successful retry must clear the pair on both helms")

/datum/unit_test/overmap_docking/ship_release_blocked/proc/block_flight_berth(turf/flight_anchor)
	flight_blocker = allocate(/obj/item/crowbar, flight_anchor)

/** Declining or superseding a docking request cannot bypass the sender's notification cooldown. */
/datum/unit_test/overmap_docking/ship_request_cooldown
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/ship_request_cooldown/Run()
	navigation.observer.record_ship_observation(host_ship.shuttle_id, host_navigation, "signal")
	var/list/contact = navigation.observer.ship_observations[host_ship.shuttle_id]
	TEST_ASSERT_NOTNULL(contact, "A real sensor observation must supply the crew-local recipient number")
	var/obj/machinery/computer/overmap_navigation/console = allocate(/obj/machinery/computer/overmap_navigation, get_turf(ship))
	console.vessel = ship
	TEST_ASSERT(console.navigation_command("ship_dock", contact["id"]), "The sender's first real docking request must be accepted")
	var/token = host_navigation.docking_request_sequence
	TEST_ASSERT(host_navigation.respond_ship_docking(token, FALSE), "The recipient must decline the actual pending request")
	TEST_ASSERT(!console.navigation_command("ship_dock", contact["id"]), "Declining a request must not permit an immediate notification repeat")
	TEST_ASSERT_EQUAL(host_navigation.docking_request_sequence, token, "A cooldown rejection must not publish another recipient token")
	var/revision = navigation.control_revision
	TEST_ASSERT(console.navigation_command("stop"), "The sender must be able to issue a manual helm order")
	TEST_ASSERT_NOTEQUAL(navigation.control_revision, revision, "The stop order must change the helm revision")
	TEST_ASSERT(!console.navigation_command("ship_dock", contact["id"]), "A stop order must not reset the sender's docking request cooldown")
	TEST_ASSERT_EQUAL(host_navigation.docking_request_sequence, token, "A stop order followed by a rejected request must leave the token unchanged")
	// Verify the cooldown window is active, then expire it without waiting thirty seconds in real time.
	TEST_ASSERT(COOLDOWN_TIMELEFT(navigation, ship_docking_request_cooldown) > 0 && COOLDOWN_TIMELEFT(navigation, ship_docking_request_cooldown) <= (30 SECONDS), "The sender must hold a finite thirty-second request cooldown")
	COOLDOWN_RESET(navigation, ship_docking_request_cooldown)
	TEST_ASSERT(console.navigation_command("ship_dock", contact["id"]), "One new docking request must be permitted after the full cooldown")
	TEST_ASSERT_EQUAL(host_navigation.docking_request_sequence, token + 1, "The allowed request must publish exactly one new response token")
	TEST_ASSERT(host_navigation.respond_ship_docking(token + 1, FALSE), "The new real request must remain answerable")
	TEST_ASSERT(!console.navigation_command("ship_dock", contact["id"]), "The allowed request must start the next cooldown")
	TEST_ASSERT_EQUAL(host_navigation.docking_request_sequence, token + 1, "A second immediate repeat must not publish another token")

/** Boarding between ordinary exterior airlocks must leave both hulls walkable on a single level. */
/datum/unit_test/overmap_docking/physical_boarding
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/physical_boarding/Run()
	ship_sector.set_ship_velocity(navigation, 6, 0, 0)
	ship_sector.set_ship_velocity(host_navigation, -6, 0, 0)
	TEST_ASSERT(navigation.boarding_problem(host_navigation), "Equal absolute speeds in opposite directions must reject boarding")
	ship_sector.set_ship_velocity(host_navigation, 5, 0, 0)
	TEST_ASSERT_NULL(navigation.boarding_problem(host_navigation), "The relative-speed boundary of one must admit two fast hulls")
	TEST_ASSERT(ship_sector.set_ship_velocity(navigation, 6, 0.05, 2) && ship_sector.set_ship_velocity(host_navigation, 6, -0.05, -0.25), "Give both real hulls high linear speed and independent spin")
	TEST_ASSERT(!navigation.can_join_ship(host_navigation), "Matched linear speeds cannot admit a fast-spinning hull")
	TEST_ASSERT(navigation.boarding_problem(host_navigation), "The boarding pilot must steady the attacking hull")
	ship_sector.set_ship_velocity(navigation, 6, 0.05, 0.25)
	TEST_ASSERT(navigation.can_join_ship(host_navigation), "Slow relative motion and bounded spin permit approach")
	ship_sector.set_ship_velocity(host_navigation, 6, -0.05, -15)
	TEST_ASSERT(!navigation.can_join_ship(host_navigation), "A spinning target still prevents voluntary docking")
	TEST_ASSERT_NULL(navigation.boarding_problem(host_navigation), "Target spin alone cannot veto hostile capture")
	var/guest_mass = max(1, ship.hull_mass)
	var/host_mass = max(1, host_ship.hull_mass)
	var/shared_y = 0.05 * (guest_mass - host_mass) / (guest_mass + host_mass)
	navigation.observer.record_ship_observation(host_ship.shuttle_id, host_navigation, "active")
	var/list/contact = navigation.observer.ship_sensor_observation(host_ship.shuttle_id)
	TEST_ASSERT(navigation.request_boarding(contact["id"]), "Start capture through a real sensor contact")
	ship_sector.set_ship_velocity(host_navigation, 6, -0.05, 20)
	TEST_ASSERT_EQUAL(navigation.boarding_attempt.end_time, world.time + (35 SECONDS), "The boarding countdown must use the configured duration")
	deltimer(navigation.boarding_attempt.commit_timer)
	navigation.boarding_attempt.complete()
	TEST_ASSERT_EQUAL(ship.z, host_ship.z, "The whole guest hull must reach the host level")
	var/datum/overmap/ship_docking/boarding/link = navigation.ship_docking
	TEST_ASSERT(istype(link) && link.flush && length(link.collar?.floors) == 1, "One physical collar must bridge the hatches")
	TEST_ASSERT(navigation.motion.velocity_x == 6 && host_navigation.motion.velocity_x == 6 && abs(navigation.motion.velocity_y - shared_y) < 0.001 && abs(host_navigation.motion.velocity_y - shared_y) < 0.001, "Capture must conserve the pair's combined linear momentum at high speed")
	TEST_ASSERT(!navigation.motion.angular_velocity && !host_navigation.motion.angular_velocity, "The physical collar must lock both spins")
	// Point the attacker's real main drive against the drift; the target has no drive to contribute.
	STOP_PROCESSING(SSfastprocess, ship_sector)
	var/start = world.time
	ship_sector.advance_to(start)
	ship_sector.place_ship_at_boundary(navigation, navigation.motion.sector_x, navigation.motion.sector_y, 270, 6, 0, start)
	ship_sector.place_ship_at_boundary(host_navigation, host_navigation.motion.sector_x, host_navigation.motion.sector_y, host_navigation.motion.heading, 6, 0, start)
	var/expected_acceleration = navigation.get_drive_acceleration() * guest_mass / (guest_mass + host_mass)
	TEST_ASSERT(expected_acceleration > 0, "The attacker must supply its own real drive")
	ship_sector.advance_to(start + 1 SECONDS)
	TEST_ASSERT(abs(navigation.motion.velocity_x - (6 - expected_acceleration)) < 0.001, "Counterthrust must accelerate the combined mass, not each hull as an independent powered ship")
	TEST_ASSERT_EQUAL(navigation.motion.velocity_x, host_navigation.motion.velocity_x, "The powerless target must share the attacker's braking impulse")
	TEST_ASSERT(navigation.set_engines_running(FALSE), "Cut only the attacker's engines")
	var/coast_speed = navigation.motion.velocity_x
	ship_sector.advance_to(start + 2 SECONDS)
	TEST_ASSERT_EQUAL(navigation.motion.velocity_x, coast_speed, "Without the attacker's engines the captured pair must coast")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Restore the attacker's own propulsion")
	ship_sector.advance_to(start + 20 SECONDS)
	TEST_ASSERT(navigation.motion.speed == 0 && host_navigation.motion.speed == 0, "The real attacking drive must stop both hulls without reversing their drift")
	TEST_ASSERT(!navigation.braking && !navigation.commanded_thrust(), "A stopped pair must cease automatic engine demand")
	START_PROCESSING(SSfastprocess, ship_sector)
	var/coupled_x = navigation.motion.sector_x
	var/turf/passage = link.collar.floors[1]
	var/obj/machinery/computer/overmap_navigation/initiator = allocate(/obj/machinery/computer/overmap_navigation, get_turf(ship))
	var/obj/machinery/computer/overmap_navigation/peer = allocate(/obj/machinery/computer/overmap_navigation, get_turf(host_ship))
	initiator.vessel = ship
	peer.vessel = host_ship
	TEST_ASSERT(!peer.navigation_command("release_boarding"), "A powerless hull cannot release a hostile collar")
	TEST_ASSERT(initiator.navigation_command("release_boarding"), "A powered helm starts preparation")
	TEST_ASSERT_EQUAL(link.release_at - world.time, (90 SECONDS), "The full countdown starts while the real collar remains in place")
	TEST_ASSERT(!peer.navigation_command("cancel_boarding_release"), "Cancellation requires taking the initiating helm")
	TEST_ASSERT(initiator.navigation_command("cancel_boarding_release"), "Anyone operating the initiating helm can countermand its order")
	TEST_ASSERT(initiator.navigation_command("release_boarding"), "Immediately restarting must create a new independent order")
	sleep(2 SECONDS)
	TEST_ASSERT(link.release_helm == navigation && ship.z == host_ship.z, "The cancelled worker cannot clear the replacement timer")
	TEST_ASSERT(navigation.set_engines_running(FALSE), "Cut thrust mid-preparation")
	sleep(2 SECONDS)
	TEST_ASSERT(!link.release_helm && !link.closing && link.collar, "Losing thrust aborts the order and leaves the gangway in place")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Restore thrust")
	var/obj/item/crowbar/left_item = allocate(/obj/item/crowbar, passage)
	TEST_ASSERT(link.release(navigation, instant = TRUE), "A powered hull can complete release with an item on the gangway")
	TEST_ASSERT_EQUAL(ship.get_docked(), navigation.flight_berth, "The guest returns to its own native berth")
	TEST_ASSERT(isspaceturf(passage) && !host_navigation.ship_docking, "The host regains open space at the hatch")
	TEST_ASSERT_EQUAL(get_turf(left_item), passage, "The item must remain in space where the gangway was")
	TEST_ASSERT(navigation.motion.sector_x == coupled_x && navigation.motion.speed == 0 && host_navigation.motion.speed == 0, "The stopped pair must remain stopped through the normal release")

/** Real counterthrust must carry the peer's mass without borrowing any of the peer's engines. */
/datum/unit_test/overmap_docking/boarding_counterthrust
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/boarding_counterthrust/Run()
	STOP_PROCESSING(SSfastprocess, ship_sector)
	install_flight_thrusters()
	ship.hull_mass = 100
	host_ship.hull_mass = 200
	var/obj/machinery/power/shuttle_engine/own_drive = ship.engine_list[1]
	own_drive.crew_enabled = FALSE
	var/obj/machinery/power/shuttle_engine/peer_drive = allocate(__IMPLIED_TYPE__, get_turf(host_ship))
	peer_drive.anchored = TRUE
	peer_drive.engine_state = initial(peer_drive.engine_state)
	peer_drive.connect_to_shuttle(TRUE, host_ship)
	TEST_ASSERT(host_navigation.set_engines_running(TRUE), "The peer needs a real engine to prove it cannot contribute")
	var/datum/overmap/ship_docking/boarding/link = allocate(__IMPLIED_TYPE__, navigation, host_navigation)
	navigation.braking = navigation.helm_engaged = TRUE
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 90, 6, 0)
	var/seconds = 0.2
	var/list/authority = navigation.thruster_authority(seconds, 1)
	var/list/solo = navigation.controlled_step(seconds, 6, 0, 90, 0, 0, 0, 1, authority, apply_thrust = FALSE, follow_route = FALSE)
	TEST_ASSERT(solo[3] < 6, "The attacker's actual reverse nozzles must supply a counter-impulse")
	var/list/paired = link.braking_step(seconds)
	TEST_ASSERT(abs((6 - paired[3]) - (6 - solo[3]) / 3) < 0.00001, "The same native nozzles must produce one third of the solo acceleration when carrying 100 + 200 mass")
	TEST_ASSERT(!navigation.applied_main_throttle && !host_navigation.commanded_thrust(), "Only the attacker's maneuvering nozzles may fire in this setup")
	for(var/obj/machinery/ship_engine/thruster/thruster as anything in ship.thruster_list.Copy())
		qdel(thruster)
	paired = link.braking_step(seconds)
	TEST_ASSERT(paired[3] == 6 && paired[4] == 0, "Losing the attacker's nozzles must leave drift even while the peer's drive is running")

/** Real exterior impact and a funded emitter shared by the field motion and teardown regressions. */
/datum/unit_test/overmap_docking/harpoon
	parent_type = /datum/unit_test/overmap_docking/ship_pair
	abstract_type = /datum/unit_test/overmap_docking/harpoon
	/// Owned source emitter; the test capacitor stands in for previously paid weapons energy.
	var/obj/machinery/overmap_autocannon/harpoon/emitter
	/// Real exterior wall hit by the incoming charge.
	var/turf/anchor_wall

/datum/unit_test/overmap_docking/harpoon/New()
	..()
	navigation.set_engines_running(FALSE)
	STOP_PROCESSING(SSfastprocess, ship_sector)
	ship_sector.place_ship(navigation, 500, 500, 90)
	ship_sector.place_ship(host_navigation, 550, 500, 90)
	ship.hull_mass = 100
	host_ship.hull_mass = 200
	ship.combat_power_managed = TRUE
	emitter = allocate(/obj/machinery/overmap_autocannon/harpoon, get_turf(ship))
	emitter.connect_to_shuttle(FALSE, ship)
	emitter.capacitor_charge = emitter.capacitor_capacity
	anchor_wall = locate(host_ship.x, host_ship.y, host_ship.z)
	anchor_wall = anchor_wall.ChangeTurf(/turf/closed/wall)

/datum/unit_test/overmap_docking/harpoon/Destroy()
	emitter = null
	anchor_wall = null
	return ..()

/** Use native projectile travel, bounds checks and on_hit rather than constructing a link in the test. */
/datum/unit_test/overmap_docking/harpoon/proc/fire_anchor()
	var/obj/projectile/bullet/overmap_kinetic/energy/harpoon/charge = allocate(emitter.projectile_type, get_step(anchor_wall, WEST))
	charge.source_navigation_ref = WEAKREF(navigation)
	charge.emitter_ref = WEAKREF(emitter)
	charge.target_hull_ref = WEAKREF(host_ship)
	charge.fire(90)
	var/deadline = world.time + 3 SECONDS
	UNTIL(navigation.harpoon_link || world.time >= deadline)
	return navigation.harpoon_link

/** A native incoming charge must accept mapped exterior areas and solid windows as hull supports. */
/datum/unit_test/overmap_docking/harpoon/exterior_contacts/Run()
	var/area/hull_area = get_area(anchor_wall)
	for(var/direction in list(WEST, SOUTH))
		var/turf/exterior = get_step(anchor_wall, direction)
		exterior.change_area(get_area(exterior), hull_area)
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link, "Ship-owned exterior space must not make a real outer wall impossible to anchor")
	qdel(link)
	anchor_wall = anchor_wall.ChangeTurf(/turf/open/floor/plating)
	var/obj/structure/window/reinforced/fulltile/window = allocate(__IMPLIED_TYPE__, anchor_wall)
	link = fire_anchor()
	TEST_ASSERT(link && link.anchor.support == window, "A solid fulltile window must accept the incoming anchor and own its support")
	qdel(window)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link, "Destroying the window must release the attached field")
	window = allocate(__IMPLIED_TYPE__, anchor_wall)
	link = fire_anchor()
	TEST_ASSERT(link?.anchor.support == window, "Reattach to the replacement window")
	window.set_anchored(FALSE)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link, "Detaching the support must release both ships even if the window survives")
	qdel(window)
	anchor_wall = anchor_wall.ChangeTurf(/turf/closed/wall)
	ship_sector.place_ship(host_navigation, 550, 500, dir2angle(host_ship.preferred_direction))
	var/datum/overmap/kinetic_shot/harpoon/shot = allocate(__IMPLIED_TYPE__)
	shot.projectile_type = /obj/projectile/bullet/overmap_kinetic/energy/harpoon
	shot.source_ref = WEAKREF(navigation)
	shot.weapon_ref = WEAKREF(emitter)
	// The sector-to-deck projection must carry the source refs to the physical incoming charge.
	shot.project_into_hull(host_navigation, 0, -1, 1, 90)
	var/deadline = world.time + 3 SECONDS
	UNTIL(navigation.harpoon_link || world.time >= deadline)
	TEST_ASSERT(navigation.harpoon_link?.anchor.attachment == anchor_wall, "Sector projection must create the same real hull anchor, including through ship-owned exterior space")

/** An idle, engine-off pair must move under field tension while conserving both components of momentum. */
/datum/unit_test/overmap_docking/harpoon/motion/Run()
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link && host_navigation.harpoon_link == link, "A real exterior charge must create exactly one shared field")
	TEST_ASSERT(!navigation.can_harpoon(host_navigation, emitter), "An occupied hull cannot accept another link")
	var/start = world.time
	ship_sector.simulated_until = start
	ship_sector.start_motion_interval(navigation, start)
	ship_sector.start_motion_interval(host_navigation, start)
	link.length = 80
	ship_sector.advance_to(start + 1 SECONDS)
	TEST_ASSERT(navigation.motion.velocity_x == 0 && host_navigation.motion.velocity_x == 0, "Slack cannot attract an idle pair")
	link.mode = "in"
	link.length = 45
	ship_sector.advance_to(start + 2 SECONDS)
	TEST_ASSERT(navigation.motion.velocity_x > 0 && host_navigation.motion.velocity_x < 0, "A taut field must accelerate both engine-off hulls toward each other")
	TEST_ASSERT(abs(navigation.motion.velocity_x * 100 + host_navigation.motion.velocity_x * 200) < 0.001, "Internal field force must conserve total linear momentum")
	TEST_ASSERT(navigation.motion.velocity_y == 0 && host_navigation.motion.velocity_y == 0, "A radial field cannot create transverse momentum")
	TEST_ASSERT(abs(navigation.motion.velocity_x + host_navigation.motion.velocity_x * 2) < 0.001, "The lighter hull must receive twice the acceleration")
	var/first_speed = navigation.motion.velocity_x
	ship_sector.advance_to(start + 2 SECONDS)
	TEST_ASSERT_EQUAL(navigation.motion.velocity_x, first_speed, "Reading an already-published interval cannot apply another impulse")
	emitter.capacitor_charge = 0
	ship_sector.advance_to(start + 3 SECONDS)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link, "An empty weapons capacitor must release both endpoints")
	TEST_ASSERT_EQUAL(navigation.motion.velocity_x, first_speed, "Power loss preserves the last physical velocity")

/** Boarding depends on flight conditions, including after loss of the field used to start it. */
/datum/unit_test/overmap_docking/harpoon/release/Run()
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link, "The charge must attach before checking reservation cleanup")
	navigation.observer.ship_observations -= host_ship.shuttle_id
	var/list/readout = link.display_data(navigation)
	TEST_ASSERT(readout["boarding_problem"] && isnull(readout["contact"]) && isnull(readout["x"]) && isnull(readout["y"]), "A field alone must neither enable boarding nor disclose a lost contact")
	navigation.observer.record_ship_observation(host_ship.shuttle_id, host_navigation, "active")
	var/list/contact = navigation.observer.ship_sensor_observation(host_ship.shuttle_id)
	readout = link.display_data(navigation)
	TEST_ASSERT(!readout["boarding_problem"] && readout["contact"] == contact["id"], "A fresh fix must restore the boarding prompt")
	TEST_ASSERT(navigation.request_boarding(contact["id"], link), "The field may start a real boarding reservation")
	qdel(link.anchor)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link && navigation.boarding_attempt == host_navigation.boarding_attempt && navigation.boarding_attempt, "Anchor destruction must leave the independent boarding reservation intact")
	var/start = world.time
	ship_sector.advance_to(start + 1 SECONDS)
	TEST_ASSERT(navigation.boarding_attempt, "A pair still meeting the approach conditions must continue boarding without a field")
	ship_sector.set_ship_velocity(host_navigation, 2, 0, 0)
	ship_sector.advance_to(start + 2 SECONDS)
	TEST_ASSERT(!navigation.boarding_attempt && !host_navigation.boarding_attempt, "The native approach checks must cancel boarding when the freed target escapes")
	ship_sector.set_ship_velocity(host_navigation, 0, 0, 0)
	link = fire_anchor()
	TEST_ASSERT(link && navigation.request_boarding(contact["id"]), "Ordinary boarding remains available with a field present")
	qdel(link.anchor)
	TEST_ASSERT(navigation.boarding_attempt && navigation.boarding_attempt == host_navigation.boarding_attempt, "A release must not cancel an independently started attempt")
	qdel(navigation.boarding_attempt)

/** A physical overload must collapse before injecting an artificial impulse into either hull. */
/datum/unit_test/overmap_docking/harpoon/overload/Run()
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link, "A native anchor impact must create the field")
	var/start = world.time
	ship_sector.simulated_until = start
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 90, 0, 0, start)
	ship_sector.place_ship_at_boundary(host_navigation, 550, 500, 90, 10, 0, start)
	ship_sector.advance_to(start + 1 SECONDS)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link, "Excessive radial separation must collapse the overloaded field")
	TEST_ASSERT(navigation.motion.velocity_x == 0 && host_navigation.motion.velocity_x == 10, "Collapse must preserve both pre-existing velocities without a snap impulse")

/** Reeling a massive pair must respect the winch's force rating instead of instantly breaking its field. */
/datum/unit_test/overmap_docking/harpoon/heavy_reel/Run()
	ship.hull_mass = host_ship.hull_mass = 2000
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link, "The charge must attach to the heavy pair")
	var/start = world.time
	ship_sector.simulated_until = start
	ship_sector.start_motion_interval(navigation, start)
	ship_sector.start_motion_interval(host_navigation, start)
	link.mode = "in"
	ship_sector.advance_to(start + 1 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.integrity == 100, "The winch must stall or slow under its own rated load, without overload damage")
	TEST_ASSERT(navigation.motion.velocity_x > 0 && host_navigation.motion.velocity_x < 0, "A force-limited winch must still close an unresisting pair")

/** Slack take-up and pair motion must remain consistent across partial instrument-driven sector steps. */
/datum/unit_test/overmap_docking/harpoon/partial_steps/Run()
	var/datum/overmap/harpoon_link/link = fire_anchor()
	TEST_ASSERT(link, "The charge must attach before comparing common motion intervals")
	var/start = world.time
	ship_sector.simulated_until = start
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 90, 0, 0, start)
	ship_sector.place_ship_at_boundary(host_navigation, 550, 500, 90, 1, 0, start)
	link.length = 50.05
	ship_sector.advance_to(start + 1 SECONDS)
	var/coarse_speed = navigation.motion.velocity_x
	TEST_ASSERT(coarse_speed > 0 && host_navigation.motion.velocity_x < 1, "Crossing slack inside a bounded step must create tension")
	TEST_ASSERT(abs(100 * coarse_speed + 200 * host_navigation.motion.velocity_x - 200) < 0.001, "Slack take-up must preserve total momentum")
	start = ship_sector.simulated_until
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 90, 0, 0, start)
	ship_sector.place_ship_at_boundary(host_navigation, 550, 500, 90, 1, 0, start)
	link.length = 50.05
	for(var/index in 1 to 20)
		ship_sector.advance_to(start + index * 0.5)
	TEST_ASSERT(abs(navigation.motion.velocity_x - coarse_speed) < 0.02, "Partial simulation steps must give comparable soft-field motion: coarse [coarse_speed], fine [navigation.motion.velocity_x]")
	TEST_ASSERT(abs(100 * navigation.motion.velocity_x + 200 * host_navigation.motion.velocity_x - 200) < 0.001, "Partial UI updates must not apply one endpoint's impulse twice")
