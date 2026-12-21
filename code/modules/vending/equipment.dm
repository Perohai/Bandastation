/**
 * Parent type for department equipment vendors.
 *
 * Inherits the regular vending machine stock, restocking, maintenance, breaking,
 * and TGUI behaviour. It only adds personal voucher claims on top so one crew
 * member cannot empty a shared department vendor.
 */
/obj/machinery/vending/equipment
	name = "\improper Department Equipment Vendor"
	desc = "A vending machine stocked with department-issued equipment."
	icon = 'icons/obj/machines/vending.dmi'
	icon_state = "generic"
	all_products_free = TRUE
	allow_custom = FALSE
	ui_template = "EquipmentVendor"
	/// Physical voucher type accepted by this vendor.
	var/voucher_type = /obj/item/equipment_voucher
	/// Optional map of product typepath to claim group key. Unlisted products form their own group.
	var/list/claim_groups = list()
	/// Optional display metadata for multi-product choice groups, keyed by claim group key.
	var/list/claim_group_ui = list()
	/// Optional explanatory notes for products, keyed by product typepath.
	var/list/product_ui_notes = list()

/// Returns the claim group a product belongs to.
/obj/machinery/vending/equipment/proc/get_claim_group(product_path)
	return claim_groups[product_path] || product_path

/// Returns every distinct claim group offered by the vendor.
/obj/machinery/vending/equipment/proc/get_claim_groups()
	var/list/groups = list()
	for(var/datum/data/vending_product/record as anything in product_records + coin_records + hidden_records)
		groups |= get_claim_group(record.product_path)
	return groups

/// Returns every matching voucher currently carried by the user.
/obj/machinery/vending/equipment/proc/get_vouchers(mob/user)
	var/list/vouchers = list()
	if(!isliving(user))
		return vouchers
	for(var/obj/item/equipment_voucher/voucher as anything in user.get_all_contents())
		if(istype(voucher, voucher_type))
			vouchers += voucher
	return vouchers

/// Whether any carried voucher can still claim this group.
/obj/machinery/vending/equipment/proc/can_claim_group(list/vouchers, group)
	for(var/obj/item/equipment_voucher/voucher as anything in vouchers)
		if(!voucher.has_claimed(group))
			return TRUE
	return FALSE

/// Whether one of the carried vouchers already redeemed this exact product.
/obj/machinery/vending/equipment/proc/is_product_claimed(list/vouchers, group, product_path)
	for(var/obj/item/equipment_voucher/voucher as anything in vouchers)
		if(voucher.claimed_groups[group] == product_path)
			return TRUE
	return FALSE

/// Number of claim groups the user has not yet redeemed for this vendor.
/obj/machinery/vending/equipment/proc/get_remaining_claims(list/vouchers)
	if(!length(vouchers))
		return 0
	var/remaining = 0
	for(var/group in get_claim_groups())
		if(can_claim_group(vouchers, group))
			remaining++
	return remaining

/// Mirrors the sanitized product key used by the standard vending UI.
/obj/machinery/vending/equipment/proc/get_product_ui_key(product_path)
	return replacetext(replacetext("[product_path]", "/obj/item/", ""), "/", "-")

/obj/machinery/vending/equipment/vend_product(datum/data/vending_product/item_record, mob/user)
	var/group = get_claim_group(item_record.product_path)
	for(var/obj/item/equipment_voucher/voucher as anything in get_vouchers(user))
		if(voucher.has_claimed(group))
			continue
		. = ..()
		if(.)
			voucher.claimed_groups[group] = item_record.product_path
		return

	var/obj/item/product = item_record.product_path
	speak("Для получения [declent_ru_initial(product::name, GENITIVE, product::name)] нужен неиспользованный ваучер на снаряжение.")
	if(icon_deny)
		flick(icon_deny, src)
	return null

/obj/machinery/vending/equipment/ui_data(mob/user)
	. = ..()
	var/list/vouchers = get_vouchers(user)
	.["voucher"] = list(
		"has_voucher" = length(vouchers) > 0,
		"remaining" = get_remaining_claims(vouchers),
		"total" = length(get_claim_groups()),
	)

	var/list/stock = .["stock"]
	if(!islist(stock))
		return
	for(var/datum/data/vending_product/record as anything in product_records + coin_records + hidden_records)
		var/list/stock_entry = stock[get_product_ui_key(record.product_path)]
		if(!islist(stock_entry))
			continue
		var/group = get_claim_group(record.product_path)
		var/group_blocked = length(vouchers) && !can_claim_group(vouchers, group)
		stock_entry["claimed"] = group_blocked && is_product_claimed(vouchers, group, record.product_path)
		stock_entry["unavailable"] = group_blocked && !stock_entry["claimed"]

/obj/machinery/vending/equipment/ui_static_data(mob/user)
	. = ..()
	var/list/products_by_key = list()
	var/list/group_products = list()
	for(var/list/record_list in list(.["product_records"], .["coin_records"], .["hidden_records"]))
		for(var/list/product as anything in record_list)
			products_by_key[product["path"]] = product

	for(var/datum/data/vending_product/record as anything in product_records + coin_records + hidden_records)
		var/group = get_claim_group(record.product_path)
		var/product_key = get_product_ui_key(record.product_path)
		if(!group_products[group])
			group_products[group] = list()
		group_products[group] += product_key
		var/list/product = products_by_key[product_key]
		if(!islist(product))
			continue
		var/note = product_ui_notes[record.product_path]
		if(!isnull(note))
			product["note"] = note

	var/list/ordered_groups = list()
	for(var/group in claim_group_ui)
		ordered_groups += group
	for(var/group in group_products)
		if(!(group in ordered_groups))
			ordered_groups += group

	var/list/choice_groups = list()
	for(var/group in ordered_groups)
		var/list/products = group_products[group]
		if(length(products) < 2)
			continue
		var/list/meta = claim_group_ui[group]
		var/group_title = "Вариант на выбор"
		var/group_hint = "Можно получить только один предмет из этой пары."
		var/group_icon = "circle-question"
		if(islist(meta))
			group_title = meta["title"] || group_title
			group_hint = meta["hint"] || group_hint
			group_icon = meta["icon"] || group_icon
		choice_groups += list(list(
			"id" = "[group]",
			"title" = group_title,
			"hint" = group_hint,
			"icon" = group_icon,
			"products" = products,
		))
	.["choice_groups"] = choice_groups
	return .
