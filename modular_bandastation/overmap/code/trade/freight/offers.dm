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

/datum/overmap/ship/proc/freight_board(corporation)
	var/list/board = freight_offer_boards[corporation]
	if(board && (world.time < board["refresh_at"] || freight_board_reserved(corporation)))
		return board
	if(!overmap_freight_is_corporation(corporation))
		return null
	var/list/candidates = list()
	for(var/destination in overmap_freight_corporations())
		if(destination == corporation)
			continue
		for(var/kind in list("crate", "heavy", "passenger"))
			var/list/profile = kind == "passenger" ? freight_passenger_profile(corporation) : null
			var/express = prob(FREIGHT_EXPRESS_CHANCE)
			freight_offer_serial++
			candidates += list(list(
				"id" = "[REF(src)]-freight-[freight_offer_serial]",
				"destination" = destination,
				"kind" = kind,
				"shipment" = profile ? profile["title"] : freight_shipment(corporation, kind),
				"brief" = profile?["brief"],
				"specialty" = profile?["specialty"],
				"express" = express,
				"durationMinutes" = overmap_freight_contract_duration(kind, express) / (1 MINUTES),
				"reward" = freight_quote(kind, express),
			))
	shuffle_inplace(candidates)
	board = list("offers" = candidates, "used" = 0, "refresh_at" = world.time + FREIGHT_OFFER_REFRESH)
	freight_offer_boards[corporation] = board
	return board

/// Project a stable board onto the presently usable routes. A crate is always included,
/// even at zero standing. Reservations consume offer budget.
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
			if(offer["kind"] == "crate" && (offer["destination"] in routes) && !freight_reservations[offer["id"]])
				result += list(offer)
				break
	for(var/list/offer as anything in pool)
		if(length(result) >= budget)
			break
		if((passenger_only && offer["kind"] != "passenger") || !(offer["destination"] in routes) || (offer in result) || freight_reservations[offer["id"]])
			continue
		result += list(offer)
	// Pending offers count against the budget even though they are no longer displayed.
	var/reserved_count = 0
	for(var/id in freight_reservations)
		var/list/reservation = freight_reservations[id]
		if(reservation["source"] == corporation)
			reserved_count++
	var/remaining = max(0, budget - reserved_count)
	if(length(result) > remaining)
		result.Cut(remaining + 1)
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
	var/end_x = tile.x + (kind == "heavy" ? 2 : 0)
	for(var/id in freight_reservations)
		if(id == except_id)
			continue
		var/list/reservation = freight_reservations[id]
		var/turf/other = reservation["tile"]
		if(other && other.z == tile.z && other.y == tile.y && other.x <= end_x && tile.x <= other.x + (reservation["kind"] == "heavy" ? 2 : 0))
			return TRUE
	return FALSE

/datum/overmap/ship/proc/reserve_freight_offer(corporation, list/offer, turf/tile, manual = FALSE)
	var/id = offer["id"]
	var/kind = offer["kind"]
	if(freight_reservations[id] || freight_tile_reserved(tile, kind) || active_freight_contract_count() + length(freight_reservations) >= FREIGHT_MAX_ACTIVE_CONTRACTS)
		return FALSE
	if(kind == "passenger" && (freight_pending || world.time < freight_passenger_retry_at))
		return FALSE
	var/token = ++freight_reservation_serial
	freight_reservations[id] = list("source" = corporation, "tile" = tile, "kind" = kind, "manual" = manual, "express" = !!offer["express"], "token" = token, "timer" = addtimer(CALLBACK(src, PROC_REF(expire_freight_reservation), id, token), 2 MINUTES, TIMER_STOPPABLE))
	if(kind == "passenger")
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
	if(reservation["kind"] == "passenger")
		freight_pending = FALSE
		if(!success)
			freight_passenger_retry_at = world.time + (1 MINUTES)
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

/proc/overmap_freight_reward(kind)
	switch(kind)
		if("crate")
			return 500
		if("heavy")
			return 1200
		if("passenger")
			return 800
	return 0

/// Time-sensitive cargo pays a premium for giving up half the delivery window.
/proc/freight_quote(kind, express)
	var/base_reward = overmap_freight_reward(kind)
	return express ? round(base_reward * 1.5) : base_reward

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
		if("crate")
			return choices[1]
		if("heavy")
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
