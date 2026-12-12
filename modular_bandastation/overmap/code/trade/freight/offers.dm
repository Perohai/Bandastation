/datum/overmap/ship/proc/freight_reputation_for(corporation)
	if(!overmap_freight_is_corporation(corporation))
		return FREIGHT_REPUTATION_NEUTRAL
	if(isnull(freight_reputation[corporation]))
		freight_reputation[corporation] = FREIGHT_REPUTATION_NEUTRAL
	return clamp(freight_reputation[corporation], 0, 100)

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
	if(!applied_delta)
		return new_value
	freight_reputation[corporation] = new_value
	var/hull_name = port ? port.name : "unknown hull"
	log_game("Freight reputation for [corporation] on [hull_name] changed by [applied_delta] to [new_value]: [reason]")
	return new_value

/datum/overmap/ship/proc/freight_reputation_data()
	var/list/result = list()
	for(var/corporation in overmap_freight_corporations())
		var/list/last_change = freight_last_change_by_corporation[corporation]
		var/reputation = freight_reputation_for(corporation)
		var/completed_count = freight_completed_by_corporation[corporation]
		var/failed_count = freight_failed_by_corporation[corporation]
		if(isnull(completed_count))
			completed_count = 0
		if(isnull(failed_count))
			failed_count = 0
		result += list(list(
			"name" = corporation,
			"value" = reputation,
			"tier" = overmap_freight_reputation_tier(reputation),
			"completed" = completed_count,
			"failed" = failed_count,
			"last_delta" = last_change?["delta"],
			"last_reason" = last_change?["reason"],
		))
	result += list(freight_passenger_standing_data())
	return result

/// Keep an independently timed, stable candidate order for each corporation.
/// A reputation change adjusts the visible budget, not the random order or consumed IDs.
/datum/overmap/ship/proc/freight_board_reserved(corporation)
	for(var/id in freight_reservations)
		var/list/reservation = freight_reservations[id]
		if(reservation["source"] == corporation)
			return TRUE
	return FALSE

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

/datum/overmap/ship/proc/freight_board(corporation)
	var/list/board = freight_offer_boards[corporation]
	if(board && (world.time < board["refresh_at"] || freight_board_reserved(corporation)))
		return board
	if(!overmap_freight_is_corporation(corporation))
		return null
	var/list/candidates = list()
	var/list/distances = freight_distances(corporation)
	var/list/remaining_titles = list()
	for(var/destination in overmap_freight_corporations())
		if(destination == corporation)
			continue
		var/distance = distances[destination] || 0
		for(var/kind in list(FREIGHT_KIND_CRATE, FREIGHT_KIND_HEAVY, FREIGHT_KIND_PASSENGER))
			var/list/profile = kind == FREIGHT_KIND_PASSENGER ? freight_passenger_profile(corporation, remaining_titles = remaining_titles) : null
			var/express = prob(FREIGHT_EXPRESS_CHANCE)
			var/paperwork = kind != FREIGHT_KIND_PASSENGER && prob(30) ? pick("records", "seal", "receipt") : null
			freight_offer_serial++
			candidates += list(list(
				"id" = "[REF(src)]-freight-[freight_offer_serial]",
				"destination" = destination,
				"kind" = kind,
				"kindLabel" = overmap_freight_kind_label(kind),
				"shipment" = profile ? profile["title"] : freight_shipment(corporation, kind),
				"brief" = profile?["brief"],
				"specialty" = profile?["specialty"],
				"express" = express,
				"durationMinutes" = overmap_freight_contract_duration(kind, express) / (1 MINUTES),
				"distance" = distance,
				"paperwork" = paperwork,
				"reward" = freight_quote(kind, express, distance),
			))
	shuffle_inplace(candidates)
	board = list("offers" = candidates, "used" = 0, "refresh_at" = world.time + FREIGHT_OFFER_REFRESH)
	freight_offer_boards[corporation] = board
	return board

/datum/overmap/ship/proc/freight_en_route(destination)
	for(var/datum/overmap_freight_contract/trip as anything in freight_contracts)
		if(!trip.accepting && trip.status == FREIGHT_CONTRACT_ACTIVE && trip.destination_name == destination && trip.sector_ref?.resolve() == navigation?.sector)
			return TRUE
	return FALSE

/// Both clients receive the same public terms. Never serialize private passenger instructions.
/datum/overmap/ship/proc/public_freight_offer(list/offer)
	var/list/result = list()
	for(var/field in list("id", "destination", "kind", "kindLabel", "shipment", "express", "durationMinutes", "distance", "reward"))
		result[field] = offer[field]
	result["paperwork"] = offer["paperwork"] ? overmap_freight_paperwork_label(offer["paperwork"]) : null
	result["distanceBonus"] = offer["reward"] - freight_quote(offer["kind"], offer["express"])
	result["routeBonus"] = freight_en_route(offer["destination"]) ? FREIGHT_ROUTE_BONUS : 0
	return result

/// Project a stable board onto the presently usable routes. A crate is always included,
/// even at zero standing. A pending reservation remains visible in the same stable slot.
/datum/overmap/ship/proc/visible_freight_offers(corporation, list/routes, passenger_only = FALSE)
	var/list/result = list()
	var/list/board = freight_board(corporation)
	if(!board)
		return result
	var/list/pool = board["offers"]
	// Consuming one offer must not shrink the visible board: the next candidate fills only that slot.
	var/budget = max(0, overmap_freight_offer_count(freight_reputation_for(corporation)))
	if(!budget)
		return result
	if(!passenger_only)
		for(var/list/offer as anything in pool)
			if(offer["kind"] == FREIGHT_KIND_CRATE && (offer["destination"] in routes))
				result += list(offer)
				break
	// Reserve at most one additional slot for the current itinerary.
	if(length(result) < budget && length(freight_contracts))
		for(var/list/offer as anything in pool)
			if((offer in result) || !(offer["destination"] in routes) || (passenger_only && offer["kind"] != FREIGHT_KIND_PASSENGER))
				continue
			if(freight_en_route(offer["destination"]))
				result += list(offer)
				break
	for(var/list/offer as anything in pool)
		if(length(result) >= budget)
			break
		if((passenger_only && offer["kind"] != FREIGHT_KIND_PASSENGER) || !(offer["destination"] in routes) || (offer in result))
			continue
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
	var/id = offer["id"]
	var/kind = offer["kind"]
	if(freight_reservations[id] || freight_tile_reserved(tile, kind) || active_freight_contract_count() + length(freight_reservations) >= FREIGHT_MAX_ACTIVE_CONTRACTS)
		return FALSE
	if(kind == FREIGHT_KIND_PASSENGER && (freight_pending || world.time < freight_passenger_retry_at))
		return FALSE
	var/token = ++freight_reservation_serial
	freight_reservations[id] = list("source" = corporation, "tile" = tile, "kind" = kind, "manual" = manual, "express" = !!offer["express"], "token" = token, "timer" = addtimer(CALLBACK(src, PROC_REF(expire_freight_reservation), id, token), 2 MINUTES, TIMER_STOPPABLE))
	if(kind == FREIGHT_KIND_PASSENGER)
		freight_pending = TRUE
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
			freight_passenger_retry_at = world.time + (1 MINUTES)
			// Preserve the same offer through the retry window if its normal refresh elapsed during polling.
			var/list/board = freight_offer_boards[reservation["source"]]
			var/retry_board_expiry = freight_passenger_retry_at + FREIGHT_OFFER_REFRESH
			if(board && board["refresh_at"] < retry_board_expiry)
				board["refresh_at"] = retry_board_expiry
	freight_reservations -= offer_id

/proc/overmap_freight_corporations()
	var/static/list/corporations = list(
		"Концерн Sable",
		"Зелёная Экспансия",
		"Ol Corp",
		"Верфи Зувийена",
		"WitherVit",
		"Donk Co.",
		"Interdyne Pharmaceutics",
		"Nanotrasen",
	)
	return corporations

/proc/overmap_freight_is_corporation(corporation)
	return istext(corporation) && (corporation in overmap_freight_corporations())

/proc/overmap_freight_offer_count(reputation)
	if(reputation >= 80)
		return 5
	if(reputation >= 60)
		return 4
	if(reputation >= 40)
		return 3
	if(reputation >= 20)
		return 2
	return 1

/proc/overmap_freight_reputation_tier(reputation)
	if(reputation >= 80)
		return "Приоритетный партнёр"
	if(reputation >= 60)
		return "Надёжный перевозчик"
	if(reputation >= 40)
		return "Нейтральные отношения"
	if(reputation >= 20)
		return "Низкое доверие"
	return "Нежелательный перевозчик"

/// Immutable kind definitions; callers must not mutate the shared lists.
/proc/overmap_freight_kind_data(kind)
	var/static/list/kinds = list(
		FREIGHT_KIND_CRATE = list("label" = "Ящик · 1 тайл", "reward" = 500, "standard_duration" = FREIGHT_STANDARD_DURATION, "express_duration" = FREIGHT_EXPRESS_DURATION, "manual" = TRUE, "payload_type" = /obj/structure/closet/crate/freight_contract, "cargo_incidents" = TRUE, "crate_incidents" = TRUE),
		FREIGHT_KIND_HEAVY = list("label" = "Контейнер · 3×1 тайла", "reward" = 1200, "standard_duration" = FREIGHT_STANDARD_DURATION, "express_duration" = FREIGHT_EXPRESS_DURATION, "manual" = FALSE, "payload_type" = /obj/structure/shipping_container/freight_contract, "cargo_incidents" = TRUE, "crate_incidents" = FALSE),
		FREIGHT_KIND_PASSENGER = list("label" = "Пассажир", "reward" = 800, "standard_duration" = FREIGHT_PASSENGER_STANDARD_DURATION, "express_duration" = FREIGHT_PASSENGER_EXPRESS_DURATION, "manual" = TRUE, "payload_type" = /mob/living, "cargo_incidents" = FALSE, "crate_incidents" = FALSE),
	)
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
	return round(base_reward * (100 + (express ? 50 : 0) + 5 * steps) / 100)

/// Each sender has a small consignment and an industrial load.
/proc/freight_shipment(corporation, kind)
	var/static/list/shipments = list(
		"Концерн Sable" = list("Калибры для станков", "Линия проката стали"),
		"Зелёная Экспансия" = list("Фильтры питьевой воды", "Жилой модуль колонии"),
		"Ol Corp" = list("Семена редких культур", "Гидропонная ферма"),
		"Верфи Зувийена" = list("Датчики герметичности", "Секция шлюза"),
		"WitherVit" = list("Лоты закрытого аукциона", "Экспедиционный вездеход"),
		"Donk Co." = list("Партия донк-покетов", "Морозильная линия"),
		"Interdyne Pharmaceutics" = list("Образцы вакцины", "Мобильный томограф"),
		"Nanotrasen" = list("Архив кадровой службы", "Серверная стойка"),
	)
	var/list/choices = shipments[corporation]
	if(!choices)
		return null
	switch(kind)
		if(FREIGHT_KIND_CRATE)
			return choices[1]
		if(FREIGHT_KIND_HEAVY)
			return choices[2]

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

/// Mutually exclusive percentages for covert agents and rare violent criminals.
/proc/overmap_freight_passenger_risk(standing)
	if(standing >= 80)
		return list(5, 1)
	if(standing >= 60)
		return list(10, 2)
	if(standing >= 40)
		return list(20, 3)
	if(standing >= 20)
		return list(30, 4)
	return list(40, 5)
