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
	entity.expire_freight_reservation(offer["id"], token)
	TEST_ASSERT(!entity.freight_pending && !entity.freight_reservations[offer["id"]], "Reservation expiry releases an unfinished poll.")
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

/// Combined reputation opens extra simultaneous contracts from the starting four up to ten.
/datum/unit_test/overmap_docking/freight_capacity_progression/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/corporations = overmap_freight_catalog()
	var/base_limit = 4
	var/first_threshold = 55
	var/neutral = 50
	var/turf/base_tile = space.bottom_left_turfs[reservation_decks]
	var/list/reservation_tiles = list()
	var/list/reservation_offers = list()
	for(var/index in 1 to (base_limit + 1))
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
	for(var/corporation in corporations)
		entity.adjust_freight_reputation(corporation, 100, "Unit test: reach maximum standing", null, FALSE)
	entity.adjust_passenger_standing(100, "Unit test: reach maximum standing", null, FALSE)
	TEST_ASSERT_EQUAL(entity.freight_active_contract_limit(), 10, "Perfect standing caps capacity at ten contracts.")

/// The display index must use the same two predicates as the uncached offer rows and count a same-node contract only once.
/datum/unit_test/overmap_docking/freight_offer_projection/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/datum/overmap/sector/space/local_sector = navigation.sector
	var/datum/overmap/sector/space/foreign_sector = allocate(__IMPLIED_TYPE__)
	// No timers are needed to exercise this read-only projection; the contract datums model each lifecycle state.
	var/datum/overmap_freight_contract/local_trip = allocate(__IMPLIED_TYPE__, entity, local_sector, "Nanotrasen", "Donk Co.", "crate", 500, null, TRUE)
	local_trip.accepting = FALSE
	var/datum/overmap_freight_contract/pending_trip = allocate(__IMPLIED_TYPE__, entity, local_sector, "Donk Co.", "WitherVit", "crate", 500, null, TRUE)
	var/datum/overmap_freight_contract/same_node = allocate(__IMPLIED_TYPE__, entity, local_sector, "Nanotrasen", "Nanotrasen", "crate", 500, null, TRUE)
	same_node.accepting = FALSE
	var/datum/overmap_freight_contract/foreign_trip = allocate(__IMPLIED_TYPE__, entity, foreign_sector, "WitherVit", "Ol Corp", "crate", 500, null, TRUE)
	foreign_trip.accepting = FALSE
	var/datum/overmap_freight_contract/completed_trip = allocate(__IMPLIED_TYPE__, entity, local_sector, "Nanotrasen", "Ol Corp", "crate", 500, null, TRUE)
	completed_trip.accepting = FALSE
	completed_trip.status = "completed"
	var/datum/overmap_freight_contract/failed_trip = allocate(__IMPLIED_TYPE__, entity, local_sector, "Ol Corp", "Donk Co.", "crate", 500, null, TRUE)
	failed_trip.accepting = FALSE
	failed_trip.status = "failed"

	var/list/projection = entity.freight_offer_projection()
	var/list/counts = projection["active_by_corporation"]
	var/list/destinations = projection["route_destinations"]
	TEST_ASSERT_EQUAL(counts["Nanotrasen"], 2, "Same-node freight contributes only once, and completed contracts do not count.")
	TEST_ASSERT_EQUAL(counts["Donk Co."], 2, "Accepting contracts contribute to the displayed node count.")
	TEST_ASSERT_EQUAL(counts["WitherVit"], 2, "Node counts include both local accepting and foreign active contracts.")
	TEST_ASSERT_EQUAL(counts["Ol Corp"], 1, "Failed and completed history must not affect active node counts.")
	TEST_ASSERT(destinations["Nanotrasen"] && destinations["Donk Co."], "Local committed routes qualify for the route bonus.")
	TEST_ASSERT(!destinations["WitherVit"] && !destinations["Ol Corp"], "Pending, foreign and historical routes cannot qualify.")
	var/list/board = seed_freight_slots("crate", 1)
	var/list/offer = board["offers"][1]
	for(var/corporation in list("Nanotrasen", "Donk Co.", "WitherVit", "Ol Corp"))
		var/list/quoted = offer.Copy()
		quoted["destination"] = corporation
		var/list/indexed_offer = entity.public_freight_offer(quoted, destinations)
		var/list/live_offer = entity.public_freight_offer(quoted)
		TEST_ASSERT_EQUAL(indexed_offer["routeBonus"], live_offer["routeBonus"], "Projected and live route bonuses must agree for [corporation].")
		TEST_ASSERT(!indexed_offer["brief"] && !indexed_offer["specialty"], "The indexed projection must not expose private passenger data.")

	pending_trip.accepting = FALSE
	projection = entity.freight_offer_projection()
	var/list/next_destinations = projection["route_destinations"]
	TEST_ASSERT(next_destinations["WitherVit"] && !destinations["WitherVit"], "Each new view sees the current contract state without mutating a previous projection.")

/// A bulk fresh pass must use the same unique-link semantics as the single-level resolver.
/datum/unit_test/overmap_docking/freight_route_infrastructure
	/// The second physical berth must be force-deleted before the base fixture restores port counters.
	var/obj/docking_port/stationary/overmap_berth/alternate_bay
	var/datum/overmap/site/space/alternate_site

/datum/unit_test/overmap_docking/freight_route_infrastructure/Destroy()
	if(!QDELETED(alternate_site) && alternate_site.berth == alternate_bay)
		alternate_site.berth = null
	alternate_site = null
	if(!QDELETED(alternate_bay))
		qdel(alternate_bay, force = TRUE)
	alternate_bay = null
	return ..()

/datum/unit_test/overmap_docking/freight_route_infrastructure/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/datum/overmap/sector/space/sector = navigation.sector
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	// Reserved decks share a physical Z, so use the unit test room for the second hub.
	var/turf/other_counter = run_loc_floor_bottom_left
	TEST_ASSERT_NOTEQUAL(counter.z, other_counter.z, "The two trade hubs must be on distinct physical Z levels.")
	var/level_key = "[counter.z]"
	var/other_level_key = "[other_counter.z]"
	var/list/levels = list()
	levels[level_key] = TRUE
	levels[other_level_key] = TRUE
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, counter)
	core.hub_id = "freight_routes_[REF(src)]"
	var/list/index = overmap_freight_fresh_infrastructure_by_level(levels)
	TEST_ASSERT(!index[level_key] && !index[other_level_key], "A level lacking a linked terminal is unavailable.")
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	terminal.hub_id = core.hub_id
	core.set_is_operational(TRUE)
	terminal.set_is_operational(TRUE)
	var/obj/machinery/trade_hub_core/other_core = allocate(__IMPLIED_TYPE__, other_counter)
	other_core.hub_id = core.hub_id
	var/obj/machinery/computer/trade_hub/other_terminal = allocate(__IMPLIED_TYPE__, get_step(other_counter, EAST))
	other_terminal.hub_id = other_core.hub_id
	index = overmap_freight_fresh_infrastructure_by_level(levels)
	TEST_ASSERT_EQUAL(index[level_key]?["core"], core, "One unique core on the requested level is returned.")
	TEST_ASSERT_EQUAL(index[level_key]?["terminal"], terminal, "One correctly linked terminal on the requested level is returned.")
	TEST_ASSERT_EQUAL(index[other_level_key]?["terminal"], other_terminal, "An identical link on another Z is independent.")
	TEST_ASSERT("Donk Co." in entity.freight_available_destinations(TRUE), "A fresh route can use the available physical berth.")

	var/obj/machinery/computer/trade_hub/unlinked = allocate(__IMPLIED_TYPE__, get_step(counter, NORTH))
	unlinked.hub_id = "[core.hub_id]_unlinked"
	index = overmap_freight_fresh_infrastructure_by_level(levels)
	TEST_ASSERT_EQUAL(index[level_key]?["terminal"], terminal, "An unrelated terminal on the same level does not make the link ambiguous.")
	unlinked.hub_id = core.hub_id
	index = overmap_freight_fresh_infrastructure_by_level(levels)
	TEST_ASSERT(!index[level_key] && index[other_level_key], "A duplicate linked terminal rejects only its own level, even after a successful lookup.")
	TEST_ASSERT(!("Donk Co." in entity.freight_available_destinations(TRUE)), "A newly ambiguous node is excluded by fresh acceptance routes.")
	qdel(unlinked)
	TEST_ASSERT("Donk Co." in entity.freight_available_destinations(TRUE), "Removing a duplicate restores the fresh route.")

	var/obj/machinery/trade_hub_core/duplicate_core = allocate(__IMPLIED_TYPE__, counter)
	duplicate_core.hub_id = "[core.hub_id]_duplicate"
	index = overmap_freight_fresh_infrastructure_by_level(levels)
	TEST_ASSERT(!index[level_key] && index[other_level_key], "Even a differently named second core makes its level ambiguous.")
	TEST_ASSERT(!("Donk Co." in entity.freight_available_destinations(TRUE)), "Fresh acceptance routes cannot trust a previous core.")
	qdel(duplicate_core)
	TEST_ASSERT("Donk Co." in entity.freight_available_destinations(TRUE), "A new pass sees the restored unique core.")

	terminal.panel_open = TRUE
	TEST_ASSERT(!("Donk Co." in entity.freight_available_destinations(TRUE)), "Fresh routes still reject an open service panel.")
	terminal.panel_open = FALSE
	core.set_is_operational(FALSE)
	TEST_ASSERT(!("Donk Co." in entity.freight_available_destinations(TRUE)), "Fresh routes still reject an inoperative core.")
	core.set_is_operational(TRUE)
	site.failed = TRUE
	TEST_ASSERT(!("Donk Co." in entity.freight_available_destinations(TRUE)), "The infrastructure index does not grant access to a failed berth.")
	alternate_bay = allocate(/obj/docking_port/stationary/overmap_berth, locate(counter.x + 15, counter.y + 4, counter.z))
	alternate_bay.width = ship.width
	alternate_bay.height = ship.height
	alternate_bay.setDir(EAST)
	alternate_site = chart_berth(navigation, alternate_bay, "unit_test_freight_alternate", "Alternate bay")
	TEST_ASSERT("Donk Co." in entity.freight_available_destinations(TRUE), "Another berth on the same level may remain available.")
	site.failed = FALSE
	var/list/routes = entity.freight_available_destinations(TRUE)
	TEST_ASSERT_EQUAL(length(routes), 1, "Two available berths at one node still produce a single corporate destination.")
	alternate_site.failed = TRUE
	TEST_ASSERT("Donk Co." in entity.freight_available_destinations(TRUE), "Restoring the original berth enables the route.")
