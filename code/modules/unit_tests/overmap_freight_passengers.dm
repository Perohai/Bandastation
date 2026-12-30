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

/datum/unit_test/overmap_docking/freight_nested_removal/Run()
	var/turf/origin = get_turf(ship)
	var/obj/machinery/sleeper/medical = allocate(__IMPLIED_TYPE__, origin)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(medical)
	TEST_ASSERT(contract.check_validity(), "Onboard treatment must remain valid.")
	medical.forceMove(get_turf(bay))
	contract.audit()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Periodic audit must detect a passenger carried outside by medical equipment without UI or direct passenger movement.")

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
	contract.stowaway_transfer_pending = TRUE
	contract.process_incident()
	TEST_ASSERT(contract.incident, "A possession callback must not be reported as a missed volunteer before ownership is known.")
	contract.stowaway_transfer_pending = FALSE
	navigation.relocating = TRUE
	contract.process_incident()
	navigation.relocating = FALSE
	TEST_ASSERT(contract.incident, "Do not commit the incident during relocation.")
	contract.process_incident()
	TEST_ASSERT(!contract.incident && !contract.incident_deadline, "The first stable audit must release delivery even if the poll already returned.")
	TEST_ASSERT_EQUAL(contract.status, "active", "A missed volunteer does not fail the delivery.")
	// Exercise the final ownership-backed commit without requiring a real ghost client.
	contract.incident = "cryo"
	contract.incident_deadline = world.time + (5 SECONDS)
	var/expiry = contract.incident_deadline
	var/list/claim = list()
	contract.stowaway_claim = claim
	var/mob/living/carbon/human/consistent/body = allocate(__IMPLIED_TYPE__, get_turf(ship))
	body.mind_initialize()
	TEST_ASSERT(!freight_stowaway_possessed(body, "freightstowawaytest"), "An unowned new body is not a successful handoff.")
	TEST_ASSERT(!contract.finish_stowaway_incident(crate, "cryo", expiry, list(), body, "freightstowawaytest"), "A different claim cannot publish the result.")
	TEST_ASSERT(contract.finish_stowaway_incident(crate, "cryo", expiry, claim, body, "freightstowawaytest"), "A failed handoff closes neutrally.")
	TEST_ASSERT_EQUAL(contract.incident_report, "Отсек пуст. Пломба цела.", "Do not announce an occupant if ownership has not transferred.")
	contract.incident = "cryo"
	contract.incident_deadline = expiry
	contract.stowaway_claim = list()
	body.mind.key = "FreightStowawayTest"
	var/owned = freight_stowaway_possessed(body, "freightstowawaytest")
	var/result = contract.finish_stowaway_incident(crate, "cryo", expiry, contract.stowaway_claim, body, "freightstowawaytest")
	body.mind.key = null
	TEST_ASSERT(owned, "A matching mind and current body prove ownership even without a connected client.")
	TEST_ASSERT(result, "A confirmed owner closes the incident.")
	TEST_ASSERT_EQUAL(contract.incident_report, "Из отсека вышел человек. Пломба цела.", "Only the confirmed owner produces a successful report.")
	TEST_ASSERT(!contract.finish_stowaway_incident(crate, "cryo", expiry, contract.stowaway_claim, body, "freightstowawaytest"), "The same incident cannot commit twice.")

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
	var/list/terminal_context = entity.manual_freight_context(TRUE)
	TEST_ASSERT(entity.freight_payload_at_desk(passenger, terminal, terminal_context), "A passenger on the adjacent terminal floor is physically present.")
	var/obj/structure/closet/carrier = allocate(__IMPLIED_TYPE__, drop_tile)
	passenger.forceMove(carrier)
	TEST_ASSERT(!entity.freight_payload_at_desk(passenger, terminal, terminal_context), "Nesting the same passenger in a nearby holder is not a floor handoff.")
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

/// The public fare sets the odds, never the passenger title or rating.
/datum/unit_test/overmap_docking/freight_passenger_fares/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/expected = list(
		"standard" = list(60, 15, 20, 5, 560),
		"vip" = list(65, 10, 20, 5, 840),
		"unchecked" = list(30, 25, 30, 15, 840),
		"rowdy" = list(10, 55, 20, 15, 980),
		"danger" = list(10, 20, 30, 40, 1400),
	)
	for(var/fare in expected)
		var/service = fare == "vip" ? "vip" : "passenger"
		var/list/terms = overmap_freight_service(service, fare)
		var/list/rates = list("civilian" = 0, "rowdy" = 0, "agent" = 0, "hostile" = 0)
		for(var/roll in 1 to 100)
			rates[overmap_freight_passenger_role(terms, roll)]++
		var/list/target = expected[fare]
		for(var/index in 1 to 4)
			TEST_ASSERT_EQUAL(rates[rates[index]], target[index], "Wrong passenger odds for [fare].")
		var/quote = freight_quote("passenger", terms["express"]) + terms["delta"]
		TEST_ASSERT_EQUAL(quote, target[5], "Risk premium must apply exactly once.")
		var/list/offer = list("kind" = "passenger", "service" = service, "passenger_fare" = fare, "reward" = quote, "express" = terms["express"], "hostile" = TRUE)
		var/list/public_data = entity.public_freight_offer(offer)
		TEST_ASSERT_EQUAL(!!public_data["escortNotice"], (fare in list("rowdy", "danger", "unchecked")), "Warn before booking risky passengers.")
		TEST_ASSERT(!public_data["hostile"] && !public_data["passenger_fare"], "Do not leak the role or server-side roll table.")

/// A rowdy passenger can want handcuffs without becoming a bounty or failing the fare.
/datum/unit_test/overmap_docking/freight_rowdy_cuffs/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	passenger.mind_initialize()
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 980, passenger)
	var/datum/antagonist/freight_agent/rowdy/agent = allocate(__IMPLIED_TYPE__)
	agent.owner = passenger.mind
	agent.operation = "cuffs"
	agent.mission = new /datum/objective
	agent.arrival = new /datum/objective
	trip.passenger_agent = WEAKREF(agent)
	trip.audit()
	TEST_ASSERT(!agent.mission.completed, "Boarding alone cannot complete the stunt.")
	var/obj/item/restraints/handcuffs/cuffs = allocate(__IMPLIED_TYPE__, passenger)
	passenger.set_handcuffed(cuffs)
	trip.audit()
	TEST_ASSERT(agent.mission.completed && !agent.arrival.completed, "The audit must credit the restrained passenger without needing an action.")
	TEST_ASSERT(!trip.hostile_is_detained(passenger) && !trip.detention_bonus_amount, "A rowdy ticket is not grounds for a bounty.")
	TEST_ASSERT_EQUAL(entity.freight_active_crew_count(), 0, "Passengers are never crew.")
