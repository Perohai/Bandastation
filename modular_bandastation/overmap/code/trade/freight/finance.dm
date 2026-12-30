/// Starting capital assigned to a newly created ship account. Only hulls that opt in receive it.
/obj/docking_port/mobile/overmap_ship
	var/freight_starting_balance = 0

/// Lazily create an account that is deliberately excluded from the station's personal-account registry.
/datum/overmap/ship/proc/get_freight_account()
	RETURN_TYPE(/datum/bank_account/remote)
	if(QDELETED(src) || QDELETED(port) || !port.has_ship_bank())
		return null
	if(!freight_account || QDELETED(freight_account))
		var/ship_name = port.name ? port.name : "Неизвестный корабль"
		freight_account = new /datum/bank_account/remote/freight("Счёт корабля «[ship_name]»", null, 1, FALSE)
		freight_account.pay_token = null
		if(IS_FINITE(port.freight_starting_balance) && port.freight_starting_balance > 0)
			freight_account.account_balance = round(port.freight_starting_balance)
	return freight_account

/// Outstanding passenger adjustments are paid before new income can be spent.
/datum/bank_account/remote/freight/adjust_money(amount, reason, operation_type, actor, source, recipient, id, from_reserved = FALSE)
	. = ..()
	if(. && amount > 0 && account_debt > 0 && account_balance > 0)
		pay_debt(min(account_debt, account_balance))

/// Return operation-local financial facts independently of the capped ledger history.
/// An omitted receipt preserves the existing boolean settlement API.
/datum/overmap/ship/proc/write_freight_payment_receipt(list/payment_receipt, gross, posted_amount, debt_collected)
	if(!islist(payment_receipt))
		return
	payment_receipt["gross"] = gross
	payment_receipt["posted_amount"] = posted_amount
	payment_receipt["debt_collected"] = debt_collected

/// Only recipients with current financial permission receive debt and balance details.
/datum/overmap/ship/proc/freight_payment_notice(message, list/payment_receipt, datum/mind/recipient)
	if(!islist(payment_receipt) || isnull(payment_receipt["gross"]) || !freight_has_permission(recipient, "FINANCE_VIEW"))
		return message
	return "[message] Изменение остатка: [payment_receipt["posted_amount"]] кр.; погашение долга: [payment_receipt["debt_collected"]] кр."

/// Deliver one notice per recipient while preserving the existing dispatch audience.
/datum/overmap/ship/proc/notify_freight_payment(message, list/payment_receipt, mob/living/operator, dispatch = TRUE, operator_direct = FALSE)
	if(operator?.client)
		var/operator_message = freight_payment_notice(message, payment_receipt, operator.mind)
		if(operator_direct || !notify_freight_member(operator.mind, operator_message))
			to_chat(operator, span_notice(operator_message))
	ship_ui_changed("freight")
	for(var/datum/mind/crew_mind as anything in freight_crew_minds())
		if(crew_mind == operator?.mind)
			continue
		if(!freight_is_captain(crew_mind) && (!dispatch || !(freight_has_permission(crew_mind, "ACCEPT") || freight_has_permission(crew_mind, "DELIVER"))))
			continue
		notify_freight_member(crew_mind, freight_payment_notice(message, payment_receipt, crew_mind), "VIEW", dispatch ? "dispatch" : "captain")

/// Credit one completed contract exactly once and append the ship-specific finance ledger.
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract, detention_bonus_amount = 0, list/payment_receipt)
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
	var/balance_change = account.account_balance - previous_balance
	write_freight_payment_receipt(payment_receipt, total_amount, balance_change, debt_collected)
	var/single_entry = !detention_bonus_amount
	var/base_debt_collected = min(amount, debt_collected)
	var/base_posted_amount = amount - base_debt_collected
	var/entry_debt_collected = single_entry ? debt_collected : base_debt_collected
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "income",
		"contract" = contract.payload_name,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"amount" = contract.reward,
		"rating" = contract.kind == FREIGHT_KIND_PASSENGER ? contract.trip_rating : null,
		"fare" = contract.fare_before_rating,
		"balance" = single_entry ? account.account_balance : previous_balance + base_posted_amount,
		"posted_amount" = single_entry ? balance_change : base_posted_amount,
		"debt_collected" = entry_debt_collected,
		"debt_change" = -entry_debt_collected,
		"debt" = single_entry ? account.account_debt : previous_debt - base_debt_collected,
		"id" = operation_id,
	))
	if(detention_bonus_amount)
		var/bonus_debt_collected = debt_collected - base_debt_collected
		record_freight_transaction(list(
			"time" = round_timestamp("hh:mm"),
			"type" = "detention_bonus",
			"contract" = "Премия за задержание: [contract.payload_name]",
			"source" = contract.source_name,
			"destination" = contract.destination_name,
			"amount" = detention_bonus_amount,
			"balance" = account.account_balance,
			"posted_amount" = balance_change - base_posted_amount,
			"debt_collected" = bonus_debt_collected,
			"debt_change" = -bonus_debt_collected,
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
		// Keep the unpaid part even when the crew already distributed the fare.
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
	var/list/payment_receipt = list()
	ship.write_freight_payment_receipt(payment_receipt, payment_delta, account.account_balance - previous_balance, max(0, previous_debt - account.account_debt))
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
	ship.notify_freight_payment("Оценка поездки: [rating_label]. Пассажирская репутация: [standing_label]. Исходный тариф [fare_before_rating] кр., итоговый тариф [reward] кр.", payment_receipt, dispatch = FALSE)
	return TRUE

/// Wait briefly for the exact reviewer to reconnect, never follow the key into a new character.
/datum/overmap_freight_contract/proc/wait_for_trip_reviewer(mob/reviewer, passenger_key, reconnect_deadline)
	while(!QDELETED(src) && !QDELETED(reviewer) && status == FREIGHT_CONTRACT_COMPLETED && !trip_rating_locked)
		if(reviewer.client)
			return reviewer.ckey == passenger_key
		if(world.time >= reconnect_deadline)
			return FALSE
		sleep(2 SECONDS)
	return FALSE

/// Keep feedback tied to the observer created at handoff.
/datum/overmap_freight_contract/proc/collect_trip_review_after_delivery(mob/dead/observer/reviewer, passenger_key)
	if(!passenger_key || status != FREIGHT_CONTRACT_COMPLETED || trip_rating_locked)
		return FALSE
	var/reconnect_deadline = world.time + (2 MINUTES)
	var/rating
	var/review
	while(wait_for_trip_reviewer(reviewer, passenger_key, reconnect_deadline))
		rating = request_trip_rating(reviewer)
		if(QDELETED(src) || trip_rating_locked)
			return FALSE
		if(QDELETED(reviewer) || (reviewer.client && reviewer.ckey != passenger_key))
			break
		if(reviewer.client || rating)
			if(!apply_trip_review(rating, null))
				return FALSE
			break
		if(world.time >= reconnect_deadline)
			break
	if(QDELETED(src))
		return FALSE
	if(!trip_rating_locked)
		trip_rating_locked = TRUE
		return FALSE
	if(!reviewer?.client || reviewer.ckey != passenger_key)
		return TRUE
	var/rating_label = trip_rating ? "[trip_rating]/5" : "без оценки"
	to_chat(reviewer, span_notice("Поездка завершена. [rating_label]. Итоговый тариф перевозчика: [reward] кр."))
	review = request_trip_review(reviewer)
	if(QDELETED(src) || !length(review) || QDELETED(reviewer) || reviewer.ckey != passenger_key)
		return TRUE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return TRUE
	trip_review = review
	if(!trip_rating)
		ship.record_freight_passenger_review(src)
	else
		for(var/list/entry as anything in ship.freight_passenger_reviews)
			if(entry["operation"] == operation_id)
				entry["review"] = review
				break
	ship.ship_ui_changed("freight")
	return TRUE

/// Read model for the PDA finance page; entries are immutable after insertion.
/datum/overmap/ship/proc/freight_finance_data(datum/mind/viewer)
	if(!freight_has_permission(viewer, "FINANCE_VIEW"))
		return null
	var/datum/bank_account/remote/account = get_freight_account()
	return list(
		"balance" = account ? account.account_balance : 0,
		"debt" = account ? account.account_debt : 0,
		"history" = freight_finance_history.Copy(),
	)

/// Keep the newest operations first, including expenses as negative amounts.
/datum/overmap/ship/proc/record_freight_transaction(list/entry)
	freight_finance_history.Insert(1, list(entry.Copy()))
	if(length(freight_finance_history) > 100)
		freight_finance_history.Cut(101)
	ship_ui_changed("bank")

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

/datum/overmap/ship
	/// Fixed credits or a percentage of the opening balance. Both zero means paused.
	var/freight_payroll_percent = 0
	var/freight_payroll_budget = 0
	/// Weak mind references mapped to whole percentages.
	var/list/freight_shares = list()

/// Remove departed crew before allocating the next budget.
/datum/overmap/ship/proc/freight_share_total()
	var/total = 0
	for(var/datum/weakref/key as anything in freight_shares.Copy())
		var/datum/mind/member = key.resolve()
		if(!member || !overmap_freight_crew_member(member, port))
			freight_shares -= key
			continue
		total += freight_shares[key]
	return total

/datum/overmap/ship/proc/configure_freight_payroll(datum/mind/actor, member_id, value, mode)
	if(!port?.has_ship_bank() || !freight_has_permission(actor, "PAYROLL") || !isnum(value) || !IS_FINITE(value))
		return FALSE
	if(mode == "percent")
		if(!isnull(member_id) || value < 1 || value > 100 || value != round(value))
			return FALSE
		freight_payroll_percent = value
		freight_payroll_budget = 0
		ship_ui_changed("bank")
		return TRUE
	if(!isnull(mode))
		return FALSE
	if(isnull(member_id))
		if(!(value in list(0, 100, 250, 500, 1000)))
			return FALSE
		freight_payroll_percent = 0
		freight_payroll_budget = value
		ship_ui_changed("bank")
		return TRUE
	var/datum/mind/member = freight_resolve_crew_mind(member_id)
	if(!member || value < 0 || value > 100 || value != round(value))
		return FALSE
	var/datum/weakref/key = WEAKREF(member)
	var/total = freight_share_total()
	if(total - freight_shares[key] + value > 100)
		return FALSE
	if(value)
		freight_shares[key] = value
	else
		freight_shares -= key
	ship_ui_changed("bank")
	if(member.current)
		to_chat(member.current, span_notice("Ваша доля зарплатного фонда [port.name] теперь составляет [value]%."))
	return TRUE

/datum/controller/subsystem/economy/proc/process_freight_payroll()
	if(!SSshuttle?.mobile_docking_ports)
		return
	for(var/obj/docking_port/mobile/overmap_ship/hull in SSshuttle.mobile_docking_ports)
		var/datum/overmap/ship/ship = hull.overmap_ship
		if(!QDELETED(ship) && ship.port == hull && (ship.freight_payroll_budget || ship.freight_payroll_percent) && ship.is_registered())
			ship.issue_freight_payroll()

/// All salaries use the same opening balance. Unclaimed credits stay aboard.
/datum/overmap/ship/proc/issue_freight_payroll()
	var/total = freight_share_total()
	if(!total)
		return
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account))
		return
	var/available = max(0, account.account_balance)
	var/budget = freight_payroll_percent ? round(available * freight_payroll_percent / 100) : freight_payroll_budget
	if(available * 100 < budget * total)
		notify_freight_crew("Недостаточно средств на зарплату. На выплаты доступно [available] кр.", "MANAGE_ACCESS")
	for(var/datum/weakref/key as anything in freight_shares)
		var/datum/mind/member = key.resolve()
		if(!member || !ishuman(member.current) || member.current.stat == DEAD)
			continue
		var/share = freight_shares[key]
		var/amount = min(round(budget * share / 100), round(available * share / total))
		if(amount > 0 && !transfer_freight_pay(member, amount))
			notify_freight_crew("Не удалось перечислить зарплату сотруднику [member.current?.real_name].", "MANAGE_ACCESS")

/// The payroll operator chooses a crew member, never an arbitrary bank account or a card.
/datum/overmap/ship/proc/pay_freight_bonus(datum/mind/actor, member_id, amount)
	if(!freight_has_permission(actor, "PAYROLL") || !isnum(amount) || !(amount in list(100, 250, 500)))
		return FALSE
	// The UI balance is only a snapshot. Validate against the live ship account below instead:
	// a previous bonus can make the snapshot stale without making this payment invalid.
	var/datum/mind/member = member_id == REF(actor) ? actor : freight_resolve_crew_mind(member_id)
	return transfer_freight_pay(member, amount, actor)

/datum/overmap/ship/proc/transfer_freight_pay(datum/mind/member, amount, datum/mind/actor)
	if(!overmap_freight_crew_member(member, port) || amount <= 0)
		return FALSE
	var/mob/living/carbon/human/recipient = member?.current
	if(!istype(recipient) || recipient.mind != member || recipient.stat == DEAD)
		return FALSE
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account) || !account.has_money(amount))
		return FALSE
	var/datum/bank_account/personal = freight_personal_account_for(recipient)
	if(QDELETED(personal) || personal == account)
		return FALSE
	var/sender = actor ? actor.current?.real_name : port.name
	var/reason = actor ? "Премия экипажу [port.name] от [sender]" : "Зарплата экипажу [port.name]"
	var/previous_balance = account.account_balance
	var/previous_debt = account.account_debt
	if(!personal.transfer_money(account, amount, reason, actor ? "freight_bonus" : "freight_salary", sender))
		return FALSE
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = actor ? "bonus" : "salary",
		"contract" = actor ? "Премия экипажу" : "Зарплата экипажу",
		"source" = sender,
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
