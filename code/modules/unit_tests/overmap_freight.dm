/// Passenger creation must reject vacuum, oxygen deficiency and hazardous air.
/datum/unit_test/freight_passenger_spawn_air/Run()
	var/datum/gas_mixture/air = allocate(/datum/gas_mixture)
	air.temperature = 293
	TEST_ASSERT(!overmap_freight_passenger_air_safe(air), "Vacuum is not a safe passenger spawn.")
	air.moles[/datum/gas/oxygen] = 22
	air.moles[/datum/gas/nitrogen] = 82
	TEST_ASSERT(overmap_freight_passenger_air_safe(air), "Normal air is safe for a passenger.")
	air.moles[/datum/gas/plasma] = 5
	TEST_ASSERT(!overmap_freight_passenger_air_safe(air), "Toxic gas is not safe.")
	air.moles[/datum/gas/plasma] = 0
	air.moles[/datum/gas/oxygen] = 5
	air.moles[/datum/gas/nitrogen] = 99
	TEST_ASSERT(!overmap_freight_passenger_air_safe(air), "Normal total pressure cannot hide oxygen deficiency.")

/// Every sender's full rotation includes a local entertainer and a traveller with a stocked bar.
/datum/unit_test/overmap_docking/freight_passenger_luggage/Run()
	var/list/props = list()
	for(var/corporation in overmap_freight_catalog())
		var/list/remaining = list()
		var/list/seen = list()
		var/list/clown
		var/list/drinker
		do
			var/list/profile = freight_passenger_profile(corporation, remaining_titles = remaining)
			TEST_ASSERT(!(profile["title"] in seen), "Duplicate passenger during the [corporation] rotation.")
			seen += profile["title"]
			switch(freight_passenger_outfit(corporation, profile))
				if(/datum/outfit/freight_passenger/clown)
					clown = profile
				if(/datum/outfit/freight_passenger/drinker)
					drinker = profile
		while(length(remaining))
		TEST_ASSERT(clown && drinker && ispath(clown["prop"], /obj/item), "Missing special passenger for [corporation].")
		TEST_ASSERT(!(clown["prop"] in props), "Each clown should have a distinct prop.")
		props += clown["prop"]
	var/list/offer = freight_passenger_profile("Nanotrasen", "Пассажир-алкоголик")
	offer["shipment"] = offer["title"]
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	passenger.equipOutfit(freight_passenger_outfit("Nanotrasen", offer))
	passenger.mind_initialize()
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	trip.brief_passenger(passenger, offer, FALSE)
	TEST_ASSERT(istype(passenger.has_status_effect(/datum/status_effect/inebriated), /datum/status_effect/inebriated/tipsy), "The drinker should start slightly tipsy.")
	TEST_ASSERT(/datum/addiction/alcohol in passenger.mind.active_addictions, "The drinker should start with alcohol addiction.")
	var/bottles = 0
	for(var/obj/item/reagent_containers/cup/glass/bottle/bottle in passenger.back)
		bottles++
	TEST_ASSERT_EQUAL(bottles, 6, "The traveller should have six bottles in their backpack.")
	var/empty_glasses = 0
	for(var/obj/item/reagent_containers/cup/glass/drinkingglass/glass_item in passenger.back)
		if(!glass_item.reagents.total_volume)
			empty_glasses++
	TEST_ASSERT_EQUAL(empty_glasses, 2, "The drinker should have two empty glasses.")
	TEST_ASSERT(locate(/obj/item/food/peanuts) in passenger.back, "The drinker should have a snack.")
	TEST_ASSERT(istype(passenger.wear_id, /obj/item/card/id/advanced/freight_passenger), "Special passengers still need a cabin pass.")

/// A mark must be real, on board, unique and still present until the objective is met.
/datum/unit_test/overmap_docking/freight_vandalism/Run()
	var/turf/origin = get_turf(ship)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	passenger.mind_initialize()
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	var/datum/antagonist/freight_agent/agent = allocate(__IMPLIED_TYPE__)
	agent.owner = passenger.mind
	agent.operation = "vandalism"
	agent.mission = new /datum/objective
	trip.passenger_agent = WEAKREF(agent)
	var/obj/item/storage/backpack/bag = allocate(__IMPLIED_TYPE__, passenger)
	agent.pack_luggage(bag)
	var/obj/item/reagent_containers/spray/freight_paint/sprayer = locate() in bag
	TEST_ASSERT_NOTNULL(sprayer, "The agent needs paint.")
	sprayer.forceMove(origin)
	sprayer.spray(origin, passenger)
	sprayer.spray(origin, passenger)
	TEST_ASSERT_EQUAL(length(agent.vandalism), 1, "Painting one tile twice must not advance the objective.")
	var/obj/effect/decal/cleanable/crayon/mark = locate() in origin
	qdel(mark)
	trip.record_passenger_mess(passenger, null, show_progress = TRUE)
	TEST_ASSERT(!length(agent.vandalism) && !agent.mission.completed, "Cleaning the floor removes progress.")
	var/obj/item/grenade/freight_litter/grenade = locate() in bag
	TEST_ASSERT_NOTNULL(grenade, "The agent needs a litter grenade.")
	grenade.forceMove(origin)
	grenade.arm_grenade(passenger)
	grenade.detonate()
	TEST_ASSERT(QDELETED(grenade) && length(agent.vandalism) > 1, "A grenade scatters real, removable litter across several tiles.")
	for(var/datum/weakref/mark_ref as anything in agent.vandalism)
		qdel(mark_ref.resolve())

/// Regression coverage for freight payload identity, seals and multi-tile occupancy.
/datum/unit_test/overmap_freight/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/east = get_step(origin, EAST)
	var/turf/far_east = get_step(east, EAST)
	TEST_ASSERT_NOTNULL(far_east, "Freight test requires three contiguous cells.")
	var/obj/item/modular_computer/pda/crew/generic_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(!generic_pda.find_file_by_name("freight_manager"), "Generic crew PDAs keep the stock app set.")
	TEST_ASSERT(!HAS_TRAIT(generic_pda, TRAIT_MODPC_TWO_ID_SLOTS), "Generic crew PDAs do not gain a second ID slot.")
	var/obj/item/modular_computer/pda/crew/engineering/engineering_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(!engineering_pda.find_file_by_name("freight_manager"), "Unrelated station PDAs keep the stock app set.")
	var/obj/item/modular_computer/pda/crew/security/security_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(!security_pda.find_file_by_name("freight_manager"), "Security PDAs are not changed by freight presets.")
	var/obj/item/modular_computer/pda/crew/heads/hos/hos_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(!hos_pda.find_file_by_name("freight_manager"), "Head PDAs outside ship command are not changed by freight presets.")
	var/obj/item/modular_computer/pda/crew/patrol/patrol_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(!patrol_pda.find_file_by_name("freight_manager"), "Patrol PDAs are not freight carrier presets.")
	TEST_ASSERT(!HAS_TRAIT(patrol_pda, TRAIT_MODPC_TWO_ID_SLOTS), "Patrol PDAs are not carrier command PDAs.")
	var/obj/item/modular_computer/pda/crew/freight_command/command_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(istype(command_pda.find_file_by_name("freight_manager"), /datum/computer_file/program/freight_manager), "Away command PDAs include the ship logistics app.")
	TEST_ASSERT(HAS_TRAIT(command_pda, TRAIT_MODPC_TWO_ID_SLOTS), "Command PDAs grant the second ID slot for access management.")
	var/obj/item/modular_computer/pda/crew/mule/freight_command/mule_command_pda = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(istype(mule_command_pda.find_file_by_name("freight_manager"), /datum/computer_file/program/freight_manager), "Mule command PDAs include the ship logistics app.")
	TEST_ASSERT(HAS_TRAIT(mule_command_pda, TRAIT_MODPC_TWO_ID_SLOTS), "Mule command PDAs grant the second ID slot for access management.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("crate"), 350, "Standard freight reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("heavy"), 840, "Heavy freight reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("passenger"), 560, "Passenger reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("invalid"), 0, "Unknown contract kinds must not grant money.")
	var/list/action_states = icon_states('modular_bandastation/overmap/icons/freight_actions.dmi')
	for(var/action_state in list("contracts", "deliver", "reputation", "ticket", "covert"))
		TEST_ASSERT(action_state in action_states, "Freight action icon state [action_state] must exist.")
	TEST_ASSERT_EQUAL(overmap_freight_contract_duration("passenger", FALSE), 40 MINUTES, "Standard passenger contracts must allow forty minutes.")
	TEST_ASSERT_EQUAL(overmap_freight_contract_duration("passenger", TRUE), 20 MINUTES, "Express passenger contracts must allow twenty minutes.")
	TEST_ASSERT_EQUAL(overmap_freight_contract_duration("crate", FALSE), 20 MINUTES, "Standard cargo deadlines remain unchanged.")
	TEST_ASSERT_EQUAL(overmap_freight_contract_duration("crate", TRUE), 10 MINUTES, "Express cargo deadlines remain unchanged.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(1), "major", "The first two percent of rolls are major events.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(20), "major", "The major-event threshold is inclusive.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(21), "minor", "Minor events begin immediately after the major tier.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(220), "minor", "The minor-event tier occupies twenty percent of rolls.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(221), "bonus", "Positive telemetry is outside the bad-event chance.")
	TEST_ASSERT_EQUAL(overmap_freight_incident_tier(235), "bonus", "The telemetry bonus remains rare.")
	TEST_ASSERT(isnull(overmap_freight_incident_tier(236)), "Most departures must have no cargo event.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(0), 5, "Unrated passenger standing.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(1), -15, "One star loses fifteen standing.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(2), -5, "Two stars lose five standing.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(3), 5, "Three stars earn five standing.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(4), 10, "Four stars earn ten standing.")
	TEST_ASSERT_EQUAL(overmap_freight_passenger_reputation(5), 15, "Five stars earn fifteen standing.")
	var/list/high_risk = overmap_freight_passenger_risk(0)
	var/list/low_risk = overmap_freight_passenger_risk(100)
	TEST_ASSERT(high_risk[1] > low_risk[1] && high_risk[2] > low_risk[2], "Poor passenger standing increases both criminal risks.")
	TEST_ASSERT_EQUAL(high_risk[2], 5, "Violent criminals remain rare at zero reputation.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(100), 5, "Excellent standing unlocks five offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(80), 5, "The highest offer tier begins at 80.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(60), 4, "Good standing unlocks four offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(50), 3, "Neutral standing unlocks three offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(20), 2, "Poor standing retains two offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(0), 1, "Even hostile standing retains one basic offer.")
	TEST_ASSERT(overmap_freight_is_corporation("Nanotrasen"), "Mapped corporations have independent reputation.")
	TEST_ASSERT(!overmap_freight_is_corporation("All American Diner"), "Non-corporate destinations do not get a corporate standing.")
	TEST_ASSERT(overmap_freight_has_cold_chain("Зелёная Экспансия"), "Green Expansion must support cold-chain incidents.")
	var/list/green_passenger_profile = freight_passenger_profile("Зелёная Экспансия", "Врач колонии")
	TEST_ASSERT_NOTNULL(green_passenger_profile, "The colony doctor profile exists.")
	TEST_ASSERT_EQUAL(green_passenger_profile["specialty"], "cold", "The colony doctor profile must match the cold-chain incident pool.")
	var/list/random_profile = freight_passenger_profile("Зелёная Экспансия")
	TEST_ASSERT(random_profile["title"] && random_profile["specialty"] && random_profile["brief"], "Random profiles expose the public title, specialty and brief fields.")
	var/obj/structure/closet/crate/freight_contract/crate = allocate(/obj/structure/closet/crate/freight_contract, origin)
	TEST_ASSERT(isnull(crate.material_drop) && !crate.material_drop_amount, "A contract crate must not yield free materials when deconstructed.")
	TEST_ASSERT(freight_payload_at(crate, origin), "The exact crate is selectable at its location.")
	TEST_ASSERT(!freight_payload_at(crate, east), "An adjacent tile cannot deliver this crate.")
	TEST_ASSERT(!overmap_freight_clear_tile(origin), "An occupied tile must reject new freight.")
	var/datum/export_report/crate_export_report = export_single_item(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += crate_export_report
	TEST_ASSERT(!QDELETED(crate), "A freight contract crate must survive direct export with delete_unsold enabled.")
	crate.after_open(null, TRUE)
	TEST_ASSERT(crate.seal_broken, "Opening a crate permanently breaks its seal.")
	qdel(crate)
	var/obj/structure/shipping_container/freight_contract/container = allocate(/obj/structure/shipping_container/freight_contract, origin)
	TEST_ASSERT_EQUAL(container.bound_width, 96, "Container must occupy three tiles horizontally.")
	TEST_ASSERT_EQUAL(container.bound_height, 32, "Container must occupy one tile vertically.")
	TEST_ASSERT(freight_payload_at(container, origin), "The container anchor must be selectable.")
	TEST_ASSERT(freight_payload_at(container, east), "The middle cell must select the same container.")
	TEST_ASSERT(freight_payload_at(container, far_east), "The final cell must select the same container.")
	TEST_ASSERT(!overmap_freight_clear_tile(far_east), "A container must reserve all three cells.")
	var/datum/export_report/container_export_report = export_single_item(container, dry_run = FALSE, delete_unsold = TRUE)
	allocated += container_export_report
	TEST_ASSERT(!QDELETED(container), "A freight shipping container must survive direct export with delete_unsold enabled.")
	qdel(container)

/// A sender can replace the loot before takeoff, but neither the destination nor passengers can.
/datum/unit_test/overmap_docking/freight_sender_trap/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	entity.freight_reputation["Nanotrasen"] = 0
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "A distrusted carrier can still accept a recovery run.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The shipment must commit before sabotage is rolled.")
	entity.release_freight_offer(offer["id"], TRUE, token)
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT(crate.sender_trap in list("leak", "smoke"), "A sender at zero standing always replaces the merchandise.")
	TEST_ASSERT(!contract.incident_deadline && contract.incident_roll_pending, "No alarm runs at the berth.")
	entity.freight_reputation["Nanotrasen"] = 50
	TEST_ASSERT(contract.roll_cargo_incident(), "Improving standing cannot reroll an issued shipment.")
	TEST_ASSERT_EQUAL(contract.incident, crate.sender_trap, "The hidden fault replaces the normal event.")
	crate.bust_open()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Breach still fails the contract.")
	TEST_ASSERT(locate(/obj/effect/decal/cleanable/confetti) in origin, "The false bottom must open on a breach.")
	crate.bust_open()
	var/list/sender = overmap_freight_sender("Nanotrasen")
	for(var/item_type in sender["merchandise"])
		TEST_ASSERT(!(locate(item_type) in origin), "A rigged crate must not dispense merchandise.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Only the first breach costs standing.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 50, "The destination is unaffected.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50, "Passenger reviews are independent.")
	qdel(crate)

/// Use the actual navigation and native shuttle fixtures rather than a fake freight model.
/datum/unit_test/overmap_docking/freight_audit_loop/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	var/timer_id = contract.audit_timer
	contract.deadline = world.time + (4 MINUTES)
	var/timeout = world.time + (10 SECONDS)
	UNTIL(contract.deadline_warning_sent || world.time >= timeout)
	TEST_ASSERT(contract.deadline_warning_sent, "The audit must issue the deadline warning without an open UI.")
	TEST_ASSERT_EQUAL(contract.audit_timer, timer_id, "The audit must reuse its timer.")
	crate.seal_broken = TRUE
	timeout = world.time + (10 SECONDS)
	UNTIL(contract.status == "failed" || world.time >= timeout)
	TEST_ASSERT_EQUAL(contract.status, "failed", "A later audit must still detect a broken seal.")
	TEST_ASSERT(!contract.audit_timer && isnull(timeleft(timer_id)), "Failure inside the callback must remove the repeating timer.")

/datum/unit_test/overmap_docking/freight_lifecycle/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT_EQUAL(contract.deadline - world.time, 20 MINUTES, "Ordinary contracts have twenty minutes.")
	TEST_ASSERT(contract.check_validity(), "The initial contract must be on its own hull.")
	crate.after_open(null, TRUE)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Opening must fail without a console.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "One broken seal costs fifteen standing.")
	TEST_ASSERT(!contract.fail("Duplicate failure"), "A failure cannot be applied twice.")
	TEST_ASSERT(!contract.complete(), "A failed contract cannot pay out.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Repeated callbacks cannot reduce standing twice.")
	TEST_ASSERT(!contract.deadline_timer && !contract.audit_timer && contract.history_timer, "Only history cleanup survives a terminal state.")
	qdel(crate)

	var/obj/structure/closet/crate/freight_contract/lost = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/lost_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, lost)
	lost.forceMove(get_turf(bay))
	TEST_ASSERT_EQUAL(lost_contract.status, "failed", "Direct removal must fail immediately even without a console.")
	qdel(lost)
	var/obj/structure/closet/crate/freight_contract/destroyed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/destroyed_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, destroyed)
	qdel(destroyed)
	TEST_ASSERT_EQUAL(destroyed_contract.status, "failed", "QDELETING must fail the contract.")
	var/obj/structure/closet/crate/freight_contract/late = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/late_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, late)
	deltimer(late_contract.deadline_timer)
	late_contract.deadline_timer = addtimer(CALLBACK(late_contract, TYPE_PROC_REF(/datum/overmap_freight_contract, expire)), 1, TIMER_STOPPABLE)
	var/wait_deadline = world.time + (10 SECONDS)
	UNTIL(late_contract.status == "failed" || world.time >= wait_deadline)
	TEST_ASSERT_EQUAL(late_contract.status, "failed", "The actual deadline callback runs without any UI polling.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 35, "Standing belongs to the issuing corporation.")
	qdel(late)

/// Passenger treatment and real death/movement events must not depend on a cargo console.
/datum/unit_test/overmap_docking/freight_passenger/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/machinery/sleeper/medical = allocate(__IMPLIED_TYPE__, origin)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(medical)
	TEST_ASSERT(contract.check_validity(), "A passenger inside onboard medical machinery remains valid.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Treatment is not a material-cargo seal violation.")
	var/datum/export_report/report = export_single_item(passenger, dry_run = FALSE, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += report
	TEST_ASSERT(!QDELETED(passenger) && !length(report.total_value), "Generated passengers cannot be sold or deleted as unsold export.")
	passenger.death()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Death must fail immediately inside medical machinery.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 25, "Passenger death costs twenty-five standing.")
	TEST_ASSERT(!contract.fail("Repeated failure"), "Passenger failure cannot apply twice.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 25, "Repeated failure does not change standing.")
	var/mob/living/carbon/human/consistent/reviewer = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/reviewed = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 1200, reviewer, FALSE, TRUE)
	TEST_ASSERT_EQUAL(reviewed.deadline - world.time, 20 MINUTES, "Express passenger contracts have twenty minutes.")
	TEST_ASSERT(!reviewer.client, "The fixture represents a disconnected passenger.")
	TEST_ASSERT(reviewed.manual_passenger_handoff_ready(), "A conscious disconnected passenger remains eligible for physical handoff.")
	reviewed.hostile_passenger = TRUE
	TEST_ASSERT(reviewed.public_handoff_ready() && reviewed.manual_passenger_handoff_ready(), "Hidden hostile status must not change public handoff readiness.")
	reviewed.hostile_passenger = FALSE
	var/review_balance_before = entity.get_freight_account().account_balance
	reviewed.settling = TRUE
	TEST_ASSERT(reviewed.complete(TRUE), "Passenger contract completes before the review prompt.")
	TEST_ASSERT_EQUAL(reviewed.reward, 1200, "The base fare is paid before the passenger is asked to rate the trip.")
	TEST_ASSERT(reviewed.apply_trip_review(5, "Good trip"), "A passenger may rate the trip after successful completion.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, review_balance_before + 1680, "The rating adjustment is applied after the base fare.")
	TEST_ASSERT_EQUAL(length(entity.freight_passenger_reviews), 1, "Passenger feedback is retained.")
	var/list/entry = entity.freight_passenger_reviews[1]
	TEST_ASSERT_EQUAL(entry["review"], "Good trip", "Text feedback is retained verbatim.")
	TEST_ASSERT_EQUAL(entry["rating"], 5, "The rating accompanies the review.")
	TEST_ASSERT_EQUAL(reviewed.reward, 1680, "The rating multiplies the generated fare.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 40, "Five stars grant fifteen standing after the previous passenger failure.")
	TEST_ASSERT_EQUAL(entry["reputationDelta"], 15, "The review stores the actual reputation gain.")
	qdel(reviewed)
	TEST_ASSERT_EQUAL(length(entity.freight_passenger_reviews), 1, "Feedback survives manifest cleanup.")
	var/mob/living/carbon/human/consistent/unhappy = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/poor_trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, unhappy)
	poor_trip.trip_rating = 1
	poor_trip.settling = TRUE
	TEST_ASSERT(poor_trip.complete(TRUE), "A poor rating does not fail an otherwise completed delivery.")
	TEST_ASSERT_EQUAL(poor_trip.reward, 480, "A poor review still pays its rated fare.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 25, "One star reduces standing by fifteen.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_completed, 2, "Poor reviews still count as completed trips.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_failed, 1, "Only the actual passenger failure counts as failed.")
	TEST_ASSERT(!poor_trip.complete(TRUE), "A repeated settlement cannot apply the rating twice.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 25, "Standing is unchanged after repeated settlement.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 50, "Passenger service must not modify corporate standing.")
	var/mob/living/carbon/human/consistent/criminal = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/hostile = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, criminal)
	hostile.hostile_passenger = TRUE
	criminal.death()
	TEST_ASSERT_EQUAL(hostile.status, "neutralized", "An aggressive passenger death neutralizes rather than fails the contract.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 25, "Neutralization does not reduce passenger standing.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_neutralized, 1, "Neutralizations are counted independently.")
	TEST_ASSERT(hostile.trip_rating_locked && !hostile.reward_paid && !hostile.reward, "Neutralized criminals cannot rate or pay a fare.")
	TEST_ASSERT(!hostile.complete(TRUE), "Neutralization prevents later payout or reviews.")

/// Standard observers keep a reference to their former mind, not ownership of a living body.
/datum/unit_test/freight_observer_body/Run()
	var/mob/living/carbon/human/consistent/body = allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)
	body.mind_initialize()
	var/mob/dead/observer/ghost = allocate(__IMPLIED_TYPE__, body)
	TEST_ASSERT_EQUAL(ghost.mind, body.mind, "The observer must reference the original mind.")
	TEST_ASSERT(!freight_observer_available(ghost), "A living former body blocks volunteering.")
	body.death()
	TEST_ASSERT(freight_observer_available(ghost), "A dead former body must not block a passenger role.")

/// A paid trip releases the player before they rate it, even when the rating is poor.
/datum/unit_test/overmap_docking/freight_passenger_observer/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	var/opening = entity.get_freight_account().account_balance
	TEST_ASSERT_NULL(trip.end_passenger_role(), "An unpaid trip must not end the role.")
	TEST_ASSERT(!QDELETED(passenger), "The passenger remains until settlement succeeds.")
	trip.settling = TRUE
	TEST_ASSERT(trip.complete(TRUE), "The ship receives the fare before disembarkation.")
	passenger.key = "FreightObserverTest"
	var/passenger_key = passenger.ckey
	var/mob/dead/observer/reviewer = trip.end_passenger_role()
	if(!QDELETED(passenger))
		passenger.key = null
	TEST_ASSERT_NOTNULL(reviewer, "The passenger becomes an observer.")
	allocated += reviewer
	var/reviewer_key = reviewer.ckey
	reviewer.key = null
	TEST_ASSERT_EQUAL(reviewer_key, passenger_key, "The original player owns the observer.")
	TEST_ASSERT(!reviewer.can_reenter_corpse && QDELETED(passenger), "The delivered body is removed and cannot be re-entered.")
	TEST_ASSERT(trip.apply_trip_review(2, null), "A two-star review works after the passenger is removed.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, opening + 640, "Two stars pay 80% of the fare.")
	TEST_ASSERT(!trip.apply_trip_review(5, null), "A second rating cannot adjust the fare again.")
	TEST_ASSERT_NULL(trip.end_passenger_role(), "The same trip cannot create a second observer.")

/// A delayed review replaces only the standing actually credited at handoff.
/datum/unit_test/overmap_docking/freight_review_cap/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	entity.freight_passenger_standing = 98
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	contract.settling = TRUE
	TEST_ASSERT(contract.complete(TRUE), "The unrated trip must settle first.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 100, "Only two baseline points fit below the cap.")
	TEST_ASSERT(contract.apply_trip_review(1, null), "The completed trip can be rated once.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 83, "A one-star trip costs fifteen points from the original standing.")
	TEST_ASSERT_EQUAL(contract.reputation_delta, -15, "The review must report the net change.")
	TEST_ASSERT(!contract.apply_trip_review(5, null), "A second review cannot revise the payment.")

/// A stowaway poll may time out while native movement prevents incident settlement.
/datum/unit_test/overmap_docking/freight_stowaway_timeout/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.incident = "stowaway"
	contract.incident_deadline = world.time
	navigation.relocating = TRUE
	contract.process_incident()
	navigation.relocating = FALSE
	TEST_ASSERT(contract.incident, "Do not commit the incident during relocation.")
	contract.process_incident()
	TEST_ASSERT(!contract.incident && !contract.incident_deadline, "The first stable audit must release delivery even if the poll already returned.")
	TEST_ASSERT_EQUAL(contract.status, "active", "A missed volunteer does not fail the delivery.")

/// Existing native relocation must preserve an intact crate.
/datum/unit_test/overmap_docking/freight_native_relocation/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crate.anchored = TRUE
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Fixture propulsion is required.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "Native docking must complete.")
	TEST_ASSERT(overmap_freight_physical_dock(navigation), "Native and chart berth ownership must agree.")
	TEST_ASSERT(contract.check_validity(), "Native relocation must not fail the cargo.")
	var/datum/overmap/sector/space/sector = navigation.sector
	TEST_ASSERT(istype(sector), "The fixture must use a space sector.")
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	ship.record_away_crew(crew.mind)
	var/obj/machinery/computer/camera_advanced/freight_contract/outpost_console = allocate(__IMPLIED_TYPE__, space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(outpost_console.get_hull(crew), ship, "An outpost console selects the physically docked assigned hull.")
	outpost_console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(outpost_console.get_hull(), ship, "An active outpost session retains its physical hull.")
	TEST_ASSERT(navigation.depart(instant = TRUE), "Native departure must complete.")
	TEST_ASSERT(!outpost_console.get_hull(), "Departure invalidates the pinned outpost session instead of selecting another hull.")
	TEST_ASSERT(!overmap_freight_physical_dock(navigation), "Departed hulls cannot trade at their former berth.")
	TEST_ASSERT(contract.check_validity(), "The crate remains aboard after departure.")
	TEST_ASSERT(contract.complete(FALSE), "The lifecycle transition changes state once without a simulated payout.")
	TEST_ASSERT(!contract.complete(), "A completed contract cannot complete twice.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 60, "Completion rewards ten standing exactly once.")

/// Supply a deterministic service pool for tests that need a particular physical payload.
/datum/unit_test/overmap_docking/proc/seed_freight_slots(service, count)
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/board = entity.freight_board("Nanotrasen", list())
	entity.fill_freight_slots("Nanotrasen", board, list("Donk Co."), count, list(service))
	return board

/// A single destination still supports the whole progression; downgrades hide cached offers.
/datum/unit_test/overmap_docking/freight_grades/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/routes = list("Donk Co.")
	var/list/expected = list(
		list("recovery"),
		list("crate", "recovery"),
		list("crate", "heavy", "passenger"),
		list("crate", "specialist", "passenger", "heavy"),
		list("contraband", "rare", "vip", "specialist", "crate", "passenger", "heavy"),
		list("strategic", "contraband", "rare", "vip", "specialist", "crate", "passenger", "heavy"),
	)
	for(var/standing in list(100, 99, 80, 79, 60, 59, 40, 39, 20, 19, 0))
		entity.freight_reputation["Nanotrasen"] = standing
		var/list/visible = entity.visible_freight_offers("Nanotrasen", routes)
		var/list/services = expected[1 + round(standing / 20)]
		var/list/grade = overmap_freight_grade(standing)
		TEST_ASSERT_EQUAL(("contraband" in grade["services"]), standing >= 80, "Contraband unlocks at 80 standing.")
		TEST_ASSERT_EQUAL(length(visible), min(5, 1 + round(standing / 20)), "Wrong board size at [standing].")
		for(var/list/offer as anything in visible)
			TEST_ASSERT(offer["service"] in services, "Wrong service at [standing].")
			var/list/public_offer = entity.public_freight_offer(offer)
			TEST_ASSERT(!public_offer["brief"] && !public_offer["specialty"], "VIP instructions must stay private.")
			TEST_ASSERT_EQUAL(public_offer["distanceBonus"], freight_quote(offer["kind"], offer["express"], offer["distance"]) - freight_quote(offer["kind"], offer["express"]), "Service premiums are not distance bonuses.")
			if(offer["service"] == "vip")
				TEST_ASSERT(offer["brief"] && offer["specialty"] && !offer["express"], "VIP travellers need their own profile.")
			if(offer["service"] == "recovery")
				TEST_ASSERT(!offer["express"] && offer["reward"] < freight_quote("crate", FALSE, offer["distance"]), "Recovery runs must be affordable and never rushed.")
			if(offer["service"] == "specialist")
				TEST_ASSERT(offer["paperwork"] && offer["kind"] == "heavy", "Specialists carry documented equipment.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 50, "Another client's board is independent.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50, "Corporate grades cannot change passenger ratings.")

/// The same server-side commit path must reject lost eligibility and honour an accepted quote.
/datum/unit_test/overmap_docking/freight_charter/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	entity.freight_reputation["Nanotrasen"] = 100
	seed_freight_slots("strategic", 1)
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT(offer["service"] == "strategic" && offer["express"], "A strategic run is urgent.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "Reserve the strategic offer.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	entity.freight_reputation["Nanotrasen"] = 99
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, reservation["token"], crate), "A stale premium offer cannot commit.")
	entity.freight_reputation["Nanotrasen"] = 100
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, reservation["token"], crate), "Eligible carrier must be able to commit.")
	entity.release_freight_offer(offer["id"], TRUE, reservation["token"])
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT(entity.has_strategic_freight("Nanotrasen") && !entity.freight_charters["Nanotrasen"], "Booking alone grants no charter.")
	entity.freight_reputation["Nanotrasen"] = 80
	contract.settling = TRUE
	TEST_ASSERT(contract.complete(TRUE), "Complete the premium run after a downgrade.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, offer["reward"], "The accepted premium survives a grade change.")
	TEST_ASSERT(entity.freight_charters["Nanotrasen"] && !entity.freight_charters["Donk Co."], "Only the sender grants priority.")
	TEST_ASSERT(!contract.complete(TRUE), "Cannot repeat charter payment.")
	qdel(crate)
	seed_freight_slots("crate", 5)
	visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	offer = visible[1]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "Reserve the next shipment.")
	reservation = entity.freight_reservations[offer["id"]]
	crate = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, reservation["token"], crate), "Priority refill follows acceptance.")
	entity.release_freight_offer(offer["id"], TRUE, reservation["token"])
	var/list/refills = entity.freight_offer_boards["Nanotrasen"]["refills"]
	TEST_ASSERT_EQUAL(refills[offer["slot"]], world.time + (1 MINUTES), "Chartered slots refill in one minute.")
	qdel(crate)

/// A consumed slot stays empty until its own refill passes instead of displacing the last visible service.
/datum/unit_test/overmap_docking/freight_board_refill/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	entity.freight_reputation["Nanotrasen"] = 60
	seed_freight_slots("crate", 4)
	var/list/routes = list("Donk Co.")
	var/list/visible = entity.visible_freight_offers("Nanotrasen", routes)
	TEST_ASSERT_EQUAL(length(visible), 4, "The full board is visible before booking.")
	var/list/offer = visible[1]
	var/taken_slot = offer["slot"]
	var/taken_id = offer["id"]
	var/list/original_ids = list()
	for(var/list/candidate in visible)
		TEST_ASSERT_EQUAL(candidate["kind"], "crate", "All four slots may carry the same kind.")
		original_ids[candidate["slot"]] = candidate["id"]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "Reserve the first offer.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, reservation["token"], crate), "Commit the first offer.")
	entity.release_freight_offer(offer["id"], TRUE, reservation["token"])
	// The consumed slot must not be regenerated before its refill delay passes,
	// and every other visible offer must keep its identity.
	entity.freight_board("Nanotrasen", routes)
	for(var/list/candidate as anything in entity.freight_offer_boards["Nanotrasen"]["offers"])
		TEST_ASSERT(candidate["slot"] != taken_slot, "The consumed slot stays empty during its refill delay.")
	visible = entity.visible_freight_offers("Nanotrasen", routes)
	TEST_ASSERT_EQUAL(length(visible), 3, "Only the consumed slot is missing from the board.")
	for(var/list/candidate in visible)
		TEST_ASSERT_EQUAL(candidate["id"], original_ids[candidate["slot"]], "Remaining offers keep their identities after a booking.")
	// Once the refill has passed, exactly that slot is generated again.
	entity.freight_offer_boards["Nanotrasen"]["refills"][taken_slot] = world.time - 1
	entity.freight_board("Nanotrasen", routes)
	var/refilled = FALSE
	for(var/list/candidate as anything in entity.freight_offer_boards["Nanotrasen"]["offers"])
		if(candidate["slot"] == taken_slot)
			TEST_ASSERT(candidate["id"] != taken_id, "The refilled slot is a new offer.")
			refilled = TRUE
	TEST_ASSERT(refilled, "The consumed slot refills after its delay.")
	// Destroying a booked crate lowers reputation and removes a slot at the grade boundary.
	qdel(crate)

/// Per-corporation stable offers, route filtering, and independent reservation accounting.
/datum/unit_test/overmap_docking/freight_offers/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/first_board = entity.freight_board("Nanotrasen")
	var/list/other_board = entity.freight_board("Donk Co.")
	TEST_ASSERT(first_board != other_board, "Each corporation owns a separate board.")
	TEST_ASSERT(entity.freight_board("Nanotrasen") == first_board, "Returning to a corporation must not reroll its board.")
	entity.freight_reputation["Nanotrasen"] = 0
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	TEST_ASSERT_EQUAL(length(visible), 1, "Hostile standing still has a viable route.")
	var/list/basic = visible[1]
	TEST_ASSERT_EQUAL(basic["kind"], "crate", "The recovery offer is guaranteed ordinary freight.")
	TEST_ASSERT_EQUAL(basic["destination"], "Donk Co.", "Unavailable destinations must be hidden.")
	visible = entity.visible_freight_offers("Nanotrasen", list("WitherVit"))
	TEST_ASSERT_EQUAL(length(visible), 1, "A changed route does not require a new board.")
	TEST_ASSERT(entity.freight_board("Nanotrasen") == first_board, "Route changes must preserve board identity.")
	entity.freight_reputation["Nanotrasen"] = 100
	seed_freight_slots("passenger", 1)
	entity.freight_board("Nanotrasen", list("Donk Co."))
	var/list/pool = first_board["offers"]
	for(var/list/offer as anything in pool)
		TEST_ASSERT_EQUAL(offer["durationMinutes"], overmap_freight_contract_duration(offer["kind"], offer["express"]) / (1 MINUTES), "Every offer exposes its actual deadline to the booking UI.")
	var/list/passenger_offer
	for(var/list/offer as anything in pool)
		if(offer["kind"] == "passenger")
			passenger_offer = offer
			break
	TEST_ASSERT_NOTNULL(passenger_offer, "The candidate pool includes passengers.")
	var/turf/origin = get_turf(ship)
	var/turf/other = get_step(origin, NORTH)
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", passenger_offer, origin), "Passenger polling reserves the tile and slot.")
	TEST_ASSERT(entity.freight_pending, "Only one passenger poll may be pending.")
	seed_freight_slots("crate", 2)
	TEST_ASSERT_EQUAL(first_board["offers"][1], passenger_offer, "A pending passenger keeps the original slot.")
	basic = first_board["offers"][2]
	TEST_ASSERT(!entity.reserve_freight_offer("Nanotrasen", basic, origin), "A second operation cannot take a reserved tile.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", basic, other), "Ordinary freight at another tile remains independent.")
	TEST_ASSERT_EQUAL(length(entity.freight_reservations), 2, "Both reservations count toward the ship limit.")
	entity.freight_reservations[passenger_offer["id"]]["no_volunteers"] = TRUE
	entity.release_freight_offer(passenger_offer["id"], FALSE)
	TEST_ASSERT(!entity.freight_pending && entity.freight_passenger_retry_at == world.time + (1 MINUTES), "Failed passenger polls receive a separate cooldown.")
	TEST_ASSERT(!entity.reserve_freight_offer("Nanotrasen", passenger_offer, origin), "The passenger cooldown prevents spam.")
	var/list/old_reservation = entity.freight_reservations[basic["id"]]
	var/old_token = old_reservation["token"]
	entity.release_freight_offer(basic["id"], TRUE)
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", basic, origin), "Ordinary freight is not affected by passenger cooldown.")
	entity.release_freight_offer(basic["id"], FALSE, old_token)
	TEST_ASSERT(entity.freight_reservations[basic["id"]], "A stale asynchronous completion cannot release a newer reservation.")
	entity.release_freight_offer(basic["id"], TRUE)
	TEST_ASSERT(entity.consume_freight_offer("Nanotrasen", basic["id"]), "A consumed offer cannot be accepted again.")
	TEST_ASSERT(!entity.consume_freight_offer("Nanotrasen", basic["id"]), "The same offer cannot be consumed twice.")
	TEST_ASSERT_EQUAL(length(entity.freight_reservations), 0, "Release must leave no reserved slots.")
	var/previous_offer_cooldown = entity.freight_next_offer
	entity.freight_next_offer = world.time
	TEST_ASSERT(entity.freight_offer_cooldown_ready(), "A new operation may start after the previous cooldown expires.")
	entity.freight_next_offer = world.time + (30 SECONDS)
	TEST_ASSERT(!entity.freight_offer_cooldown_ready(), "A contract committed during passenger polling must block the stale acceptance.")
	entity.freight_next_offer = previous_offer_cooldown

/// Real crew assignments, not mere presence or ID access, authorize ship contract operation.
/datum/unit_test/overmap_docking/freight_crew/Run()
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	stranger.mind_initialize()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT(!length(entity.freight_crew_minds()), "Start with a warm empty roster.")
	ship.record_away_crew(crew.mind)
	var/list/roster = entity.freight_crew_minds()
	TEST_ASSERT(crew.mind in roster, "Registration invalidates the empty roster.")
	roster.Cut()
	TEST_ASSERT(crew.mind in entity.freight_crew_minds(), "Callers cannot edit the cached roster.")
	crew.mind.release_away_mission_seat()
	TEST_ASSERT(!length(entity.freight_crew_minds()), "Departure removes a member immediately.")
	ship.record_away_crew(crew.mind)
	TEST_ASSERT(overmap_freight_crew_member(crew.mind, ship), "The ship's assigned crew can operate freight.")
	TEST_ASSERT(!overmap_freight_crew_member(stranger.mind, ship), "A stranger on the deck is not crew.")
	TEST_ASSERT_EQUAL(overmap_freight_hull_for_user(crew), ship, "Initial PDA binding resolves the assigned hull.")
	crew.forceMove(get_turf(bay))
	TEST_ASSERT_EQUAL(overmap_freight_hull_for_user(crew), ship, "Crew logistics remains bound when the operator leaves the ship.")
	TEST_ASSERT_EQUAL(overmap_freight_hull_for_user(crew), ship, "Explicit refresh outside the ship keeps crew ownership.")
	TEST_ASSERT(!overmap_freight_hull_for_user(stranger), "The PDA resolver rejects non-crew even when they stand on the hull.")
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT(console.hull_contains(get_turf(ship), ship), "The ship's own deck belongs to its hull.")
	TEST_ASSERT(!console.hull_contains(get_turf(bay), ship), "An unrelated area at the same z-level is not part of the hull.")
	console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(console.get_hull(), ship, "A valid pinned hull is retained.")
	console.forceMove(get_turf(bay))
	TEST_ASSERT(!console.get_hull(), "A pinned console outside its hull cannot silently rebind.")
	console.current_user = crew
	console.remove_eye_control(crew)
	TEST_ASSERT(!console.current_user && !console.session_hull_ref && !console.session_camera_ref, "Cleanup releases the session with no client.")

/// A headless window exercises the real event and fallback timers without a client.
/datum/tgui/freight_test
	var/refresh_count = 0

/datum/tgui/freight_test/process(seconds_per_tick, force = FALSE)
	if(force || autoupdate)
		refresh_count++

/datum/unit_test/overmap_docking/freight_ui_events/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/mob/living/carbon/human/consistent/viewer = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/tgui/freight_test/ui = allocate(__IMPLIED_TYPE__, viewer, ship, "NtosFreightManager")
	ui.watch_ship_updates(entity, "freight")
	TEST_ASSERT(!ui.autoupdate && ui.ship_ui_timer, "A subscribed window uses a bounded fallback.")
	entity.ship_ui_changed("bank")
	TEST_ASSERT(!ui.ship_ui_pending, "Bank-only events skip logistics windows.")
	entity.ship_ui_changed("freight")
	entity.ship_ui_changed("freight")
	var/deadline = world.time + (3 SECONDS)
	UNTIL(ui.refresh_count || world.time >= deadline)
	TEST_ASSERT_EQUAL(ui.refresh_count, 1, "Two consecutive events resolve to one update.")
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/job = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	ui.watch_ship_updates(entity, "freight", TRUE)
	TEST_ASSERT(job.audit_timer && timeleft(ui.ship_ui_timer) <= (1 SECONDS), "Opening a live manifest shortens the idle timer for visible deadlines.")
	ui.watch_ship_updates(entity, "bank")
	entity.ship_ui_changed("freight")
	TEST_ASSERT(!ui.ship_ui_pending, "Switching scopes drops logistics events.")
	entity.record_freight_transaction(list("amount" = 1))
	TEST_ASSERT(ui.ship_ui_pending, "A ledger change wakes the bank.")
	ui.watch_ship_updates(null)
	TEST_ASSERT(ui.autoupdate && !ui.ship_ui_timer && !ui.ship_ui_pending, "Leaving restores the normal window policy.")

/// Export and integrity hooks are tested against the actual cargo API.
/datum/unit_test/overmap_docking/freight_export_damage/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	var/datum/export_report/estimate = export_item_and_contents(crate, dry_run = TRUE, delete_unsold = FALSE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT_EQUAL(length(estimate.total_value), 0, "Contract crates cannot be recycled for credits.")
	var/datum/export_report/actual = export_item_and_contents(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += actual
	TEST_ASSERT_EQUAL(length(actual.total_value), 0, "Ordinary export cannot pay for contract cargo.")
	TEST_ASSERT(!QDELETED(crate), "Protected freight survives the native unsold deletion policy.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Export does not fail a protected contract.")
	qdel(crate)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Actual cargo deletion triggers a contract failure.")
	var/obj/structure/shipping_container/freight_contract/heavy = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/heavy_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "heavy", 1200, heavy)
	heavy.update_integrity(heavy.max_integrity * 0.75)
	TEST_ASSERT_EQUAL(heavy_contract.status, "active", "Minor damage does not destroy a heavy contract.")
	heavy.update_integrity(heavy.max_integrity * 0.5)
	TEST_ASSERT_EQUAL(heavy_contract.status, "failed", "Critical damage fails through the integrity signal.")

/// The upper deck is discovered through actual native deck ownership, not the mobile marker's z.
/datum/unit_test/overmap_carrier_multideck/freight_camera/Run()
	var/turf/upper = get_turf(upper_helm)
	TEST_ASSERT_NOTEQUAL(upper.z, host_ship.z, "The fixture needs a separate upper deck.")
	var/obj/machinery/camera/freight_contract/camera = allocate(__IMPLIED_TYPE__, upper)
	var/obj/machinery/computer/camera_advanced/freight_contract/first = allocate(__IMPLIED_TYPE__, upper)
	var/obj/machinery/computer/camera_advanced/freight_contract/second = allocate(__IMPLIED_TYPE__, upper)
	camera.cargo_link = "unit_test_freight"
	first.cargo_link = camera.cargo_link
	second.cargo_link = camera.cargo_link
	TEST_ASSERT_EQUAL(host_ship.overmap_ship.get_freight_camera(camera.cargo_link), camera, "The shared resolver finds the unique freight camera on a registered multideck hull.")
	TEST_ASSERT(first.hull_contains(camera, host_ship), "The upper-deck freight camera belongs to its actual hull.")
	TEST_ASSERT(first.camera_covers(upper, host_ship, camera, TRUE), "Fresh visibility accepts the camera's own upper-deck tile.")
	TEST_ASSERT(!first.camera_covers(get_turf(host_ship), host_ship, camera, TRUE), "The lower deck is not visible through the upper-deck camera.")
	first.get_cached_camera_view(camera)
	var/cache_until = camera.freight_cached_until
	var/cached_view = camera.freight_cached_view
	second.get_cached_camera_view(camera)
	TEST_ASSERT_EQUAL(camera.freight_cached_until, cache_until, "Two consoles must reuse one display cache in the same interval.")
	TEST_ASSERT(camera.freight_cached_view == cached_view, "The second console must reuse the existing view list.")
	camera.freight_cached_until = 0
	second.get_cached_camera_view(camera)
	TEST_ASSERT(camera.freight_cached_until > world.time, "The shared display cache expires and rebuilds.")

/// PDA camera discovery must resolve one camera per physical deck without ambiguity.
/datum/unit_test/overmap_carrier_multideck/freight_camera_decks/Run()
	host_ship.ship_bank = TRUE
	var/datum/overmap/ship/entity = host_ship.overmap_ship
	var/turf/lower = get_turf(host_ship)
	var/turf/upper = get_turf(upper_helm)
	TEST_ASSERT_NOTEQUAL(lower.z, upper.z, "The fixture needs distinct lower and upper decks.")

	var/cargo_link = "unit_test_multideck_[REF(src)]"
	var/obj/machinery/camera/freight_contract/lower_camera = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/camera/freight_contract/upper_camera = allocate(__IMPLIED_TYPE__, upper)
	lower_camera.cargo_link = cargo_link
	upper_camera.cargo_link = cargo_link

	var/list/available_decks = entity.get_freight_camera_decks(cargo_link)
	TEST_ASSERT(lower.z in available_decks, "The lower-deck freight camera must be discoverable.")
	TEST_ASSERT(upper.z in available_decks, "The upper-deck freight camera must be discoverable.")
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(cargo_link, lower.z), lower_camera, "The lower deck resolves its own camera.")
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(cargo_link, upper.z), upper_camera, "The upper deck resolves its own camera.")

	var/obj/machinery/computer/camera_advanced/freight_contract/lower_console = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/computer/camera_advanced/freight_contract/upper_console = allocate(__IMPLIED_TYPE__, upper)
	lower_console.cargo_link = cargo_link
	upper_console.cargo_link = cargo_link
	TEST_ASSERT_EQUAL(lower_console.get_cargo_camera(host_ship), lower_camera, "A local console prefers the camera on its own deck.")
	TEST_ASSERT_EQUAL(upper_console.get_cargo_camera(host_ship), upper_camera, "An upper-deck console does not bind to the lower-deck camera.")

	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, lower)
	crew.mind_initialize()
	host_ship.record_away_crew(crew.mind)
	crew.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander))
	var/datum/freight_operation_session/lower_session = allocate(/datum/freight_operation_session, crew, entity, lower_camera, TRUE)
	TEST_ASSERT(lower_session.is_authorized(crew, lower, TRUE), "A live PDA session validates its assigned crew member and camera tile.")
	TEST_ASSERT(!entity.accept_freight_offer(lower_session, "unit_test_missing_offer", null), "The acceptance entry point rejects a session without an authenticated client.")
	TEST_ASSERT(!entity.deliver_freight_contract(lower_session, "unit_test_missing_contract", lower), "The delivery entry point rejects a session without an authenticated client.")
	TEST_ASSERT(!lower_session.is_authorized(crew, upper, TRUE), "A session cannot submit a tile from another deck or camera.")
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, lower)
	stranger.mind_initialize()
	var/datum/freight_operation_session/stranger_session = allocate(/datum/freight_operation_session, stranger, entity, lower_camera, TRUE)
	TEST_ASSERT(!stranger_session.is_authorized(stranger, lower, TRUE), "A person on the hull without a crew assignment cannot use the service.")
	lower_session.invalidate()
	TEST_ASSERT(!lower_session.is_authorized(crew, lower, TRUE), "Closing the owning interface invalidates its capability.")
	var/mob/living/carbon/human/consistent/logistician = allocate(__IMPLIED_TYPE__, lower)
	logistician.mind_initialize()
	logistician.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_engineer))
	host_ship.record_away_crew(logistician.mind)
	TEST_ASSERT(entity.freight_is_captain(crew.mind), "The mission's declared commander receives ship captain authority.")
	TEST_ASSERT_EQUAL(overmap_freight_purchase_ship(crew), entity, "The captain resolves their own ship for node purchases.")
	TEST_ASSERT_EQUAL(overmap_freight_purchase_ship(logistician), entity, "Ordinary crew can spend the ship account by default.")
	TEST_ASSERT_NULL(overmap_freight_purchase_ship(stranger), "A person without a ship cannot spend a ship account.")
	host_ship.freight_carrier = TRUE
	TEST_ASSERT(entity.freight_has_permission(crew.mind, "MANAGE_ACCESS"), "The captain always retains access administration.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "VIEW"), "Ordinary crew receive freight access by default.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "PURCHASE"), "Ordinary crew receive purchase rights by default.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "ACCEPT") && entity.freight_has_permission(logistician.mind, "DELIVER"), "Ordinary crew can accept and deliver contracts by default.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list("VIEW", "ACCEPT", "DELIVER")), "The captain can grant the logistics profile.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "VIEW") && entity.freight_has_permission(logistician.mind, "ACCEPT") && entity.freight_has_permission(logistician.mind, "DELIVER"), "The logistics profile grants its three explicit permissions.")
	var/datum/freight_operation_session/logistics_session = allocate(/datum/freight_operation_session, logistician, entity, lower_camera, TRUE)
	TEST_ASSERT(logistics_session.is_authorized(logistician, lower, TRUE, "ACCEPT"), "An assigned logistician can accept cargo.")
	TEST_ASSERT(logistics_session.is_authorized(logistician, lower, TRUE, "DELIVER"), "An assigned logistician can deliver cargo.")
	TEST_ASSERT(!entity.set_freight_access(crew.mind, REF(logistician.mind), list("ACCEPT")), "Operational rights cannot be granted without the required VIEW permission.")
	TEST_ASSERT(!entity.freight_has_permission(logistician.mind, "FINANCE_VIEW") && !entity.freight_has_permission(logistician.mind, "MANAGE_ACCESS"), "A logistics profile cannot inspect finances or administer access.")
	TEST_ASSERT(isnull(entity.freight_finance_data(logistician.mind)), "A logistics profile cannot read the ship finance ledger.")
	TEST_ASSERT(isnull(entity.freight_access_data(logistician.mind)), "A logistics profile cannot read the crew access roster.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list("VIEW", "FINANCE_VIEW")), "The captain can replace the assigned profile.")
	TEST_ASSERT(!logistics_session.is_authorized(logistician, lower, TRUE, "ACCEPT"), "Revoking ACCEPT invalidates pending acceptance without revoking VIEW.")
	TEST_ASSERT(!logistics_session.is_authorized(logistician, lower, TRUE, "DELIVER"), "Revoking DELIVER invalidates pending delivery without revoking VIEW.")
	TEST_ASSERT(!entity.freight_has_permission(logistician.mind, "ACCEPT") && entity.freight_has_permission(logistician.mind, "FINANCE_VIEW"), "Replacing a profile removes permissions not in the new set.")
	TEST_ASSERT_NOTNULL(entity.freight_finance_data(logistician.mind), "A financial profile can read the ship finance ledger.")
	var/datum/bank_account/remote/ship_account = entity.get_freight_account()
	TEST_ASSERT_NOTNULL(ship_account, "The ship account was not created for its first financial read.")
	ship_account.account_balance = 1234
	var/obj/item/card/id/advanced/captain_id = allocate(__IMPLIED_TYPE__, lower)
	crew.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(crew.equip_to_slot_if_possible(captain_id, ITEM_SLOT_ID), "The test captain needs an ID card for personal banking.")
	TEST_ASSERT(!crew.account_id, "The test captain starts without a paycheck-created personal account.")
	TEST_ASSERT(entity.pay_freight_bonus(crew.mind, REF(crew.mind), 100), "The captain can issue a bonus to their own newly linked account.")
	var/datum/bank_account/personal_account = SSeconomy.bank_accounts_by_id["[crew.account_id]"]
	TEST_ASSERT_NOTNULL(personal_account, "Self-payment creates a registered personal bank account.")
	allocated += personal_account
	TEST_ASSERT_EQUAL(captain_id.registered_account, personal_account, "The new personal account is linked to the captain's ID card.")
	TEST_ASSERT_EQUAL(personal_account.account_balance, 100, "The captain receives the bonus into their own account.")
	TEST_ASSERT_EQUAL(ship_account.account_balance, 1134, "The ship account is debited exactly once.")
	var/list/finance_page = entity.freight_finance_data(logistician.mind)
	TEST_ASSERT_EQUAL(finance_page["balance"], 1134, "The finance page must report the post-bonus ship account balance.")
	TEST_ASSERT(findtext(ship_account.account_holder, host_ship.name), "The ship account name must preserve the actual vessel name.")
	var/mob/living/carbon/human/consistent/no_id_captain = allocate(__IMPLIED_TYPE__, lower)
	no_id_captain.mind_initialize()
	no_id_captain.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander))
	host_ship.record_away_crew(no_id_captain.mind)
	TEST_ASSERT(!no_id_captain.account_id && !no_id_captain.wear_id, "The second captain starts without a personal account or equipped ID.")
	var/saved_balance = ship_account.account_balance
	ship_account.account_balance = 0
	TEST_ASSERT(!entity.pay_freight_bonus(no_id_captain.mind, REF(no_id_captain.mind), 100), "An unfunded bonus must fail.")
	TEST_ASSERT(!no_id_captain.account_id, "A rejected bonus must not register a personal account.")
	ship_account.account_balance = saved_balance
	TEST_ASSERT(entity.pay_freight_bonus(no_id_captain.mind, REF(no_id_captain.mind), 100), "A captain without an equipped ID can still pay a bonus to themselves.")
	var/datum/bank_account/no_id_personal = SSeconomy.bank_accounts_by_id["[no_id_captain.account_id]"]
	TEST_ASSERT_NOTNULL(no_id_personal, "Self-payment without an ID creates a registered personal account.")
	allocated += no_id_personal
	TEST_ASSERT_EQUAL(no_id_personal.account_balance, 100, "The no-ID captain receives the bonus into their personal account.")
	TEST_ASSERT_EQUAL(ship_account.account_balance, 1034, "The no-ID self-payment debits the ship account exactly once.")
	var/mob/living/carbon/human/consistent/foreign_card_recipient = allocate(__IMPLIED_TYPE__, lower)
	foreign_card_recipient.mind_initialize()
	var/obj/item/card/id/advanced/foreign_card = allocate(__IMPLIED_TYPE__, lower)
	foreign_card.set_account(personal_account)
	foreign_card_recipient.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(foreign_card_recipient.equip_to_slot_if_possible(foreign_card, ITEM_SLOT_ID), "The recipient wears another crew member's card.")
	TEST_ASSERT(!foreign_card_recipient.account_id, "The recipient has no established account.")
	var/datum/bank_account/own_account = entity.freight_personal_account_for(foreign_card_recipient)
	TEST_ASSERT_NOTNULL(own_account, "A recipient with a foreign ID receives a separate account.")
	allocated += own_account
	TEST_ASSERT(own_account != personal_account, "A foreign card cannot replace the recipient's banking identity.")
	TEST_ASSERT_EQUAL(foreign_card.registered_account, personal_account, "The foreign card must remain linked to its original account.")
	TEST_ASSERT_EQUAL(personal_account.account_balance, 100, "No funds may be moved from the foreign account.")
	TEST_ASSERT_EQUAL(entity.freight_personal_account_for(foreign_card_recipient), own_account, "Later bonuses resolve the same personal account.")
	var/standing_before_minigame = entity.freight_reputation_for("Nanotrasen")
	var/failed_before_minigame = entity.freight_failed_by_corporation["Nanotrasen"]
	if(isnull(failed_before_minigame))
		failed_before_minigame = 0
	var/standing_after_minigame = entity.adjust_freight_reputation("Nanotrasen", -3, "Unit test: failed cargo minigame", null, count_outcome = FALSE)
	var/failed_after_minigame = entity.freight_failed_by_corporation["Nanotrasen"]
	if(isnull(failed_after_minigame))
		failed_after_minigame = 0
	TEST_ASSERT_EQUAL(standing_after_minigame, standing_before_minigame - 3, "A failed cargo minigame lowers corporate standing by three.")
	TEST_ASSERT_EQUAL(failed_after_minigame, failed_before_minigame, "A minigame penalty does not count as a failed contract.")
	TEST_ASSERT(isnull(entity.freight_access_data(logistician.mind)), "A financial profile cannot read the crew access roster.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list()), "The captain can revoke all access.")
	TEST_ASSERT(!entity.freight_has_permission(logistician.mind, "VIEW"), "Revoked crew lose access immediately.")
	TEST_ASSERT(isnull(entity.freight_finance_data(logistician.mind)), "Revoking access also blocks the finance read model.")
	TEST_ASSERT(!entity.set_freight_access(logistician.mind, REF(stranger.mind), list("VIEW")), "A non-captain cannot grant permissions.")
	var/list/access_page = entity.freight_access_data(crew.mind)
	TEST_ASSERT_NOTNULL(access_page, "The captain can open the ship access roster.")
	var/list/logistician_entry
	for(var/list/member as anything in access_page["members"])
		if(member["id"] == REF(logistician.mind))
			logistician_entry = member
	TEST_ASSERT(istext(logistician_entry?["name"]) && logistician_entry["name"] != "1", "The access roster must display the crew member's name, not a logical boolean.")
	TEST_ASSERT(istext(logistician_entry?["role"]) && logistician_entry["role"] != "1", "The access roster must display the crew member's role, not a logical boolean.")
	var/list/first_access_event = access_page["history"][1]
	TEST_ASSERT(istext(first_access_event["actor"]) && istext(first_access_event["target"]), "The access audit must preserve readable actor and target names.")
	TEST_ASSERT_EQUAL(length(entity.freight_access_history), 3, "Grant, profile change and revoke are audited.")


	var/duplicate_link = "unit_test_ambiguous_[REF(src)]"
	var/turf/duplicate_tile = get_step(lower, NORTH)
	TEST_ASSERT_NOTNULL(duplicate_tile, "The fixture needs another tile on the lower deck.")
	var/obj/machinery/camera/freight_contract/duplicate_first = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/camera/freight_contract/duplicate_second = allocate(__IMPLIED_TYPE__, duplicate_tile)
	duplicate_first.cargo_link = duplicate_link
	duplicate_second.cargo_link = "inactive_[duplicate_link]"
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(duplicate_link, lower.z), duplicate_first, "Prime the unique camera cache.")
	duplicate_second.cargo_link = duplicate_link
	TEST_ASSERT(!entity.get_freight_camera_for_deck(duplicate_link, lower.z, TRUE), "Two cameras on the same deck must be rejected as ambiguous.")
	var/list/ambiguous_decks = entity.get_freight_camera_decks(duplicate_link)
	TEST_ASSERT(!(lower.z in ambiguous_decks), "An ambiguous deck must not be offered by the PDA selector.")

/// Only the camera's sight response is controlled. All hull and tile checks are real.
/obj/machinery/camera/freight_contract/unit_test_visibility
	var/alist/test_sight = alist()

/obj/machinery/camera/freight_contract/unit_test_visibility/can_see()
	return test_sight.Copy()

/// Switching PDA tabs may reduce data work but never grants permissions.
/datum/unit_test/freight_manager_page_subscription/Run()
	TEST_ASSERT(overmap_freight_manager_page_allowed("overview", FALSE), "Every authorized viewer can open the overview.")
	TEST_ASSERT(overmap_freight_manager_page_allowed("camera", FALSE), "Viewers may inspect the camera.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("finance", FALSE), "Viewing logistics does not grant financial access.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("access", FALSE), "Financial viewing does not grant access management.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("finance", TRUE), "Even commanders use the dedicated bank for financial data.")
	TEST_ASSERT(overmap_freight_manager_page_allowed("access", TRUE), "A captain may subscribe to the access roster.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("invalid", TRUE), "Unknown pages fail closed.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed(null, TRUE), "Missing pages fail closed.")

/datum/unit_test/overmap_docking/freight_visibility/Run()
	var/turf/origin = get_turf(ship)
	var/turf/target = get_step(origin, NORTH)
	var/obj/machinery/camera/freight_contract/unit_test_visibility/camera = allocate(__IMPLIED_TYPE__, origin)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, origin)
	camera.test_sight += target
	TEST_ASSERT(console.camera_covers(target, ship, camera), "Initially the target appears in the cached view.")
	camera.test_sight = alist()
	TEST_ASSERT(console.camera_covers(target, ship, camera), "The display may retain the one-second snapshot.")
	TEST_ASSERT(!console.camera_covers(target, ship, camera, TRUE), "Critical operations must reject the target using current sight.")

/datum/unit_test/overmap_docking/freight_nested_removal/Run()
	var/turf/origin = get_turf(ship)
	var/obj/machinery/sleeper/medical = allocate(__IMPLIED_TYPE__, origin)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(medical)
	TEST_ASSERT(contract.check_validity(), "Onboard treatment must remain valid.")
	medical.forceMove(get_turf(bay))
	var/wait_deadline = world.time + (10 SECONDS)
	UNTIL(contract.status == "failed" || world.time >= wait_deadline)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Periodic audit must detect a passenger carried outside by medical equipment without UI or direct passenger movement.")

/datum/unit_test/overmap_docking/freight_packaging_history/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/failed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/failed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, failed)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "An active contract crate cannot be quoted.")
	failed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(failed_contract.status, "failed", "Opening a contract crate fails the original contract.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "Failed packaging stays protected.")
	qdel(failed_contract)
	TEST_ASSERT(!failed.freight_contract_ref, "Removing history must clear the old weak reference.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "The restriction does not depend on history.")
	var/obj/structure/closet/crate/freight_contract/completed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/completed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, completed)
	TEST_ASSERT(completed_contract.complete(FALSE), "A terminal completed record must be reachable without simulating a delivery payout.")
	completed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(completed, origin), 0, "A surviving completed package is not ordinary tare.")
	qdel(completed_contract)
	var/datum/export_report/quote = export_item_and_contents(completed, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += quote
	TEST_ASSERT(!length(quote.total_value), "Removing completed history must not unlock ordinary or pirate export.")

/datum/unit_test/overmap_docking/freight_recursive_export/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/outer = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner = allocate(__IMPLIED_TYPE__, origin)
	inner.forceMove(outer)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(inner)
	TEST_ASSERT(contract.check_validity(), "A nested passenger is still physically aboard.")
	var/datum/export_report/filtered = export_item_and_contents(outer, ignore_typecache = typecacheof(inner.type, only_root_path = TRUE))
	allocated += filtered
	TEST_ASSERT(!length(filtered.total_value) && !QDELETED(outer) && inner.loc == outer, "Ignoring a nested container for pricing must not hide its passenger.")
	var/datum/export_report/estimate = export_item_and_contents(outer, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT(!length(estimate.total_value), "Recursive quotes must reject a protected passenger and their containing object.")
	var/datum/export_report/actual = export_item_and_contents(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += actual
	TEST_ASSERT(!length(actual.total_value) && !QDELETED(outer) && !QDELETED(inner) && !QDELETED(passenger), "Recursive sale must neither pay nor delete a passenger through an ancestor.")
	contract.fail("Test terminal state")
	qdel(contract)
	var/datum/export_report/single = export_single_item(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += single
	TEST_ASSERT(!length(single.total_value) && passenger.loc == inner && inner.loc == outer && !QDELETED(outer), "Single-object export must also protect nested passengers after history removal.")
	var/obj/structure/closet/crate/freight_contract/freight_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/cargo_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, freight_cargo)
	cargo_contract.shipment_name = "Nested shipment"
	TEST_ASSERT(cargo_contract.create_freight_manifest(), "A freight crate issues its manifest.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = cargo_contract.attached_freight_manifest()
	TEST_ASSERT_NOTNULL(document, "The issued freight manifest is attached to the crate.")
	var/obj/structure/closet/crate/outer_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner_cargo = allocate(__IMPLIED_TYPE__, origin)
	inner_cargo.forceMove(outer_cargo)
	freight_cargo.forceMove(inner_cargo)
	TEST_ASSERT_EQUAL(cargo_contract.status, "failed", "Nesting material freight fails the active contract.")
	qdel(cargo_contract)
	var/datum/export_report/cargo_actual = export_item_and_contents(outer_cargo, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += cargo_actual
	TEST_ASSERT(!length(cargo_actual.total_value) && !QDELETED(outer_cargo) && !QDELETED(inner_cargo) && !QDELETED(freight_cargo) && !QDELETED(document), "Recursive sale must neither pay nor delete nested freight cargo and its manifest.")

/datum/unit_test/overmap_docking/freight_board_independence/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/first_board = entity.freight_board("Nanotrasen", list("Donk Co."))
	var/list/second_board = entity.freight_board("Donk Co.", list("Nanotrasen"))
	TEST_ASSERT(first_board != second_board, "Each corporation owns an independent board.")
	var/list/original_ids = list()
	for(var/list/offer in first_board["offers"])
		original_ids += offer["id"]
	// Expire one unreserved offer: only that slot is replaced, the board itself and the rest stay.
	var/list/expired_offer = first_board["offers"][1]
	var/expired_id = expired_offer["id"]
	expired_offer["expires_at"] = world.time
	TEST_ASSERT(entity.freight_board("Nanotrasen", list("Donk Co.")) == first_board, "An expired offer must not regenerate the whole board.")
	var/preserved = 0
	for(var/list/offer in first_board["offers"])
		if(offer["id"] == expired_id)
			continue
		for(var/original_id in original_ids)
			if(original_id == offer["id"])
				preserved++
				break
	TEST_ASSERT_EQUAL(preserved, length(original_ids) - 1, "Only the expired offer was replaced.")
	TEST_ASSERT_EQUAL(length(first_board["offers"]), length(original_ids), "The board refills to its full candidate pool.")
	// A reserved offer survives its own expiry until the reservation ends.
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, get_turf(ship)), "The first corporation must retain its reservation.")
	offer["expires_at"] = world.time
	entity.freight_board("Nanotrasen", list("Donk Co."))
	var/still_present = FALSE
	for(var/list/candidate in first_board["offers"])
		if(candidate["id"] == offer["id"])
			still_present = TRUE
			break
	TEST_ASSERT(still_present, "A reservation pins its own offer past expiry.")
	entity.release_freight_offer(offer["id"], TRUE)
	entity.freight_board("Nanotrasen", list("Donk Co."))
	still_present = FALSE
	for(var/list/candidate in first_board["offers"])
		if(candidate["id"] == offer["id"])
			still_present = TRUE
			break
	TEST_ASSERT(!still_present, "The expired offer is replaced once its reservation is released.")

/datum/unit_test/overmap_docking/freight_accept_and_payout/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/list/board = seed_freight_slots("crate", 1)
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT_EQUAL(offer["kind"], "crate", "The seeded cargo offer must be available.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "The production reservation must succeed.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	var/expected_reward = offer["reward"]
	var/expected_express = !!offer["express"]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	crate.anchored = TRUE
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The real acceptance transaction must register an ordinary cargo contract.")
	entity.release_freight_offer(offer["id"], TRUE, token)
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT_NOTNULL(contract, "Acceptance must register its exact payload.")
	TEST_ASSERT(!crate.sender_trap, "A neutral sender must never substitute the cargo.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest = crate.manifest?.resolve()
	TEST_ASSERT_NOTNULL(manifest, "Accepted cargo crates receive an attached transport invoice.")
	TEST_ASSERT_EQUAL(manifest.order_id, contract.freight_waybill_number, "The invoice must carry the issued waybill number.")
	TEST_ASSERT_EQUAL(manifest.freight_fields["Номер контракта"], contract.operation_id, "The printed contract ID matches the ledger.")
	TEST_ASSERT_EQUAL(manifest.freight_fields["Тариф"], "[expected_reward] кредитов", "The invoice shows the quoted tariff.")
	TEST_ASSERT_EQUAL(manifest.order_cost, 0, "Freight invoices must not carry a refundable supply order value.")
	TEST_ASSERT(contract.freight_manifest_matches(manifest), "The issued paper must pass the receiving terminal check.")
	TEST_ASSERT_EQUAL(manifest.loc, crate, "The invoice is attached inside the crate and exposed by its manifest overlay.")
	TEST_ASSERT(!overmap_freight_payload_has_unexpected_contents(crate), "The attached invoice is not treated as unauthorized cargo.")
	contract.incident = null
	contract.incident_deadline = null
	TEST_ASSERT_EQUAL(contract.express, expected_express, "The server-generated urgency survives acceptance.")
	TEST_ASSERT_EQUAL(contract.reward, expected_reward, "The quoted reward survives acceptance.")
	TEST_ASSERT_EQUAL(contract.deadline - world.time, expected_express ? (10 MINUTES) : (20 MINUTES), "The generated modifier determines the deadline.")
	TEST_ASSERT(!contract.accepting && contract.deadline_timer && contract.audit_timer, "A committed contract owns the real lifecycle timers.")
	TEST_ASSERT_EQUAL(board["used"], 1, "Acceptance consumes one offer.")
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The consumed offer cannot create another contract.")
	TEST_ASSERT_EQUAL(entity.active_freight_contract_count(), 1, "Only one active contract may exist.")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The fixture needs propulsion.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The real ship must dock before settlement.")
	var/datum/overmap/sector/space/sector = navigation.sector
	TEST_ASSERT(istype(sector), "The fixture must use a space sector.")
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, counter)
	core.hub_id = "freight_payout_[REF(src)]"
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	terminal.hub_id = core.hub_id
	core.power_change()
	terminal.power_change()
	core.set_is_operational(TRUE)
	terminal.set_is_operational(TRUE)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, get_step(counter, NORTH))
	var/mob/living/carbon/human/consistent/operator = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/turf/payment_tile = get_turf(console)
	TEST_ASSERT_EQUAL(entity.freight_current_outpost(), "Donk Co.", "The shared ship service resolves the physical receiving terminal without a console.")
	TEST_ASSERT_EQUAL(overmap_freight_core_at_level(counter.z), core, "The unique core warms the cache.")
	TEST_ASSERT_EQUAL(overmap_freight_terminal_at_level(counter.z), terminal, "The unique terminal warms the cache.")
	var/obj/machinery/trade_hub_core/duplicate_core = allocate(__IMPLIED_TYPE__, counter)
	duplicate_core.hub_id = "[core.hub_id]_duplicate"
	TEST_ASSERT(!overmap_freight_core_at_level(counter.z, TRUE), "A fresh core lookup rejects a duplicate even after warming its cache.")
	TEST_ASSERT(!entity.freight_current_outpost(TRUE), "A duplicate core makes the node unavailable to critical operations.")
	qdel(duplicate_core)
	TEST_ASSERT_EQUAL(overmap_freight_core_at_level(counter.z, TRUE), core, "Removing the duplicate restores the unique core.")
	var/obj/machinery/computer/trade_hub/duplicate_terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	duplicate_terminal.hub_id = core.hub_id
	TEST_ASSERT(!overmap_freight_terminal_at_level(counter.z, TRUE), "A fresh terminal lookup rejects a duplicate even after warming its cache.")
	TEST_ASSERT(!entity.freight_current_outpost(TRUE), "A duplicate terminal makes the node unavailable to critical operations.")
	qdel(duplicate_terminal)
	TEST_ASSERT_EQUAL(entity.freight_current_outpost(TRUE), "Donk Co.", "Removing the duplicate restores the trade node.")
	contract.settling = TRUE
	TEST_ASSERT_EQUAL(console.current_outpost(navigation), "Donk Co.", "The console delegates to the shared service.")
	var/list/overview = entity.freight_manager_nodes(FALSE, FALSE, "Donk Co.", 1)
	TEST_ASSERT(overview == entity.freight_manager_nodes(FALSE, TRUE, "Donk Co.", 1), "The overview is shared across viewers in one tick.")
	TEST_ASSERT(entity.freight_manager_nodes(TRUE, FALSE, "Donk Co.", 1) != entity.freight_manager_nodes(TRUE, TRUE, "Donk Co.", 1), "Offer readiness is isolated by permission.")
	entity.invalidate_freight_route_cache()
	TEST_ASSERT(overview != entity.freight_manager_nodes(FALSE, FALSE, "Donk Co.", 1), "Navigation changes discard cached views immediately.")
	var/list/trade_nodes = entity.freight_trade_nodes(console)
	var/list/donk_node
	for(var/list/node as anything in trade_nodes)
		if(node["name"] == "Donk Co." && node["current"])
			donk_node = node
	TEST_ASSERT_NOTNULL(donk_node, "The connected trade node is visible through the native communications-range check.")
	TEST_ASSERT(donk_node["current"] && donk_node["connected"], "The physically docked node is marked as the current connected node.")
	TEST_ASSERT(islist(donk_node["offers"]) && islist(donk_node["routes"]), "The remote node card carries informational offers and routes.")

	TEST_ASSERT(entity.commit_freight_delivery(operator, contract, navigation, get_turf(crate)), "The ship-owned settlement used by both interfaces must deliver the registered payload.")
	TEST_ASSERT(QDELETED(crate), "Delivery consumes the delivered crate.")
	TEST_ASSERT(!QDELETED(manifest) && isturf(manifest.loc), "The stamped waybill stays behind as paper.")
	TEST_ASSERT_EQUAL(contract.status, "completed", "The delivered crate must have a closed contract.")
	var/datum/bank_account/remote/freight_account = entity.get_freight_account()
	TEST_ASSERT_NOTNULL(freight_account, "The ship owns a dedicated freight account.")
	TEST_ASSERT(!freight_account.add_to_accounts, "The ship account is not registered as a personal or station account.")
	TEST_ASSERT(isnull(freight_account.account_id) && isnull(freight_account.pay_token), "The ship account has no public account ID or payment token.")
	TEST_ASSERT_EQUAL(freight_account.account_balance, expected_reward, "The delivered reward is credited to the ship account.")
	TEST_ASSERT_EQUAL(length(entity.freight_finance_history), 1, "The ship ledger records one delivery.")
	var/list/transaction = entity.freight_finance_history[1]
	TEST_ASSERT_EQUAL(transaction["amount"], expected_reward, "The ledger records the contract reward.")
	TEST_ASSERT_EQUAL(transaction["balance"], expected_reward, "The ledger records the resulting balance.")
	TEST_ASSERT_EQUAL(transaction["source"], "Nanotrasen", "The ledger records the issuing corporation.")
	TEST_ASSERT_EQUAL(transaction["destination"], "Donk Co.", "The ledger records the receiving corporation.")
	TEST_ASSERT_EQUAL(transaction["contract"], contract.payload_name, "The ledger records the delivered payload.")
	TEST_ASSERT(contract.reward_paid, "Payment is marked on the contract independently of the retained ledger.")
	TEST_ASSERT(!entity.pay_freight_contract(contract), "A repeated payment request cannot credit the same contract twice.")
	var/obj/item/holochip/payment = locate(/obj/item/holochip) in payment_tile
	TEST_ASSERT(!payment, "Ship-account settlement does not create physical cash.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "Delivery raises the issuing standing exactly once.")
	var/obj/structure/closet/crate/freight_contract/outage_crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/outage_contract = allocate(__IMPLIED_TYPE__, entity, sector, "Nanotrasen", "Donk Co.", "crate", 500, outage_crate)
	terminal.panel_open = TRUE
	TEST_ASSERT(entity.freight_destination_outage(outage_contract), "The docked destination remains identifiable when its terminal is unavailable.")
	TEST_ASSERT(outage_contract.resolve_freight_deadline(), "An intact delivery at an offline destination may close.")
	TEST_ASSERT_EQUAL(outage_contract.status, "failed", "An unavailable destination cannot be paid as a completed delivery.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "An outage at the actual destination does not penalize the carrier.")
	TEST_ASSERT(!outage_contract.reward_paid, "An unavailable destination never grants a fare.")
	terminal.panel_open = FALSE
	TEST_ASSERT(!entity.commit_freight_delivery(operator, contract, navigation, payment_tile), "A repeated settlement cannot pay again.")
	TEST_ASSERT_EQUAL(freight_account.account_balance, expected_reward, "Repeated settlement cannot change the ship balance.")
	TEST_ASSERT_EQUAL(length(entity.freight_finance_history), 1, "Repeated settlement cannot duplicate the ledger entry.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "Repeated settlement cannot change standing.")

/datum/unit_test/overmap_docking/freight_accept_expiry/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/list/board = seed_freight_slots("passenger", 1)
	var/list/pool = board["offers"]
	var/list/offer
	for(var/list/candidate as anything in pool)
		if(candidate["kind"] == "passenger")
			offer = candidate
			break
	TEST_ASSERT_NOTNULL(offer, "The pool must contain a passenger offer.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "The passenger offer must reserve its slot.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	deltimer(reservation["timer"])
	reservation["timer"] = addtimer(CALLBACK(entity, TYPE_PROC_REF(/datum/overmap/ship, expire_freight_reservation), offer["id"], token), 1, TIMER_STOPPABLE)
	var/wait_deadline = world.time + (10 SECONDS)
	UNTIL(!entity.freight_pending || world.time >= wait_deadline)
	TEST_ASSERT(!entity.freight_pending && !entity.freight_reservations[offer["id"]], "Actual timeout releases an unfinished poll.")
	var/mob/living/carbon/human/consistent/body = allocate(__IMPLIED_TYPE__, origin)
	var/mob/dead/observer/observer = allocate(__IMPLIED_TYPE__)
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, body, observer), "The expired async worker cannot commit.")
	TEST_ASSERT_EQUAL(board["used"], 0, "Timeout must not consume an offer.")
	TEST_ASSERT_EQUAL(entity.active_freight_contract_count(), 0, "Timeout must not register a contract.")
	entity.freight_passenger_retry_at = 0
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "The same offer can be retried after cooldown.")
	var/list/new_reservation = entity.freight_reservations[offer["id"]]
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, body, observer), "The old token cannot use the new reservation.")
	entity.release_freight_offer(offer["id"], FALSE, token)
	TEST_ASSERT(entity.freight_reservations[offer["id"]] == new_reservation, "The old worker cannot release a newer reservation.")
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, new_reservation["token"], body, observer), "A disconnected volunteer cannot create an accepted passenger.")
	entity.release_freight_offer(offer["id"], FALSE, new_reservation["token"])
	discard_unowned_freight_payload(body)
	TEST_ASSERT(QDELETED(body) && (offer in pool) && !board["used"], "Failed acceptance removes only the unowned body and keeps the offer.")
	TEST_ASSERT(!entity.freight_pending && !length(entity.freight_reservations), "All reservation resources are released.")
	TEST_ASSERT(entity.freight_passenger_retry_at < world.time + (1 MINUTES), "A technical failure must not impose a full poll cooldown.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 50, "Uncommitted acceptance cannot penalize reputation.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation
	var/obj/structure/closet/crate/freight_contract/removed_crate
	var/datum/overmap_freight_contract/removed_contract

/datum/unit_test/overmap_docking/freight_cancelled_relocation/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/retained = allocate(__IMPLIED_TYPE__, origin)
	retained.anchored = TRUE
	var/datum/overmap_freight_contract/retained_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, retained)
	removed_crate = allocate(__IMPLIED_TYPE__, get_step(origin, NORTH))
	removed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, removed_crate)
	ship.preflight_action = CALLBACK(src, PROC_REF(remove_during_preflight))
	TEST_ASSERT(!navigation.dock(instant = TRUE), "The real native approach must cancel.")
	TEST_ASSERT(!navigation.relocating && !navigation.berth_operation, "The cancelled worker must release its navigation state.")
	TEST_ASSERT_EQUAL(retained_contract.status, "active", "A crate still aboard cannot fail merely because a move cancelled.")
	TEST_ASSERT_EQUAL(removed_contract.status, "failed", "The relocation boundary immediately checks the removed crate.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 35, "Only the removed cargo incurs a penalty.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation/proc/remove_during_preflight()
	TEST_ASSERT(navigation.relocating && navigation.berth_operation, "The native preflight must own the relocation lock.")
	removed_crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(removed_contract.status, "active", "Intermediate relocation membership is not authoritative.")
	navigation.berth_operation.finish()


/// The hijack is attributed to the passenger who actually starts the native jump.
/datum/unit_test/overmap_docking/freight_hijack_jump/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/datum/overmap/sector/space/origin = navigation.sector
	origin.id = "unit_test_freight_hijack_origin"
	origin.ready = TRUE
	var/datum/overmap/sector/space/destination = allocate(__IMPLIED_TYPE__)
	destination.id = "unit_test_freight_hijack_destination"
	destination.ready = TRUE
	TEST_ASSERT(SSovermap.register_sector(origin), "Register the hijack origin.")
	TEST_ASSERT(SSovermap.register_sector(destination), "Register the hijack destination.")
	origin.jump_routes = list(destination.id)
	var/datum/overmap/site/space/jump_point/point = allocate(__IMPLIED_TYPE__)
	point.id = "unit_test_freight_hijack_point"
	point.sector_x = navigation.motion.sector_x + 100000
	point.sector_y = navigation.motion.sector_y
	origin.jump_points += point
	origin.sites[point.id] = point
	var/obj/machinery/overmap_bluespace_drive/drive = allocate(__IMPLIED_TYPE__, get_turf(ship))
	drive.charges = 2
	drive.connect_to_shuttle(TRUE, ship)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	passenger.mind_initialize()
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, origin, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	var/datum/antagonist/freight_agent/agent = allocate(__IMPLIED_TYPE__)
	agent.owner = passenger.mind
	agent.operation = "hijack"
	agent.hostile = TRUE
	agent.mission = new /datum/objective
	agent.arrival = new /datum/objective
	agent.objectives += list(agent.mission, agent.arrival)
	contract.passenger_agent = WEAKREF(agent)
	contract.hostile_passenger = TRUE
	TEST_ASSERT(!entity.freight_hijack_contract_for(passenger), "An ordinary ticket never permits hijacking, even with a forced objective.")
	contract.express = TRUE
	TEST_ASSERT_EQUAL(entity.freight_hijack_contract_for(passenger), contract, "Only the actual hostile passenger owns the hijack.")
	TEST_ASSERT(!navigation.request_jump(destination.id, passenger), "A hijack cannot start outside a jump point.")
	TEST_ASSERT(!agent.mission.completed, "Reaching or controlling the helm is not success.")
	point.sector_x = navigation.motion.sector_x
	TEST_ASSERT(navigation.request_jump(destination.id), "An ordinary jump without the passenger's order can start.")
	TEST_ASSERT(!navigation.jump.freight_hijack_ref, "An unrelated pilot must never retire the hull.")
	navigation.cancel_jump()
	TEST_ASSERT(navigation.request_jump(destination.id, passenger), "A real passenger-initiated jump can start at the point.")
	TEST_ASSERT_EQUAL(navigation.jump.freight_hijack_ref?.resolve(), contract, "The exact contract is bound to the jump.")
	navigation.cancel_jump()
	TEST_ASSERT(!agent.mission.completed && !agent.arrival.completed, "Cancelling the warmup cannot complete the objectives.")
	TEST_ASSERT_EQUAL(drive.charges, 2, "Cancellation cannot spend a charge.")
	TEST_ASSERT(navigation.request_jump(destination.id, passenger), "The hijacker may retry.")
	var/obj/item/restraints/handcuffs/cuffs = allocate(__IMPLIED_TYPE__, passenger)
	passenger.set_handcuffed(cuffs)
	TEST_ASSERT(!navigation.jump.finish(), "Handcuffs prevent a hostile passenger from retiring the ship.")
	passenger.set_handcuffed(null)
	TEST_ASSERT(!QDELETED(ship) && !agent.mission.completed, "A failed hijack leaves the physical ship and objective intact.")
	TEST_ASSERT_EQUAL(drive.charges, 2, "A rejected hijack must not spend a charge.")
	TEST_ASSERT(navigation.request_jump(destination.id, passenger), "The released hijacker may attempt another jump.")
	var/turf/outside_tile
	for(var/turf/candidate as anything in ship.return_turfs())
		if(candidate == get_turf(ship))
			continue
		outside_tile = candidate
		break
	TEST_ASSERT_NOTNULL(outside_tile, "The hull rectangle needs another tile beside the anchor.")
	outside_tile.change_area(get_area(outside_tile), navigation.exterior)
	var/mob/living/carbon/human/consistent/outsider = allocate(/mob/living/carbon/human/consistent, outside_tile)
	outsider.mind_initialize()
	var/ship_id = ship.shuttle_id
	TEST_ASSERT(navigation.jump.finish(), "Completing the native jump retires the hijacked vessel.")
	TEST_ASSERT(agent.mission.completed && agent.arrival.completed, "Successful retirement completes both objectives.")
	TEST_ASSERT(QDELETED(ship), "The native physical hull must be retired.")
	TEST_ASSERT(!QDELETED(outsider) && get_turf(outsider) == outside_tile && outsider.mind?.current == outsider, "A living mob outside the hull area must not be retired with the vessel.")
	TEST_ASSERT(!outsider.mind?.force_escaped, "An exterior bystander must not be marked as escaped.")
	TEST_ASSERT_NULL(get_turf(passenger), "A real hull occupant is stowed with the retired vessel.")
	TEST_ASSERT_NULL(origin.get_ship_navigation(ship_id), "The retired hull disappears from the departure map.")
	TEST_ASSERT_NULL(destination.get_ship_navigation(ship_id), "The retired hull must not appear in another playable system.")

/// Manual transport must not be eligible for the old camera settlement path.
/datum/unit_test/overmap_docking/freight_manual_transport/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manually carried shipment is valid aboard the assigned hull.")
	var/mob/living/carbon/human/consistent/operator = allocate(__IMPLIED_TYPE__, origin)
	contract.settling = TRUE
	TEST_ASSERT(!entity.commit_freight_delivery(operator, contract, navigation, origin), "The camera path must never settle a manual shipment.")
	contract.settling = FALSE
	TEST_ASSERT(!contract.reward_paid, "An invalid camera delivery cannot pay.")
	crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(contract.status, "failed", "A manual shipment off the ship in free flight is lost.")

/// Regression: a manual shipment spawned at the source terminal must stay valid before boarding.
/// Destination-only off-hull validity failed such contracts immediately at acceptance.
/datum/unit_test/overmap_docking/freight_manual_source_pickup/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The fixture ship must dock at the source node.")
	var/datum/overmap/sector/space/sector = navigation.sector
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/turf/pickup = get_step(counter, NORTH)
	pickup = pickup.ChangeTurf(/turf/open/floor/plating, pickup.baseturfs, CHANGETURF_NO_AREA_CHANGE)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, pickup)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, sector, "Donk Co.", "Ol Corp", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manual shipment awaiting pickup at the source node remains valid ([contract.status]: [contract.failure_reason]).")
	TEST_ASSERT_EQUAL(contract.status, "active", "Source-node pickup must not fail the contract.")

/// A passenger reservation may move to another safe tile, but never onto a different order.
/datum/unit_test/overmap_docking/freight_passenger_placement/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, counter)
	var/turf/original = get_step(counter, NORTH)
	var/turf/alternate = get_step(counter, EAST)
	for(var/turf/tile as anything in list(original, alternate))
		var/turf/open/floor/floor = tile.ChangeTurf(/turf/open/floor/plating, flags = CHANGETURF_NO_AREA_CHANGE)
		floor.air.temperature = 293
		floor.air.moles[/datum/gas/oxygen] = 22
		floor.air.moles[/datum/gas/nitrogen] = 82
	var/list/offer = list("id" = "boarding", "kind" = "passenger", "slot" = "1")
	TEST_ASSERT(entity.reserve_freight_offer("Donk Co.", offer, original, TRUE), "The first safe tile should be reserved.")
	allocate(/obj/item/pen, original)
	TEST_ASSERT_EQUAL(entity.manual_freight_spawn_tile("passenger", terminal, "boarding"), alternate, "An occupied tile must not waste a volunteer.")
	TEST_ASSERT(entity.reserve_freight_offer("Donk Co.", list("id" = "cargo", "kind" = "crate", "slot" = "2"), alternate, TRUE), "The other operation can reserve the alternate tile.")
	TEST_ASSERT_NULL(entity.manual_freight_spawn_tile("passenger", terminal, "boarding"), "Never use another order's reservation.")
	entity.release_freight_offer("boarding", FALSE)
	entity.release_freight_offer("cargo", FALSE)

/// A cuffed hostile passenger can be surrendered at the destination terminal without a detention area.
/datum/unit_test/overmap_docking/freight_manual_hostile_surrender/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	contract.manual_transport = TRUE
	contract.hostile_passenger = TRUE
	var/obj/item/restraints/handcuffs/cuffs = allocate(__IMPLIED_TYPE__, passenger)
	passenger.set_handcuffed(cuffs)
	TEST_ASSERT_EQUAL(contract.deadline - world.time, 40 MINUTES, "Standard passenger contracts have a forty-minute deadline.")
	TEST_ASSERT(contract.hostile_is_detained(passenger), "Handcuffs detain the passenger without a special area.")
	TEST_ASSERT(contract.check_validity(), "A cuffed prisoner remains a valid live contract aboard the ship.")
	// The fixture has no walls. Secure the passenger against pressure changes during native docking.
	var/obj/structure/chair/seat = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(seat.buckle_mob(passenger, force = TRUE), "The prisoner must remain aboard during the manoeuvre.")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The fixture requires propulsion.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The ship must dock at the destination.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Docking alone must not surrender a cuffed passenger ([contract.failure_reason]).")
	seat.unbuckle_mob(passenger, force = TRUE)
	var/datum/overmap/sector/space/sector = navigation.sector
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, counter)
	core.hub_id = "freight_surrender_[REF(src)]"
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	terminal.hub_id = core.hub_id
	core.power_change()
	terminal.power_change()
	core.set_is_operational(TRUE)
	terminal.set_is_operational(TRUE)
	var/turf/drop_tile = get_step(counter, NORTH)
	TEST_ASSERT_NOTNULL(drop_tile, "The terminal needs a free adjacent floor tile.")
	drop_tile = drop_tile.ChangeTurf(/turf/open/floor/plating, drop_tile.baseturfs, CHANGETURF_NO_AREA_CHANGE)
	passenger.forceMove(drop_tile)
	passenger.set_handcuffed(null)
	TEST_ASSERT(!entity.manual_freight_hostile_surrender_valid(contract, terminal), "An uncuffed hostile passenger cannot be surrendered as a prisoner.")
	var/obj/item/restraints/handcuffs/reapplied_cuffs = allocate(__IMPLIED_TYPE__, passenger)
	passenger.set_handcuffed(reapplied_cuffs)
	contract.deadline = world.time - 1
	TEST_ASSERT(contract.hostile_is_detained(passenger), "A cuffed prisoner remains detained after being carried to the trade node.")
	TEST_ASSERT(contract.check_validity(), "The prisoner is not failed by the ordinary delivery deadline.")
	TEST_ASSERT(entity.manual_freight_hostile_surrender_valid(contract, terminal), "A live cuffed prisoner at the destination terminal is eligible for surrender.")
	var/mob/living/carbon/human/consistent/operator = allocate(/mob/living/carbon/human/consistent, get_turf(ship))
	TEST_ASSERT(entity.finish_hostile_prisoner_handoff(operator, contract, terminal, null, entity.manual_freight_context(TRUE)), "The trade terminal accepts the cuffed prisoner.")
	TEST_ASSERT(QDELETED(passenger), "A surrendered prisoner is removed only after the paid handoff succeeds.")
	TEST_ASSERT_EQUAL(contract.status, "neutralized", "Surrender neutralizes the hostile contract.")
	TEST_ASSERT(contract.reward_paid, "Arresting and surrendering the hostile passenger pays the full fare.")
	TEST_ASSERT(contract.detention_bonus_paid, "The detention bonus is recorded separately.")
	TEST_ASSERT_EQUAL(contract.reward, 800, "The full passenger fare is retained.")
	TEST_ASSERT_EQUAL(contract.detention_bonus_amount, 400, "The arrest bonus is fifty percent of the passenger fare.")
	TEST_ASSERT_EQUAL(contract.fare_before_rating, 800, "The finance record retains the original fare.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, 1200, "The ship account receives the full fare and arrest bonus exactly once.")
	var/expected_standing_delta = 5 + round(5 * 0.5)
	TEST_ASSERT_EQUAL(contract.reputation_delta, expected_standing_delta, "Detention grants the unrated standing reward plus a fifty-percent bonus, rounded by DM.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50 + expected_standing_delta, "The ship receives the combined standing reward.")
	TEST_ASSERT(!entity.complete_manual_hostile_surrender(contract, terminal), "A neutralized criminal cannot be rewarded twice.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, 1200, "Repeated surrender cannot pay the fare or bonus again.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50 + expected_standing_delta, "Repeated surrender cannot award additional standing.")

/datum/unit_test/overmap_docking/ship_bank/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT_NULL(entity.get_freight_account(), "Unconfigured hulls have no private account.")
	ship.ship_bank = TRUE
	var/mob/living/carbon/human/consistent/captain = allocate(__IMPLIED_TYPE__, get_turf(ship))
	captain.mind_initialize()
	var/datum/job/role = SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander)
	captain.mind.set_assigned_role(role)
	ship.record_away_crew(captain.mind)
	var/obj/item/modular_computer/pda/crew/generic_device = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT_NULL(generic_device.find_file_by_name("ship_bank"), "Station PDA presets must not include banking.")
	var/obj/item/modular_computer/pda/crew/patrol/device = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT_NULL(device.find_file_by_name("ship_bank"), "Patrol PDAs receive banking only on assignment.")
	TEST_ASSERT_NULL(device.find_file_by_name("freight_manager"), "Patrol PDAs must not be freight carrier presets.")
	captain.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(captain.equip_to_slot_if_possible(device, ITEM_SLOT_LPOCKET), "The patrol PDA must be equipped before job setup.")
	role.after_spawn(captain, null)
	var/datum/computer_file/program/ship_bank/bank = device.find_file_by_name("ship_bank")
	TEST_ASSERT_NOTNULL(bank, "The patrol commander receives banking without a freight licence.")
	TEST_ASSERT_EQUAL(bank.bank_ship(captain), entity, "The assigned commander can use the onboard bank.")
	var/datum/bank_account/personal = entity.freight_personal_account_for(captain)
	allocated += personal
	personal.account_balance = 500
	TEST_ASSERT(entity.deposit_ship_funds(captain, 300), "The commander can fund the patrol ship.")
	TEST_ASSERT(!entity.deposit_ship_funds(captain, 300), "Overdrafts must fail.")
	TEST_ASSERT_EQUAL(personal.account_balance, 200, "Only the successful deposit debits the commander.")
	var/mob/living/carbon/human/consistent/member = allocate(__IMPLIED_TYPE__, get_turf(ship))
	member.mind_initialize()
	device.forceMove(member)
	TEST_ASSERT_NULL(bank.bank_ship(member), "Possession of a crew PDA does not grant station staff access.")
	ship.record_away_crew(member.mind)
	TEST_ASSERT_NOTNULL(entity.freight_finance_data(member.mind), "Registered crew can read the ledger by default.")
	var/list/payroll = entity.freight_access_data(member.mind, bank = TRUE)
	TEST_ASSERT(payroll && !payroll["canManageAccess"] && !payroll["members"][1]["permissions"], "Payroll does not expose permission controls or grants.")
	TEST_ASSERT(entity.configure_freight_payroll(member.mind, null, 250), "Crew can configure payroll by default.")
	TEST_ASSERT(!entity.set_ship_permissions(member.mind, REF(captain.mind), list(), TRUE), "Only the commander can change bank rights.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list(), TRUE), "The captain may revoke all banking rights.")
	TEST_ASSERT_NULL(entity.freight_finance_data(member.mind), "Revocation hides the ledger.")
	TEST_ASSERT(!entity.pay_freight_bonus(member.mind, REF(captain.mind), 100), "Revocation blocks payouts.")
	TEST_ASSERT(!entity.set_ship_permissions(captain.mind, REF(member.mind), list("PAYROLL"), TRUE), "Payroll requires ledger access.")
	TEST_ASSERT(!entity.set_ship_permissions(captain.mind, REF(member.mind), list("FINANCE_VIEW"), FALSE), "Logistics cannot grant financial rights.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list("FINANCE_VIEW"), TRUE), "The commander can delegate bank viewing.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list(), FALSE), "Logistics can be revoked separately.")
	TEST_ASSERT(!entity.freight_has_permission(member.mind, "VIEW") && entity.freight_finance_data(member.mind), "Revoking logistics preserves financial access.")
	TEST_ASSERT(!entity.configure_freight_payroll(member.mind, null, 100), "A viewer cannot edit payroll.")
	TEST_ASSERT(entity.configure_freight_payroll(captain.mind, null, 100), "Patrol can set a salary fund.")
	TEST_ASSERT(entity.configure_freight_payroll(captain.mind, REF(captain.mind), 50), "Assign a share.")
	entity.issue_freight_payroll()
	TEST_ASSERT(entity.pay_freight_bonus(captain.mind, REF(captain.mind), 100), "Patrol can pay bonuses.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, 150, "Salary and bonus debit the funded ship.")
	TEST_ASSERT_EQUAL(personal.account_balance, 350, "Crew pay reaches the personal account.")
	var/balance_before_dead_bonus = entity.get_freight_account().account_balance
	member.death()
	TEST_ASSERT(!entity.pay_freight_bonus(captain.mind, REF(member.mind), 100), "A dead crew member cannot receive a ship bonus.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, balance_before_dead_bonus, "A rejected bonus does not debit the ship.")
	TEST_ASSERT(!entity.freight_board("Nanotrasen"), "Bank access does not enable freight.")

/datum/unit_test/overmap_docking/freight_objective_transfer/Run()
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/replacement = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	ship.record_away_crew(crew.mind)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	var/datum/antagonist/freight_agent/agent = allocate(__IMPLIED_TYPE__)
	contract.passenger_agent = WEAKREF(agent)
	contract.configure_hostile_agent(agent, passenger)
	TEST_ASSERT_EQUAL(agent.operation, "murder", "The only eligible objective targets the crew member.")
	crew.mind.transfer_to(replacement)
	crew.death()
	TEST_ASSERT(!contract.objective_death_seen, "The old body no longer counts.")
	replacement.death()
	TEST_ASSERT(contract.objective_death_seen, "The new body's death must be recorded immediately.")

/// A hidden hostile passenger without detention uses the same neutral public handoff as a civilian.
/datum/unit_test/overmap_docking/freight_hidden_hostile_handoff/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	passenger.mind_initialize()
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	contract.manual_transport = TRUE
	contract.hostile_passenger = TRUE
	var/datum/antagonist/freight_agent/agent = allocate(__IMPLIED_TYPE__)
	agent.owner = passenger.mind
	agent.hostile = TRUE
	agent.mission = new /datum/objective
	agent.arrival = new /datum/objective
	contract.passenger_agent = WEAKREF(agent)
	TEST_ASSERT(contract.public_handoff_ready() && contract.manual_passenger_handoff_ready(), "A hidden hostile passenger shares the public handoff path.")
	var/balance_before = entity.get_freight_account().account_balance
	contract.settling = TRUE
	TEST_ASSERT(entity.finish_manual_passenger_delivery(null, contract, null, null, passenger, null), "A disconnected hidden hostile passenger settles neutrally like a civilian.")
	TEST_ASSERT_EQUAL(contract.status, "neutralized", "Neutral settlement closes the transport without revealing the role.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, balance_before + 800, "Neutral settlement pays the ordinary fare.")
	TEST_ASSERT(QDELETED(passenger), "Paid handoff removes the disconnected passenger without revealing the hidden role.")
	TEST_ASSERT(!contract.detention_bonus_paid && !agent.arrival.completed, "The hidden role objective and detention reward stay server-side.")

/datum/unit_test/overmap_docking/freight_ship_pass/Run()
	var/obj/item/card/id/card = allocate(/obj/item/card/id, get_turf(ship))
	card.access = list(ACCESS_CARGO, "freight_passenger")
	TEST_ASSERT(!card.set_freight_pass(ship, FALSE), "A stale revoke must be rejected.")
	TEST_ASSERT(!card.set_freight_pass(ship, TRUE), "An unknown hull grants nothing.")
	ship.area_type = /area/shuttle/overmap_ship/hermes
	var/original_id = ship.shuttle_id
	ship.shuttle_id = "trade_hermes_2"
	var/obj/docking_port/mobile/overmap_ship/other = allocate(/obj/docking_port/mobile/overmap_ship/unit_test_docking, get_turf(bay), list(get_area(bay)))
	other.area_type = ship.area_type
	TEST_ASSERT(card.set_freight_pass(ship, TRUE), "An additional Hermes can issue a pass.")
	TEST_ASSERT(!card.set_freight_pass(other, FALSE), "A different hull of the same type cannot revoke the pass.")
	TEST_ASSERT("hermes_engineer" in card.GetAccess(), "A full pass includes the engineering deck.")
	card.access -= "freight_passenger"
	card.access |= list(ACCESS_MEDICAL, "hermes")
	TEST_ASSERT("freight_passenger" in card.GetAccess(), "The full pass still covers the cabin.")
	TEST_ASSERT(card.set_freight_pass(ship, FALSE), "The issuer can remove the pass.")
	TEST_ASSERT(!card.set_freight_pass(ship, FALSE), "Repeated revoke must fail.")
	TEST_ASSERT(!("freight_passenger" in card.GetAccess()) && !("hermes_engineer" in card.GetAccess()), "Only temporary access expires.")
	TEST_ASSERT((ACCESS_MEDICAL in card.access) && (ACCESS_CARGO in card.access) && ("hermes" in card.access), "Independent changes must survive.")
	ship.area_type = /area/shuttle/overmap_ship/mule
	TEST_ASSERT(card.set_freight_pass(ship, TRUE) && (ACCESS_SYNDICATE in card.GetAccess()), "Mule access is ship specific.")
	TEST_ASSERT(!(ACCESS_CENT_SPECOPS in card.GetAccess()), "The Mule cannot issue patrol access.")
	var/obj/item/storage/wallet/wallet = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.forceMove(wallet)
	TEST_ASSERT(ACCESS_SYNDICATE in wallet.GetAccess(), "Wallets must include active passes.")
	wallet.forceMove(get_turf(bay))
	ship.shuttle_id = original_id
	qdel(other, force = TRUE)
	TEST_ASSERT(!(ACCESS_SYNDICATE in wallet.GetAccess()), "Wallets must not cache temporary access.")
	TEST_ASSERT(!(ACCESS_SYNDICATE in card.GetAccess()), "A Mule pass must not grant syndicate access outside the hull.")

/// Guest cabin access is separate from permanent permissions on the ID card.
/datum/unit_test/overmap_docking/freight_guest_pass/Run()
	var/obj/item/card/id/advanced/freight_passenger/passenger_card = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT("freight_passenger" in passenger_card.access, "The permanent passenger card owns its access.")
	TEST_ASSERT(passenger_card.set_freight_guest_pass(TRUE), "A guest pass can be issued to the permanent passenger card.")
	TEST_ASSERT(passenger_card.freight_guest_pass && ("freight_passenger" in passenger_card.GetAccess()), "Guest access is active while issued.")
	TEST_ASSERT(passenger_card.set_freight_guest_pass(FALSE), "The guest pass can be revoked.")
	TEST_ASSERT(!passenger_card.freight_guest_pass && ("freight_passenger" in passenger_card.access) && ("freight_passenger" in passenger_card.GetAccess()), "Revoking a guest pass preserves permanent card access.")
	var/obj/item/card/id/card = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.access = list(ACCESS_CARGO)
	TEST_ASSERT(!card.set_freight_guest_pass(2), "Invalid guest pass states are rejected.")
	TEST_ASSERT(card.set_freight_guest_pass(TRUE), "A generic card can receive a guest pass.")
	TEST_ASSERT(("freight_passenger" in card.GetAccess()) && (ACCESS_CARGO in card.GetAccess()), "Guest access is included dynamically.")
	TEST_ASSERT(!("freight_passenger" in card.access) && (ACCESS_CARGO in card.access), "Guest access does not mutate permanent card permissions.")
	var/obj/item/storage/wallet/wallet = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.forceMove(wallet)
	TEST_ASSERT("freight_passenger" in wallet.GetAccess(), "Wallets include a card's active guest pass.")
	TEST_ASSERT(card.set_freight_guest_pass(FALSE), "The guest pass can be revoked from a wallet.")
	TEST_ASSERT(!("freight_passenger" in wallet.GetAccess()) && (ACCESS_CARGO in wallet.GetAccess()), "Wallet access follows guest revocation without touching permanent permissions.")

/datum/unit_test/overmap_docking/freight_neutral_route/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	ship.freight_carrier = TRUE
	var/mob/living/carbon/human/consistent/first = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/second = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/lead = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, first)
	var/datum/overmap_freight_contract/next_trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, second)
	var/opening = entity.get_freight_account().account_balance
	lead.settling = TRUE
	next_trip.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(lead, first), "Neutral handoff settles.")
	TEST_ASSERT(QDELETED(first) && lead.trip_rating_locked, "An unrated handoff removes the passenger and closes feedback.")
	TEST_ASSERT(next_trip.route_bonus_pending, "Neutral handoff unlocks the companion fare.")
	TEST_ASSERT(entity.settle_unrated_passenger(next_trip, second), "The companion also disembarks without a rating.")
	TEST_ASSERT(!entity.settle_unrated_passenger(next_trip, second), "No double payment.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, opening + 1050, "Exactly one route bonus.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_neutralized, 2, "Both journeys counted exactly once.")

/datum/unit_test/overmap_docking/freight_manifest_export/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.shipment_name = "Test shipment"
	TEST_ASSERT(contract.create_freight_manifest(), "Issue the waybill.")
	var/obj/item/paper/document = contract.attached_freight_manifest()
	var/datum/export_report/report = export_item_and_contents(crate, delete_unsold = TRUE)
	allocated += report
	TEST_ASSERT(!QDELETED(crate) && !QDELETED(document) && document.loc == crate, "Export preserves the crate and its waybill.")

/// Companion fares and detention bonuses must compose in either settlement order.
/datum/unit_test/overmap_docking/freight_detention_route_bonus/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/mob/living/carbon/human/consistent/first = allocate(/mob/living/carbon/human/consistent, origin)
	var/mob/living/carbon/human/consistent/second = allocate(/mob/living/carbon/human/consistent, origin)
	var/datum/overmap_freight_contract/lead = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, first)
	var/datum/overmap_freight_contract/detained = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, second)
	detained.hostile_passenger = TRUE
	var/opening_balance = entity.get_freight_account().account_balance
	lead.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(lead, first), "The first companion journey settles.")
	TEST_ASSERT(detained.route_bonus_pending, "Delivering cargo first grants the later detention fare its companion bonus.")
	detained.settling = TRUE
	TEST_ASSERT(detained.neutralize_hostile("Detained", 0.5), "The detained passenger still receives the arrest payout.")
	TEST_ASSERT_EQUAL(detained.route_bonus, 50, "The companion supplement is recorded on the detention trip.")
	TEST_ASSERT_EQUAL(detained.reward, 850, "The ordinary detention payout includes the companion supplement.")
	TEST_ASSERT_EQUAL(detained.detention_bonus_amount, 400, "The arrest bonus stays half of the base fare, separate from the companion supplement.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, opening_balance + 1750, "The pairing pays the fare, route supplement and detention bonus once.")
	var/after_first_pair = entity.get_freight_account().account_balance
	var/mob/living/carbon/human/consistent/third = allocate(/mob/living/carbon/human/consistent, origin)
	var/mob/living/carbon/human/consistent/fourth = allocate(/mob/living/carbon/human/consistent, origin)
	var/datum/overmap_freight_contract/next_normal = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, third)
	var/datum/overmap_freight_contract/next_hostile = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, fourth)
	next_hostile.hostile_passenger = TRUE
	next_hostile.settling = TRUE
	TEST_ASSERT(next_hostile.neutralize_hostile("Detained first", 0.5), "The arrested passenger can settle before the companion trip.")
	TEST_ASSERT(next_normal.route_bonus_pending, "A detention payout unlocks the next active trip to the same node.")
	next_normal.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(next_normal, third), "The following companion trip settles.")
	TEST_ASSERT_EQUAL(next_normal.route_bonus, 50, "Settling the detention trip first still pays the following companion bonus.")
	TEST_ASSERT_EQUAL(next_normal.reward, 550, "The companion payout retains the supplement on the next trip.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, after_first_pair + 1750, "Both settlement orders yield the same total payout.")

/// Seized cargo still exposes actionable label and sorting hints after being redirected.
/datum/unit_test/overmap_docking/freight_seized_incident_examine/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.seized = TRUE
	contract.deadline = INFINITY
	contract.incident = "label"
	contract.label_code = 4387
	contract.incident_deadline = world.time + (60 SECONDS)
	var/label_notes = jointext(contract.freight_examine_notes(), "\n")
	TEST_ASSERT(findtext(label_notes, "4387"), "A seized label incident must retain its four-digit hint.")
	TEST_ASSERT(findtext(label_notes, "Перенаправленная партия"), "The resale note remains visible alongside the incident hint.")
	contract.incident = "sorting"
	contract.label_code = 4310
	contract.sorting_lamp = 2
	var/sorting_notes = jointext(contract.freight_examine_notes(), "\n")
	TEST_ASSERT(findtext(sorting_notes, "Секции слева направо: 4309, 4310, 4311"), "A seized sorting incident must retain its section numbers.")
	TEST_ASSERT(findtext(sorting_notes, "средняя"), "A seized sorting incident must identify the blinking lamp.")

/// Covert freight missions cannot target redirected cargo whose resale skips their completion.
/datum/unit_test/overmap_docking/freight_seized_not_agent_target/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/obj/structure/closet/crate/freight_contract/seized_crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/seized = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, seized_crate)
	seized.shipment_name = "Seized shipment"
	TEST_ASSERT(seized.create_freight_manifest(), "The seized lot carries its original waybill.")
	seized.seized = TRUE
	var/mob/living/carbon/human/consistent/passenger = allocate(/mob/living/carbon/human/consistent, get_turf(ship))
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, passenger)
	var/datum/antagonist/freight_agent/agent = allocate(/datum/antagonist/freight_agent)
	agent.operation = "tag"
	TEST_ASSERT(!seized.can_forge_freight_manifest(), "Seized cargo cannot be selected for invoice sabotage.")
	TEST_ASSERT_NULL(trip.covert_shipment(null, agent), "A tag objective cannot target seized cargo.")
	agent.operation = "invoice"
	TEST_ASSERT_NULL(trip.covert_shipment(null, agent), "An invoice objective cannot target seized cargo.")
	var/obj/structure/closet/crate/freight_contract/normal_crate = allocate(__IMPLIED_TYPE__, get_step(ship, EAST))
	var/datum/overmap_freight_contract/normal = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, normal_crate)
	normal.shipment_name = "Normal shipment"
	TEST_ASSERT(normal.create_freight_manifest(), "A regular shipment retains its waybill.")
	TEST_ASSERT(normal.can_forge_freight_manifest(), "Regular cargo remains forgeable.")
	agent.operation = "tag"
	TEST_ASSERT_EQUAL(trip.covert_shipment(null, agent), normal, "Tag objectives still resolve to regular cargo.")
	agent.operation = "invoice"
	TEST_ASSERT_EQUAL(trip.covert_shipment(null, agent), normal, "Invoice objectives still resolve to regular cargo.")

/// Free exchange notices expire unless extended, while archive entries retain their final status.
/datum/unit_test/freight_delivery_order_lifecycle/Run()
	var/datum/delivery_board/board = allocate(__IMPLIED_TYPE__)
	var/mob/living/carbon/human/consistent/author = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	author.mind_initialize()
	var/datum/record/crew/member = allocate(__IMPLIED_TYPE__)
	member.name = author.real_name
	TEST_ASSERT_NULL(board.post(author, member, list("details" = "Доставить два ящика", "meeting" = "У бара", "price" = 100)), "A valid delivery notice is posted.")
	var/datum/delivery_order/order = board.orders["1"]
	TEST_ASSERT_NOTNULL(order, "Posting adds the notice to the board.")
	TEST_ASSERT_EQUAL(order.expires_at - world.time, 30 MINUTES, "A free notice gets the full lifetime.")
	var/list/live_row = order.row(author.mind, null, FALSE)
	TEST_ASSERT(live_row["expiresIn"] > 0, "A free notice exposes its remaining lifetime.")
	TEST_ASSERT("extend" in order.options(author.mind, null), "The author can extend a free notice.")
	order.expires_at = world.time + (1 SECONDS)
	var/revision = order.revision
	TEST_ASSERT_NULL(board.change(author, null, "extend", list("id" = order.id, "revision" = revision)), "Extending a live free notice succeeds.")
	TEST_ASSERT_EQUAL(order.revision, revision + 1, "Extension advances the optimistic revision.")
	TEST_ASSERT(order.expires_at >= world.time + (30 MINUTES), "Extension resets the notice lifetime.")
	order.expires_at = world.time
	TEST_ASSERT(board.prune_orders(), "An expired free notice is pruned.")
	TEST_ASSERT_NULL(board.orders[order.id], "The expired notice leaves the active board.")
	TEST_ASSERT(order in board.archive, "The expired notice is archived ([length(board.archive)] entries).")
	TEST_ASSERT_EQUAL(order.status, "Истёк", "The expired notice keeps the expired status, got [order.status].")
	TEST_ASSERT_EQUAL(order.row(author.mind, null, TRUE)["status"], "Истёк", "The archive keeps the stored final status instead of presenting the notice as free.")

/// Remote PDA views must not advertise console handoff when the operator is not at that console.
/datum/unit_test/overmap_docking/freight_remote_handoff_ui/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The fixture requires propulsion.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The ship must dock at the destination.")
	var/datum/overmap/sector/space/sector = navigation.sector
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, counter)
	core.hub_id = "freight_remote_ready_[REF(src)]"
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	terminal.hub_id = core.hub_id
	core.power_change()
	terminal.power_change()
	core.set_is_operational(TRUE)
	terminal.set_is_operational(TRUE)
	var/turf/drop_tile = get_step(counter, NORTH)
	drop_tile = drop_tile.ChangeTurf(/turf/open/floor/plating, drop_tile.baseturfs, CHANGETURF_NO_AREA_CHANGE)
	crate.forceMove(drop_tile)
	var/list/remote_row
	for(var/list/row as anything in entity.freight_manifest(null, "Donk Co.", TRUE, FALSE))
		if(row["id"] == REF(contract))
			remote_row = row
			break
	TEST_ASSERT_NOTNULL(remote_row, "The manifest includes the delivered crate.")
	TEST_ASSERT(!remote_row["nearConsole"] && !remote_row["ready"], "A remote view hides the console-only handoff action.")
	var/list/local_row
	for(var/list/row as anything in entity.freight_manifest(null, "Donk Co.", TRUE, TRUE))
		if(row["id"] == REF(contract))
			local_row = row
			break
	TEST_ASSERT_NOTNULL(local_row, "The local manifest includes the delivered crate.")
	TEST_ASSERT(local_row["nearConsole"] && local_row["ready"], "A local console still exposes the valid handoff action.")

/// Boarding view access does not grant the delivery permission required to redirect cargo.
/datum/unit_test/overmap_docking/freight_boarding_permission
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/freight_boarding_permission/Run()
	var/obj/docking_port/mobile/overmap_ship/attacker_hull = ship
	var/datum/overmap/ship/attacker = ship.overmap_ship
	var/obj/docking_port/mobile/overmap_ship/victim = host_ship
	var/turf/console_tile = get_turf(victim)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(/obj/machinery/computer/camera_advanced/freight_contract, console_tile)
	console.set_is_operational(TRUE)
	var/mob/living/carbon/human/consistent/captain = allocate(/mob/living/carbon/human/consistent, get_turf(attacker_hull))
	captain.mind_initialize()
	captain.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/hermes/captain))
	attacker_hull.record_away_crew(captain.mind)
	var/mob/living/carbon/human/consistent/observer = allocate(/mob/living/carbon/human/consistent, get_step(console_tile, NORTH))
	observer.mind_initialize()
	observer.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/hermes/loader))
	attacker_hull.record_away_crew(observer.mind)
	TEST_ASSERT(attacker.set_freight_access(captain.mind, REF(observer.mind), list("VIEW")), "The captain can assign the observer profile.")
	var/datum/overmap/ship_docking/boarding/link = allocate(/datum/overmap/ship_docking/boarding, navigation, host_navigation)
	link.flush = TRUE
	link.collar = new /datum/overmap/dock_gangway/ship_to_ship()
	TEST_ASSERT_EQUAL(console.boarding_receiver(victim, link), attacker_hull, "The paired attacker hull resolves as the redirect destination.")
	TEST_ASSERT(attacker.freight_has_permission(observer.mind, "VIEW"), "The observer keeps the inspection permission.")
	TEST_ASSERT(!attacker.freight_has_permission(observer.mind, "DELIVER"), "VIEW alone does not grant the redirect permission.")
	TEST_ASSERT(attacker.set_freight_access(captain.mind, REF(observer.mind), list("VIEW", "DELIVER")), "The captain can add delivery access.")
	TEST_ASSERT(attacker.freight_has_permission(observer.mind, "DELIVER"), "An operator with DELIVER can redirect captured cargo.")

/// Combined reputation opens extra simultaneous contracts from the starting four up to ten.
/datum/unit_test/overmap_docking/freight_capacity_progression/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/corporations = overmap_freight_catalog()
	var/scale_count = length(corporations) + 1
	var/base_limit = 4
	var/max_limit = 10
	var/first_threshold = 55
	var/threshold_step = 5
	var/neutral = 50
	TEST_ASSERT_EQUAL(entity.freight_reputation_scale_count(), scale_count, "All corporate and passenger scales count toward progression.")
	TEST_ASSERT_EQUAL(entity.freight_total_reputation(), neutral * scale_count, "Combined reputation starts neutral.")
	TEST_ASSERT_EQUAL(entity.freight_combined_reputation, neutral * scale_count, "The aggregate variable stores the initial sum.")
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Neutral reputation keeps the starting four slots.")
	for(var/index in 1 to max_limit - base_limit)
		var/value = first_threshold + (index - 1) * threshold_step
		for(var/corporation in corporations)
			entity.freight_reputation[corporation] = value
		entity.freight_passenger_standing = value
		var/total = entity.freight_total_reputation()
		TEST_ASSERT_EQUAL(total, value * scale_count, "Combined reputation sums every scale at [value].")
		TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit + index, "Threshold [value] unlocks the next simultaneous slot.")
		var/list/progress = entity.freight_reputation_progress_data()
		TEST_ASSERT_EQUAL(progress["total"], total, "The UI summary reports the combined total.")
		TEST_ASSERT_EQUAL(progress["average"], value, "The UI summary reports the average scale.")
		TEST_ASSERT_EQUAL(progress["limit"], base_limit + index, "The UI summary reports the active limit.")
		if(base_limit + index < max_limit)
			TEST_ASSERT_EQUAL(progress["nextLimit"], base_limit + index + 1, "The next slot is previewed.")
			TEST_ASSERT_EQUAL(progress["nextAverage"], value + threshold_step, "The next threshold is previewed.")
		else
			TEST_ASSERT_NULL(progress["nextLimit"], "The maximum limit has no next tier.")
			TEST_ASSERT_EQUAL(progress["progress"], 100, "The progress bar is full at the ceiling.")
	for(var/corporation in corporations)
		entity.freight_reputation[corporation] = first_threshold
	entity.freight_passenger_standing = first_threshold
	entity.freight_reputation["Nanotrasen"] = first_threshold - 1
	TEST_ASSERT_EQUAL(entity.freight_total_reputation(), first_threshold * scale_count - 1, "Loss on one scale lowers the combined total.")
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Falling below a threshold removes the bonus slot.")
	entity.adjust_freight_reputation("Nanotrasen", 1, "Unit test: restore capacity threshold", FALSE, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_total_reputation(), first_threshold * scale_count, "Regaining reputation updates the aggregate.")
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit + 1, "Crossing the threshold restores the slot.")
	entity.adjust_freight_reputation("Nanotrasen", -1, "Unit test: lose capacity threshold", FALSE, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Losing reputation lowers the limit again.")
	entity.adjust_passenger_standing(1, "Unit test: passenger standing threshold", FALSE, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit + 1, "Passenger standing also contributes to progression.")
	entity.adjust_passenger_standing(-1, "Unit test: passenger standing threshold", FALSE, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Passenger standing loss lowers the limit.")
	for(var/corporation in corporations)
		entity.freight_reputation[corporation] = 100
	entity.freight_passenger_standing = 100
	TEST_ASSERT_EQUAL(entity.freight_total_reputation(), scale_count * 100, "Perfect standing sums to the maximum total.")
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), max_limit, "The cap is ten simultaneous contracts.")
	for(var/corporation in corporations)
		entity.freight_reputation[corporation] = neutral
	entity.freight_passenger_standing = neutral
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Resetting to neutral restores the base limit.")
	var/turf/base_tile = space.bottom_left_turfs[reservation_decks]
	var/list/reservation_tiles = list()
	var/list/reservation_offers = list()
	for(var/index in 1 to max_limit)
		reservation_tiles += locate(base_tile.x + index, base_tile.y, base_tile.z)
		reservation_offers += list(list("id" = "capacity_[index]_[REF(src)]", "kind" = "crate", "slot" = "[index]", "express" = FALSE))
	for(var/index in 1 to base_limit)
		TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", reservation_offers[index], reservation_tiles[index]), "Reservation [index] fits the base limit.")
	TEST_ASSERT(!entity.reserve_freight_offer("Nanotrasen", reservation_offers[base_limit + 1], reservation_tiles[base_limit + 1]), "The fifth simultaneous contract is blocked at neutral standing.")
	for(var/corporation in corporations)
		entity.adjust_freight_reputation(corporation, first_threshold - neutral, "Unit test: reach first capacity threshold", null, FALSE)
	entity.adjust_passenger_standing(first_threshold - neutral, "Unit test: reach first capacity threshold", null, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit + 1, "Average 55 unlocks the fifth slot.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", reservation_offers[base_limit + 1], reservation_tiles[base_limit + 1]), "The unlocked fifth reservation succeeds.")
	entity.adjust_passenger_standing(-5, "Unit test: capacity downgrade", null, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), base_limit, "Downgrade lowers the limit immediately.")
	TEST_ASSERT_EQUAL(length(entity.freight_reservations), base_limit + 1, "Existing reservations survive a downgrade.")
	for(var/list/offer as anything in reservation_offers)
		entity.release_freight_offer(offer["id"], FALSE)

/// Passenger role messages are rendered as a structured ticket card.
/datum/unit_test/overmap_docking/freight_passenger_ticket/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/outside = space.bottom_left_turfs[reservation_decks]
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, outside)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 560, passenger)
	contract.passenger_title = "Архивист"
	contract.passenger_brief = "В каталоге есть только название корабля."
	contract.deadline = world.time + 40 MINUTES
	var/markup = contract.ticket_markup(passenger)
	TEST_ASSERT_NOTNULL(markup, "An active passenger contract renders a ticket.")
	TEST_ASSERT(findtext(markup, "boxed_message blue_box"), "The ticket is rendered as a styled card.")
	TEST_ASSERT(findtext(markup, "<h2>Архивист</h2>"), "The passenger role is the card heading.")
	TEST_ASSERT(findtext(markup, "Nanotrasen → Donk Co."), "The route is shown on the card.")
	TEST_ASSERT(!findtext(markup, "Donk Co.."), "The route does not double the destination period.")
	TEST_ASSERT(findtext(markup, "Личные заметки"), "The card separates personal notes.")
	TEST_ASSERT(findtext(markup, "Памятка пассажира"), "The card includes a passenger checklist.")
	TEST_ASSERT(findtext(markup, "До вылета поднимитесь на борт"), "An ashore passenger sees the boarding step.")
	TEST_ASSERT(findtext(markup, "Ваша именная карта открывает двери пассажирских зон."), "The card explains passenger access.")
	TEST_ASSERT(findtext(markup, "По желанию согласуйте с экипажем осмотр одной партии"), "The card explains the optional inspection.")
	passenger.forceMove(get_turf(ship))
	markup = contract.ticket_markup(passenger)
	TEST_ASSERT(findtext(markup, "Оставайтесь на борту до отстыковки."), "An aboard passenger sees the remaining boarding instruction.")
	TEST_ASSERT(!findtext(markup, "До вылета поднимитесь на борт"), "An aboard passenger is not told to board again.")
	contract.witnessed_shipment = "freight-42"
	markup = contract.ticket_markup(passenger)
	TEST_ASSERT(findtext(markup, "Подписан акт осмотра freight-42."), "A signed inspection replaces the invitation.")
	TEST_ASSERT(!findtext(markup, "По желанию согласуйте с экипажем осмотр одной партии"), "The inspection invitation disappears after signing.")
