/// Freight state belongs to the registered hull and survives console/user changes.
/datum/overmap/ship
	var/list/freight_contracts = list()
	var/freight_pending = FALSE
	var/freight_passenger_retry_at = 0
	var/list/freight_reservations = list()
	var/freight_next_offer = 0
	var/freight_next_alarm = 0
	var/list/freight_reputation = list()
	var/list/freight_completed_by_corporation = list()
	var/list/freight_failed_by_corporation = list()
	var/list/freight_last_change_by_corporation = list()

	var/datum/bank_account/remote/freight_account
	var/list/freight_finance_history = list()
	var/list/freight_passenger_reviews = list()
	var/freight_passenger_standing = 50
	var/freight_passenger_completed = 0
	var/freight_passenger_failed = 0
	var/freight_passenger_neutralized = 0
	var/freight_passenger_last_delta = 0
	var/freight_passenger_last_reason
	var/freight_contract_serial = 0
	var/list/freight_access = list()
	var/list/freight_access_history = list()
	var/list/freight_offer_boards = list()
	var/list/freight_route_cache = list()
	var/list/freight_route_cache_until = list()
	var/datum/weakref/freight_route_sector_ref
	var/datum/weakref/freight_route_berth_ref
	var/freight_route_transitioning = FALSE
	var/freight_offer_serial = 0
	var/freight_reservation_serial = 0

/datum/overmap/ship/proc/active_freight_contract_count()
	var/active_count = 0
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.status == FREIGHT_CONTRACT_ACTIVE)
			active_count++
	return active_count

/datum/overmap/ship/proc/prune_freight_contracts()
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if(contract.status == FREIGHT_CONTRACT_ACTIVE)
			contract.check_validity()
		else if(!isnull(contract.resolved_at) && world.time >= contract.resolved_at + FREIGHT_CONTRACT_HISTORY)
			qdel(contract)

/// Both the PDA and the console use the same delivery eligibility and countdown.
/datum/overmap/ship/proc/freight_manifest(turf/selected_turf, source_name, can_deliver)
	var/list/contracts = list()
	var/list/terminal_context
	var/terminal_context_resolved = FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.accepting)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		var/selected = !contract.manual_transport && payload && selected_turf && freight_payload_at(payload, selected_turf)
		var/stage
		var/at_terminal = FALSE
		var/active = contract.status == FREIGHT_CONTRACT_ACTIVE
		var/on_hull = active && !QDELETED(payload) && freight_payload_on_hull(payload, port)
		if(contract.terminal_handoff_allowed && active)
			var/node = on_hull ? null : manual_freight_node(payload)
			if(on_hull)
				stage = source_name == contract.destination_name ? "На борту: выгрузите на узел назначения" : "На борту"
			else if(node == contract.destination_name)
				if(!terminal_context_resolved)
					terminal_context = manual_freight_context()
					terminal_context_resolved = TRUE
				at_terminal = manual_freight_at_terminal(contract, terminal_context?["terminal"], terminal_context)
				stage = at_terminal ? "У терминала назначения · Alt+ЛКМ по терминалу для сдачи" : "На узле назначения: доставьте к терминалу"
			else if(node)
				stage = "На узле: доставьте на борт до отстыковки"
			else
				stage = "Проверка местоположения"
		var/near_console = contract.manual_transport && at_terminal
		var/ready = can_deliver && active && !contract.incident_deadline && !contract.settling && source_name == contract.destination_name && contract.sector_ref?.resolve() == navigation?.sector
		// The desk advertises physical presence. Private objectives are evaluated only at settlement.
		contracts += list(list(
			"id" = REF(contract),
			"number" = contract.operation_id,
			"waybill" = contract.freight_waybill_number,
			"paperwork" = contract.freight_paperwork_task ? contract.freight_paperwork_label() : null,
			"paperworkDone" = contract.freight_paperwork_done,
			"paperworkResult" = contract.freight_paperwork_result,
			"settling" = contract.settling,
			"name" = contract.passenger_title ? "[contract.passenger_title] · [contract.payload_name]" : contract.payload_name,
			"destination" = contract.destination_name,
			"source" = contract.source_name,
			"kind" = contract.kind,
			"kindLabel" = overmap_freight_kind_label(contract.kind),
			"express" = contract.express,
			"reward" = contract.reward,
			"base" = overmap_freight_reward(contract.kind),
			"expressBonus" = freight_quote(contract.kind, contract.express) - overmap_freight_reward(contract.kind),
			"quoted" = contract.quoted_reward,
			"routeBonus" = active && contract.route_bonus_pending ? FREIGHT_ROUTE_BONUS : contract.route_bonus,
			"rewardPaid" = contract.reward_paid,
			"detentionBonus" = contract.detention_bonus_amount,
			"rating" = contract.trip_rating,
			"reputationDelta" = contract.reputation_delta,
			"review" = contract.status == FREIGHT_CONTRACT_COMPLETED ? contract.trip_review : null,
			"fare" = contract.fare_before_rating,
			"seconds" = max(0, ceil((contract.deadline - world.time) / (1 SECONDS))),
			"selected" = selected,
			"manual" = contract.manual_transport,
			"terminalHandoffPending" = active && !QDELETED(payload) && contract.terminal_handoff_allowed && !on_hull,
			"stage" = stage,
			"status" = contract.status,
			"failure_reason" = contract.failure_reason,
			"incident" = contract.incident_description(),
			"incidentSeconds" = contract.incident_deadline ? max(0, ceil((contract.incident_deadline - world.time) / (1 SECONDS))) : 0,
			"nearConsole" = near_console,
			"ready" = ready && ((selected && on_hull) || near_console),
		))
	return contracts

/// Retain feedback independently of the short-lived manifest and financial permissions.
/datum/overmap/ship/proc/record_freight_passenger_review(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || contract.ship_ref?.resolve() != src || contract.kind != FREIGHT_KIND_PASSENGER || contract.status != FREIGHT_CONTRACT_COMPLETED || (!contract.trip_rating && !length(contract.trip_review)))
		return
	freight_passenger_reviews.Insert(1, list(list(
		"time" = round_timestamp("hh:mm"),
		"passenger" = contract.payload_name,
		"title" = contract.passenger_title,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"rating" = contract.trip_rating,
		"reputationDelta" = contract.reputation_delta,
		"review" = contract.trip_review,
	)))
	if(length(freight_passenger_reviews) > 100)
		freight_passenger_reviews.Cut(101)

/datum/overmap/ship/proc/freight_review_data(datum/mind/viewer)
	var/list/result = list()
	if(!freight_has_permission(viewer, "VIEW"))
		return result
	for(var/list/entry as anything in freight_passenger_reviews)
		result += list(entry.Copy())
	return result

/// Passenger service is independent of the eight corporate freight standings.
/datum/overmap/ship/proc/adjust_passenger_standing(amount, reason, completed, count_outcome = TRUE)
	var/old_value = freight_passenger_standing
	freight_passenger_standing = clamp(old_value + amount, 0, 100)
	if(count_outcome)
		if(completed)
			freight_passenger_completed++
		else
			freight_passenger_failed++
	freight_passenger_last_delta = freight_passenger_standing - old_value
	freight_passenger_last_reason = reason
	return freight_passenger_last_delta

/datum/overmap/ship/proc/neutralize_passenger_standing(reason, amount = 0)
	var/old_value = freight_passenger_standing
	freight_passenger_standing = clamp(old_value + amount, 0, 100)
	freight_passenger_neutralized++
	freight_passenger_last_delta = freight_passenger_standing - old_value
	freight_passenger_last_reason = reason
	return freight_passenger_last_delta

/// Show this ninth, independent scale in both existing reputation interfaces.
/datum/overmap/ship/proc/freight_passenger_standing_data()
	return list("name" = "Пассажирские перевозки", "value" = freight_passenger_standing, "tier" = overmap_freight_reputation_tier(freight_passenger_standing), "completed" = freight_passenger_completed, "failed" = freight_passenger_failed, "neutralized" = freight_passenger_neutralized, "last_delta" = freight_passenger_last_delta, "last_reason" = freight_passenger_last_reason, "passenger" = TRUE)
