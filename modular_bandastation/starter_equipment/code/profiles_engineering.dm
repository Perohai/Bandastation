/datum/starter_equipment_profile/station_engineer
	job_type = /datum/job/station_engineer
	mandatory = list(
		/obj/item/clothing/glasses/meson/engine,
		/obj/item/clothing/suit/armor/vest,
		/obj/item/storage/toolbox/mechanical,
		/obj/item/holosign_creator/engineering,
		/obj/item/clothing/mask/gas,
		/obj/item/storage/bag/construction,
	)
	extras = list(
		list(
			"title" = "Инженерное снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/weldingtool = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/engineer = 10,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
			),
		),
	)

/datum/starter_equipment_profile/atmospheric_technician
	job_type = /datum/job/atmospheric_technician
	mandatory = list(
		/obj/item/storage/toolbox/mechanical,
		/obj/item/holosign_creator/atmos,
		/obj/item/watertank/atmos,
		/obj/item/clothing/suit/utility/fire/atmos,
		/obj/item/clothing/mask/gas/atmos,
		/obj/item/extinguisher/advanced,
		/obj/item/pipe_dispenser,
		/obj/item/clothing/shoes/workboots,
		/obj/item/clothing/suit/armor/vest,
	)
	choices = list(
		list(
			"id" = "gloves",
			"title" = "Перчатки",
			"icon" = "hand-fist",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/gloves/atmos,
				/obj/item/clothing/gloves/color/black,
			),
		),
		list(
			"id" = "glasses",
			"title" = "Защитные очки",
			"icon" = "glasses",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/glasses/meson/engine,
				/obj/item/clothing/glasses/meson/engine/tray,
			),
		),
		list(
			"id" = "headwear",
			"title" = "Каска",
			"icon" = "hard-hat",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/head/utility/hardhat/dblue,
				/obj/item/clothing/head/utility/hardhat/welding/atmos,
			),
		),
	)
	extras = list(
		list(
			"title" = "Инженерное снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/engineer = 10,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
			),
		),
	)
