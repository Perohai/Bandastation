/**
 * A department equipment voucher.
 *
 * Each voucher can claim one item from every product group offered by a matching
 * equipment vendor. Products that share a group (for example, sidearm options)
 * are mutually exclusive on the same voucher.
 */
/obj/item/equipment_voucher
	name = "equipment voucher"
	desc = "A personal voucher for claiming department equipment from a matching vendor. It can be spent once per position in the vendor's range."
	icon = 'icons/obj/mining.dmi'
	icon_state = "mining_voucher"
	w_class = WEIGHT_CLASS_TINY
	/// Claim groups already redeemed with this voucher.
	var/list/claimed_groups = list()
	/// Concrete product paths already redeemed with this voucher.
	var/list/claimed_products = list()

/obj/item/equipment_voucher/proc/has_claimed(group)
	return group in claimed_groups

/obj/item/equipment_voucher/proc/claim(group, product_path)
	if(has_claimed(group))
		return FALSE
	claimed_groups += group
	if(product_path)
		claimed_products += product_path
	return TRUE

/obj/item/equipment_voucher/security
	name = "security equipment voucher"
	desc = "Issued to security personnel. Present it at a security equipment vendor to claim your standard equipment and one sidearm of choice."
	icon = 'icons/obj/security_voucher.dmi'
	icon_state = "security_voucher"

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
	/// Physical voucher type accepted by this vendor.
	var/voucher_type = /obj/item/equipment_voucher
	/// Optional map of product typepath to claim group key. Unlisted products form their own group.
	var/list/claim_groups = list()

/obj/machinery/vending/equipment/Initialize(mapload)
	. = ..()
	// Voucher vendors are always free of charge, including admin-spawned or constructed ones.
	if(!all_products_free)
		all_products_free = TRUE
		var/datum/component/payment/payment = GetComponent(/datum/component/payment)
		if(payment)
			qdel(payment)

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

/// Returns a carried voucher that has not claimed this group yet.
/obj/machinery/vending/equipment/proc/find_claim_voucher(mob/living/user, group)
	for(var/obj/item/equipment_voucher/voucher as anything in get_vouchers(user))
		if(!voucher.has_claimed(group))
			return voucher
	return null

/// Whether any carried voucher can still claim this group.
/obj/machinery/vending/equipment/proc/can_claim_group(list/vouchers, group)
	for(var/obj/item/equipment_voucher/voucher as anything in vouchers)
		if(!voucher.has_claimed(group))
			return TRUE
	return FALSE

/// Whether one of the carried vouchers already redeemed this exact product.
/obj/machinery/vending/equipment/proc/is_product_claimed(list/vouchers, product_path)
	for(var/obj/item/equipment_voucher/voucher as anything in vouchers)
		if(product_path in voucher.claimed_products)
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

/obj/machinery/vending/equipment/vend(list/params, mob/user, list/greyscale_colors)
	var/datum/data/vending_product/item_record = locate(params["ref"])
	if(!istype(item_record) || !item_record.product_path || item_record.amount <= 0 || !isliving(user))
		return ..()
	var/list/record_to_check = product_records + coin_records
	if(extended_inventory)
		record_to_check += hidden_records
	if(!(item_record in record_to_check))
		return ..()

	var/mob/living/living_user = user
	var/group = get_claim_group(item_record.product_path)
	var/obj/item/equipment_voucher/voucher = find_claim_voucher(living_user, group)
	if(!voucher)
		speak("You need an unused equipment voucher to claim [item_record.name].")
		if(icon_deny)
			flick(icon_deny, src)
		return FALSE

	voucher.claim(group, item_record.product_path)
	. = ..()
	if(!.)
		voucher.claimed_groups -= group
		voucher.claimed_products -= item_record.product_path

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
		var/group_blocked = length(vouchers) && !can_claim_group(vouchers, get_claim_group(record.product_path))
		stock_entry["claimed"] = group_blocked && is_product_claimed(vouchers, record.product_path)
		stock_entry["unavailable"] = group_blocked && !stock_entry["claimed"]
