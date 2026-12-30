/datum/overmap/ship/proc/freight_reputation_for(corporation)
	if(!overmap_freight_is_corporation(corporation))
		return FREIGHT_REPUTATION_NEUTRAL
	if(isnull(freight_reputation[corporation]))
		freight_reputation[corporation] = FREIGHT_REPUTATION_NEUTRAL
	return clamp(freight_reputation[corporation], 0, 100)

/// Progression curve shared by the reputation UI and capacity checks.
/proc/overmap_freight_capacity_limit(total_reputation, scale_count)
	if(!isnum(total_reputation) || !isnum(scale_count) || scale_count <= 0)
		return FREIGHT_BASE_ACTIVE_CONTRACTS
	var/limit = FREIGHT_BASE_ACTIVE_CONTRACTS
	for(var/extra in 1 to FREIGHT_MAX_ACTIVE_CONTRACTS - FREIGHT_BASE_ACTIVE_CONTRACTS)
		var/threshold = FREIGHT_CAPACITY_THRESHOLD_FIRST + (extra - 1) * FREIGHT_CAPACITY_THRESHOLD_STEP
		if(threshold > FREIGHT_CAPACITY_THRESHOLD_LAST || total_reputation < threshold * scale_count)
			break
		limit++
	return min(limit, FREIGHT_MAX_ACTIVE_CONTRACTS)

/datum/overmap/ship/proc/adjust_freight_reputation(corporation, amount, reason, completed, count_outcome = TRUE)
	if(!overmap_freight_is_corporation(corporation) || !amount)
		return freight_reputation_for(corporation)
	var/old_value = freight_reputation_for(corporation)
	var/new_value = clamp(old_value + amount, 0, 100)
	// A delivered passenger may give a negative rating without failing the contract.
	if(count_outcome)
		if(isnull(completed) ? amount > 0 : completed)
			var/completed_count = freight_completed_by_corporation[corporation]
			freight_completed_by_corporation[corporation] = (isnull(completed_count) ? 0 : completed_count) + 1
		else
			var/failed_count = freight_failed_by_corporation[corporation]
			freight_failed_by_corporation[corporation] = (isnull(failed_count) ? 0 : failed_count) + 1
	var/applied_delta = new_value - old_value
	freight_last_change_by_corporation[corporation] = list(
		"delta" = applied_delta,
		"reason" = reason,
		"time" = world.time,
	)
	if(applied_delta)
		freight_reputation[corporation] = new_value
	freight_total_reputation()
	ship_ui_changed("freight")
	if(!applied_delta)
		return new_value
	var/hull_name = port ? port.name : "unknown hull"
	log_game("Freight reputation for [corporation] on [hull_name] changed by [applied_delta] to [new_value]: [reason]")
	return new_value

/datum/overmap/ship/proc/freight_reputation_data()
	freight_total_reputation()
	var/list/result = list()
	for(var/corporation in overmap_freight_catalog())
		var/list/last_change = freight_last_change_by_corporation[corporation]
		var/reputation = freight_reputation_for(corporation)
		var/list/grade = overmap_freight_grade(reputation)
		var/completed_count = freight_completed_by_corporation[corporation]
		var/failed_count = freight_failed_by_corporation[corporation]
		if(isnull(completed_count))
			completed_count = 0
		if(isnull(failed_count))
			failed_count = 0
		result += list(list(
			"name" = corporation,
			"value" = reputation,
			"tier" = grade["name"],
			"slots" = grade["slots"],
			"nextTier" = grade["next"],
			"benefit" = grade["benefit"],
			"unlock" = grade["unlock"],
			"charter" = !!freight_charters[corporation],
			"trapChance" = max(0, FREIGHT_REPUTATION_NEUTRAL_MIN - reputation) * 100 / FREIGHT_REPUTATION_NEUTRAL_MIN,
			"completed" = completed_count,
			"failed" = failed_count,
			"last_delta" = last_change?["delta"],
			"last_reason" = last_change?["reason"],
		))
	result += list(freight_passenger_standing_data())
	return result

/// Summary for the reputation screen: combined total, average and simultaneous contract limit.
/datum/overmap/ship/proc/freight_reputation_progress_data()
	var/total = freight_total_reputation()
	var/scales = max(1, freight_reputation_scale_count())
	var/limit = overmap_freight_capacity_limit(total, scales)
	var/progress = 100
	var/next_average
	var/next_total
	if(limit < FREIGHT_MAX_ACTIVE_CONTRACTS)
		var/extra = limit - FREIGHT_BASE_ACTIVE_CONTRACTS + 1
		next_average = FREIGHT_CAPACITY_THRESHOLD_FIRST + (extra - 1) * FREIGHT_CAPACITY_THRESHOLD_STEP
		next_total = next_average * scales
		var/previous_total = FREIGHT_REPUTATION_NEUTRAL * scales
		if(limit > FREIGHT_BASE_ACTIVE_CONTRACTS)
			previous_total = (next_average - FREIGHT_CAPACITY_THRESHOLD_STEP) * scales
		progress = clamp(round(100 * (total - previous_total) / max(1, next_total - previous_total)), 0, 100)
	return list(
		"total" = total,
		"average" = round(total / scales),
		"scales" = scales,
		"maximumTotal" = scales * 100,
		"limit" = limit,
		"base" = FREIGHT_BASE_ACTIVE_CONTRACTS,
		"maximum" = FREIGHT_MAX_ACTIVE_CONTRACTS,
		"nextLimit" = next_average ? limit + 1 : null,
		"nextAverage" = next_average,
		"nextTotal" = next_total,
		"progress" = progress,
	)

/// Quote the direct chart distance once per board. Detours and duplicate berths never increase pay.
/datum/overmap/ship/proc/freight_distances(source_name)
	var/list/nodes = list()
	var/list/distances = list()
	var/datum/overmap/sector/space/sector = navigation?.sector
	for(var/site_id in sector?.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth))
			continue
		var/corporation = sector.trade_outpost_names?["[site.berth.z]"]
		if(corporation && !nodes[corporation])
			nodes[corporation] = site
	var/datum/overmap/site/space/origin = nodes[source_name]
	if(origin)
		for(var/destination in nodes)
			var/datum/overmap/site/space/target = nodes[destination]
			distances[destination] = round(sqrt((target.sector_x - origin.sector_x) ** 2 + (target.sector_y - origin.sector_y) ** 2))
	return distances

/datum/overmap/ship/proc/freight_board(corporation, list/routes)
	if(!port?.freight_carrier)
		return null
	if(!overmap_freight_is_corporation(corporation))
		return null
	var/list/board = freight_offer_boards[corporation]
	if(!board)
		board = list("offers" = list(), "used" = 0, "refills" = list(), "remaining_titles" = list())
		freight_offer_boards[corporation] = board
	if(isnull(routes))
		routes = freight_routes(corporation)
	var/list/grade = overmap_freight_grade(freight_reputation_for(corporation))
	fill_freight_slots(corporation, board, routes - corporation, grade["slots"], grade["services"])
	return board

/// Roll only vacant slots. Two offers of the same service have independent identities and refill timers.
/datum/overmap/ship/proc/fill_freight_slots(corporation, list/board, list/destinations, slot_count, list/services)
	var/list/pool = board["offers"]
	var/list/refills = board["refills"]
	var/list/occupied = list()
	// Passenger handoff can re-enter the UI between consumption and commit or rollback.
	for(var/id in freight_reservations)
		var/list/reservation = freight_reservations[id]
		if(reservation["source"] == corporation && reservation["slot"])
			occupied[reservation["slot"]] = TRUE
	var/list/available = services
	if(("strategic" in services) && has_strategic_freight(corporation))
		available = services - "strategic"
	for(var/index = length(pool); index >= 1; index--)
		var/list/offer = pool[index]
		var/slot = offer["slot"]
		if(!(offer["id"] in freight_reservations))
			if(offer["expires_at"] <= world.time || !(offer["service"] in available) || text2num(slot) > slot_count)
				pool.Cut(index, index + 1)
				continue
			if(length(destinations) && !(offer["destination"] in destinations))
				pool.Cut(index, index + 1)
				continue
		occupied[slot] = TRUE
		if(offer["service"] == "strategic")
			available = available - "strategic"
	if(!length(destinations))
		return
	var/list/distances
	var/list/remaining_titles = board["remaining_titles"]
	var/list/sender = overmap_freight_sender(corporation)
	var/next_slot = 1
	while(next_slot <= slot_count && length(available))
		var/slot = "[next_slot]"
		if(occupied[slot] || refills[slot] > world.time)
			next_slot++
			continue
		refills -= slot
		if(!distances)
			distances = freight_distances(corporation)
		var/service = pick(available)
		var/destination = pick(destinations)
		var/passenger_fare
		if(service == FREIGHT_KIND_PASSENGER)
			passenger_fare = pick_weight(list("standard" = 50, "unchecked" = 25, "rowdy" = 20, "danger" = 5))
		var/list/terms = overmap_freight_service(service, passenger_fare)
		var/kind = terms["kind"]
		var/distance = distances[destination] || 0
		var/list/profile
		var/shipment
		if(kind == FREIGHT_KIND_PASSENGER)
			profile = service == "vip" ? sender["vip"] : freight_passenger_profile(corporation, remaining_titles = remaining_titles)
			shipment = profile?["title"]
		else
			shipment = service == kind ? freight_shipment(corporation, kind) : sender[service]
			if(!shipment)
				shipment = freight_shipment(corporation, kind)
		if(!shipment)
			// Some senders omit a service. Retry the same slot without that service.
			available = available - service
			continue
		next_slot++
		var/express = terms["express"]
		if(isnull(express))
			express = prob(FREIGHT_EXPRESS_CHANCE)
		var/paperwork
		if(kind != FREIGHT_KIND_PASSENGER && service != "recovery" && (service == "specialist" || prob(30)))
			paperwork = pick("records", "seal", "receipt")
		if(service == "strategic")
			available = available - "strategic"
		freight_offer_serial++
		pool += list(list(
			"slot" = slot,
			"id" = "[REF(src)]-freight-[freight_offer_serial]",
			"destination" = destination,
			"kind" = kind,
			"service" = service,
			"passenger_fare" = passenger_fare,
			"source" = corporation,
			"kindLabel" = overmap_freight_kind_label(kind),
			"shipment" = shipment,
			"brief" = profile?["brief"],
			"specialty" = profile?["specialty"],
			"outfit" = profile?["outfit"],
			"prop" = profile?["prop"],
			"express" = express,
			"durationMinutes" = overmap_freight_contract_duration(kind, express) / (1 MINUTES),
			"distance" = distance,
			"paperwork" = paperwork,
			"reward" = freight_quote(kind, express, distance) + terms["delta"],
			"expires_at" = world.time + rand(FREIGHT_OFFER_LIFETIME_MIN, FREIGHT_OFFER_LIFETIME_MAX),
		))

/datum/overmap/ship/proc/freight_en_route(destination)
	for(var/datum/overmap_freight_contract/trip as anything in freight_contracts)
		if(!trip.accepting && trip.status == FREIGHT_CONTRACT_ACTIVE && trip.destination_name == destination && trip.sector_ref?.resolve() == navigation?.sector)
			return TRUE
	return FALSE

/// One synchronous display projection; accepting contracts count at their nodes, but do not qualify for a route bonus.
/datum/overmap/ship/proc/freight_offer_projection()
	var/list/active_by_corporation = list()
	var/list/route_destinations = list()
	var/datum/overmap/sector/space/sector = navigation?.sector
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.status != FREIGHT_CONTRACT_ACTIVE)
			continue
		var/source = contract.source_name
		var/destination = contract.destination_name
		if(istext(source))
			active_by_corporation[source]++
		if(istext(destination))
			if(destination != source)
				active_by_corporation[destination]++
			if(!contract.accepting && contract.sector_ref?.resolve() == sector)
				route_destinations[destination] = TRUE
	return list("active_by_corporation" = active_by_corporation, "route_destinations" = route_destinations)

/// Both clients receive the same public terms. Never serialize private passenger instructions.
/datum/overmap/ship/proc/public_freight_offer(list/offer, list/route_destinations)
	var/list/result = list()
	for(var/field in list("id", "destination", "kind", "kindLabel", "shipment", "express", "durationMinutes", "distance", "reward"))
		result[field] = offer[field]
	result["paperwork"] = offer["paperwork"] ? overmap_freight_paperwork_label(offer["paperwork"]) : null
	var/list/terms = overmap_freight_service(offer["service"], offer["passenger_fare"])
	result["escortNotice"] = terms["escort"]
	result["serviceLabel"] = terms["label"]
	result["awardsCharter"] = terms["charter"] && !freight_charters[offer["source"]]
	result["serviceDelta"] = terms["delta"]
	result["distanceBonus"] = offer["reward"] - terms["delta"] - freight_quote(offer["kind"], offer["express"])
	var/destination = offer["destination"]
	var/en_route = islist(route_destinations) && istext(destination) ? route_destinations[destination] : freight_en_route(destination)
	result["routeBonus"] = en_route ? FREIGHT_ROUTE_BONUS : 0
	return result

/// Only one strategic consignment per sender can be in transit at once.
/datum/overmap/ship/proc/has_strategic_freight(corporation)
	for(var/datum/overmap_freight_contract/trip as anything in freight_contracts)
		if(trip.status == FREIGHT_CONTRACT_ACTIVE && trip.source_name == corporation && trip.service_terms?["charter"])
			return TRUE
	return FALSE

/// Recheck eligibility after a ghost poll and immediately before committing the payload.
/datum/overmap/ship/proc/freight_service_available(corporation, list/offer)
	var/list/grade = overmap_freight_grade(freight_reputation_for(corporation))
	var/service = offer["service"]
	return offer["source"] == corporation && (service in grade["services"]) && (service != "strategic" || !has_strategic_freight(corporation))

/// Keep the same ordering on the console and PDA, including after a partial refill.
/datum/overmap/ship/proc/visible_freight_offers(corporation, list/routes)
	var/list/result = list()
	var/list/board = freight_board(corporation, routes)
	if(!board)
		return result
	var/list/grade = overmap_freight_grade(freight_reputation_for(corporation))
	var/list/by_slot = list()
	for(var/list/offer as anything in board["offers"])
		if((offer["destination"] in routes) && freight_service_available(corporation, offer))
			by_slot[offer["slot"]] = offer
	for(var/index in 1 to grade["slots"])
		var/list/offer = by_slot["[index]"]
		if(offer)
			result += list(offer)
	return result

/datum/overmap/ship/proc/consume_freight_offer(corporation, offer_id)
	var/list/board = freight_offer_boards[corporation]
	var/list/pool = board?["offers"]
	if(!length(pool))
		return FALSE
	for(var/index in 1 to length(pool))
		var/list/offer = pool[index]
		if(offer["id"] == offer_id)
			pool.Cut(index, index + 1)
			board["used"]++
			ship_ui_changed("freight")
			return TRUE
	return FALSE

/datum/overmap/ship/proc/freight_tile_reserved(turf/tile, kind, except_id)
	if(!tile)
		return TRUE
	var/end_x = tile.x + (kind == FREIGHT_KIND_HEAVY ? 2 : 0)
	for(var/id in freight_reservations)
		if(id == except_id)
			continue
		var/list/reservation = freight_reservations[id]
		var/turf/other = reservation["tile"]
		if(other && other.z == tile.z && other.y == tile.y && other.x <= end_x && tile.x <= other.x + (reservation["kind"] == FREIGHT_KIND_HEAVY ? 2 : 0))
			return TRUE
	return FALSE

/datum/overmap/ship/proc/reserve_freight_offer(corporation, list/offer, turf/tile, manual = FALSE)
	if(!port?.freight_carrier)
		return FALSE
	var/id = offer["id"]
	var/kind = offer["kind"]
	if(freight_reservations[id] || freight_tile_reserved(tile, kind) || active_freight_contract_count() + length(freight_reservations) >= freight_active_contract_limit())
		return FALSE
	if(kind == FREIGHT_KIND_PASSENGER && (freight_pending || world.time < freight_passenger_retry_at))
		return FALSE
	var/token = ++freight_reservation_serial
	freight_reservations[id] = list("source" = corporation, "slot" = offer["slot"], "tile" = tile, "kind" = kind, "manual" = manual, "express" = !!offer["express"], "token" = token, "timer" = addtimer(CALLBACK(src, PROC_REF(expire_freight_reservation), id, token), 2 MINUTES, TIMER_STOPPABLE))
	if(kind == FREIGHT_KIND_PASSENGER)
		freight_pending = TRUE
	ship_ui_changed("freight")
	return TRUE

/datum/overmap/ship/proc/expire_freight_reservation(offer_id, token)
	var/list/reservation = freight_reservations[offer_id]
	if(reservation && reservation["token"] == token)
		reservation["timer"] = null
		release_freight_offer(offer_id, FALSE, token)

/datum/overmap/ship/proc/release_freight_offer(offer_id, success, token)
	var/list/reservation = freight_reservations[offer_id]
	if(!reservation || (!isnull(token) && reservation["token"] != token))
		return
	if(reservation["timer"])
		deltimer(reservation["timer"])
	if(reservation["kind"] == FREIGHT_KIND_PASSENGER)
		freight_pending = FALSE
		if(!success)
			// Only an unanswered poll needs the long anti-spam delay.
			freight_passenger_retry_at = world.time + (reservation["no_volunteers"] ? (1 MINUTES) : FREIGHT_OFFER_ACCEPT_COOLDOWN)
			// Preserve the same offer through the retry window if its own lifetime elapsed during polling.
			var/list/board = freight_offer_boards[reservation["source"]]
			var/retry_expiry = freight_passenger_retry_at + FREIGHT_OFFER_REFRESH
			if(board)
				for(var/list/offer in board["offers"])
					if(offer["id"] == offer_id)
						offer["expires_at"] = max(offer["expires_at"], retry_expiry)
						break
	freight_reservations -= offer_id
	ship_ui_changed("freight")

/// Services are the eligible draws for each independent slot.
/// Passenger reviews use a separate scale and never unlock corporate services.
/proc/overmap_freight_grade(reputation)
	var/static/list/grades = list(
		list("name" = "Недоверие", "slots" = 1, "next" = 20,
			"services" = list("recovery"),
			"benefit" = "Недорогие ящики без экспресс-доставки.", "unlock" = "коммерческие заказы"),
		list("name" = "Восстановление отношений", "slots" = 2, "next" = FREIGHT_REPUTATION_NEUTRAL_MIN,
			"services" = list(FREIGHT_KIND_CRATE, "recovery"),
			"benefit" = "Коммерческие и недорогие ящики.", "unlock" = "контейнеры и пассажиры"),
		list("name" = "Стандартный перевозчик", "slots" = 3, "next" = 60,
			"services" = list(FREIGHT_KIND_CRATE, FREIGHT_KIND_HEAVY, FREIGHT_KIND_PASSENGER),
			"benefit" = "Ящики, контейнеры и пассажиры.", "unlock" = "специализированные контейнеры"),
		list("name" = "Надёжный партнёр", "slots" = 4, "next" = 80,
			"services" = list(FREIGHT_KIND_CRATE, "specialist", FREIGHT_KIND_PASSENGER, FREIGHT_KIND_HEAVY),
			"benefit" = "Спецконтейнеры с заданием на оформление.", "unlock" = "редкие грузы, контрабанда и VIP-рейсы"),
		list("name" = "Приоритетный партнёр", "slots" = 5, "next" = 100,
			"services" = list("contraband", "rare", "vip", "specialist", FREIGHT_KIND_CRATE, FREIGHT_KIND_PASSENGER, FREIGHT_KIND_HEAVY),
			"benefit" = "Редкие грузы, VIP-рейсы, спецконтейнеры и контрабанда.", "unlock" = "стратегический рейс"),
		list("name" = "Стратегический партнёр", "slots" = 5,
			"services" = list("strategic", "contraband", "rare", "vip", "specialist", FREIGHT_KIND_CRATE, FREIGHT_KIND_PASSENGER, FREIGHT_KIND_HEAVY),
			"benefit" = "Доступна контрабанда. Стратегический рейс открывает приоритетную выдачу заказов."),
	)
	for(var/list/grade as anything in grades)
		if(isnull(grade["next"]) || reputation < grade["next"])
			return grade

/proc/overmap_freight_offer_count(reputation)
	var/list/grade = overmap_freight_grade(reputation)
	return grade["slots"]

/// Service changes the quote, never the payload's physical kind or its handling rules.
/proc/overmap_freight_service(service, passenger_fare)
	// All premiums are relative to 560 credits. Express already adds 50% to the quote.
	if(service == FREIGHT_KIND_PASSENGER)
		var/static/list/fares = list(
			"standard" = list("kind" = FREIGHT_KIND_PASSENGER, "delta" = 0, "express" = FALSE, "rowdy" = 15, "agent" = 20, "hostile" = 5),
			"unchecked" = list("kind" = FREIGHT_KIND_PASSENGER, "delta" = 0, "express" = TRUE, "rowdy" = 25, "agent" = 30, "hostile" = 15, "escort" = "Документы не проверены. Рекомендуется охрана. Срочность +50%."),
			"rowdy" = list("kind" = FREIGHT_KIND_PASSENGER, "label" = "Буйный пассажир", "delta" = 420, "express" = FALSE, "rowdy" = 55, "agent" = 20, "hostile" = 15, "escort" = "Буйный пассажир · +75%. На прошлых рейсах были жалобы. Возможен конфликт с экипажем."),
			"danger" = list("kind" = FREIGHT_KIND_PASSENGER, "label" = "Особо опасный рейс", "delta" = 840, "express" = FALSE, "rowdy" = 20, "agent" = 30, "hostile" = 40, "escort" = "Особо опасный рейс · +150%. Данные засекречены. Рекомендуется вооружённая охрана."),
		)
		return fares[passenger_fare || "standard"]
	var/static/list/terms = list(
		"recovery" = list("kind" = FREIGHT_KIND_CRATE, "label" = "Базовый груз", "delta" = -140, "express" = FALSE),
		FREIGHT_KIND_CRATE = list("kind" = FREIGHT_KIND_CRATE, "delta" = 0),
		FREIGHT_KIND_HEAVY = list("kind" = FREIGHT_KIND_HEAVY, "delta" = 0),
		"specialist" = list("kind" = FREIGHT_KIND_HEAVY, "label" = "Спецзаказ", "delta" = 280),
		"contraband" = list("kind" = FREIGHT_KIND_CRATE, "label" = "Контрабанда · штраф за провал ×1,5", "delta" = 900, "contraband" = TRUE),
		"rare" = list("kind" = FREIGHT_KIND_CRATE, "label" = "Редкий груз", "delta" = 350),
		"vip" = list("kind" = FREIGHT_KIND_PASSENGER, "label" = "VIP", "delta" = 280, "express" = FALSE, "rowdy" = 10, "agent" = 20, "hostile" = 5),
		"strategic" = list("kind" = FREIGHT_KIND_CRATE, "label" = "Стратегический рейс", "delta" = 525, "express" = TRUE, "charter" = TRUE),
	)
	return terms[service]

/// Passenger service labels are independent of corporate contract grades.
/proc/overmap_freight_reputation_tier(reputation)
	if(reputation >= 80)
		return "Приоритетный партнёр"
	if(reputation >= 60)
		return "Надёжный перевозчик"
	if(reputation >= FREIGHT_REPUTATION_NEUTRAL_MIN)
		return "Нейтральные отношения"
	if(reputation >= 20)
		return "Низкое доверие"
	return "Нежелательный перевозчик"

/// Immutable kind definitions; callers must not mutate the shared lists.
/proc/overmap_freight_kinds()
	var/static/list/kinds = list(
		FREIGHT_KIND_CRATE = list("label" = "Ящик · 1 тайл", "reward" = 350, "standard_duration" = FREIGHT_STANDARD_DURATION, "express_duration" = FREIGHT_EXPRESS_DURATION, "manual" = TRUE, "payload_type" = /obj/structure/closet/crate/freight_contract, "cargo_incidents" = TRUE, "crate_incidents" = TRUE),
		FREIGHT_KIND_HEAVY = list("label" = "Контейнер · 3×1 тайла", "reward" = 840, "standard_duration" = FREIGHT_STANDARD_DURATION, "express_duration" = FREIGHT_EXPRESS_DURATION, "manual" = FALSE, "payload_type" = /obj/structure/shipping_container/freight_contract, "cargo_incidents" = TRUE, "crate_incidents" = FALSE),
		FREIGHT_KIND_PASSENGER = list("label" = "Пассажир", "reward" = 560, "standard_duration" = FREIGHT_PASSENGER_STANDARD_DURATION, "express_duration" = FREIGHT_PASSENGER_EXPRESS_DURATION, "manual" = TRUE, "payload_type" = /mob/living, "cargo_incidents" = FALSE, "crate_incidents" = FALSE),
	)
	return kinds

/proc/overmap_freight_kind_data(kind)
	var/list/kinds = overmap_freight_kinds()
	return kinds[kind]

/proc/overmap_freight_kind_label(kind)
	var/list/definition = overmap_freight_kind_data(kind)
	return definition?["label"]

/proc/overmap_freight_reward(kind)
	var/list/definition = overmap_freight_kind_data(kind)
	return definition ? definition["reward"] : 0

/// Time-sensitive cargo pays a premium for giving up half the delivery window.
/proc/freight_quote(kind, express, distance = 0)
	var/base_reward = overmap_freight_reward(kind)
	var/steps = clamp(round(distance / FREIGHT_DISTANCE_STEP), 0, FREIGHT_DISTANCE_MAX_STEPS)
	// Hand-carried consignments and escorted passengers require a second trip to the desk.
	var/distance_rate = kind == FREIGHT_KIND_HEAVY ? 5 : 10
	return round(base_reward * (100 + (express ? 50 : 0) + distance_rate * steps) / 100)

/proc/freight_shipment(corporation, kind)
	var/list/sender = overmap_freight_sender(corporation)
	var/list/shipments = sender?["shipments"]
	var/choices = shipments?[kind]
	if(islist(choices))
		return length(choices) ? pick(choices) : null
	return choices

/// A rating changes the independent passenger standing, independently of payment.
/proc/overmap_freight_passenger_reputation(rating)
	switch(rating)
		if(1)
			return -15
		if(2)
			return -5
		if(4)
			return 10
		if(5)
			return 15
	// Three stars and an unrated trip have the same baseline.
	return 5

/// The fare is fixed before polling. The identity is rolled privately for an eligible volunteer.
/proc/overmap_freight_passenger_role(list/terms, roll)
	if(roll <= terms["hostile"])
		return "hostile"
	if(roll <= terms["hostile"] + terms["agent"])
		return "agent"
	if(roll <= terms["hostile"] + terms["agent"] + terms["rowdy"])
		return "rowdy"
	return "civilian"
