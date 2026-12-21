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
	/// Maps each redeemed group to the product type chosen for it.
	var/list/claimed_groups = list()

/// Whether this voucher already redeemed the given claim group.
/obj/item/equipment_voucher/proc/has_claimed(group)
	return group in claimed_groups

/obj/item/equipment_voucher/security
	name = "security equipment voucher"
	desc = "Issued to security personnel. Present it at a security equipment vendor to claim your standard equipment, one belt, and one sidearm of choice."
	icon = 'icons/obj/security_voucher.dmi'
	icon_state = "security_voucher"
