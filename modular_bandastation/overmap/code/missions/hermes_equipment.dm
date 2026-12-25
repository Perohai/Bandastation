/// Merchant fleet watch uniform. The rolled sleeves leave the torso covered.
/obj/item/clothing/under/rank/ship_guard
	name = "Форма корабельной охраны"
	desc = "Синяя рубашка с нашивками торгового флота и брюки с усиленными коленями."
	icon = 'modular_bandastation/overmap/icons/ship_guard.dmi'
	worn_icon = 'modular_bandastation/overmap/icons/ship_guard_worn.dmi'
	icon_state = "watch"
	strip_delay = 5 SECONDS
	armor_type = /datum/armor/clothing_under/ship_guard
	sensor_mode = SENSOR_COORDS
	random_sensor = FALSE
	alt_covers_chest = TRUE

/datum/armor/clothing_under/ship_guard
	melee = 10
	bullet = 5
	laser = 5
	energy = 10
	bomb = 10
	fire = 50
	acid = 50

/obj/item/clothing/under/rank/ship_guard/skirt
	name = "Форма корабельной охраны с юбкой"
	desc = "Синяя рубашка с нашивками торгового флота и форменная юбка в складку."
	icon_state = "watch_skirt"
	body_parts_covered = CHEST|GROIN|ARMS
	dying_key = DYE_REGISTRY_JUMPSKIRT
	female_sprite_flags = FEMALE_UNIFORM_TOP_ONLY
	supports_variations_flags = CLOTHING_DIGITIGRADE_VARIATION_NO_NEW_ICON

/obj/item/clothing/suit/armor/vest/ship_guard
	name = "Бронекуртка корабельной охраны"
	desc = "Тёмно-синяя куртка со светлыми полосами на рукавах. На груди приколот жетон торгового флота."
	icon = 'modular_bandastation/overmap/icons/ship_guard.dmi'
	worn_icon = 'modular_bandastation/overmap/icons/ship_guard_worn.dmi'
	icon_state = "escort"
	body_parts_covered = CHEST|ARMS

/obj/item/clothing/suit/armor/vest/ship_guard/Initialize(mapload)
	. = ..()
	AddComponent(/datum/component/toggle_icon)

/obj/item/clothing/head/ship_guard
	name = "Берет корабельной охраны"
	desc = "Синий берет с золотистой кокардой торгового флота."
	icon = 'modular_bandastation/overmap/icons/ship_guard.dmi'
	worn_icon = 'modular_bandastation/overmap/icons/ship_guard_worn.dmi'
	icon_state = "watch_beret"
	hair_mask = /datum/hair_mask/standard_hat_middle
	armor_type = /datum/armor/suit_armor
	dog_fashion = /datum/dog_fashion/head/beret

/obj/item/storage/backpack/ship_guard
	name = "Рюкзак корабельной охраны"
	desc = "Тёмный патрульный рюкзак с боковыми карманами и голубым шевроном торгового флота."
	icon = 'modular_bandastation/overmap/icons/ship_guard.dmi'
	worn_icon = 'modular_bandastation/overmap/icons/ship_guard_worn.dmi'
	icon_state = "patrol_pack"

/// Spare duty kits share only the ship's radio and a first aid dressing.
/obj/structure/closet/secure_closet/hermes
	name = "Шкаф вахтенной службы"
	desc = "Запасная форма и снаряжение для корабельной вахты."
	icon = 'modular_bandastation/overmap/icons/hermes_furniture.dmi'
	icon_state = "pilot"
	req_access = list(ACCESS_HERMES)

/obj/structure/closet/secure_closet/hermes/PopulateContents()
	..()
	new /obj/item/radio/headset/hermes(src)
	new /obj/item/stack/medical/wrap/gauze(src)

/obj/item/clothing/head/hermes
	name = "Вахтенная кепка «Гермеса»"
	desc = "Мягкая форменная кепка с латунной кокардой торгового флота."
	icon = 'modular_bandastation/overmap/icons/hermes_caps.dmi'
	worn_icon = 'modular_bandastation/overmap/icons/hermes_caps.dmi'
	icon_state = "pilot"
	worn_icon_state = "pilot_worn"

/obj/item/clothing/head/hermes/guard
	name = "Кепка охраны «Гермеса»"
	icon_state = "guard"
	worn_icon_state = "guard_worn"

/obj/structure/closet/secure_closet/hermes/guard
	name = "Шкаф охраны"
	icon_state = "guard"
	req_access = list(ACCESS_HERMES_ARMORY)

/obj/structure/closet/secure_closet/hermes/guard/PopulateContents()
	..()
	new /obj/item/clothing/head/hermes/guard(src)
	new /obj/item/clothing/head/ship_guard(src)
	new /obj/item/storage/backpack/ship_guard(src)
	new /obj/item/clothing/under/rank/ship_guard(src)
	new /obj/item/clothing/suit/armor/vest/ship_guard(src)
	new /obj/item/clothing/shoes/jackboots(src)
	new /obj/item/clothing/gloves/color/black(src)
	new /obj/item/flashlight/seclite(src)
	new /obj/item/storage/box/handcuffs(src)
	new /obj/item/healthanalyzer(src)

/obj/item/clothing/head/hermes/engineer
	name = "Кепка бортинженера «Гермеса»"
	icon_state = "engineer"
	worn_icon_state = "engineer_worn"

/obj/structure/closet/secure_closet/hermes/engineer
	name = "Шкаф бортинженера"
	icon_state = "engineer"
	req_access = list(ACCESS_HERMES_ENGINEER)

/obj/structure/closet/secure_closet/hermes/engineer/PopulateContents()
	..()
	new /obj/item/clothing/head/hermes/engineer(src)
	new /obj/item/clothing/under/rank/engineering/engineer(src)
	new /obj/item/clothing/shoes/workboots(src)
	new /obj/item/clothing/head/utility/hardhat/welding/up(src)
	new /obj/item/clothing/glasses/meson(src)
	new /obj/item/storage/belt/utility/full/engi(src)
	new /obj/item/analyzer(src)
	new /obj/item/t_scanner(src)

/obj/structure/closet/secure_closet/hermes/engineer/populate_contents_immediate()
	. = ..()
	new /obj/item/clothing/gloves/color/yellow(src)

/obj/item/clothing/head/hermes/pilot
	name = "Кепка пилота «Гермеса»"
	icon_state = "pilot"
	worn_icon_state = "pilot_worn"

/obj/structure/closet/secure_closet/hermes/pilot
	name = "Шкаф пилота"
	icon_state = "pilot"

/obj/structure/closet/secure_closet/hermes/pilot/PopulateContents()
	..()
	new /obj/item/clothing/head/hermes/pilot(src)
	new /obj/item/clothing/under/suit/charcoal(src)
	new /obj/item/clothing/shoes/laceup(src)
	new /obj/item/clothing/suit/jacket/bomber(src)
	new /obj/item/clothing/gloves/fingerless(src)
	new /obj/item/pinpointer/overmap_docking(src)
	new /obj/item/binoculars(src)
	new /obj/item/stack/marker_beacon/ten(src)
	new /obj/item/flashlight(src)

/obj/structure/closet/secure_closet/hermes/pilot/populate_contents_immediate()
	. = ..()
	new /obj/item/clothing/glasses/sunglasses(src)

/// The two mattress centres in hermes_furniture.dmi are 12 pixels apart.
#define HERMES_BUNK_OFFSET 12

/obj/structure/bed/hermes_bunk
	name = "Двухъярусная койка"
	desc = "Две койки на общей раме. Первым занимают нижний ярус, затем верхний."
	icon = 'modular_bandastation/overmap/icons/hermes_furniture.dmi'
	icon_state = "bunk"
	max_buckled_mobs = 2
	build_stack_amount = 4
	custom_materials = list(/datum/material/iron = SHEET_MATERIAL_AMOUNT * 4)
	/// Keep the upper berth occupied even if the lower sleeper leaves first.
	var/mob/living/upper_sleeper

/obj/structure/bed/hermes_bunk/Initialize(mapload)
	. = ..()
	// The combined sprite is for map editors. In game, sheets go between the bunks.
	icon_state = "bunk_lower"
	update_appearance(UPDATE_OVERLAYS)

/obj/structure/bed/hermes_bunk/update_overlays()
	. = ..()
	// A tucked sheet uses BELOW_MOB_LAYER. A sheet covering a sleeper uses ABOVE_MOB_LAYER.
	. += mutable_appearance(icon, "bunk_upper", layer = LOW_MOB_LAYER)
	. += mutable_appearance(icon, "bunk_ladder", layer = ABOVE_MOB_LAYER + 0.01)

/obj/structure/bed/hermes_bunk/post_buckle_mob(mob/living/target)
	. = ..()
	if(length(buckled_mobs) == 2 && !upper_sleeper)
		upper_sleeper = target
		target.add_offsets(type, z_add = HERMES_BUNK_OFFSET, animate = FALSE)

/obj/structure/bed/hermes_bunk/post_unbuckle_mob(mob/living/target)
	. = ..()
	if(target == upper_sleeper)
		target.remove_offsets(type, animate = FALSE)
		upper_sleeper = null

#undef HERMES_BUNK_OFFSET
