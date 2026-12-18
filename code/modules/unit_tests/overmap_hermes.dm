/** Exercise the real mapped Hermes hull, its crew landmarks and carrier registration. */
/datum/unit_test/overmap_hermes_spawn
	/// Loaded map owned by this test until its yielding cleanup.
	var/datum/map_template/overmap/ship/template
	/// Full flight exterior adopted during native registration.
	var/area/space/overmap_flight/exterior
	/// Native port name counters restored after the temporary hull is discarded.
	var/list/original_mobile_ports
	/// Native stationary port counters, including the temporary flight berth.
	var/list/original_stationary_ports

/datum/unit_test/overmap_hermes_spawn/Run()
	original_mobile_ports = SSshuttle.assoc_mobile.Copy()
	original_stationary_ports = SSshuttle.assoc_stationary.Copy()
	var/list/original_names = SSovermap.replace_test_ship_names()
	try
		check_hull()
	catch(var/exception/failure)
		SSovermap.replace_test_ship_names(original_names)
		discard_hull()
		throw failure
	SSovermap.replace_test_ship_names(original_names)
	discard_hull()

/datum/unit_test/overmap_hermes_spawn/Destroy()
	SSshuttle.assoc_mobile = original_mobile_ports
	SSshuttle.assoc_stationary = original_stationary_ports
	original_mobile_ports = null
	original_stationary_ports = null
	return ..()

/// Verify carrier registration, usable job landmarks and the cryopod arrival on the actual map.
/datum/unit_test/overmap_hermes_spawn/proc/check_hull()
	var/datum/roundstart_away_mission/hermes/mission = locate() in roundstart_away_missions()
	TEST_ASSERT_NOTNULL(mission, "The Hermes must be available from the mission pool")
	TEST_ASSERT_EQUAL(length(mission.crew_jobs), 5, "The Hermes crew must have five roles")
	template = allocate(/datum/map_template/overmap/ship, mission.map_path, "Hermes test")
	var/obj/docking_port/mobile/overmap_ship/vessel = template.load_ship()
	TEST_ASSERT_NOTNULL(vessel, "The actual Hermes hull must load")
	TEST_ASSERT(vessel.freight_carrier, "The Hermes hull must be registered as a freight carrier")
	var/datum/overmap/sector/space/sector = allocate(/datum/overmap/sector/space)
	sector.id = "unit_test_hermes"
	sector.ready = TRUE
	TEST_ASSERT(SSovermap.register_ship(vessel, sector), "The native overmap must accept the Hermes hull")
	TEST_ASSERT_EQUAL(vessel.overmap_ship.get_freight_account()?.account_balance, 2000, "The trade ship starts with its capital")
	exterior = vessel.get_navigation().exterior
	var/datum/id_trim/engineer = SSid_access.trim_singletons_by_path[/datum/id_trim/hermes/engineer]
	var/datum/id_trim/loader = SSid_access.trim_singletons_by_path[/datum/id_trim/hermes/loader]
	var/area/engineering = locate(/area/shuttle/overmap_ship/hermes/engineering) in vessel.shuttle_areas
	TEST_ASSERT_NOTNULL(engineering?.apc, "The engine room must have an APC")
	TEST_ASSERT(engineering.apc.check_access_list(engineer.access), "The engineer must be able to manage the ship's APC")
	TEST_ASSERT(!engineering.apc.check_access_list(loader.access), "General crew access must not unlock the APC")
	TEST_ASSERT(length(mission.ship_names) > 1 && !("Гермес" in mission.ship_names), "The hull class must stay separate from round callsigns.")
	vessel.draw_away_ship_name(mission.ship_names)
	var/ship_name = vessel.overmap_ship.away_ship_name
	TEST_ASSERT(ship_name in mission.ship_names, "The ship must draw a callsign from the mission pool.")
	TEST_ASSERT_EQUAL(vessel.name, "Торговое судно «[ship_name]»", "The ship must display its round callsign.")
	TEST_ASSERT_EQUAL(engineering.name, "[ship_name]: машинное отделение", "Compartments must display the same callsign.")
	var/list/spawns = mission.find_crew_spawns(vessel)
	TEST_ASSERT_EQUAL(length(spawns), length(mission.crew_jobs), "Every Hermes role must have usable mapped spawn positions")
	for(var/job_type in mission.crew_jobs)
		var/datum/job/away_mission/job = SSjob.get_job_type(job_type)
		TEST_ASSERT_EQUAL(length(spawns[job_type]), job.spawn_positions, "The mapped spawn positions must fit [job.title]")
	TEST_ASSERT_NOTNULL(mission.find_latejoin_spawn(vessel), "The Hermes must provide a walkable cryopod arrival tile")
	var/checked_lockers = 0
	for(var/turf/tile as anything in vessel.return_turfs())
		for(var/obj/structure/closet/secure_closet/hermes/locker in tile)
			TEST_ASSERT(!findtext(locker.name, "Гермес"), "Hermes lockers must keep neutral names without the fixed ship name.")
			checked_lockers++
	TEST_ASSERT(checked_lockers >= 3, "The Hermes map must contain the mapped crew lockers.")
	var/obj/item/modular_computer/pda/crew/hermes/trader_pda = allocate(/obj/item/modular_computer/pda/crew/hermes, get_turf(vessel))
	var/datum/computer_file/program/trader_trade_monitor/trader_app = trader_pda.find_file_by_name("trader_monitor")
	TEST_ASSERT_NOTNULL(trader_app, "Hermes crew PDAs include the trader trade monitor.")
	TEST_ASSERT(istype(trader_pda.find_file_by_name("freight_manager"), /datum/computer_file/program/freight_manager), "Hermes crew PDAs retain the freight manager.")
	var/obj/item/modular_computer/pda/crew/hermes/command/captain_pda = allocate(/obj/item/modular_computer/pda/crew/hermes/command, get_turf(vessel))
	TEST_ASSERT(istype(captain_pda.find_file_by_name("trader_monitor"), /datum/computer_file/program/trader_trade_monitor), "Hermes command PDA includes the trader trade monitor.")
	TEST_ASSERT(istype(captain_pda.find_file_by_name("freight_manager"), /datum/computer_file/program/freight_manager), "Hermes command PDA retains the freight manager.")
	TEST_ASSERT(HAS_TRAIT(captain_pda, TRAIT_MODPC_TWO_ID_SLOTS), "Hermes command PDA retains the second ID slot.")
	var/obj/item/modular_computer/pda/crew/engineering/station_pda = allocate(/obj/item/modular_computer/pda/crew/engineering, get_turf(vessel))
	TEST_ASSERT_NULL(station_pda.find_file_by_name("trader_monitor"), "Ordinary station PDAs must not receive the trader app.")
	var/obj/item/modular_computer/pda/crew/mule/mule_pda = allocate(/obj/item/modular_computer/pda/crew/mule, get_turf(vessel))
	TEST_ASSERT_NULL(mule_pda.find_file_by_name("trader_monitor"), "Mule pirate PDAs must not receive the trader app.")
	var/obj/item/modular_computer/pda/crew/freight_command/generic_command_pda = allocate(/obj/item/modular_computer/pda/crew/freight_command, get_turf(vessel))
	TEST_ASSERT_NULL(generic_command_pda.find_file_by_name("trader_monitor"), "The shared away-command preset must not receive the trader app.")
	var/mob/living/carbon/human/consistent/crew = allocate(/mob/living/carbon/human/consistent, get_turf(vessel))
	crew.mind_initialize()
	crew.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/hermes/pilot))
	vessel.record_away_crew(crew.mind)
	TEST_ASSERT(trader_app.can_run(crew), "A registered Hermes crew member may run the trader monitor.")
	var/mob/living/carbon/human/consistent/outsider = allocate(/mob/living/carbon/human/consistent, get_turf(vessel))
	outsider.mind_initialize()
	outsider.mind.set_assigned_role(SSjob.get_job_type(/datum/job/cargo_technician))
	TEST_ASSERT(!trader_app.can_run(outsider), "Station staff without a Hermes seat cannot run the trader monitor.")
	crew.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(crew.put_in_active_hand(trader_pda), "The Hermes crew member must be able to hold the PDA.")
	trader_pda.enabled = TRUE
	trader_pda.active_program = trader_app
	var/list/trader_data = trader_app.ui_data(crew)
	TEST_ASSERT_EQUAL(trader_data["denied"], FALSE, "The Hermes crew member sees the sector report screen.")
	TEST_ASSERT(trader_data["can_refresh"], "The Hermes crew member can request the sector report.")
	TEST_ASSERT_NULL(trader_data["hubs"], "A fresh sector has no cached report before a request.")
	var/datum/tgui/trader_session = allocate(/datum/tgui, crew, trader_pda, "NtosSectorTradeMonitor")
	trader_session.status = UI_INTERACTIVE
	TEST_ASSERT(trader_app.ui_act("refresh", list(), trader_session), "The trader monitor refreshes the ship's sector report.")
	trader_data = trader_app.ui_data(crew)
	TEST_ASSERT(islist(trader_data["hubs"]), "The refreshed report is returned to the trader PDA.")
	TEST_ASSERT_EQUAL(trader_data["age_seconds"], 0, "The refreshed report is immediately current.")
	TEST_ASSERT_EQUAL(trader_data["refresh_seconds"], 300, "The shared sector report keeps its five-minute cooldown.")

/// Map cleanup yields, so finish it before the unit-test datum's synchronous Destroy.
/datum/unit_test/overmap_hermes_spawn/proc/discard_hull()
	if(!template)
		return
	template.discard_loaded_ship()
	exterior?.release_flight_space()
	exterior = null
	template = null
