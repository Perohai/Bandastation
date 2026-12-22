/// Away crew do not belong in the station manifest, even if a record already exists.
/datum/unit_test/overmap_away_manifest/Run()
	var/mob/living/carbon/human/crew = allocate(/mob/living/carbon/human/consistent)
	crew.mind_initialize()
	crew.real_name = "Away manifest test"

	var/datum/record/crew/stale_record = allocate(/datum/record/crew)
	stale_record.name = "Away record test"
	var/datum/record/crew/manual_record = allocate(/datum/record/crew)
	manual_record.name = "Station records test"

	for(var/datum/roundstart_away_mission/mission as anything in roundstart_away_missions())
		for(var/job_type in mission.crew_jobs)
			var/datum/job/job = SSjob.get_job_type(job_type)
			TEST_ASSERT_NOTNULL(job, "The crew job [job_type] must be registered.")
			crew.mind.set_assigned_role(job)
			GLOB.manifest.inject(crew, initial_join = TRUE)
			var/datum/record/crew/crew_record = find_record(crew.real_name)
			var/datum/record/locked/locked_record = find_record(crew.real_name, locked_only = TRUE)
			allocated += crew_record
			allocated += locked_record
			TEST_ASSERT(isnull(crew_record) && isnull(locked_record), "Joining as [job.title] created a station record.")

		var/datum/job/commander = SSjob.get_job_type(mission.commander_job)
		stale_record.trim = commander.title
		stale_record.initial_rank = commander.title
		var/list/manifest = GLOB.manifest.get_manifest()
		var/list/unassigned = manifest[DEPARTMENT_UNASSIGNED]
		var/found_manual_record = FALSE
		for(var/list/entry as anything in unassigned)
			TEST_ASSERT_NOTEQUAL(entry["name"], stale_record.name, "[mission.name] appeared as unassigned station crew.")
			if(entry["name"] == manual_record.name)
				found_manual_record = TRUE
		TEST_ASSERT(found_manual_record, "The manifest lost an unassigned station record.")

/// Orbit groups crew by their mission even when they are away from their vessel or disconnected.
/datum/unit_test/overmap_away_orbit/Run()
	var/mob/dead/observer/observer = allocate(/mob/dead/observer)
	var/list/mission_crew = list()
	for(var/datum/roundstart_away_mission/mission as anything in roundstart_away_missions())
		var/mob/living/carbon/human/crew = allocate(/mob/living/carbon/human/consistent)
		crew.mind_initialize()
		crew.mind.set_assigned_role(SSjob.get_job_type(mission.commander_job))
		crew.player_logged = mission.type != /datum/roundstart_away_mission/mule
		mission_crew[mission.name] = REF(crew)

	var/list/orbit_data = GLOB.orbit_menu.ui_static_data(observer)
	var/list/away_crews = orbit_data["away_crews"]
	TEST_ASSERT_NOTNULL(away_crews, "Orbit did not return away crew categories.")
	for(var/mission_name in mission_crew)
		var/list/crew = away_crews[mission_name]
		TEST_ASSERT_EQUAL(length(crew), 1, "Orbit did not group the crew of [mission_name] separately.")
		var/list/member = crew[1]
		TEST_ASSERT_EQUAL(member["ref"], mission_crew[mission_name], "Orbit returned the wrong member for [mission_name].")
		TEST_ASSERT(member["mind_job"], "Orbit lost the crew member's role for display and search.")

	var/list/away_refs = assoc_to_values(mission_crew)
	for(var/list/member as anything in orbit_data["alive"])
		TEST_ASSERT(!(member["ref"] in away_refs), "Away crew also appeared in the station's Alive group.")

/// Confirm only the latest quote and pay the active crew once, regardless of who closes the booking.
/datum/unit_test/overmap_comet_fares/Run()
	var/datum/roundstart_away_mission/comet/taxi = allocate(/datum/roundstart_away_mission/comet)
	var/mob/living/carbon/human/customer = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/driver = allocate(/mob/living/carbon/human/consistent)
	customer.mind_initialize()
	driver.mind_initialize()
	var/mob/living/carbon/human/engineer = allocate(/mob/living/carbon/human/consistent)
	engineer.mind_initialize()
	var/datum/bank_account/payer = allocate(/datum/bank_account, "Passenger", SSjob.get_job_type(/datum/job/assistant))
	var/datum/bank_account/driver_account = allocate(/datum/bank_account, "Driver", SSjob.get_job_type(/datum/job/away_mission/comet/driver))
	var/datum/bank_account/engineer_account = allocate(/datum/bank_account, "Engineer", SSjob.get_job_type(/datum/job/away_mission/comet/engineer))
	customer.account_id = payer.account_id
	engineer.account_id = engineer_account.account_id
	driver.account_id = driver_account.account_id
	payer.account_balance = 100
	var/list/crew = list(driver.mind, engineer.mind)
	var/list/route = list("pickup" = "A", "destination" = "B")
	TEST_ASSERT(taxi.request_ride(customer.mind, "Passenger", route, crew), "Could not request a ride.")
	var/datum/comet_order/order = taxi.orders[customer.mind]
	var/list/ride = list("id" = order.display["id"])
	var/list/offer = ride.Copy()
	offer["fare"] = 60
	TEST_ASSERT(taxi.update_ride(driver.mind, "quote", offer, crew), "The driver could not quote a fare.")
	ride["quote_id"] = order.display["quote_id"]
	TEST_ASSERT(!taxi.update_ride(engineer.mind, "confirm", ride, crew, payer), "The crew accepted its own offer.")
	TEST_ASSERT(!taxi.update_ride(driver.mind, "complete", ride, crew), "A fare was collected without consent.")
	TEST_ASSERT(taxi.update_ride(customer.mind, "decline", ride, crew), "The customer could not request a new price.")
	offer["fare"] = 40
	TEST_ASSERT(taxi.update_ride(driver.mind, "quote", offer, crew), "Re-quoting failed.")
	TEST_ASSERT(!taxi.update_ride(customer.mind, "confirm", ride, crew, payer), "A stale response accepted a different price.")
	TEST_ASSERT_EQUAL(payer.account_balance, 100, "An unconfirmed quote locked money.")
	ride["quote_id"] = order.display["quote_id"]
	TEST_ASSERT(taxi.update_ride(customer.mind, "confirm", ride, crew, payer), "Confirmation failed.")
	TEST_ASSERT(!taxi.update_ride(customer.mind, "confirm", ride, crew, payer), "A repeated click reserved the fare twice.")
	TEST_ASSERT_EQUAL(payer.account_balance, 60, "The wrong fare was held.")
	TEST_ASSERT_EQUAL(payer.account_balance + payer.reserved_credits, 100, "A hold changed total funds.")
	TEST_ASSERT_EQUAL(length(payer.transaction_history), 0, "A hold was logged as a completed payment.")
	TEST_ASSERT(!payer.adjust_money(-61), "Another transaction spent reserved credits.")
	engineer.account_id = null
	TEST_ASSERT(!taxi.update_ride(driver.mind, "complete", ride, crew), "A missing account redirected a share.")
	TEST_ASSERT_EQUAL(payer.reserved_credits, 40, "A failed payment lost its hold.")
	TEST_ASSERT_EQUAL(driver_account.account_balance, 0, "A failed payment partially credited the driver.")
	engineer.account_id = engineer_account.account_id
	TEST_ASSERT(taxi.update_ride(engineer.mind, "complete", ride, crew), "A second operator could not finish the ride.")
	TEST_ASSERT(!taxi.update_ride(driver.mind, "complete", ride, crew), "The same ride was settled twice.")
	TEST_ASSERT_EQUAL(payer.account_balance, 60, "Wrong debit.")
	TEST_ASSERT_EQUAL(driver_account.account_balance, 20, "The driver did not get half the fare.")
	TEST_ASSERT_EQUAL(engineer_account.account_balance, 20, "The engineer did not get half the fare.")
	TEST_ASSERT_EQUAL(length(payer.transaction_history), 1, "The passenger should see one debit.")
	TEST_ASSERT_EQUAL(payer.reserved_credits, 0, "A completed trip left a hold behind.")

	payer.account_debt = 100
	TEST_ASSERT(taxi.request_ride(customer.mind, "Passenger", route, crew), "The previous trip did not close.")
	order = taxi.orders[customer.mind]
	offer["id"] = order.display["id"]
	TEST_ASSERT(taxi.update_ride(driver.mind, "quote", offer, crew), "The next fare was rejected.")
	offer["quote_id"] = order.display["quote_id"]
	TEST_ASSERT(taxi.update_ride(customer.mind, "confirm", offer, crew, payer), "The next reservation failed.")
	TEST_ASSERT(taxi.update_ride(customer.mind, "cancel", offer, crew), "The customer could not cancel.")
	TEST_ASSERT_EQUAL(payer.account_balance, 60, "Cancellation did not release all held funds.")
	TEST_ASSERT_EQUAL(payer.account_debt, 100, "Cancelling a trip must not count as income.")
	TEST_ASSERT_EQUAL(length(payer.transaction_history), 1, "Cancellation created a phantom transaction.")
	TEST_ASSERT_EQUAL(driver_account.account_balance, 20, "A cancelled fare reached the driver.")
	TEST_ASSERT_EQUAL(engineer_account.account_balance, 20, "A cancelled fare reached the engineer.")

	// An odd fare should not give the quoting operator a rounding advantage.
	TEST_ASSERT(taxi.request_ride(customer.mind, "Passenger", route, crew), "Could not request the odd fare.")
	order = taxi.orders[customer.mind]
	offer = list("id" = order.display["id"], "fare" = 35)
	TEST_ASSERT(taxi.update_ride(engineer.mind, "quote", offer, crew), "The engineer could not quote a fare.")
	offer["quote_id"] = order.display["quote_id"]
	TEST_ASSERT(taxi.update_ride(customer.mind, "confirm", offer, crew, payer), "The odd fare was rejected.")
	TEST_ASSERT(taxi.update_ride(driver.mind, "complete", offer, crew), "The odd fare could not be paid.")
	TEST_ASSERT_EQUAL(driver_account.account_balance, 37.5, "The driver's share was rounded.")
	TEST_ASSERT_EQUAL(engineer_account.account_balance, 37.5, "The engineer's share was rounded.")

	TEST_ASSERT(taxi.request_ride(customer.mind, "Passenger", route, crew), "Could not request the last ride.")
	order = taxi.orders[customer.mind]
	offer = list("id" = order.display["id"], "fare" = 25)
	TEST_ASSERT(taxi.update_ride(driver.mind, "quote", offer, crew), "The last quote failed.")
	offer["quote_id"] = order.display["quote_id"]
	TEST_ASSERT(taxi.update_ride(customer.mind, "confirm", offer, crew, payer), "The last confirmation failed.")
	crew -= driver.mind
	TEST_ASSERT(taxi.update_ride(engineer.mind, "complete", offer, crew), "A solo engineer could not finish the trip.")
	TEST_ASSERT_EQUAL(driver_account.account_balance, 37.5, "A departed operator received a payment.")
	TEST_ASSERT_EQUAL(engineer_account.account_balance, 62.5, "A solo operator should get the entire fare.")
	TEST_ASSERT_EQUAL(payer.account_balance, 0, "The fares do not match the total charged.")

/// Exercise the resident taxi on both Cyberiad overmaps without moving it or spending its charge.
/datum/unit_test/overmap_comet_ship/Run()
	var/station_id = SSmapping.current_map?.overmap?["station_id"]
	if(station_id != "cyberiad")
		return
	var/datum/roundstart_away_mission/comet/taxi = locate() in roundstart_away_missions()
	var/list/ships = taxi?.get_loaded_ships()
	TEST_ASSERT(length(ships), "The starting fleet must include the Comet taxi.")
	var/obj/docking_port/mobile/overmap_ship/ship = ships[1]
	var/datum/overmap/navigation/space/navigation = ship.get_navigation()
	var/obj/machinery/computer/overmap_navigation/helm = locate() in ship.overmap_consoles
	TEST_ASSERT(helm?.vessel == ship && helm.is_operational, "The taxi needs a powered helm linked to its hull.")
	TEST_ASSERT_EQUAL(length(ship.engine_list), 2, "The taxi needs two independently registered twin-nozzle drives.")
	TEST_ASSERT_EQUAL(ship.initial_engine_power, 4, "The two drives must retain the original nominal thrust.")
	TEST_ASSERT_EQUAL(ship.delivered_engine_power(), 4, "The taxi must have full thrust without engineering intervention.")
	TEST_ASSERT(navigation.can_steer_route(navigation.thruster_authority(0.2, 1)), "The taxi needs working lateral thrust, steering and braking.")

	TEST_ASSERT_EQUAL(ship.ship_class, /obj/docking_port/stationary/overmap_berth/standard_s::accepted_ship_class, "The taxi must register as an S-class ship.")
	TEST_ASSERT(min(ship.width, ship.height) <= /obj/docking_port/stationary/overmap_berth/standard_s::width \
		&& max(ship.width, ship.height) <= /obj/docking_port/stationary/overmap_berth/standard_s::height, "The loaded [ship.width]x[ship.height] taxi must fit a standard S berth.")
	var/datum/overmap/site/space/station = navigation.sector.sites[station_id]
	var/obj/docking_port/stationary/overmap_berth/standard/bay = station?.berth
	TEST_ASSERT(istype(bay) && bay.dock_class == "M" && bay.accepts(ship), "The taxi must fit Cyberiad's M berth.")
	ship.initialize_docking_layers()
	var/has_hatch = FALSE
	var/obj/machinery/door/airlock/external/surface_exit
	var/obj/machinery/computer/overmap_bluespace/jump_terminal
	var/obj/machinery/power/smes/ship/storage
	var/obj/machinery/power/port_gen/pacman/ship/generator
	var/list/occupied_panels = list()
	var/seats = 0
	for(var/turf/tile as anything in ship.return_turfs())
		if(!ship.shuttle_areas[get_area(tile)])
			continue
		// Different rooms can still attach equipment to the same wall tile.
		for(var/obj/fixture in tile)
			var/datum/component/atom_mounted/mount = fixture.GetComponent(/datum/component/atom_mounted)
			if(!mount)
				continue
			var/turf/panel = get_turf(mount.hanging_support_atom)
			TEST_ASSERT_NULL(occupied_panels[panel], "[fixture] and [occupied_panels[panel]] share the wall panel at [COORD(panel)].")
			occupied_panels[panel] = fixture
		if(istype(get_area(tile), /area/shuttle/overmap_ship/comet/saloon) && (locate(/obj/structure/chair) in tile))
			seats++
		for(var/obj/machinery/door/airlock/overmap_docking/ship/hatch in tile)
			TEST_ASSERT_NULL(bay.hatch_problem(ship, hatch), "The taxi hatch at [COORD(tile)] must have a clear passage.")
			has_hatch = TRUE
		surface_exit ||= locate(/obj/machinery/door/airlock/external) in tile
		jump_terminal ||= locate(/obj/machinery/computer/overmap_bluespace) in tile
		storage ||= locate(/obj/machinery/power/smes/ship) in tile
		generator ||= locate(/obj/machinery/power/port_gen/pacman/ship) in tile
	TEST_ASSERT(seats >= 6, "The passenger compartment needs at least six separate seats.")
	TEST_ASSERT(has_hatch && surface_exit?.hasPower(), "The taxi needs a docking hatch and a powered exit for surface landings.")
	TEST_ASSERT(jump_terminal?.navigation() == navigation && navigation.jump_drive(), "The jump terminal and charged drive must belong to this taxi.")
	TEST_ASSERT(storage?.terminal?.powernet && storage.powernet && storage.output_attempt && storage.ui_data()["charge"] > 0, "The taxi needs a charged, connected SMES.")
	TEST_ASSERT_NOTEQUAL(storage.terminal.powernet, storage.powernet, "The input and output grids must not bypass the SMES.")
	TEST_ASSERT(generator?.powernet == storage.terminal.powernet && generator.active && generator.HasFuel(), "A running, fueled generator must feed the SMES input.")
	for(var/area/compartment as anything in ship.shuttle_areas)
		if(!compartment.requires_power)
			continue
		TEST_ASSERT(compartment.apc?.terminal?.powernet == storage.powernet && compartment.powered(AREA_USAGE_EQUIP), "The APC in [compartment.type] must supply equipment from the SMES output.")
