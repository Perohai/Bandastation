/datum/overmap/ship/proc/freight_passenger_exit()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/level = navigation?.docked?.berth?.z
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level)
	if(!terminal || !terminal.is_operational || terminal.panel_open)
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(!core?.is_operational || core.panel_open || terminal.get_core() != core)
		return null
	for(var/turf/tile in range(1, terminal))
		if(get_area(tile) == get_area(terminal) && overmap_freight_clear_tile(tile))
			return tile
	return null

/// Deliver one selected payload. Passenger consent may yield; the session is revalidated afterward.
/datum/overmap/ship/proc/deliver_freight_contract(datum/freight_operation_session/session, contract_id, turf/tile)
	var/mob/living/user = session?.user_ref?.resolve()
	if(!tile || QDELETED(session) || session.ship_ref?.resolve() != src || !session.is_valid(user, tile, TRUE, "DELIVER"))
		return FALSE
	if(!freight_has_permission(user.mind, "DELIVER"))
		to_chat(user, span_warning("Нет разрешения DELIVER на сдачу грузов."))
		return FALSE
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/destination_name = freight_current_outpost()
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if((contract_id && REF(contract) != contract_id) || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.settling || contract.destination_name != destination_name || contract.sector_ref?.resolve() != navigation.sector)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		if(!payload || !freight_payload_at(payload, tile) || !contract.check_validity())
			continue
		if(contract.incident_deadline)
			to_chat(user, span_warning(contract.incident_description()))
			return FALSE
		contract.settling = TRUE
		if(isliving(payload))
			var/mob/living/passenger = payload
			var/turf/exit_tile = freight_passenger_exit()
			if(!exit_tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
				contract.settling = FALSE
				to_chat(user, span_warning("Пассажир должен быть в сознании, свободен и иметь место для высадки."))
				return FALSE
			var/datum/mind/passenger_mind = passenger.mind
			var/passenger_key = passenger.ckey
			var/consent
			var/rating = 0
			try
				consent = tgui_alert(passenger, "Высадиться на узле [destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
				if(consent == "Да" && !QDELETED(contract) && !contract.trip_rating_locked && !QDELETED(passenger) && passenger.mind == passenger_mind && passenger.ckey == passenger_key && !QDELETED(session) && session.is_valid(user, tile, TRUE, "DELIVER") && freight_current_outpost() == destination_name)
					rating = contract.request_trip_rating(passenger)
			catch(var/exception/problem)
				if(!QDELETED(contract))
					contract.settling = FALSE
				throw problem
			if(QDELETED(contract))
				return FALSE
			if(consent != "Да" || QDELETED(passenger) || passenger.mind != passenger_mind || passenger.ckey != passenger_key || QDELETED(navigation) || navigation != src.navigation || QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER") || freight_current_outpost() != destination_name)
				contract.settling = FALSE
				return FALSE
			if(!contract.check_validity() || !freight_payload_at(passenger, tile) || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
				contract.settling = FALSE
				return FALSE
			if(!contract.trip_rating_locked)
				contract.trip_rating = rating
				contract.trip_rating_locked = TRUE
			return settle_freight_delivery(session, user, contract, navigation, tile, exit_tile)
		return settle_freight_delivery(session, user, contract, navigation, tile)
	if(user?.client)
		to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))
	return FALSE

/// Settlement is ship-owned and independent of which UI requested the delivery.
/datum/overmap/ship/proc/settle_freight_delivery(datum/freight_operation_session/session, mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	if(QDELETED(contract))
		return FALSE
	if(QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER"))
		contract.settling = FALSE
		return FALSE
	var/success = FALSE
	try
		success = commit_freight_delivery(user, contract, navigation, tile, exit_tile)
	catch(var/exception/problem)
		if(!QDELETED(contract))
			contract.handing_off = FALSE
			contract.settling = FALSE
			contract.check_validity()
		throw problem
	if(!QDELETED(contract))
		contract.settling = FALSE
	return success

/// Low-level delivery commit. Callers must hold a valid freight operation session before invoking it.
/datum/overmap/ship/proc/commit_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	if(QDELETED(src) || QDELETED(contract) || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || contract.ship_ref?.resolve() != src || contract.sector_ref?.resolve() != navigation.sector || freight_current_outpost() != contract.destination_name || contract.incident_deadline || !contract.check_validity())
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(!freight_payload_at(payload, tile))
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(!exit_tile || freight_passenger_exit() != exit_tile || !overmap_freight_clear_tile(exit_tile) || passenger.loc != tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
			return FALSE
		contract.handing_off = TRUE
		passenger.forceMove(exit_tile)
		if(QDELETED(contract))
			return FALSE
		contract.handing_off = FALSE
		if(QDELETED(passenger) || passenger.loc != exit_tile)
			contract.check_validity()
			return FALSE
	else if(length(payload.contents))
		contract.fail("В транспортный груз добавлены посторонние предметы")
		if(user?.client)
			to_chat(user, span_warning("Груз загрязнён посторонними предметами. Контракт провален."))
		return FALSE
	if(!contract.complete(TRUE))
		if(isliving(payload) && exit_tile && !QDELETED(payload) && payload.loc == exit_tile)
			payload.forceMove(tile)
			contract.check_validity()
		return FALSE
	if(!isliving(payload))
		qdel(payload)
	if(user?.client)
		to_chat(user, span_notice("Доставка завершена. Репутация [contract.source_name] повышена. На счёт корабля поступило [contract.reward] кредитов."))
	return TRUE
