/datum/starter_equipment_profile/explorer
	job_type = /datum/job/explorer
	mandatory = list(
		/obj/item/radio,
		/obj/item/analyzer,
		/obj/item/binoculars,
		/obj/item/stack/marker_beacon/ten,
	)
	extras = list(
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/flashlight/seclite = 10,
			),
		),
	)

/datum/starter_equipment_profile/expedition_leader
	job_type = /datum/job/explorer/leader
	mandatory = list(
		/obj/item/radio,
		/obj/item/analyzer,
		/obj/item/binoculars,
		/obj/item/stack/marker_beacon/ten,
		/obj/item/taperecorder,
		/obj/item/tape/random,
		/obj/item/assembly/flash/handheld,
		/obj/item/encryptionkey/expedition,
		/obj/item/hatchet/expedition_machete/deluxe,
		/obj/item/clothing/accessory/expedition_sheath,
	)
	extras = list(
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/flashlight/seclite = 10,
			),
		),
	)

/datum/starter_equipment_profile/expedition_pilot
	job_type = /datum/job/explorer/pilot
	mandatory = list(
		/obj/item/radio,
		/obj/item/analyzer,
		/obj/item/binoculars,
		/obj/item/stack/marker_beacon/ten,
		/obj/item/storage/belt/utility/full,
	)
	extras = list(
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/flashlight/seclite = 10,
			),
		),
	)

/datum/starter_equipment_profile/expedition_medic
	job_type = /datum/job/explorer/medic
	mandatory = list(
		/obj/item/radio,
		/obj/item/analyzer,
		/obj/item/binoculars,
		/obj/item/stack/marker_beacon/ten,
		/obj/item/healthanalyzer,
		/obj/item/storage/medkit/advanced,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/o2 = 10,
				/obj/item/defibrillator/loaded = 25,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/flashlight/seclite = 10,
			),
		),
	)

/datum/starter_equipment_profile/expedition_engineer
	job_type = /datum/job/explorer/engineer
	mandatory = list(
		/obj/item/radio,
		/obj/item/analyzer,
		/obj/item/binoculars,
		/obj/item/stack/marker_beacon/ten,
		/obj/item/multitool,
		/obj/item/flashlight/seclite,
	)
	extras = list(
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/storage/medkit/regular = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/engineer = 10,
			),
		),
	)
