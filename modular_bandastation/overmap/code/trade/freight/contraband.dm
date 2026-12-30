/// The false bottom belongs to the crate even when the shipment changes hands or expires.
/obj/structure/closet/crate/freight_contract
	var/contraband_type
	var/contraband_marked = FALSE

/obj/structure/closet/crate/freight_contract/proc/pack_contraband()
	contraband_type = pick(
		/obj/item/card/emag,
		/obj/item/gun/ballistic/automatic/pistol,
		/obj/item/grenade/empgrenade,
		/obj/item/melee/energy/sword/saber,
	)

/obj/structure/closet/crate/freight_contract/proc/mark_contraband()
	if(contraband_marked)
		return
	contraband_marked = TRUE
	icon = 'modular_bandastation/overmap/icons/freight_inspection.dmi'
	base_icon_state = "seized"
	update_appearance()

/obj/item/storage/box/freight_scanners
	name = "freight inspection kit"
	desc = "Патрульный комплект из трёх сканеров двойного дна. Для досмотра не нужно срывать пломбу."
	icon = 'modular_bandastation/overmap/icons/freight_inspection.dmi'
	icon_state = "kit"
	illustration = null

/obj/item/storage/box/freight_scanners/PopulateContents()
	for(var/index in 1 to 3)
		new /obj/item/freight_scanner(src)

/obj/item/freight_scanner
	name = "freight contraband scanner"
	desc = "Ручной томограф таможенного контроля. Приложите его к запечатанному транспортному ящику. При обнаружении тайника прибор пометит ящик красной лентой. Патруль сдаёт опечатанный груз на узле Nanotrasen."
	icon = 'modular_bandastation/overmap/icons/freight_inspection.dmi'
	icon_state = "scanner"
	inhand_icon_state = "analyzer"
	lefthand_file = 'icons/mob/inhands/equipment/tools_lefthand.dmi'
	righthand_file = 'icons/mob/inhands/equipment/tools_righthand.dmi'
	w_class = WEIGHT_CLASS_SMALL

/obj/item/freight_scanner/interact_with_atom(atom/interacting_with, mob/living/user, list/modifiers)
	var/obj/structure/closet/crate/freight_contract/crate = interacting_with
	if(!istype(crate))
		return NONE
	if(!user.Adjacent(crate) || !user.can_read(src) || user.is_blind())
		return ITEM_INTERACT_BLOCKING
	if(crate.opened || crate.broken || crate.seal_broken)
		crate.balloon_alert(user, "пломба нарушена!")
		return ITEM_INTERACT_BLOCKING
	crate.balloon_alert(user, "идёт досмотр...")
	if(!do_after(user, 2 SECONDS, target = crate) || QDELETED(src) || QDELETED(crate) || !user.is_holding(src) || !user.Adjacent(crate) || !user.can_perform_action(crate) || crate.opened || crate.broken || crate.seal_broken)
		return ITEM_INTERACT_BLOCKING
	if(crate.contraband_type)
		var/first_scan = !crate.contraband_marked
		crate.mark_contraband()
		flick("alarm", src)
		crate.audible_message(span_boldwarning("Сканер таможенного контроля издаёт три коротких сигнала. «Обнаружено двойное дно. Содержимое отсека не указано в декларации. Груз подлежит изъятию»."))
		if(first_scan)
			crate.visible_message(span_warning("Из сканера выдвигается красная лента и опечатывает [crate]."))
		to_chat(user, span_notice("На дисплее высвечивается предписание НТ. «Сохранить заводскую пломбу. Передать груз патрулю для доставки на торговый узел Nanotrasen»."))
	else
		flick("clear", src)
		crate.balloon_alert(user, "тайников нет")
		to_chat(user, span_notice("Досмотр [crate.name]. Скрытых отсеков не обнаружено."))
	return ITEM_INTERACT_SUCCESS

/// The evidence travels with the physical crate, independently of the original carrier's contract.
/datum/overmap/ship/proc/can_surrender_contraband(mob/living/operator, obj/structure/closet/crate/freight_contract/crate, obj/machinery/computer/trade_hub/terminal, list/context)
	if(QDELETED(port) || port.area_type != /area/shuttle/overmap_ship/nt_patrol || !port.has_ship_bank())
		return FALSE
	if(QDELETED(operator) || !operator.client || !operator.mind || operator.mind.current != operator || !freight_has_permission(operator.mind, "DELIVER") || !freight_has_permission(operator.mind, "VIEW"))
		return FALSE
	if(!istype(crate) || QDELETED(crate) || !crate.contraband_marked || !crate.contraband_type || !crate.freight_late_intact())
		return FALSE
	var/datum/overmap_freight_contract/trip = crate.freight_contract_ref?.resolve()
	if(trip?.settling || trip?.accepting || trip?.reward_paid)
		return FALSE
	if(!manual_freight_context_valid(context, terminal, "Nanotrasen") || !terminal.Adjacent(operator) || !operator.can_perform_action(terminal))
		return FALSE
	return freight_payload_at_desk(crate, terminal, context)

/datum/overmap/ship/proc/surrender_contraband(mob/living/operator, obj/structure/closet/crate/freight_contract/crate, obj/machinery/computer/trade_hub/terminal)
	var/list/context = manual_freight_context(TRUE)
	if(!can_surrender_contraband(operator, crate, terminal, context))
		return FALSE
	var/obj/machinery/trade_hub_core/core = context["core"]
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account))
		return FALSE
	// Consume the cargo before bank signals can trigger a second claim.
	var/hidden_item = crate.contraband_type
	crate.contraband_type = null
	var/list/payment_receipt = list()
	if(!core.post_ship_sale(src, account, operator, crate.name, FREIGHT_PATROL_BOUNTY, "customs", payment_receipt))
		crate.contraband_type = hidden_item
		return FALSE
	var/datum/overmap_freight_contract/trip = crate.freight_contract_ref?.resolve()
	if(trip?.status == FREIGHT_CONTRACT_ACTIVE)
		trip.fail("Груз конфискован патрулём НТ")
	crate.clear_freight_late_delivery()
	log_game("[key_name(operator)] surrendered [crate.name] ([hidden_item]) to Nanotrasen for [FREIGHT_PATROL_BOUNTY] credits on [port.name].")
	qdel(crate)
	var/receipt = "Таможенная служба НТ приняла опечатанный груз. Премия кораблю «[port.name]»: [payment_receipt["gross"]] кр."
	notify_freight_payment(receipt, payment_receipt, operator, operator_direct = TRUE)
	return TRUE
