/obj/docking_port/mobile/overmap_ship
	/// Enables an independent account for an away crew without a carrier licence.
	var/ship_bank = FALSE

/obj/docking_port/mobile/overmap_ship/proc/has_ship_bank()
	return ship_bank || freight_carrier

/// Each app may change only its own permissions, preserving the other app's live grants.
/datum/overmap/ship/proc/set_ship_permissions(datum/mind/actor, member_id, list/requested, bank)
	if(!freight_is_captain(actor) || !islist(requested))
		return FALSE
	var/datum/mind/member = freight_resolve_crew_mind(member_id)
	if(!member)
		return FALSE
	var/list/financial = list("FINANCE_VIEW", "PURCHASE")
	var/list/scope = bank ? financial : (freight_delegable_permissions() - financial)
	if(length(requested) > length(scope) || length(requested - scope))
		return FALSE
	return set_freight_access(actor, member_id, (freight_permissions_for(member) - scope) | requested)

/obj/item/modular_computer/pda/proc/install_ship_bank(obj/docking_port/mobile/overmap_ship/hull)
	if(!hull?.has_ship_bank() || find_file_by_name("ship_bank"))
		return
	var/datum/computer_file/program/ship_bank/program = new
	program.hull_ref = WEAKREF(hull)
	if(!store_file(program))
		qdel(program)

/datum/computer_file/program/ship_bank
	filename = "ship_bank"
	filedesc = "Банк корабля"
	extended_desc = "Бюджет корабля, зарплаты, премии и выписка."
	program_flags = NONE
	can_run_on_flags = PROGRAM_ALL
	size = 1
	tgui_id = "NtosShipBank"
	program_icon = "building-columns"
	always_update_ui = TRUE
	var/datum/weakref/hull_ref

/// Bank access follows the registered crew, not the device or operator's physical position.
/datum/computer_file/program/ship_bank/proc/bank_ship(mob/user)
	var/obj/docking_port/mobile/overmap_ship/hull = hull_ref?.resolve()
	if(!ishuman(user) || user.stat == DEAD || !hull?.has_ship_bank() || user.mind?.away_mission_ship?.resolve() != hull || user.mind.current != user)
		return null
	if(QDELETED(computer) || !hull.overmap_ship?.is_registered() || !overmap_freight_crew_member(user.mind, hull))
		return null
	return hull.overmap_ship

/datum/computer_file/program/ship_bank/can_run(mob/user, loud = FALSE, access_to_check, downloading = FALSE, list/access)
	if(downloading || !bank_ship(user))
		if(loud && user)
			to_chat(user, span_warning("Банк доступен только зарегистрированному экипажу своего корабля."))
		return FALSE
	return ..()

/datum/computer_file/program/ship_bank/ui_interact(mob/user, datum/tgui/ui)
	ui?.watch_ship_updates(bank_ship(user), "bank")

/datum/computer_file/program/ship_bank/ui_data(mob/user)
	var/datum/overmap/ship/ship = bank_ship(user)
	if(!ship || !computer.enabled || computer.active_program != src)
		return list("missing" = TRUE)
	var/mob/living/carbon/human/operator = user
	var/datum/bank_account/personal = SSeconomy.bank_accounts_by_id["[operator.account_id]"]
	return list(
		"ship" = ship.port.name,
		"finance" = ship.freight_finance_data(user.mind),
		"access" = ship.freight_access_data(user.mind, bank = TRUE),
		"share" = max(0, ship.freight_shares[WEAKREF(user.mind)]),
		"personal" = personal?.account_balance || 0,
		"buyer" = ship.freight_has_permission(user.mind, "PURCHASE"),
	)

/datum/computer_file/program/ship_bank/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/living/carbon/human/living_user = ui.user
	var/datum/overmap/ship/ship = bank_ship(living_user)
	if(!ship || !computer.enabled || computer.active_program != src || !living_user.client || living_user.incapacitated || !ship.freight_is_captain(living_user.mind))
		return FALSE
	switch(action)
		if("set_payroll")
			if(!ship.configure_freight_payroll(living_user.mind, params["member"], params["value"], params["mode"]))
				to_chat(living_user, span_warning("Не удалось изменить зарплату. Проверьте состав экипажа и сумму долей."))
			return TRUE
		if("pay_bonus")
			if(!ship.pay_freight_bonus(living_user.mind, params["member"], params["amount"]))
				to_chat(living_user, span_warning("Премия не выплачена. Проверьте баланс и личный счёт получателя."))
			return TRUE
		if("set_access")
			return ship.set_ship_permissions(living_user.mind, params["member"], params["permissions"], TRUE)
		if("deposit")
			if(!ship.deposit_ship_funds(living_user, params["amount"]))
				to_chat(living_user, span_warning("Пополнение отклонено. Проверьте сумму и остаток на личном счёте."))
			return TRUE
	return FALSE

/// Debit only the commander's own registered account, never a card inserted into the PDA.
/datum/overmap/ship/proc/deposit_ship_funds(mob/living/carbon/human/operator, amount)
	if(!istype(operator) || !operator.account_id || !freight_is_captain(operator.mind) || operator.mind.current != operator || !isnum(amount) || !IS_FINITE(amount) || amount <= 0 || amount != round(amount))
		return FALSE
	var/datum/bank_account/personal = SSeconomy.bank_accounts_by_id["[operator.account_id]"]
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account) || QDELETED(personal) || personal.replaceable || !personal.add_to_accounts || IS_DEPARTMENTAL_ACCOUNT(personal) || personal == account)
		return FALSE
	var/before = account.account_balance
	var/debt = account.account_debt
	if(!account.transfer_money(personal, amount, "Пополнение счёта [port.name]", "ship_deposit", operator.real_name))
		return FALSE
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "deposit",
		"contract" = "Пополнение",
		"source" = personal.account_holder,
		"destination" = port.name,
		"amount" = amount,
		"posted_amount" = account.account_balance - before,
		"balance" = account.account_balance,
		"debt_collected" = debt - account.account_debt,
		"debt" = account.account_debt,
	))
	return TRUE
