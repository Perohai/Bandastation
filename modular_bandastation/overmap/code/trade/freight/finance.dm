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
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_ACTIVE || !contract.settling || contract.ship_ref?.resolve() != src || !IS_FINITE(contract.reward) || contract.reward <= 0)
		return FALSE
	var/operation_id = contract.operation_id
	if(contract.reward_paid || !operation_id)
		return FALSE
	var/amount = contract.rated_fare()
	var/datum/bank_account/remote/account = get_freight_account()
	if(!account || !account.adjust_money(amount, "Транспортный контракт: [contract.payload_name]", "freight_delivery", null, contract.source_name, contract.destination_name, operation_id))
		return FALSE
	contract.fare_before_rating = contract.reward
	contract.reward = amount
	contract.reward_paid = TRUE
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "income",
		"contract" = contract.payload_name,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"amount" = contract.reward,
		"rating" = contract.kind == "passenger" ? contract.trip_rating : null,
		"fare" = contract.fare_before_rating,
		"balance" = account.account_balance,
		"id" = operation_id,
	))
	return TRUE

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

/// The captain chooses a crew member, never an arbitrary bank account or a card.
/datum/overmap/ship/proc/pay_freight_bonus(datum/mind/actor, member_id, amount, expected_balance)
	if(!freight_is_captain(actor) || !isnum(amount) || !(amount in list(100, 250, 500)))
		return FALSE
	var/datum/mind/member = freight_resolve_crew_mind(member_id)
	var/mob/living/carbon/human/recipient = member?.current
	if(!istype(recipient) || recipient.mind != member || !recipient.account_id)
		return FALSE
	var/datum/bank_account/personal = SSeconomy.bank_accounts_by_id["[recipient.account_id]"]
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(personal) || QDELETED(account) || personal == account || account.account_balance != expected_balance)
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
