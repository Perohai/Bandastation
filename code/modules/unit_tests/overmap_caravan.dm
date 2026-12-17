/** Exercise the real mapped caravan hull, its crew landmarks and carrier registration. */
/datum/unit_test/overmap_caravan_spawn
	/// Loaded map owned by this test until its yielding cleanup.
	var/datum/map_template/overmap/ship/template
	/// Full flight exterior adopted during native registration.
	var/area/space/overmap_flight/exterior
	/// Native port name counters restored after the temporary hull is discarded.
	var/list/original_mobile_ports
	/// Native stationary port counters, including the temporary flight berth.
	var/list/original_stationary_ports

/datum/unit_test/overmap_caravan_spawn/Run()
	original_mobile_ports = SSshuttle.assoc_mobile.Copy()
	original_stationary_ports = SSshuttle.assoc_stationary.Copy()
	try
		check_hull()
	catch(var/exception/failure)
		discard_hull()
		throw failure
	discard_hull()

/datum/unit_test/overmap_caravan_spawn/Destroy()
	SSshuttle.assoc_mobile = original_mobile_ports
	SSshuttle.assoc_stationary = original_stationary_ports
	original_mobile_ports = null
	original_stationary_ports = null
	return ..()

/// Verify carrier registration, usable job landmarks and the cryopod arrival on the actual map.
/datum/unit_test/overmap_caravan_spawn/proc/check_hull()
	var/datum/roundstart_away_mission/caravan/mission = locate() in roundstart_away_missions()
	TEST_ASSERT_NOTNULL(mission, "The caravan must be available from the mission pool")
	TEST_ASSERT_EQUAL(length(mission.crew_jobs), 5, "The caravan crew must have five roles")
	template = allocate(/datum/map_template/overmap/ship, mission.map_path, "Caravan test")
	var/obj/docking_port/mobile/overmap_ship/vessel = template.load_ship()
	TEST_ASSERT_NOTNULL(vessel, "The actual caravan hull must load")
	TEST_ASSERT(vessel.freight_carrier, "The caravan hull must be registered as a freight carrier")
	var/datum/overmap/sector/space/sector = allocate(/datum/overmap/sector/space)
	sector.id = "unit_test_caravan"
	sector.ready = TRUE
	TEST_ASSERT(SSovermap.register_ship(vessel, sector), "The native overmap must accept the caravan hull")
	TEST_ASSERT_EQUAL(vessel.overmap_ship.get_freight_account()?.account_balance, 2000, "The trade ship starts with its capital")
	exterior = vessel.get_navigation().exterior
	var/datum/id_trim/engineer = SSid_access.trim_singletons_by_path[/datum/id_trim/caravan/engineer]
	var/datum/id_trim/loader = SSid_access.trim_singletons_by_path[/datum/id_trim/caravan/loader]
	var/area/engineering = locate(/area/shuttle/overmap_ship/caravan/engineering) in vessel.shuttle_areas
	TEST_ASSERT_NOTNULL(engineering?.apc, "The engine room must have an APC")
	TEST_ASSERT(engineering.apc.check_access_list(engineer.access), "The engineer must be able to manage the ship's APC")
	TEST_ASSERT(!engineering.apc.check_access_list(loader.access), "General crew access must not unlock the APC")
	var/list/spawns = mission.find_crew_spawns(vessel)
	TEST_ASSERT_EQUAL(length(spawns), length(mission.crew_jobs), "Every caravan role must have usable mapped spawn positions")
	for(var/job_type in mission.crew_jobs)
		var/datum/job/away_mission/job = SSjob.get_job_type(job_type)
		TEST_ASSERT_EQUAL(length(spawns[job_type]), job.spawn_positions, "The mapped spawn positions must fit [job.title]")
	TEST_ASSERT_NOTNULL(mission.find_latejoin_spawn(vessel), "The caravan must provide a walkable cryopod arrival tile")
	var/checked_lockers = 0
	for(var/turf/tile as anything in vessel.return_turfs())
		for(var/obj/structure/closet/secure_closet/caravan/locker in tile)
			TEST_ASSERT(!findtext(locker.name, "Караван"), "Caravan lockers must keep neutral names without the fixed ship name.")
			checked_lockers++
	TEST_ASSERT(checked_lockers >= 3, "The caravan map must contain the mapped crew lockers.")

/// Map cleanup yields, so finish it before the unit-test datum's synchronous Destroy.
/datum/unit_test/overmap_caravan_spawn/proc/discard_hull()
	if(!template)
		return
	template.discard_loaded_ship()
	exterior?.release_flight_space()
	exterior = null
	template = null
