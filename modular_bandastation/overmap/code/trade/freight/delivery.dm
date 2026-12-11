/datum/overmap/ship/proc/freight_passenger_exit()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/level = navigation?.docked?.berth?.z
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level, TRUE)
	if(!terminal || !terminal.is_operational || terminal.panel_open)
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level, TRUE)
	if(!core?.is_operational || core.panel_open || terminal.get_core() != core)
		return null
	for(var/turf/tile in range(1, terminal))
		if(get_area(tile) == get_area(terminal) && overmap_freight_clear_tile(tile))
			return tile
	return null

/// Deliver one selected payload. Passenger consent may yield; the session is revalidated afterward.
/datum/overmap/ship/proc/deliver_freight_contract(datum/freight_operation_session/session, contract_id, turf/tile, manual = FALSE)
	var/mob/living/user = session?.user_ref?.resolve()
	if(!tile || QDELETED(session) || session.ship_ref?.resolve() != src || !session.is_valid(user, tile, TRUE, "DELIVER", manual))
		return FALSE
	if(!freight_has_permission(user.mind, "DELIVER"))
		to_chat(user, span_warning("Нет разрешения DELIVER на сдачу грузов."))
		return FALSE
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/destination_name = freight_current_outpost(TRUE)
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if((contract_id && REF(contract) != contract_id) || contract.manual_transport || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.settling || contract.destination_name != destination_name || contract.sector_ref?.resolve() != navigation.sector)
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
			try
				consent = tgui_alert(passenger, "Высадиться на узле [destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
			catch(var/exception/problem)
				if(!QDELETED(contract))
					contract.settling = FALSE
				throw problem
			if(QDELETED(contract))
				return FALSE
			if(consent != "Да" || QDELETED(passenger) || passenger.mind != passenger_mind || passenger.ckey != passenger_key || QDELETED(navigation) || navigation != src.navigation || QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER", manual) || freight_current_outpost(TRUE) != destination_name)
				contract.settling = FALSE
				return FALSE
			if(!contract.check_validity() || !freight_payload_at(passenger, tile) || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
				contract.settling = FALSE
				return FALSE
			if(contract.hostile_mission_completed())
				contract.settling = FALSE
				return contract.escape_hostile_passenger(passenger)
			var/success = settle_freight_delivery(session, user, contract, navigation, tile, exit_tile, manual)
			if(success && !QDELETED(contract) && !QDELETED(passenger) && passenger.client && passenger.mind == passenger_mind && passenger.ckey == passenger_key && passenger.loc == exit_tile && !contract.hostile_passenger)
				contract.collect_trip_review_after_delivery(passenger, passenger_mind, passenger_key)
			return success
		return settle_freight_delivery(session, user, contract, navigation, tile, null, manual)
	if(user?.client)
		to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))
	return FALSE

/// Settlement is ship-owned and independent of which UI requested the delivery.
/datum/overmap/ship/proc/settle_freight_delivery(datum/freight_operation_session/session, mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile, manual = FALSE)
	if(QDELETED(contract))
		return FALSE
	if(QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER", manual))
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
	if(QDELETED(src) || QDELETED(contract) || contract.manual_transport || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || contract.ship_ref?.resolve() != src || contract.sector_ref?.resolve() != navigation.sector || freight_current_outpost(TRUE) != contract.destination_name || contract.incident_deadline || !contract.check_validity())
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
	else if(overmap_freight_payload_has_unexpected_contents(payload))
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
		var/standing_label = contract.reputation_delta > 0 ? "+[contract.reputation_delta]" : "[contract.reputation_delta]"
		to_chat(user, span_notice("Доставка завершена. Репутация: [standing_label]. На счёт корабля поступило [contract.reward] кредитов."))
	return TRUE

/// The current physical trade terminal, independent of the onboard cargo camera.
/datum/overmap/ship/proc/manual_freight_terminal(fresh = FALSE)
	if(!freight_current_outpost(fresh))
		return null
	return overmap_freight_terminal_at_level(navigation.docked.berth.z, fresh)

/// During berth manoeuvres the recorded dock remains authoritative until native relocation finishes.
/// Power loss must not make a physically present shipment disappear.
/datum/overmap/ship/proc/manual_freight_node(atom/movable/payload)
	var/datum/overmap/navigation/space/nav = navigation
	var/datum/overmap/sector/space/sector = nav?.sector
	var/turf/tile = get_turf(payload)
	if(!tile || istype(tile, /turf/open/space) || !sector || QDELETED(nav?.docked?.berth) || nav.vessel != port || tile.z != nav.docked.berth.z)
		return null
	if(!overmap_freight_physical_dock(nav) && !nav.berth_operation)
		return null
	// The node is the terminal's immediate handoff area, not every floor tile on the berth Z-level.
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(tile.z)
	if(QDELETED(terminal) || get_area(tile) != get_area(terminal) || get_dist(tile, terminal) != 1)
		return null
	var/obj/docking_port/mobile/other = SSshuttle.get_containing_shuttle(payload)
	if(other && other != port)
		return null
	var/node = sector.trade_outpost_names?["[tile.z]"]
	return overmap_freight_is_corporation(node) ? node : null

/// Small shipments use only free floor next to the actual terminal, never a shuttle tile.
/datum/overmap/ship/proc/manual_freight_spawn_valid(turf/tile, kind, except_id, atom/movable/except_payload)
	var/obj/machinery/computer/trade_hub/terminal = manual_freight_terminal()
	if(!tile || QDELETED(terminal) || get_area(tile) != get_area(terminal) || get_dist(tile, terminal) != 1 || !overmap_freight_clear_tile(tile, except_payload) || freight_tile_reserved(tile, kind, except_id))
		return FALSE
	if(port.contains_deck(tile.z) && port.shuttle_areas[get_area(tile)])
		return FALSE
	return !SSshuttle.get_containing_shuttle(tile)

/datum/overmap/ship/proc/manual_freight_spawn_tile(kind)
	var/obj/machinery/computer/trade_hub/terminal = manual_freight_terminal()
	if(!terminal)
		return null
	for(var/turf/tile in range(1, terminal))
		if(manual_freight_spawn_valid(tile, kind))
			return tile
	return null

/// A payload must have physically left its own ship and arrived at the local desk.
/datum/overmap/ship/proc/manual_freight_at_terminal(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, fresh = FALSE)
	if(QDELETED(contract) || QDELETED(terminal) || !contract.manual_transport || contract.ship_ref?.resolve() != src || contract.sector_ref?.resolve() != navigation?.sector || manual_freight_terminal(fresh) != terminal)
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	var/turf/tile = get_turf(payload)
	return !QDELETED(payload) && isturf(payload.loc) && tile && !freight_payload_on_hull(payload, port) && manual_freight_node(payload) == freight_current_outpost(TRUE) && get_area(tile) == get_area(terminal) && get_dist(tile, terminal) == 1

/datum/overmap/ship/proc/manual_freight_hostile_surrender_valid(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	if(QDELETED(contract) || QDELETED(terminal) || !terminal.is_operational || !contract.hostile_passenger || contract.kind != "passenger" || !contract.manual_transport || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.incident_deadline || freight_current_outpost(TRUE) != contract.destination_name || !manual_freight_at_terminal(contract, terminal, TRUE))
		return FALSE
	var/mob/living/carbon/passenger = contract.payload_ref?.resolve()
	return istype(passenger) && passenger.handcuffed && passenger.stat != DEAD && contract.hostile_is_detained(passenger) && contract.check_validity()

/datum/overmap/ship/proc/complete_manual_hostile_surrender(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	if(!manual_freight_hostile_surrender_valid(contract, terminal, console))
		return FALSE
	return contract.neutralize_hostile("Опасный пассажир сдан торговому узлу [contract.destination_name]", 0.5)

/datum/overmap/ship/proc/manual_freight_delivery_valid(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	var/atom/interaction_point = console || terminal
	if(QDELETED(user) || !user.client || QDELETED(terminal) || !terminal.is_operational || QDELETED(interaction_point) || !interaction_point.Adjacent(user) || !user.can_perform_action(interaction_point) || !freight_has_permission(user.mind, "DELIVER") || !freight_has_permission(user.mind, "VIEW"))
		return FALSE
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.incident_deadline || freight_current_outpost(TRUE) != contract.destination_name)
		return FALSE
	if(contract.hostile_passenger)
		var/mob/living/passenger = contract.payload_ref?.resolve()
		if(contract.hostile_mission_completed() && !contract.hostile_is_detained(passenger))
			return manual_freight_at_terminal(contract, terminal, TRUE) && contract.check_validity()
		return manual_freight_hostile_surrender_valid(contract, terminal, console)
	return manual_freight_at_terminal(contract, terminal, TRUE) && contract.check_validity()

/// Manual settlement never forceMoves a passenger. The client may only request a contract
/// that is already physically present at the correct terminal. Recheck after every prompt.
/datum/overmap/ship/proc/deliver_manual_freight(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	if(QDELETED(contract) || contract.settling || !manual_freight_delivery_valid(user, contract, terminal, console))
		return FALSE
	contract.settling = TRUE
	var/success = FALSE
	try
		success = finish_manual_freight_delivery(user, contract, terminal, console)
	catch(var/exception/problem)
		if(!QDELETED(contract))
			contract.settling = FALSE
		throw problem
	if(!QDELETED(contract))
		contract.settling = FALSE
	return success

/datum/overmap/ship/proc/finish_manual_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	if(!manual_freight_delivery_valid(user, contract, terminal, console))
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(contract.hostile_passenger && contract.hostile_is_detained(passenger))
			if(!complete_manual_hostile_surrender(contract, terminal, console))
				to_chat(user, span_warning("Для сдачи опасного пассажира доставьте его к терминалу живым и в наручниках."))
				return FALSE
			to_chat(user, span_notice("Пленный передан торговому узлу. Начислена премия за задержание."))
			return TRUE
		if(!passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
			return FALSE
		var/datum/mind/passenger_mind = passenger.mind
		var/passenger_key = passenger.ckey
		var/consent = tgui_alert(passenger, "Завершить поездку на узле [contract.destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
		// An explicit "Нет" is a veto. Silence is not: complete the handoff at base fare without a review.
		if(consent == "Нет" || (!isnull(consent) && consent != "Да") || !manual_freight_passenger_valid(user, contract, terminal, passenger, passenger_mind, passenger_key, console))
			return FALSE
		if(contract.hostile_mission_completed())
			contract.settling = FALSE
			return contract.escape_hostile_passenger(passenger)
		if(!contract.complete(TRUE))
			return FALSE
		if(consent == "Да" && !contract.hostile_passenger && !QDELETED(passenger) && passenger.client && passenger.mind == passenger_mind && passenger.ckey == passenger_key)
			contract.collect_trip_review_after_delivery(passenger, passenger_mind, passenger_key)
		else if(isnull(consent) && user?.client)
			to_chat(user, span_notice("Пассажир не ответил за отведённое время: доставка завершена без оценки по базовому тарифу."))
		return TRUE
	if(overmap_freight_payload_has_unexpected_contents(payload))
		contract.fail("В транспортный груз добавлены посторонние предметы")
		return FALSE
	if(!contract.complete(TRUE))
		return FALSE
	qdel(payload)
	return TRUE

/datum/overmap/ship/proc/manual_freight_passenger_valid(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, mob/living/passenger, datum/mind/passenger_mind, passenger_key, obj/machinery/computer/camera_advanced/freight_contract/console)
	return !QDELETED(passenger) && passenger.client && passenger.mind == passenger_mind && passenger.ckey == passenger_key && !IS_UNCONSCIOUS_OR_CRIT(passenger) && !passenger.buckled && manual_freight_delivery_valid(user, contract, terminal, console)

/// The actual desk provides physical handover even when the ship camera or PDA is broken.
/obj/machinery/computer/trade_hub/click_alt(mob/user)
	if(!isliving(user) || !Adjacent(user) || !user.can_perform_action(src))
		return ..()
	var/mob/living/operator = user
	var/list/options = list()
	for(var/obj/docking_port/mobile/overmap_ship/hull in SSshuttle.mobile_docking_ports)
		var/datum/overmap/ship/ship = hull.overmap_ship
		if(!ship?.is_registered() || ship.manual_freight_terminal() != src || !ship.freight_has_permission(operator.mind, "DELIVER") || !ship.freight_has_permission(operator.mind, "VIEW"))
			continue
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(contract.settling || !ship.manual_freight_delivery_valid(operator, contract, src))
				continue
			options["[hull.name]: [contract.payload_name] ([contract.operation_id])"] = contract
	if(!length(options))
		to_chat(operator, span_notice("Нет подходящих доставок. Подведите ящик или пленника в наручниках к терминалу назначения; требуется разрешение DELIVER."))
		return CLICK_ACTION_SUCCESS
	var/choice = tgui_input_list(operator, "Выберите физически доставленный груз или пассажира.", "Сдача транспортного контракта", options, timeout = 20 SECONDS)
	if(!choice)
		return CLICK_ACTION_SUCCESS
	var/datum/overmap_freight_contract/selected = options[choice]
	var/datum/overmap/ship/selected_ship = selected?.ship_ref?.resolve()
	if(!QDELETED(selected) && selected_ship)
		selected_ship.deliver_manual_freight(operator, selected, src)
	return CLICK_ACTION_SUCCESS
