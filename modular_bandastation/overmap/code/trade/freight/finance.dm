/// Lazily create an account that is deliberately excluded from the station's personal-account registry.
/datum/overmap/ship/proc/get_freight_account()
	RETURN_TYPE(/datum/bank_account/remote)
	if(QDELETED(src) || QDELETED(port))
		return null
	if(!freight_account || QDELETED(freight_account))
		var/ship_name = port.name ? port.name : "Неизвестный корабль"
		freight_account = new /datum/bank_account/remote/freight("Счёт корабля «[ship_name]»", null, 1, FALSE)
		freight_account.pay_token = null
	return freight_account

/// Outstanding passenger adjustments are paid before new income can be spent.
/datum/bank_account/remote/freight/adjust_money(amount, reason, operation_type, actor, source, recipient, id)
	. = ..()
	if(. && amount > 0 && account_debt > 0 && account_balance > 0)
		pay_debt(min(account_debt, account_balance))

/// Credit one completed contract exactly once and append the ship-specific finance ledger.
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract, detention_bonus_amount = 0)
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_ACTIVE || !contract.settling || contract.ship_ref?.resolve() != src || !IS_FINITE(contract.reward) || contract.reward <= 0 || !IS_FINITE(detention_bonus_amount) || detention_bonus_amount < 0)
		return FALSE
	var/operation_id = contract.operation_id
	if(contract.reward_paid || contract.detention_bonus_paid || !operation_id || (detention_bonus_amount && (contract.kind != FREIGHT_KIND_PASSENGER || !contract.hostile_passenger)))
		return FALSE
	var/amount = contract.rated_fare()
	var/total_amount = amount + detention_bonus_amount
	var/datum/bank_account/remote/account = get_freight_account()
	var/payment_reason = detention_bonus_amount ? "Транспортный контракт и премия за задержание: [contract.payload_name]" : "Транспортный контракт: [contract.payload_name]"
	var/previous_balance = account?.account_balance
	var/previous_debt = account?.account_debt
	if(!account || !account.adjust_money(total_amount, payment_reason, "freight_delivery", null, contract.source_name, contract.destination_name, operation_id))
		return FALSE
	if(isnull(contract.fare_before_rating))
		contract.fare_before_rating = contract.reward
	contract.reward = amount
	contract.reward_paid = TRUE
	contract.detention_bonus_amount = detention_bonus_amount
	contract.detention_bonus_paid = !!detention_bonus_amount
	var/debt_collected = previous_debt - account.account_debt
	var/base_debt_collected = min(amount, debt_collected)
	var/base_balance = previous_balance + amount - base_debt_collected
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "income",
		"contract" = contract.payload_name,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"amount" = contract.reward,
		"rating" = contract.kind == FREIGHT_KIND_PASSENGER ? contract.trip_rating : null,
		"fare" = contract.fare_before_rating,
		"balance" = base_balance,
		"posted_amount" = amount - base_debt_collected,
		"debt_collected" = base_debt_collected,
		"debt_change" = -base_debt_collected,
		"debt" = previous_debt - base_debt_collected,
		"id" = operation_id,
	))
	if(detention_bonus_amount)
		record_freight_transaction(list(
			"time" = round_timestamp("hh:mm"),
			"type" = "detention_bonus",
			"contract" = "Премия за задержание: [contract.payload_name]",
			"source" = contract.source_name,
			"destination" = contract.destination_name,
			"amount" = detention_bonus_amount,
			"balance" = account.account_balance,
			"posted_amount" = detention_bonus_amount - (debt_collected - base_debt_collected),
			"debt_collected" = debt_collected - base_debt_collected,
			"debt_change" = base_debt_collected - debt_collected,
			"debt" = account.account_debt,
			"id" = "[operation_id]-detention",
		))
	return TRUE

/// Apply passenger feedback only after the passenger has been handed off and the contract is complete.
/// The base fare and baseline standing are settled first; this applies only the rating difference.
/datum/overmap_freight_contract/proc/apply_trip_review(rating, review)
	if(status != FREIGHT_CONTRACT_COMPLETED || kind != FREIGHT_KIND_PASSENGER || !reward_paid || trip_rating_locked || !isnum(rating) || !(rating in list(0, 1, 2, 3, 4, 5)))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(ship))
		return FALSE
	var/base_fare = fare_before_rating
	if(!isnum(base_fare) || base_fare <= 0)
		base_fare = reward
	var/new_fare = overmap_freight_rated_fare(base_fare - route_bonus, rating) + route_bonus
	var/payment_delta = new_fare - reward
	var/datum/bank_account/remote/account = ship.get_freight_account()
	if(!account || !operation_id)
		return FALSE
	// Lock before touching money or emitting reputation signals.
	trip_rating_locked = TRUE
	trip_rating = rating
	trip_review = istext(review) ? trim(review) : null
	var/rating_operation_id = "[operation_id]-rating"
	var/previous_balance = account.account_balance
	var/previous_debt = account.account_debt
	var/reason = "Корректировка тарифа по оценке пассажира №[operation_id]"
	if(payment_delta < 0)
		var/collect_now = min(-payment_delta, max(0, account.account_balance))
		if(collect_now && !account.adjust_money(-collect_now, reason, "freight_rating", null, source_name, destination_name, rating_operation_id))
			collect_now = 0
		// Keep the unpaid part even when the captain already distributed the fare.
		account.account_debt += -payment_delta - collect_now
	else if(payment_delta > 0)
		account.adjust_money(payment_delta, reason, "freight_rating", null, source_name, destination_name, rating_operation_id)
	reward = new_fare
	var/rating_label = rating ? "[rating]/5" : "без оценки"
	// The cap may have reduced the initial credit. Never claw back points the ship did not receive.
	var/rated_standing = overmap_freight_passenger_reputation(rating)
	var/standing_delta = rated_standing - (rated_standing < 0 ? reputation_delta : overmap_freight_passenger_reputation(0))
	if(standing_delta)
		reputation_delta += ship.adjust_passenger_standing(standing_delta, "Оценка поездки [rating_label]", null, FALSE)
	// The original delivery entry is immutable; the rating has its own operation.
	ship.record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "freight_rating",
		"contract" = payload_name,
		"contract_id" = operation_id,
		"source" = source_name,
		"destination" = destination_name,
		"amount" = payment_delta,
		"posted_amount" = account.account_balance - previous_balance,
		"debt_change" = account.account_debt - previous_debt,
		"debt_collected" = max(0, previous_debt - account.account_debt),
		"debt" = account.account_debt,
		"rating" = rating,
		"fare" = base_fare,
		"balance" = account.account_balance,
		"id" = rating_operation_id,
	))
	ship.record_freight_passenger_review(src)
	var/standing_label = reputation_delta > 0 ? "+[reputation_delta]" : "[reputation_delta]"
	ship.notify_freight_crew("Оценка поездки: [rating_label]. Пассажирская репутация: [standing_label]. Тариф [fare_before_rating] кр., выплата [reward] кр. Долг по корректировкам: [account.account_debt] кр.")
	var/mob/living/passenger = payload_ref?.resolve()
	if(passenger?.client)
		to_chat(passenger, span_notice("Поездка завершена. [rating_label]. Перевозчику выплачено [reward] кр."))
	return TRUE

/// Wait briefly for the exact observer to reconnect, never follow the key into a new character.
/datum/overmap_freight_contract/proc/wait_for_trip_reviewer(mob/dead/observer/reviewer, passenger_key, reconnect_deadline)
	while(!QDELETED(src) && !QDELETED(reviewer) && status == FREIGHT_CONTRACT_COMPLETED && !trip_rating_locked)
		if(reviewer.client)
			return reviewer.ckey == passenger_key
		if(world.time >= reconnect_deadline)
			return FALSE
		sleep(2 SECONDS)
	return FALSE

/// The passenger's body has been removed and the contract settled before this prompt.
/datum/overmap_freight_contract/proc/collect_trip_review_after_delivery(mob/dead/observer/reviewer, passenger_key)
	if(!passenger_key || status != FREIGHT_CONTRACT_COMPLETED || hostile_passenger || trip_rating_locked)
		return FALSE
	var/reconnect_deadline = world.time + (2 MINUTES)
	var/rating
	var/review
	while(wait_for_trip_reviewer(reviewer, passenger_key, reconnect_deadline))
		rating = request_trip_rating(reviewer)
		if(QDELETED(src) || trip_rating_locked)
			return FALSE
		if(QDELETED(reviewer))
			break
		if(reviewer.client)
			if(reviewer.ckey != passenger_key)
				break
			while(wait_for_trip_reviewer(reviewer, passenger_key, reconnect_deadline))
				review = request_trip_review(reviewer)
				if(QDELETED(src) || trip_rating_locked)
					return FALSE
				if(QDELETED(reviewer))
					break
				if(reviewer.client)
					if(reviewer.ckey != passenger_key)
						break
					return apply_trip_review(rating, review)
				if(world.time >= reconnect_deadline)
					break
			// A confirmed rating remains valid even if the optional review is interrupted.
			return apply_trip_review(rating, null)
		if(world.time >= reconnect_deadline)
			break
	if(!QDELETED(src))
		trip_rating_locked = TRUE
	return FALSE

/// Read model for the PDA finance page; callers receive copies of ledger entries.
/datum/overmap/ship/proc/freight_finance_data(datum/mind/viewer)
	if(!freight_has_permission(viewer, "FINANCE_VIEW"))
		return null
	var/datum/bank_account/remote/account = get_freight_account()
	var/list/history = list()
	for(var/list/entry as anything in freight_finance_history)
		history += list(entry.Copy())
	return list(
		"balance" = account ? account.account_balance : 0,
		"debt" = account ? account.account_debt : 0,
		"history" = history,
	)

/// Keep the newest operations first, including expenses as negative amounts.
/datum/overmap/ship/proc/record_freight_transaction(list/entry)
	freight_finance_history.Insert(1, list(entry))
	if(length(freight_finance_history) > 100)
		freight_finance_history.Cut(101)

/// Resolve or create a registered personal account for a crew member, even without a worn ID card.
/datum/overmap/ship/proc/freight_personal_account_for(mob/living/carbon/human/recipient)
	if(!istype(recipient) || QDELETED(recipient))
		return null
	var/datum/bank_account/personal
	if(recipient.account_id)
		personal = SSeconomy.bank_accounts_by_id["[recipient.account_id]"]
		if(personal && !QDELETED(personal) && personal.add_to_accounts && !personal.replaceable && !IS_DEPARTMENTAL_ACCOUNT(personal))
			return personal
	var/obj/item/card/id/id_card = recipient.wear_id
	if(!istype(id_card) || QDELETED(id_card))
		id_card = null
	// A worn card is not proof of ownership. Never adopt its account ID.
	var/datum/bank_account/card_account = id_card?.registered_account
	var/datum/job/account_job = recipient.mind?.assigned_role
	if(!account_job)
		account_job = SSjob.get_job_type(/datum/job/unassigned)
	personal = new(recipient.real_name, account_job, 1, TRUE)
	if(!personal)
		return null
	personal.replaceable = FALSE
	recipient.account_id = personal.account_id
	if(personal.account_id)
		recipient.add_mob_memory(/datum/memory/key/account, remembered_id = personal.account_id)
	// Only a blank, empty placeholder card can be linked automatically.
	if(id_card && (!card_account || (card_account.replaceable && !card_account.add_to_accounts && !card_account.account_balance && !IS_DEPARTMENTAL_ACCOUNT(card_account))))
		id_card.set_account(personal)
	return personal

/// The captain chooses a crew member, never an arbitrary bank account or a card.
/datum/overmap/ship/proc/pay_freight_bonus(datum/mind/actor, member_id, amount)
	if(!freight_is_captain(actor) || !isnum(amount) || !(amount in list(100, 250, 500)))
		return FALSE
	// The UI balance is only a snapshot. Validate against the live ship account below instead:
	// a previous bonus can make the snapshot stale without making this payment invalid.
	var/datum/mind/member = member_id == REF(actor) ? actor : freight_resolve_crew_mind(member_id)
	var/mob/living/carbon/human/recipient = member?.current
	if(!istype(recipient) || recipient.mind != member)
		return FALSE
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account) || !account.has_money(amount))
		return FALSE
	var/datum/bank_account/personal = freight_personal_account_for(recipient)
	if(QDELETED(personal) || personal == account)
		return FALSE
	var/reason = "Премия экипажу [port.name] от [actor.current?.real_name]"
	var/previous_balance = account.account_balance
	var/previous_debt = account.account_debt
	if(!personal.transfer_money(account, amount, reason, "freight_bonus", actor.current?.real_name))
		return FALSE
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "bonus",
		"contract" = "Премия экипажу",
		"source" = actor.current?.real_name,
		"destination" = personal.account_holder,
		"amount" = -amount,
		"balance" = account.account_balance,
		"posted_amount" = account.account_balance - previous_balance,
		"debt_change" = account.account_debt - previous_debt,
		"debt_collected" = max(0, previous_debt - account.account_debt),
		"debt" = account.account_debt,
	))
	to_chat(recipient, span_notice("[reason]: [amount] кр."))
	return TRUE

/// Unrated trips retain their fare. Ratings apply to the final, possibly modified fare once.
/datum/overmap_freight_contract/proc/rated_fare()
	if(reward_paid || kind != FREIGHT_KIND_PASSENGER || !(trip_rating in list(1, 2, 3, 4, 5)))
		return reward
	return overmap_freight_rated_fare(reward - route_bonus, trip_rating) + route_bonus

/// Apply feedback only to passenger service. The route supplement is fixed.
/proc/overmap_freight_rated_fare(base_fare, rating)
	return rating ? round(base_fare * (0.4 + 0.2 * rating)) : base_fare
