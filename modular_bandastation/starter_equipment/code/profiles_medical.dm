/datum/starter_equipment_profile/medical_doctor
	job_type = /datum/job/doctor
	mandatory = list(
		/obj/item/defibrillator/loaded,
		/obj/item/clothing/glasses/hud/health,
	)
	choices = list(
		list(
			"id" = "belt",
			"title" = "Медицинский пояс",
			"icon" = "briefcase",
			"limit" = 1,
			"items" = list(
				/obj/item/storage/belt/medical,
				/obj/item/storage/belt/medical/paramedic,
			),
		),
		list(
			"id" = "gloves",
			"title" = "Медицинские перчатки",
			"icon" = "hand-fist",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/gloves/latex/nitrile,
				/obj/item/clothing/gloves/latex,
			),
		),
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/storage/medkit/advanced = 20,
				/obj/item/storage/medkit/brute = 10,
				/obj/item/storage/medkit/fire = 10,
				/obj/item/healthanalyzer = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
			),
		),
	)

/datum/starter_equipment_profile/paramedic
	job_type = /datum/job/paramedic
	mandatory = list(
		/obj/item/storage/medkit/emergency,
		/obj/item/pinpointer/crew,
		/obj/item/storage/bag/garment/paramedic,
		/obj/item/storage/pill_bottle/stimulant,
		/obj/item/reagent_containers/hypospray,
		/obj/item/clothing/shoes/sneakers/blue,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
				/obj/item/storage/medkit/o2 = 10,
				/obj/item/defibrillator/loaded = 25,
				/obj/item/healthanalyzer = 10,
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

/datum/starter_equipment_profile/psychologist
	job_type = /datum/job/psychologist
	mandatory = list(
		/obj/item/clothing/suit/jacket/straight_jacket,
		/obj/item/clothing/ears/earmuffs,
		/obj/item/clothing/mask/muzzle,
		/obj/item/clothing/glasses/blindfold,
		/obj/item/clothing/under/costume/buttondown/skirt/service,
		/obj/item/clothing/neck/tie/black,
	)
	extras = list(
		list(
			"title" = "Для работы",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/storage/box/bandages = 10,
				/obj/item/taperecorder = 10,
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
