/obj/item/storage/belt/security/holster
	name = "security belt with holster"
	desc = "Кобура на левом бедре вмещает пистолет или дизейблер. В подсумок справа помещается один предмет из обычного пояса охраны и до трёх запасных магазинов к пистолету."
	icon = 'modular_bandastation/objects/icons/obj/clothing/belts/security_holster.dmi'
	icon_state = "security_holster"
	worn_icon = 'modular_bandastation/objects/icons/mob/clothing/security_holster.dmi'
	worn_icon_state = "security_holster"
	worn_icon_species = list(SPECIES_RESOMI = 'icons/bandastation/mob/species/resomi/clothing/security_holster.dmi')
	lefthand_file = 'modular_bandastation/objects/icons/mob/inhands/security_holster_lefthand.dmi'
	righthand_file = 'modular_bandastation/objects/icons/mob/inhands/security_holster_righthand.dmi'
	inhand_icon_state = "security_holster"
	storage_type = /datum/storage/security_belt/holster
	content_overlays = FALSE

/obj/item/storage/belt/security/holster/Initialize(mapload)
	. = ..()
	AddElement(/datum/element/update_icon_updates_onmob)

/obj/item/storage/belt/security/holster/full/PopulateContents()
	new /obj/item/melee/baton/security/loaded(src)
	update_appearance()

/obj/item/storage/belt/security/holster/update_icon_state()
	var/obj/item/gun/sidearm = locate() in contents
	icon_state = initial(icon_state)
	if(sidearm)
		icon_state += istype(sidearm, /obj/item/gun/energy/disabler) ? "_disabler" : "_pistol"
	worn_icon_state = icon_state
	inhand_icon_state = icon_state
	return ..()

/obj/item/storage/belt/security/holster/update_overlays()
	. = ..()
	var/pouch_state = get_pouch_state()
	if(pouch_state)
		. += pouch_state

/obj/item/storage/belt/security/holster/worn_overlays(mutable_appearance/standing, isinhands, icon_file, bodyshape = NONE)
	. = ..()
	if(isinhands)
		return
	var/pouch_state = get_pouch_state()
	if(pouch_state)
		. += mutable_appearance(icon_file, pouch_state, -BELT_LAYER)

/// The item and fitted sheets share state names. Only the right hip shows the pouch contents.
/obj/item/storage/belt/security/holster/proc/get_pouch_state()
	var/magazines = 0
	for(var/obj/item/gear in contents)
		if(isgun(gear))
			continue
		if(istype(gear, /obj/item/ammo_box/magazine))
			magazines++
			continue
		if(istype(gear, /obj/item/melee/baton/security))
			var/obj/item/melee/baton/security/baton = gear
			return baton.active ? "baton_active" : "baton"
		if(istype(gear, /obj/item/grenade/flashbang))
			return "flashbang"
		if(istype(gear, /obj/item/restraints/handcuffs))
			return "cuffs"
		if(istype(gear, /obj/item/reagent_containers/spray/pepper))
			return "pepper"
		if(istype(gear, /obj/item/assembly/flash/handheld))
			return "flash"
		if(istype(gear, /obj/item/flashlight/seclite))
			return "seclite"
		return "pouch"
	if(magazines)
		return "magazines_[min(magazines, 3)]"
	return null

/datum/storage/security_belt/holster
	max_slots = 5
	max_total_storage = WEIGHT_CLASS_NORMAL * 5

/datum/storage/security_belt/holster/get_holdable_items()
	return ..() + list(
		/obj/item/gun/ballistic/automatic/pistol,
		/obj/item/gun/ballistic/automatic/laser/pistol,
		/obj/item/gun/energy/laser/pistol,
		/obj/item/gun/energy/disabler,
	)

/datum/storage/security_belt/holster/can_insert(obj/item/to_insert, mob/user, messages, force)
	if(!..())
		return FALSE

	var/obj/item/gun/sidearm = locate() in real_location
	if(isgun(to_insert))
		if(sidearm)
			if(messages && user)
				user.balloon_alert(user, "кобура занята!")
			return user?.inventory_rejected("В кобуре уже есть оружие.") || FALSE
		sidearm = to_insert

	var/list/pouch = real_location.contents + to_insert
	pouch -= sidearm
	if(fits_pouch(pouch, sidearm))
		return TRUE
	if(messages && user)
		user.balloon_alert(user, "не подходит для подсумка!")
	return user?.inventory_rejected("Подсумок вмещает один предмет и до трёх совместимых магазинов.") || FALSE

/// Check the proposed contents together: one ordinary item and up to three compatible magazines.
/datum/storage/security_belt/holster/proc/fits_pouch(list/pouch, obj/item/gun/sidearm)
	var/list/magazines = list()
	var/other_items = 0
	for(var/obj/item/gear as anything in pouch)
		if(istype(gear, /obj/item/ammo_box/magazine))
			magazines += gear
		else
			other_items++
	if(other_items > 1 || length(magazines) > 3)
		return FALSE
	if(!length(magazines))
		return TRUE

	if(sidearm)
		if(!istype(sidearm, /obj/item/gun/ballistic))
			return FALSE
		var/obj/item/gun/ballistic/pistol = sidearm
		return magazines_fit(magazines, pistol.accepted_magazine_type)

	// Magazines can go in first, but must all fit the same model of pistol.
	var/static/list/pistol_types = typesof(/obj/item/gun/ballistic/automatic/pistol, /obj/item/gun/ballistic/automatic/laser/pistol)
	for(var/obj/item/gun/ballistic/pistol_type as anything in pistol_types)
		if(magazines_fit(magazines, initial(pistol_type.accepted_magazine_type)))
			return TRUE
	return FALSE

/// Use the same subtype check as the pistol's magazine well, including alternate loads.
/datum/storage/security_belt/holster/proc/magazines_fit(list/magazines, magazine_type)
	for(var/obj/item/gear as anything in magazines)
		if(!istype(gear, magazine_type))
			return FALSE
	return TRUE
