/// Freight state belongs to the registered hull and survives console/user changes.
/datum/overmap/ship
	var/list/freight_contracts = list()
	var/freight_pending = FALSE
	var/freight_passenger_retry_at = 0
	var/list/freight_reservations = list()
	var/freight_next_offer = 0
	var/list/freight_reputation = list()
	var/list/freight_completed_by_corporation = list()
	var/list/freight_failed_by_corporation = list()
	var/list/freight_last_change_by_corporation = list()

	var/datum/bank_account/remote/freight_account
	var/list/freight_finance_history = list()
	var/freight_contract_serial = 0
	var/list/freight_access = list()
	var/list/freight_access_history = list()
	var/list/freight_offer_boards = list()
	var/list/freight_route_cache = list()
	var/list/freight_route_cache_until = list()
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
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.accepting)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		var/selected = payload && selected_turf && freight_payload_at(payload, selected_turf)
		contracts += list(list(
			"id" = REF(contract),
			"name" = contract.passenger_title ? "[contract.passenger_title] · [contract.payload_name]" : contract.payload_name,
			"destination" = contract.destination_name,
			"source" = contract.source_name,
			"kind" = contract.kind,
			"express" = contract.express,
			"reward" = contract.reward,
			"rating" = contract.trip_rating,
			"fare" = contract.fare_before_rating,
			"seconds" = max(0, ceil((contract.deadline - world.time) / (1 SECONDS))),
			"selected" = selected,
			"status" = contract.status,
			"failure_reason" = contract.failure_reason,
			"incident" = contract.incident_description(),
			"incidentSeconds" = contract.incident_deadline ? max(0, ceil((contract.incident_deadline - world.time) / (1 SECONDS))) : 0,
			"ready" = can_deliver && !contract.incident_deadline && contract.status == FREIGHT_CONTRACT_ACTIVE && selected && !contract.settling && source_name == contract.destination_name && contract.sector_ref?.resolve() == navigation?.sector,
		))
	return contracts
