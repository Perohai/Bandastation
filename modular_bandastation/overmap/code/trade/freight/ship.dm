/// Freight state belongs to the registered hull and survives console/user changes.
/datum/overmap/ship
	var/list/freight_contracts = list()
	/// Weak index for display only; no auditing or active contract slots.
	var/list/freight_late_crates = list()
	var/freight_pending = FALSE
	var/freight_passenger_retry_at = 0
	var/list/freight_reservations = list()
	var/freight_next_offer = 0
	var/freight_next_alarm = 0
	var/list/freight_reputation = list()
	/// First paid strategic delivery earns priority refills for this ship and sender.
	var/list/freight_charters = list()
	var/list/freight_completed_by_corporation = list()
	var/list/freight_failed_by_corporation = list()
	var/list/freight_last_change_by_corporation = list()

	var/datum/bank_account/remote/freight_account
	var/list/freight_finance_history = list()
	var/list/freight_passenger_reviews = list()
	var/freight_passenger_standing = 50
	/// Sum of all corporate and passenger standings; refreshed on every change and capacity check.
	var/freight_combined_reputation = 0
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
	var/freight_route_cache_until = 0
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

/datum/overmap/ship/proc/freight_reputation_scale_count()
	return length(overmap_freight_catalog()) + 1

/// Recompute the combined progress value from the live reputation scales.
/datum/overmap/ship/proc/freight_total_reputation()
	var/total = clamp(freight_passenger_standing, 0, 100)
	for(var/corporation in overmap_freight_catalog())
		total += freight_reputation_for(corporation)
	freight_combined_reputation = total
	return total

/datum/overmap/ship/proc/freight_active_contract_limit()
	return overmap_freight_capacity_limit(freight_total_reputation(), freight_reputation_scale_count())

/datum/overmap/ship/proc/prune_freight_contracts()
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if(contract.status == FREIGHT_CONTRACT_ACTIVE)
			contract.check_validity()
		else if(!isnull(contract.resolved_at) && world.time >= contract.resolved_at + FREIGHT_CONTRACT_HISTORY)
			qdel(contract)

/// Public preflight list. Compare operation IDs again after a pilot confirms departure.
/datum/overmap/ship/proc/freight_ashore()
	var/list/missing = list()
	for(var/datum/overmap_freight_contract/trip as anything in freight_contracts)
		if(trip.accepting || trip.status != FREIGHT_CONTRACT_ACTIVE)
			continue
		if(!freight_payload_on_hull(trip.payload_ref?.resolve(), port))
			missing += "[trip.operation_id] · [trip.payload_name]"
	return missing

/// Only physical facts belong in the manifest, never a passenger's private objectives.
/datum/overmap_freight_contract/proc/next_freight_step(current_node, on_hull, at_terminal, at_destination, selected)
	if(settling)
		return "Идёт приёмка. Дождитесь расчёта."
	if(incident_deadline)
		return "Сначала проверьте груз. Порядок действий указан ниже."
	if(at_terminal)
		return "У терминала. Выберите «Сдать перевозку» → [operation_id]."
	if(!on_hull)
		if(at_destination)
			return "Поставьте груз или подведите пассажира вплотную к торговому терминалу в том же помещении."
		return kind == FREIGHT_KIND_PASSENGER ? "Пассажир вне борта. Встретьте его у торгового терминала и проводите на корабль до вылета." : "Груз вне борта. Заберите его у торгового терминала и погрузите до вылета."
	if(!at_destination)
		if(seized)
			return "Пристыкуйтесь к любому торговому узлу и продайте партию через камеру трюма."
		if(current_node == destination_name)
			return "Проверьте сектор назначения и связь с терминалом."
		return "На борту. Следующая остановка — [destination_name]."
	if(kind == FREIGHT_KIND_PASSENGER)
		return "Проводите пассажира к торговому терминалу. Alt+ЛКМ по терминалу → запросить высадку."
	if(manual_transport)
		return "Выгрузите ящик вплотную к торговому терминалу. Alt+ЛКМ по терминалу → сдать ящик. Камера не требуется."
	return selected ? "Груз выбран. Подтвердите сдачу в манифесте." : "Оставьте груз в трюме. Выберите его камерой и вернитесь в манифест."

/// Both the PDA and the console use the same delivery eligibility and countdown.
/datum/overmap/ship/proc/freight_manifest(turf/selected_turf, source_name, can_deliver, manual_console_available = TRUE)
	var/list/contracts = list()
	var/list/terminal_context
	var/terminal_context_resolved = FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.accepting)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		if(contract.status == FREIGHT_CONTRACT_FAILED && istype(payload, /obj/structure/closet/crate/freight_contract))
			var/obj/structure/closet/crate/freight_contract/crate = payload
			if(crate.freight_late_delivery)
				continue
		var/selected = !contract.manual_transport && payload && selected_turf && freight_payload_at(payload, selected_turf)
		var/stage
		var/at_terminal = FALSE
		var/active = contract.status == FREIGHT_CONTRACT_ACTIVE
		var/on_hull = active && !QDELETED(payload) && freight_payload_on_hull(payload, port)
		var/at_destination = contract.accepts_node(source_name, navigation?.sector)
		if(active && !on_hull && at_destination && contract.terminal_handoff_allowed)
			if(!terminal_context_resolved)
				terminal_context = manual_freight_context()
				terminal_context_resolved = TRUE
			at_terminal = manual_freight_at_terminal(contract, terminal_context?["terminal"], terminal_context)
		if(active)
			stage = contract.next_freight_step(source_name, on_hull, at_terminal, at_destination, selected)
		var/display_reward = active ? contract.documented_freight_reward() : contract.reward
		var/near_console = manual_console_available && at_terminal && contract.public_handoff_ready()
		var/ready = can_deliver && active && !contract.incident_deadline && !contract.settling && at_destination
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
			"reward" = display_reward,
			"base" = overmap_freight_reward(contract.kind),
			"expressBonus" = freight_quote(contract.kind, contract.express) - overmap_freight_reward(contract.kind),
			"quoted" = contract.quoted_reward,
			"serviceLabel" = contract.service_terms?["label"],
			"escortNotice" = contract.service_terms?["escort"],
			"serviceDelta" = contract.service_terms?["delta"],
			"paperworkDelta" = active ? display_reward - contract.reward : contract.paperwork_delta,
			"invoiceDelta" = contract.invoice_delta,
			"routeBonus" = active && contract.route_bonus_pending ? FREIGHT_ROUTE_BONUS : contract.route_bonus,
			"awaitingReview" = contract.status == FREIGHT_CONTRACT_COMPLETED && contract.kind == FREIGHT_KIND_PASSENGER && !contract.trip_rating_locked,
			"rewardPaid" = contract.reward_paid,
			"latePaid" = contract.late_paid_amount,
			"detentionBonus" = contract.detention_bonus_amount,
			"rating" = contract.trip_rating,
			"reputationDelta" = contract.reputation_delta,
			"review" = contract.status == FREIGHT_CONTRACT_COMPLETED ? contract.trip_review : null,
			"fare" = contract.fare_before_rating,
			"seized" = contract.seized,
			"seconds" = contract.seized ? 0 : max(0, ceil((contract.deadline - world.time) / (1 SECONDS))),
			"selected" = selected,
			"manual" = contract.manual_transport,
			"terminalHandoffPending" = active && !QDELETED(payload) && contract.terminal_handoff_allowed && !on_hull,
			"stage" = stage,
			"status" = contract.status,
			"failure_reason" = contract.failure_reason,
			"witness" = contract.condition_witness,
			"incident" = contract.incident_description(),
			"incidentSeconds" = contract.incident_deadline ? max(0, ceil((contract.incident_deadline - world.time) / (1 SECONDS))) : 0,
			"nearConsole" = near_console,
			"ready" = ready && ((selected && on_hull) || near_console),
		))
	// Late claims remain visible even after the original failed contract is pruned.
	for(var/datum/weakref/crate_ref as anything in freight_late_crates.Copy())
		var/obj/structure/closet/crate/freight_contract/crate = crate_ref?.resolve()
		var/list/claim = crate?.freight_late_delivery
		var/datum/weakref/owner_ref = claim?["ship"]
		if(QDELETED(crate) || !claim || owner_ref?.resolve() != src)
			freight_late_crates -= crate_ref
			continue
		var/eligible = crate.freight_late_intact()
		contracts += list(list(
			"id" = REF(crate),
			"number" = claim["number"],
			"waybill" = claim["waybill"],
			"name" = crate.name,
			"destination" = claim["destination"],
			"source" = claim["source"],
			"kind" = FREIGHT_KIND_CRATE,
			"kindLabel" = overmap_freight_kind_label(FREIGHT_KIND_CRATE),
			"reward" = claim["amount"],
			"quoted" = claim["quoted"],
			"reputationDelta" = claim["reputation"],
			"status" = FREIGHT_CONTRACT_FAILED,
			"failure_reason" = "Истёк срок доставки",
			"lateDelivery" = TRUE,
			"lateEligible" = eligible,
			"manual" = TRUE,
			"ready" = FALSE,
		))
	return contracts

/// Retain feedback independently of the short-lived manifest and financial permissions.
/datum/overmap/ship/proc/record_freight_passenger_review(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || contract.ship_ref?.resolve() != src || contract.kind != FREIGHT_KIND_PASSENGER || contract.status != FREIGHT_CONTRACT_COMPLETED || (!contract.trip_rating && !length(contract.trip_review)))
		return
	freight_passenger_reviews.Insert(1, list(list(
		"operation" = contract.operation_id,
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
	freight_total_reputation()
	ship_ui_changed("freight")
	return freight_passenger_last_delta

/datum/overmap/ship/proc/neutralize_passenger_standing(reason, amount = 0)
	var/old_value = freight_passenger_standing
	freight_passenger_standing = clamp(old_value + amount, 0, 100)
	freight_passenger_neutralized++
	freight_passenger_last_delta = freight_passenger_standing - old_value
	freight_passenger_last_reason = reason
	freight_total_reputation()
	ship_ui_changed("freight")
	return freight_passenger_last_delta

/// Show this ninth, independent scale in both existing reputation interfaces.
/datum/overmap/ship/proc/freight_passenger_standing_data()
	return list("name" = "Пассажирские перевозки", "value" = freight_passenger_standing, "tier" = overmap_freight_reputation_tier(freight_passenger_standing), "completed" = freight_passenger_completed, "failed" = freight_passenger_failed, "neutralized" = freight_passenger_neutralized, "last_delta" = freight_passenger_last_delta, "last_reason" = freight_passenger_last_reason, "passenger" = TRUE)
