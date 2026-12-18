/datum/starter_equipment_profile/captain
	job_type = /datum/job/captain
	mandatory = list(
		/obj/item/storage/bag/garment/captain,
		/obj/item/disk/computer/command/captain,
		/obj/item/radio/headset/heads/captain,
		/obj/item/door_remote/captain,
		/obj/item/megaphone/command,
		/obj/item/clothing/neck/petcollar,
		/obj/item/pet_carrier,
		/obj/item/storage/photo_album/captain,
		/obj/item/storage/belt/sheath/sabre,
		/obj/item/clothing/head/beret/centcom,
		/obj/item/clothing/neck/cloak/centcom,
		/obj/item/stock_parts/power_store/cell/laser_pistol,
	)
	choices = list(
		list(
			"id" = "sidearm",
			"title" = "Табельное оружие",
			"icon" = "gun",
			"limit" = 1,
			"items" = list(
				/obj/item/gun/energy/e_gun,
				/obj/item/gun/energy/e_gun/old,
			),
		),
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/centcom = 10,
			),
		),
	)

/datum/starter_equipment_profile/head_of_personnel
	job_type = /datum/job/head_of_personnel
	mandatory = list(
		/obj/item/dog_bone,
		/obj/item/storage/bag/garment/hop,
		/obj/item/disk/computer/command/hop,
		/obj/item/megaphone/command,
		/obj/item/assembly/flash/handheld,
		/obj/item/clothing/neck/petcollar,
		/obj/item/pet_carrier,
		/obj/item/door_remote/head_of_personnel,
		/obj/item/storage/photo_album/hop,
		/obj/item/clothing/head/hats/fedora,
		/obj/item/clothing/head/hats/coordinator,
	)
	choices = list(
		list(
			"id" = "sidearm",
			"title" = "Табельное оружие",
			"icon" = "gun",
			"limit" = 1,
			"items" = list(
				/obj/item/gun/energy/e_gun,
				/obj/item/gun/energy/e_gun/mini,
			),
		),
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival/centcom = 10,
			),
		),
	)

/datum/starter_equipment_profile/quartermaster
	job_type = /datum/job/quartermaster
	mandatory = list(
		/obj/item/storage/bag/garment/quartermaster,
		/obj/item/radio/weather_monitor,
		/obj/item/megaphone/cargo,
		/obj/item/assembly/flash/handheld,
		/obj/item/universal_scanner,
		/obj/item/door_remote/quartermaster,
		/obj/item/storage/photo_album/qm,
		/obj/item/stamp/head/qm,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
		list(
			"title" = "Полевое снаряжение",
			"items" = list(
				/obj/item/flashlight/seclite = 10,
				/obj/item/tank/internals/oxygen = 10,
				/obj/item/storage/box/survival = 10,
			),
		),
	)

/datum/starter_equipment_profile/head_of_security
	job_type = /datum/job/head_of_security
	mandatory = list(
		/obj/item/disk/computer/command/hos,
		/obj/item/radio/headset/heads/hos,
		/obj/item/storage/bag/garment/hos,
		/obj/item/megaphone/sec,
		/obj/item/clothing/accessory/holster,
		/obj/item/holosign_creator/security,
		/obj/item/storage/belt/security/full,
		/obj/item/choice_beacon/weapon/hos,
		/obj/item/pinpointer/nuke,
		/obj/item/storage/photo_album/hos,
	)
	extras = list(
		list(
			"title" = "Снаряжение безопасности",
			"items" = list(
				/obj/item/storage/box/handcuffs = 10,
				/obj/item/storage/box/zipties = 10,
				/obj/item/flashlight/seclite = 10,
				/obj/item/encryptionkey/headset_sec = 5,
			),
		),
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
			),
		),
	)

/datum/starter_equipment_profile/chief_engineer
	job_type = /datum/job/chief_engineer
	mandatory = list(
		/obj/item/storage/bag/garment/engineering_chief,
		/obj/item/disk/computer/command/ce,
		/obj/item/megaphone/command,
		/obj/item/holosign_creator/atmos,
		/obj/item/assembly/flash/handheld,
		/obj/item/door_remote/chief_engineer,
		/obj/item/extinguisher/advanced,
		/obj/item/blueprints,
		/obj/item/pipe_dispenser,
		/obj/item/storage/photo_album/ce,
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
				/obj/item/storage/medkit/advanced = 20,
			),
		),
	)

/datum/starter_equipment_profile/chief_medical_officer
	job_type = /datum/job/chief_medical_officer
	mandatory = list(
		/obj/item/clothing/suit/bio_suit/cmo,
		/obj/item/clothing/head/bio_hood/cmo,
		/obj/item/storage/bag/garment/chief_medical,
		/obj/item/disk/computer/command/cmo,
		/obj/item/megaphone/command,
		/obj/item/assembly/flash/handheld,
		/obj/item/autosurgeon/medical_hud,
		/obj/item/door_remote/chief_medical_officer,
		/obj/item/clothing/neck/petcollar,
		/obj/item/pet_carrier,
		/obj/item/reagent_containers/hypospray/cmo,
		/obj/item/defibrillator/compact/loaded/cmo,
		/obj/item/storage/photo_album/cmo,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
				/obj/item/defibrillator/loaded = 20,
				/obj/item/reagent_containers/hypospray/medipen/stimpack = 15,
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

/datum/starter_equipment_profile/research_director
	job_type = /datum/job/research_director
	mandatory = list(
		/obj/item/clothing/suit/bio_suit/scientist,
		/obj/item/clothing/head/bio_hood/scientist,
		/obj/item/storage/bag/garment/research_director,
		/obj/item/disk/computer/command/rd,
		/obj/item/megaphone/command,
		/obj/item/assembly/flash/handheld,
		/obj/item/door_remote/research_director,
		/obj/item/clothing/suit/armor/reactive/teleport,
		/obj/item/storage/photo_album/rd,
	)
	extras = list(
		list(
			"title" = "Медицина",
			"items" = list(
				/obj/item/storage/medkit/advanced = 20,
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
