/datum/starter_equipment_profile/scientist
	job_type = /datum/job/scientist
	mandatory = list(
		/obj/item/analyzer,
		/obj/item/clothing/glasses/science,
		/obj/item/clothing/gloves/latex,
		/obj/item/clothing/suit/hooded/wintercoat/science,
	)
	extras = list(
		list(
			"title" = "Лаборатория",
			"items" = list(
				/obj/item/healthanalyzer = 10,
				/obj/item/storage/box/beakers = 10,
				/obj/item/storage/medkit/toxin = 15,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
	)

/datum/starter_equipment_profile/roboticist
	job_type = /datum/job/roboticist
	mandatory = list(
		/obj/item/analyzer,
		/obj/item/clothing/gloves/fingerless,
		/obj/item/clothing/glasses/welding,
		/obj/item/clothing/suit/hooded/wintercoat/science,
	)
	extras = list(
		list(
			"title" = "Мастерская",
			"items" = list(
				/obj/item/storage/box/flashes = 15,
				/obj/item/storage/medkit/regular = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
	)

/datum/starter_equipment_profile/cargo_technician
	job_type = /datum/job/cargo_technician
	mandatory = list(
		/obj/item/clothing/head/soft/orange,
		/obj/item/clothing/gloves/fingerless,
		/obj/item/clothing/glasses/sunglasses,
		/obj/item/clothing/suit/hooded/wintercoat/cargo,
	)
	extras = list(
		list(
			"title" = "Склад",
			"items" = list(
				/obj/item/stack/package_wrap = 10,
				/obj/item/storage/medkit/regular = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
	)

/datum/starter_equipment_profile/shaft_miner
	job_type = /datum/job/shaft_miner
	mandatory = list(
		/obj/item/gun/energy/recharge/kinetic_accelerator,
		/obj/item/pickaxe/drill/jackhammer,
		/obj/item/clothing/head/soft/orange,
		/obj/item/clothing/gloves/color/black/expedition,
		/obj/item/gps/mining,
		/obj/item/clothing/glasses/meson,
		/obj/item/clothing/suit/hooded/wintercoat/miner,
	)
	extras = list(
		list(
			"title" = "Шахтёрское снаряжение",
			"items" = list(
				/obj/item/storage/belt/mining = 15,
				/obj/item/resonator = 15,
				/obj/item/storage/medkit/regular = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/extinguisher/mini = 5,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
	)

/datum/starter_equipment_profile/botanist
	job_type = /datum/job/botanist
	mandatory = list(
		/obj/item/storage/bag/plants/portaseeder,
		/obj/item/cultivator,
		/obj/item/hatchet,
		/obj/item/secateurs,
	)
	extras = list(
		list(
			"title" = "Ботаника",
			"items" = list(
				/obj/item/reagent_containers/cup/bottle/mutagen = 10,
				/obj/item/reagent_containers/cup/bottle/saltpetre = 10,
				/obj/item/reagent_containers/cup/bottle/diethylamine = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/flashlight/seclite = 10,
			),
		),
	)
