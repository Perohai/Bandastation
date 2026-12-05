/// Both pirate pools use one distant, boardable Mule on Cyberiad Overmap.
/datum/unit_test/overmap_mule/Run()
	if(SSmapping.current_map?.overmap?["station_id"] != "cyberiad")
		return
	var/list/templates = list()
	var/list/original_names = SSovermap.replace_test_ship_names()
	try
		check_mule_launch(templates)
	catch(var/exception/failure)
		SSovermap.rollback_ship_templates(templates)
		SSovermap.replace_test_ship_names(original_names)
		throw failure
	SSovermap.rollback_ship_templates(templates)
	SSovermap.replace_test_ship_names(original_names)

/// Exercise the actual midround admission callback on the production hull.
/datum/unit_test/overmap_mule/proc/check_mule_launch(list/templates)
	var/datum/dynamic_ruleset/midround/pirates/light = allocate(/datum/dynamic_ruleset/midround/pirates)
	var/datum/dynamic_ruleset/midround/pirates/heavy/heavy = allocate(/datum/dynamic_ruleset/midround/pirates/heavy)
	var/datum/roundstart_away_mission/mule/mission = light.overmap_mission
	TEST_ASSERT_NOTNULL(mission, "The light pirate ruleset must replace its classic shuttle with the Mule.")
	TEST_ASSERT_EQUAL(heavy.overmap_mission, mission, "The heavy pirate ruleset must share the same mission.")
	TEST_ASSERT_EQUAL(light.get_weight(15), 3, "The light event must remain available at its original threshold.")
	TEST_ASSERT_EQUAL(heavy.get_weight(25), 3, "The heavy event must remain available at its original threshold.")
	TEST_ASSERT(!mission.allow_latejoin_launch, "Latejoin must not create another pirate ship.")

	var/datum/callback/validate_hull = CALLBACK(mission, TYPE_PROC_REF(/datum/roundstart_away_mission/mule, validate_midround_hull))
	var/obj/docking_port/mobile/overmap_ship/vessel = SSovermap.load_ship_template(mission.map_path, validate_hull, templates, new_instance = TRUE)
	TEST_ASSERT_NOTNULL(vessel, "The actual Mule must publish with a walkable latejoin arrival.")
	TEST_ASSERT(!light.can_be_selected() && !heavy.can_be_selected(), "An existing Mule must prevent either pirate event from loading a duplicate.")

	var/datum/overmap/motion/motion = vessel.get_navigation().motion
	var/distance_squared = motion.sector_x ** 2 + motion.sector_y ** 2
	TEST_ASSERT(distance_squared >= 2000 ** 2 && distance_squared < 2300 ** 2, "The Mule must start between the inner system and the jump points.")
	var/list/spawns = mission.find_crew_spawns(vessel)
	for(var/job_type in mission.crew_jobs)
		var/datum/job/away_mission/mule/job = SSjob.get_job_type(job_type)
		TEST_ASSERT_EQUAL(length(spawns[job_type]), job.spawn_positions, "Each available [job.title] seat needs its own ghost spawn.")
		TEST_ASSERT_EQUAL(mission.find_boardable_ship(job, mission.get_loaded_ships(), REF(vessel)), vessel, "A vacant [job.title] seat must be boardable on the published hull.")
