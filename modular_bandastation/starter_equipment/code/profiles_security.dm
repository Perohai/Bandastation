/datum/starter_equipment_profile/security_officer
	job_type = /datum/job/security_officer
	mandatory = list(
		/obj/item/clothing/glasses/hud/security/sunglasses,
		/obj/item/flashlight/seclite,
		/obj/item/clothing/gloves/tackler,
		/obj/item/storage/belt/security/full,
		/obj/item/clothing/suit/armor/hos/trenchcoat,
	)
	choices = list(
		list(
			"id" = "headwear",
			"title" = "Головной убор",
			"icon" = "box",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/head/beret/sec,
				/obj/item/clothing/head/soft/sec,
				/obj/item/clothing/head/beret/sec/navyofficer,
			),
		),
	)
	extras = list(
		list(
			"title" = "Боеприпасы и снаряжение",
			"items" = list(
				/obj/item/storage/box/zipties = 10,
				/obj/item/reagent_containers/spray/pepper = 5,
				/obj/item/stock_parts/power_store/cell/laser_pistol = 5,
				/obj/item/ammo_box/magazine/m9mm = 10,
				/obj/item/ammo_box/c9mm/rubber = 10,
				/obj/item/ammo_box/c9mm = 15,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
			),
		),
	)

/datum/starter_equipment_profile/warden
	job_type = /datum/job/warden
	mandatory = list(
		/obj/item/dog_bone,
		/obj/item/storage/bag/garment/warden,
		/obj/item/holosign_creator/security,
		/obj/item/storage/box/zipties,
		/obj/item/flashlight/seclite,
		/obj/item/door_remote/head_of_security,
	)
	choices = list(
		list(
			"id" = "belt",
			"title" = "Пояс снаряжения",
			"icon" = "briefcase",
			"limit" = 1,
			"items" = list(
				/obj/item/storage/belt/security/full,
				/obj/item/storage/belt/bandolier,
			),
		),
	)
	extras = list(
		list(
			"title" = "Снаряжение безопасности",
			"items" = list(
				/obj/item/storage/box/flashbangs = 15,
				/obj/item/storage/box/handcuffs = 10,
				/obj/item/reagent_containers/spray/pepper = 5,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/medkit/regular = 10,
			),
		),
	)

/datum/starter_equipment_profile/detective
	job_type = /datum/job/detective
	mandatory = list(
		/obj/item/flashlight/seclite,
		/obj/item/holosign_creator/security,
		/obj/item/reagent_containers/spray/pepper,
		/obj/item/clothing/suit/armor/vest/det_suit,
		/obj/item/clothing/accessory/holster/detective/full,
		/obj/item/pinpointer/crew,
		/obj/item/binoculars,
		/obj/item/storage/box/rxglasses/spyglasskit,
		/obj/item/clothing/head/fedora/inspector_hat,
	)
	extras = list(
		list(
			"title" = "Расследование",
			"items" = list(
				/obj/item/storage/box/tapes = 10,
				/obj/item/taperecorder = 10,
				/obj/item/storage/box/handcuffs = 10,
				/obj/item/ammo_box/speedloader/c38 = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/medkit/regular = 10,
			),
		),
	)

/datum/starter_equipment_profile/lawyer
	job_type = /datum/job/lawyer
	mandatory = list(
		/obj/item/storage/box/tapes,
		/obj/item/taperecorder,
		/obj/item/storage/briefcase/secure,
		/obj/item/storage/briefcase,
	)
	choices = list(
		list(
			"id" = "uniform",
			"title" = "Костюм",
			"icon" = "box",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/under/suit/black,
				/obj/item/clothing/under/rank/civilian/lawyer/beige,
				/obj/item/clothing/under/rank/civilian/lawyer/black,
				/obj/item/clothing/under/rank/civilian/lawyer/red,
				/obj/item/clothing/under/rank/civilian/lawyer/purpsuit,
			),
		),
		list(
			"id" = "jacket",
			"title" = "Пиджак",
			"icon" = "briefcase",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/suit/toggle/lawyer,
				/obj/item/clothing/suit/toggle/lawyer/purple,
			),
		),
		list(
			"id" = "tie",
			"title" = "Галстук",
			"icon" = "hand-fist",
			"limit" = 1,
			"items" = list(
				/obj/item/clothing/neck/tie/blue,
				/obj/item/clothing/neck/tie/black,
			),
		),
	)
	extras = list(
		list(
			"title" = "Для работы",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/storage/box/evidence = 10,
				/obj/item/storage/medkit/regular = 10,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
	)

/datum/starter_equipment_profile/nanotrasen_representative
	job_type = /datum/job/nanotrasen_representative
	mandatory = list(
		/obj/item/storage/briefcase/secure,
		/obj/item/radio/headset/heads/nanotrasen_representative,
		/obj/item/pai_card,
		/obj/item/assembly/flash/handheld,
		/obj/item/taperecorder,
		/obj/item/storage/box/tapes,
		/obj/item/storage/bag/garment/nanotrasen_representative,
	)
	extras = list(
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/centcom = 10,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
	)

/datum/starter_equipment_profile/magistrate
	job_type = /datum/job/magistrate
	mandatory = list(
		/obj/item/storage/briefcase/secure,
		/obj/item/pai_card,
		/obj/item/radio/headset/heads/magistrate,
		/obj/item/gavelblock,
		/obj/item/gavelhammer,
		/obj/item/clothing/accessory/medal/silver/bureaucracy,
		/obj/item/storage/bag/garment/magistrate,
	)
	extras = list(
		list(
			"title" = "Для работы",
			"items" = list(
				/obj/item/taperecorder = 10,
				/obj/item/storage/box/tapes = 5,
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
	)

/datum/starter_equipment_profile/blueshield
	job_type = /datum/job/blueshield
	mandatory = list(
		/obj/item/storage/briefcase/secure,
		/obj/item/storage/medkit/advanced,
		/obj/item/storage/belt/medical/paramedic,
		/obj/item/clothing/accessory/holster,
		/obj/item/storage/bag/garment/blueshield,
		/obj/item/radio/headset/blueshield,
		/obj/item/pinpointer/crew,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/storage/medkit/o2 = 10,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/zipties = 10,
				/obj/item/storage/box/handcuffs = 10,
			),
		),
	)
