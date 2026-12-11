/// Lazily create an account that is deliberately excluded from the station's personal-account registry.
/datum/overmap/ship/proc/get_freight_account()
	if(QDELETED(src) || QDELETED(port))
		return null
	if(!freight_account || QDELETED(freight_account))
		var/ship_name = port.name ? port.name : "Неизвестный корабль"
		freight_account = new /datum/bank_account/remote("Счёт корабля «[ship_name]»", null, 1, FALSE)
		freight_account.pay_token = null
	return freight_account

/// Credit one completed contract exactly once and append the ship-specific finance ledger.
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract, detention_bonus_amount = 0)
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_ACTIVE || !contract.settling || contract.ship_ref?.resolve() != src || !IS_FINITE(contract.reward) || contract.reward <= 0 || !IS_FINITE(detention_bonus_amount) || detention_bonus_amount < 0)
		return FALSE
	var/operation_id = contract.operation_id
	if(contract.reward_paid || contract.detention_bonus_paid || !operation_id || (detention_bonus_amount && (contract.kind != "passenger" || !contract.hostile_passenger)))
		return FALSE
	var/amount = contract.rated_fare()
	var/total_amount = amount + detention_bonus_amount
	var/datum/bank_account/remote/account = get_freight_account()
	var/payment_reason = detention_bonus_amount ? "Транспортный контракт и премия за задержание: [contract.payload_name]" : "Транспортный контракт: [contract.payload_name]"
	if(!account || !account.adjust_money(total_amount, payment_reason, "freight_delivery", null, contract.source_name, contract.destination_name, operation_id))
		return FALSE
	if(isnull(contract.fare_before_rating))
		contract.fare_before_rating = contract.reward
	contract.reward = amount
	contract.reward_paid = TRUE
	contract.detention_bonus_amount = detention_bonus_amount
	contract.detention_bonus_paid = !!detention_bonus_amount
	var/base_balance = account.account_balance - detention_bonus_amount
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "income",
		"contract" = contract.payload_name,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"amount" = contract.reward,
		"rating" = contract.kind == "passenger" ? contract.trip_rating : null,
		"fare" = contract.fare_before_rating,
		"balance" = base_balance,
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
			"id" = "[operation_id]-detention",
		))
	return TRUE

/// Apply passenger feedback only after the passenger has been handed off and the contract is complete.
/// The base fare and baseline standing are settled first; this applies only the rating difference.
/datum/overmap_freight_contract/proc/apply_trip_review(rating, review)
	if(status != FREIGHT_CONTRACT_COMPLETED || kind != "passenger" || !reward_paid || trip_rating_locked || !isnum(rating) || !(rating in list(0, 1, 2, 3, 4, 5)))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(ship))
		return FALSE
	var/base_fare = fare_before_rating
	if(!isnum(base_fare) || base_fare <= 0)
		base_fare = reward
	var/new_fare = rating ? round(base_fare * (0.4 + 0.2 * rating)) : base_fare
	var/payment_delta = new_fare - reward
	var/datum/bank_account/remote/account = ship.get_freight_account()
	if(payment_delta && (!account || !account.adjust_money(payment_delta, "Корректировка тарифа по оценке пассажира", "freight_rating", null, source_name, destination_name, operation_id)))
		return FALSE
	trip_rating = rating
	trip_review = istext(review) ? trim(review) : null
	trip_rating_locked = TRUE
	reward = new_fare
	var/rating_label = rating ? "[rating]/5" : "без оценки"
	var/standing_delta = overmap_freight_passenger_reputation(rating) - overmap_freight_passenger_reputation(0)
	if(standing_delta)
		reputation_delta += ship.adjust_passenger_standing(standing_delta, "Оценка поездки [rating_label]", null, FALSE)
	for(var/list/entry as anything in ship.freight_finance_history)
		if(entry["id"] != operation_id)
			continue
		entry["amount"] = reward
		entry["rating"] = rating
		entry["fare"] = base_fare
		entry["balance"] = account?.account_balance
		break
	ship.record_freight_passenger_review(src)
	var/standing_label = reputation_delta > 0 ? "+[reputation_delta]" : "[reputation_delta]"
	ship.notify_freight_crew("Оценка поездки: [rating_label]. Пассажирская репутация: [standing_label]. Тариф [fare_before_rating] кр., выплата [reward] кр.")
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
	var/datum/bank_account/personal = freight_personal_account_for(recipient)
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(personal) || QDELETED(account) || personal == account || !account.has_money(amount))
		return FALSE
	var/reason = "Премия экипажу [port.name] от [actor.current?.real_name]"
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
	))
	to_chat(recipient, span_notice("[reason]: [amount] кр."))
	return TRUE

/// Unrated trips retain their fare. Ratings apply to the final, possibly modified fare once.
/datum/overmap_freight_contract/proc/rated_fare()
	if(reward_paid || kind != "passenger" || !(trip_rating in list(1, 2, 3, 4, 5)))
		return reward
	return round(reward * (0.4 + 0.2 * trip_rating))
