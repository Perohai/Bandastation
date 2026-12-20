/** Native hull contact fixture with finite, previously paid test energy for deterministic motion trials. */
/datum/unit_test/overmap_docking/harpoon/stabilization
	abstract_type = /datum/unit_test/overmap_docking/harpoon/stabilization

/** Start each trial through a real anchor impact and reset both endpoints at a common boundary. */
/datum/unit_test/overmap_docking/harpoon/stabilization/proc/capture(tangent_speed = 2, first_mass = 100, second_mass = 200)
	QDEL_NULL(navigation.harpoon_link)
	ship.hull_mass = first_mass
	host_ship.hull_mass = second_mass
	emitter.capacitor_charge = emitter.capacitor_capacity = 2 MEGA JOULES
	var/datum/overmap/harpoon_link/link = fire_anchor()
	if(!link)
		return null
	var/start = max(world.time, ship_sector.simulated_until)
	ship_sector.simulated_until = start
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 0, 0, 0, start)
	ship_sector.place_ship_at_boundary(host_navigation, 550, 500, 0, 0, tangent_speed, start)
	link.length = 50
	link.stabilization_enabled = TRUE
	return link

/** Radial-only behavior, taut-only coupling, gentle engagement and inverse-mass impulses. */
/datum/unit_test/overmap_docking/harpoon/stabilization/motion/Run()
	var/datum/overmap/harpoon_link/link = capture()
	TEST_ASSERT(link, "The real charge must attach")
	link.stabilization_enabled = FALSE
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(link.tangential_load == 0 && abs(host_navigation.motion.velocity_y - navigation.motion.velocity_y - 2) < 0.01, "Disabled stabilization must retain the radial model")
	link = capture(4)
	link.length = 80
	ship_sector.advance_to(ship_sector.simulated_until + 1 SECONDS)
	TEST_ASSERT(link.load == 0 && link.stabilization_power == 0 && navigation.motion.speed == 0 && host_navigation.motion.velocity_y == 4, "Slack must carry no stabilizing impulse or stabilizer charge")
	link = capture(8)
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.integrity == 100 && abs(link.stabilization_force) <= 17, "A high initial transverse mismatch must ramp into stabilization without an activation shock")
	for(var/target_mass in list(100, 300))
		link = capture(2, 100, target_mass)
		ship_sector.advance_to(ship_sector.simulated_until + 3 SECONDS)
		TEST_ASSERT(navigation.harpoon_link == link && abs(host_navigation.motion.velocity_y - navigation.motion.velocity_y) < 1, "Unresisting equal and unequal hulls must synchronize below boarding speed")
		TEST_ASSERT(abs(100 * navigation.motion.velocity_y + target_mass * host_navigation.motion.velocity_y - target_mass * 2) < 0.001, "Transverse stabilization must conserve total linear momentum")
		TEST_ASSERT(abs(100 * navigation.motion.velocity_x + target_mass * host_navigation.motion.velocity_x) < 0.001, "Radial and transverse forces must both be paired")
	link = capture(4)
	link.stabilization_enabled = FALSE
	ship_sector.advance_to(ship_sector.simulated_until + 5 SECONDS)
	TEST_ASSERT(navigation.harpoon_link && host_navigation.motion.speed + navigation.motion.speed > 1, "A radial-only field must permit continued orbital movement")
	link.stabilization_enabled = TRUE
	ship_sector.advance_to(ship_sector.simulated_until + 10 SECONDS)
	TEST_ASSERT(navigation.harpoon_link && !navigation.boarding_problem(host_navigation), "Transverse stabilization must bring an orbiting pair into the ordinary boarding envelope")

/** Stabilization is orthogonal to the winch, including controlled payout of a taut field. */
/datum/unit_test/overmap_docking/harpoon/stabilization/winch/Run()
	for(var/command in list("hold", "in", "out"))
		var/datum/overmap/harpoon_link/link = capture()
		TEST_ASSERT(link, "The charge must attach for [command]")
		TEST_ASSERT(emitter.icon_state == "hold" && link.anchor.icon_state == "anchor", "Both ends must show the captured state on impact")
		link.length = 49
		link.mode = command
		ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
		TEST_ASSERT(link.mode == command && link.tangential_load > 0 && host_navigation.motion.velocity_y - navigation.motion.velocity_y < 2, "[command] must simultaneously stabilize transverse movement")
		TEST_ASSERT(emitter.icon_state == command, "The drum must follow the powered [command] command")
		TEST_ASSERT(command == "hold" ? link.length == 49 : (command == "in" ? link.length < 49 : link.length > 49), "The original winch command must still change its rest length correctly")
		qdel(link)
		TEST_ASSERT(emitter.icon_state == initial(emitter.icon_state), "Release must restore the original emitter sprite")

/** A short last movement costs only its running time, then both end stops revert to holding. */
/datum/unit_test/overmap_docking/harpoon/stabilization/end_stops/Run()
	for(var/command in list("in", "out"))
		var/datum/overmap/harpoon_link/link = capture(0, 10, 10)
		TEST_ASSERT(link, "The charge must attach before testing end stops")
		link.mode = command
		var/goal = command == "in" ? link.min_length : link.max_length
		link.length = goal + (command == "in" ? 0.1 : -0.1)
		emitter.capacitor_charge = 10 KILO JOULES
		ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
		TEST_ASSERT(link.length == goal && link.mode == "hold", "The [command] end stop must return the winch to hold")
		TEST_ASSERT(emitter.icon_state == "hold", "The drum must stop at the [command] end stop")
		TEST_ASSERT(abs(emitter.capacitor_charge - 9400) < 1, "Only 0.1 s of reeling and 0.2 s of holding should be charged")
		ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
		TEST_ASSERT(link.winch_power == 0 && link.power_draw == 1 KILO WATTS, "A stopped winch must leave the full optional budget free")

/** Requested vector load must remain visible beyond the actual force cap and damage the field. */
/datum/unit_test/overmap_docking/harpoon/stabilization/overload/Run()
	var/datum/overmap/harpoon_link/link = capture(2, 200, 200)
	TEST_ASSERT(link, "The anchor must attach")
	link.length = 39
	link.stabilization_ramp = 3 // An already running field, rather than a new activation.
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.load > 1 && link.load < 1.5, "The vector sum must enter overload even when neither individual component exceeds the break threshold")
	TEST_ASSERT(link.saturation <= 1.00001 && link.integrity < 100, "Clamping applied force must not conceal demand or prevent overload wear")
	link = capture(3, 200, 200)
	link.length = 37.5
	link.stabilization_ramp = 3
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(!navigation.harpoon_link && !host_navigation.harpoon_link, "A critical combined radial/transverse demand must break the field")
	TEST_ASSERT(navigation.motion.velocity_y == 0 && host_navigation.motion.velocity_y == 3, "Critical overload must not inject a snap impulse")

/** Optional power degrades before the base field; disengaging stabilization leaves the anchor intact. */
/datum/unit_test/overmap_docking/harpoon/stabilization/power/Run()
	var/datum/overmap/harpoon_link/link = capture()
	TEST_ASSERT(link, "The anchor must attach")
	var/reserve = 2 KILO JOULES
	emitter.capacitor_charge = reserve + 200 + 150
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.limit_reason == "power" && link.stabilization_power < link.requested_stabilization_power, "A low optional budget must reduce stabilization without discarding paid holding")
	TEST_ASSERT(emitter.capacitor_charge >= reserve - 0.01, "Stabilization cannot spend the next basic holding reserve")
	link.mode = "in"
	var/rest_length = link.length
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.winch_power == 0 && link.length == rest_length, "An unfunded winch must stall while the base field survives")
	TEST_ASSERT(emitter.icon_state == "hold", "A stalled winch must not animate")
	link.stabilization_enabled = FALSE
	emitter.capacitor_charge = 10 KILO JOULES
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(navigation.harpoon_link == link && link.tangential_load == 0 && link.stabilization_power == 0, "Turning stabilization off must retain basic radial holding")
	emitter.capacitor_charge = 0
	ship_sector.advance_to(ship_sector.simulated_until + 0.2 SECONDS)
	TEST_ASSERT(!navigation.harpoon_link, "Loss of even the mandatory holding supply must collapse the energy field")

/** Instrument-driven partial steps must not change engagement or duplicate pair impulses. */
/datum/unit_test/overmap_docking/harpoon/stabilization/partial_steps/Run()
	var/datum/overmap/harpoon_link/link = capture()
	TEST_ASSERT(link, "The charge must attach")
	ship_sector.advance_to(ship_sector.simulated_until + 2 SECONDS)
	var/coarse = host_navigation.motion.velocity_y - navigation.motion.velocity_y
	link = capture()
	var/start = ship_sector.simulated_until
	for(var/index in 1 to 40)
		ship_sector.advance_to(start + index * 0.5)
	var/fine = host_navigation.motion.velocity_y - navigation.motion.velocity_y
	TEST_ASSERT(abs(fine - coarse) < 0.02, "0.2 s and 0.05 s publication intervals must give comparable transverse stabilization: [coarse] vs [fine]")
	TEST_ASSERT(abs(100 * navigation.motion.velocity_y + 200 * host_navigation.motion.velocity_y - 400) < 0.001, "Frequent instrument requests must preserve linear momentum")
	var/speed = host_navigation.motion.velocity_y
	ship_sector.advance_to(ship_sector.simulated_until)
	TEST_ASSERT_EQUAL(host_navigation.motion.velocity_y, speed, "An already published interval must not apply stabilization twice")

/** Real engine and RCS orders can overcome the field; a target may tow the attacking hull. */
/datum/unit_test/overmap_docking/harpoon/stabilization/resistance/Run()
	var/datum/overmap/harpoon_link/link = capture(0, 100, 2000)
	TEST_ASSERT(link, "The charge must attach")
	var/obj/machinery/power/shuttle_engine/drive = allocate(__IMPLIED_TYPE__, locate(host_ship.x + 1, host_ship.y + 2, host_ship.z))
	drive.engine_power = 100
	drive.anchored = TRUE
	drive.engine_state = initial(drive.engine_state)
	drive.connect_to_shuttle(TRUE, host_ship)
	TEST_ASSERT(host_navigation.set_engines_running(TRUE), "The target needs a real main drive")
	host_navigation.flight_assist = FALSE
	host_navigation.helm_engaged = TRUE
	host_navigation.throttle = 100
	ship_sector.advance_to(ship_sector.simulated_until + 3 SECONDS)
	TEST_ASSERT(navigation.harpoon_link && navigation.motion.velocity_y > 0, "A heavy powered target must be able to tow the lighter attacking hull")
	link = capture(0, 2000, 2000)
	TEST_ASSERT(link, "The comparable massive pair must attach")
	var/start = ship_sector.simulated_until
	var/worn = FALSE
	for(var/index in 1 to 100)
		ship_sector.advance_to(start + index * 0.2 SECONDS)
		if(!navigation.harpoon_link)
			break
		worn ||= link.integrity < 100
	TEST_ASSERT(!navigation.harpoon_link && worn && navigation.motion.velocity_y > 0, "Sustained native main thrust must tow the attacker and wear its field before breaking it")
	host_navigation.clear_flight_order("Test drive stopped")
	TEST_ASSERT(host_navigation.set_engines_running(FALSE), "Stop the main drive before checking RCS alone")
	link = capture(0, 2000, 2000)
	TEST_ASSERT(link, "The next charge must attach")
	install_flight_thrusters()
	navigation.flight_assist = FALSE
	navigation.helm_engaged = TRUE
	navigation.maneuver_direction = EAST
	ship_sector.place_ship_at_boundary(navigation, 500, 500, 90, 0, 0, ship_sector.simulated_until)
	start = ship_sector.simulated_until
	for(var/index in 1 to 100)
		ship_sector.advance_to(start + index * 0.2 SECONDS)
		if(!navigation.harpoon_link)
			break
	TEST_ASSERT(!navigation.harpoon_link && navigation.motion.velocity_y < 0, "Real lateral nozzles must also be able to defeat stabilization")

/** Maintain the ordinary approach conditions for the complete boarding preparation interval. */
/datum/unit_test/overmap_docking/harpoon/stabilization/boarding/Run()
	var/datum/overmap/harpoon_link/link = capture(0.5)
	TEST_ASSERT(link, "The charge must attach")
	navigation.observer.record_ship_observation(host_ship.shuttle_id, host_navigation, "active")
	var/list/contact = navigation.observer.ship_sensor_observation(host_ship.shuttle_id)
	TEST_ASSERT(navigation.request_boarding(contact["id"]), "Ordinary boarding during a field is valid")
	var/ends_at = navigation.boarding_attempt.end_time
	var/start = ship_sector.simulated_until
	for(var/index in 1 to (35 SECONDS) / (0.2 SECONDS))
		ship_sector.advance_to(start + index * 0.2 SECONDS)
		TEST_ASSERT(navigation.harpoon_link && navigation.boarding_attempt && !navigation.boarding_problem(host_navigation, navigation.boarding_attempt), "The stabilizing field must preserve the approach conditions for the entire 35 s")
	TEST_ASSERT_EQUAL(navigation.boarding_attempt.end_time, ends_at, "The field must never restart or extend the boarding timer")
	qdel(link.anchor)
	TEST_ASSERT(navigation.boarding_attempt && navigation.boarding_attempt.end_time == ends_at, "Field loss with valid approach conditions must not cancel or restart the attempt")

/** Measure actual loaded maps and compare the native coupling against every hull's real mass. */
/datum/unit_test/overmap_docking/harpoon/stabilization/fleet/Run()
	var/list/templates = list()
	try
		measure_fleet(templates)
	catch(var/exception/failure)
		SSovermap.rollback_ship_templates(templates)
		throw failure
	SSovermap.rollback_ship_templates(templates)

/** Keep assertion returns inside the cleanup boundary, including map-load and fixture failures. */
/datum/unit_test/overmap_docking/harpoon/stabilization/fleet/proc/measure_fleet(list/templates)
	var/list/results = list()
	fdel("data/harpoon-fleet.json")
	for(var/name in list("argos", "cargo_s", "droid_relay", "nt_patrol_destroyer", "pirate_Mule", "pocketrocket", "raven", "s_dock_test", "syndi", "trurl"))
		var/map_path = "_maps/map_files/overmap_ships/[name].dmm"
		var/datum/map_template/overmap/ship/source = allocate(__IMPLIED_TYPE__, map_path)
		TEST_ASSERT(source.width <= world.maxx && source.height <= world.maxy, "Fleet integration needs the normal world dimensions, without MINIMAL_CENTCOM")
		var/obj/docking_port/mobile/overmap_ship/hull = SSovermap.create_ship_from_template(map_path, pending_templates = templates)
		TEST_ASSERT(hull, "The actual [name] map must load")
		hull.measure_hull()
		var/list/engines = list()
		var/list/thrusters = list()
		var/list/batteries = list()
		var/list/cores = list()
		// A mobile port's return_turfs() covers only its reference deck.
		var/list/hull_tiles = list()
		for(var/area/hull_area as anything in hull.shuttle_areas)
			for(var/list/deck_turfs as anything in hull_area.get_zlevel_turf_lists())
				for(var/turf/tile as anything in deck_turfs)
					if(hull.contains_deck(tile.z))
						hull_tiles += tile
		for(var/turf/tile as anything in hull_tiles)
			for(var/obj/machinery/power/shuttle_engine/engine in tile)
				engines |= engine
			for(var/obj/machinery/ship_engine/thruster/thruster in tile)
				thrusters |= thruster
			for(var/obj/machinery/power/smes/battery in tile)
				batteries |= battery
			for(var/obj/machinery/atmospherics/components/binary/overmap_fusion_core/reactor in tile)
				cores |= reactor
		var/nominal_power = 0
		for(var/obj/machinery/power/shuttle_engine/engine as anything in engines)
			nominal_power += engine.engine_power
		TEST_ASSERT(nominal_power > 0, "[name] must measure the loaded engine objects, before navigation attaches their registries")
		var/list/storage = list()
		var/list/reactors = list()
		for(var/obj/machinery/power/smes/battery as anything in batteries)
			storage += list(list("input" = battery.input_level, "output" = battery.output_level, "charge" = battery.charge))
		for(var/obj/machinery/atmospherics/components/binary/overmap_fusion_core/reactor as anything in cores)
			reactors += list(list("rating" = reactor.electrical_rating, "propellant" = "[reactor.propellant_gas]"))
		var/datum/overmap/harpoon_link/link = capture(1, 447, hull.hull_mass)
		TEST_ASSERT(link, "A charge must attach for the measured [name] mass")
		var/previous_rating = host_ship.initial_engine_power
		host_ship.initial_engine_power = nominal_power
		var/nominal_acceleration = host_navigation.drive_acceleration(nominal_power)
		host_ship.initial_engine_power = previous_rating
		var/reduced_mass = 447 * hull.hull_mass / (447 + hull.hull_mass)
		results += list(list("map" = name, "mass" = hull.hull_mass, "engine_power" = nominal_power, "main_acceleration" = nominal_acceleration, "rcs" = length(thrusters), "holding_force" = reduced_mass * nominal_acceleration, "storage" = storage, "reactors" = reactors))
		fdel("data/harpoon-fleet.json")
		text2file(json_encode(results), "data/harpoon-fleet.json")
		ship_sector.advance_to(ship_sector.simulated_until + 4 SECONDS)
		TEST_ASSERT(navigation.harpoon_link == link && abs(host_navigation.motion.velocity_y - navigation.motion.velocity_y) < 1, "A passive [name] must become boardable without granting an infinite holding force")
		TEST_ASSERT(abs(447 * navigation.motion.velocity_y + hull.hull_mass * host_navigation.motion.velocity_y - hull.hull_mass) < 0.02, "Measured [name] mass must preserve paired linear momentum")
		qdel(link)
		SSovermap.rollback_ship_templates(templates)

/** Keep the nominal engine grant fixed while the sector integrates real drive and field impulses. */
/obj/machinery/overmap_combat_power/unit_test_tow/can_route(obj/docking_port/mobile/overmap_ship/ship)
	return vessel_ref?.resolve() == ship

/** Compare the measured Mule and Cargo S ratings with the target drifting or burning directly away. */
/datum/unit_test/overmap_docking/harpoon/stabilization/towing/Run()
	var/obj/machinery/overmap_combat_power/unit_test_tow/bus = allocate(__IMPLIED_TYPE__, get_turf(ship))
	SSmachines.processing_late -= bus
	bus.connect_to_shuttle(FALSE, ship)
	var/obj/machinery/power/shuttle_engine/drive = ship.engine_list[1]
	drive.engine_power = ship.initial_engine_power = 28
	var/obj/machinery/power/shuttle_engine/peer = allocate(__IMPLIED_TYPE__, locate(host_ship.x + 1, host_ship.y + 2, host_ship.z))
	peer.engine_power = 3
	peer.anchored = TRUE
	peer.engine_state = initial(peer.engine_state)
	peer.connect_to_shuttle(TRUE, host_ship)
	host_ship.initial_engine_power = 3
	for(var/recovery in list(FALSE, TRUE))
		if(recovery)
			qdel(emitter)
			emitter = allocate(/obj/machinery/overmap_autocannon/harpoon/tug, get_turf(ship))
			emitter.connect_to_shuttle(FALSE, ship)
		for(var/resisting in list(FALSE, TRUE))
			var/datum/overmap/harpoon_link/link = capture(0, 447, 101)
			TEST_ASSERT(link, "[emitter.name] must attach before towing (counterthrust [resisting])")
			var/start = ship_sector.simulated_until
			ship_sector.place_ship_at_boundary(navigation, 500, 500, 270, 0, 0, start)
			ship_sector.place_ship_at_boundary(host_navigation, 550, 500, 90, 0, 0, start)
			bus.engine_limit = bus.start_engine_limit = 1
			navigation.set_engines_running(TRUE)
			host_navigation.set_engines_running(resisting)
			TEST_ASSERT(abs(navigation.get_drive_acceleration() - 0.696) < 0.001, "Use the nominal Mule drive")
			TEST_ASSERT(abs(host_navigation.get_drive_acceleration() - (resisting ? 0.33 : 0)) < 0.001, "Use the nominal Cargo S drive or shut it down")
			navigation.flight_assist = host_navigation.flight_assist = FALSE
			navigation.helm_engaged = host_navigation.helm_engaged = TRUE
			navigation.throttle = recovery ? 20 : 100
			host_navigation.throttle = resisting ? 100 : 0
			var/peak = 0
			for(var/step_index in 1 to 75)
				ship_sector.advance_to(start + step_index * 0.2 SECONDS)
				if(!navigation.harpoon_link)
					break
				peak = max(peak, link.load)
			log_test("Tow [emitter.name], opposing [resisting], displacement [550 - host_navigation.motion.sector_x], speed [-host_navigation.motion.velocity_x], peak [peak], attached [!!navigation.harpoon_link]")
			if(recovery && resisting)
				TEST_ASSERT(!navigation.harpoon_link, "Full Cargo S counterthrust must defeat a recovery tow")
			else
				TEST_ASSERT(navigation.harpoon_link == link && host_navigation.motion.sector_x < 545 && host_navigation.motion.velocity_x < 0, "The target must follow the towing ship for 15 seconds")
			QDEL_NULL(navigation.harpoon_link)
