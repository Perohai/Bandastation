/datum/job/away_mission/hermes
	abstract_type = /datum/job/away_mission/hermes
	paycheck = 0
	paycheck_department = null
	supervisors = "капитаном «Гермеса»"
	outfit = /datum/outfit/job/hermes

/// Commands the trade crew and owns the ship's freight contracts.
/datum/job/away_mission/hermes/captain
	title = "Капитан «Гермеса»"
	description = "Командует торговым экипажем, распоряжается контрактами и доступом к перевозкам."
	supervisors = null
	outfit = /datum/outfit/job/hermes/captain

/obj/effect/landmark/away_mission/hermes_captain
	name = "Гермес: капитан"
	job_type = /datum/job/away_mission/hermes/captain

/// Pilots the ship and performs docking.
/datum/job/away_mission/hermes/pilot
	title = "Пилот «Гермеса»"
	description = "Пилотирует судно, прокладывает курс и выполняет стыковку."
	outfit = /datum/outfit/job/hermes/pilot

/obj/effect/landmark/away_mission/hermes_pilot
	name = "Гермес: пилот"
	job_type = /datum/job/away_mission/hermes/pilot

/// Maintains power, drives and atmosphere.
/datum/job/away_mission/hermes/engineer
	title = "Бортинженер «Гермеса»"
	description = "Обслуживает энергосеть, двигатели и атмосферу."
	outfit = /datum/outfit/job/hermes/engineer

/obj/effect/landmark/away_mission/hermes_engineer
	name = "Гермес: бортинженер"
	job_type = /datum/job/away_mission/hermes/engineer

/// Works the cargo hold: accepts, secures and hands over shipments.
/datum/job/away_mission/hermes/loader
	title = "Грузчик «Гермеса»"
	description = "Работает с грузовым отсеком: принимает, крепит и выдаёт отправления."
	outfit = /datum/outfit/job/hermes/loader

/obj/effect/landmark/away_mission/hermes_loader
	name = "Гермес: грузчик"
	job_type = /datum/job/away_mission/hermes/loader

/// Ship guard in merchant fleet colours; watches the crew, the cargo and the armory.
/datum/job/away_mission/hermes/security
	title = "Охранник «Гермеса»"
	description = "Охраняет экипаж, груз и оружейную; сопровождает переговоры и досмотры."
	outfit = /datum/outfit/job/hermes/security
	auto_deadmin_role_flags = DEADMIN_POSITION_SECURITY

/datum/job/away_mission/hermes/security/is_role_banned(player_key)
	return is_banned_from(player_key, list(title, JOB_SECURITY_OFFICER, JOB_BLUESHIELD))

/obj/effect/landmark/away_mission/hermes_security
	name = "Гермес: охранник"
	job_type = /datum/job/away_mission/hermes/security

/// Crew communications use their own tunable frequency, separate from the pirate channel.
/obj/item/radio/headset/hermes
	freerange = TRUE

/obj/item/radio/headset/hermes/Initialize(mapload)
	. = ..()
	set_frequency(1247)

/// Branded credential issued to the Hermes crew.
/obj/item/card/id/advanced/hermes
	desc = "Служебная ID-карта экипажа торгового корабля класса «Гермес»."

#define HERMES_HUD 'modular_bandastation/overmap/icons/hermes_hud.dmi'

/datum/id_trim/hermes
	assignment = "Торговый корабль класса «Гермес»"
	department_color = COLOR_COMMAND_BLUE
	subdepartment_color = COLOR_COMMAND_BLUE
	access = list(ACCESS_HERMES)

/datum/id_trim/hermes/captain
	assignment = /datum/job/away_mission/hermes/captain::title
	sechud_icon = HERMES_HUD
	sechud_icon_state = "hermes_captain"
	access = list(ACCESS_HERMES, ACCESS_HERMES_ARMORY)

/datum/id_trim/hermes/pilot
	assignment = /datum/job/away_mission/hermes/pilot::title
	sechud_icon = HERMES_HUD
	sechud_icon_state = "hermes_pilot"

/datum/id_trim/hermes/engineer
	assignment = /datum/job/away_mission/hermes/engineer::title
	subdepartment_color = COLOR_ENGINEERING_ORANGE
	sechud_icon = HERMES_HUD
	sechud_icon_state = "hermes_engineer"
	access = list(ACCESS_HERMES, ACCESS_HERMES_ENGINEER)

/datum/id_trim/hermes/loader
	assignment = /datum/job/away_mission/hermes/loader::title
	subdepartment_color = COLOR_CARGO_BROWN
	sechud_icon = HERMES_HUD
	sechud_icon_state = "hermes_loader"

/datum/id_trim/hermes/security
	assignment = /datum/job/away_mission/hermes/security::title
	subdepartment_color = COLOR_CENTCOM_BLUE
	sechud_icon = HERMES_HUD
	sechud_icon_state = "hermes_security"
	access = list(ACCESS_HERMES, ACCESS_HERMES_ARMORY)

#undef HERMES_HUD

/obj/item/modular_computer/pda/crew/hermes
	starting_programs = list(
		/datum/computer_file/program/freight_manager,
		/datum/computer_file/program/trader_trade_monitor,
	)

/obj/item/modular_computer/pda/crew/hermes/UpdateDisplay()
	name = initial(name)

/obj/item/modular_computer/pda/crew/hermes/command/Initialize(mapload)
	. = ..()
	ADD_TRAIT(src, TRAIT_MODPC_TWO_ID_SLOTS, INNATE_TRAIT)

/// Shared trade-crew clothing and credentials; role outfits override their duty gear.
/datum/outfit/job/hermes
	name = "Hermes crew"
	id = /obj/item/card/id/advanced/hermes
	id_trim = /datum/id_trim/hermes
	uniform = /obj/item/clothing/under/color/grey
	shoes = /obj/item/clothing/shoes/laceup
	belt = /obj/item/modular_computer/pda/crew/hermes
	ear_right = /obj/item/radio/headset/hermes
	back = /obj/item/storage/backpack

/// Print this hull's chosen registration on the crew cards.
/datum/outfit/job/hermes/post_equip(mob/living/carbon/human/equipped, visuals_only = FALSE)
	if(!visuals_only)
		// Hermes jobs have no station paycheck department, so the standard job hook skips account creation.
		// Create the personal account before the parent outfit links the issued ID to it.
		var/datum/bank_account/personal = SSeconomy.bank_accounts_by_id["[equipped.account_id]"]
		if(QDELETED(personal) || !personal.add_to_accounts || personal.replaceable || IS_DEPARTMENTAL_ACCOUNT(personal))
			var/datum/job/account_job = SSjob.get_job_type(jobtype)
			if(istype(account_job, /datum/job/away_mission/hermes))
				personal = new(equipped.real_name, account_job, equipped.dna.species.payday_modifier, TRUE)
				equipped.account_id = personal.account_id
				equipped.add_mob_memory(/datum/memory/key/account, remembered_id = equipped.account_id)
		var/obj/docking_port/mobile/overmap_ship/vessel = SSshuttle.get_containing_shuttle(equipped)
		var/ship_name = vessel?.overmap_ship?.away_ship_name
		var/obj/item/card/id/card = equipped.wear_id
		if(ship_name && istype(card))
			card.assignment = replacetext(card.assignment, "«Гермеса»", "«[ship_name]»")
	return ..()

/datum/outfit/job/hermes/captain
	name = "Капитан «Гермеса»"
	jobtype = /datum/job/away_mission/hermes/captain
	id_trim = /datum/id_trim/hermes/captain
	belt = /obj/item/modular_computer/pda/crew/hermes/command
	uniform = /obj/item/clothing/under/rank/cargo/qm
	suit = /obj/item/clothing/suit/toggle/jacket/trenchcoat
	head = /obj/item/clothing/head/hats/caphat
	gloves = /obj/item/clothing/gloves/color/brown
	l_pocket = /obj/item/clipboard
	r_pocket = /obj/item/universal_scanner
	satchel = /obj/item/storage/backpack/satchel/leather
	glasses = /obj/item/clothing/glasses/sunglasses
	backpack_contents = list(
		/obj/item/melee/baton/telescopic = 1,
		/obj/item/stamp/head/qm = 1,
		/obj/item/pen = 1,
		/obj/item/paper = 2,
		/obj/item/overmap_distress_beacon = 1,
	)

/// Plain pens are cheap to create and trigger hard-delete failures when cached by SSwardrobe.
/datum/outfit/job/hermes/captain/get_types_to_preload()
	. = ..()
	. -= /obj/item/pen

/datum/outfit/job/hermes/pilot
	name = "Пилот «Гермеса»"
	jobtype = /datum/job/away_mission/hermes/pilot
	id_trim = /datum/id_trim/hermes/pilot
	uniform = /obj/item/clothing/under/suit/charcoal
	suit = /obj/item/clothing/suit/jacket/bomber
	head = /obj/item/clothing/head/flatcap
	l_pocket = /obj/item/pinpointer/overmap_docking
	r_pocket = /obj/item/flashlight
	gloves = /obj/item/clothing/gloves/fingerless
	glasses = /obj/item/clothing/glasses/sunglasses
	backpack_contents = list(
		/obj/item/binoculars = 1,
		/obj/item/stack/marker_beacon/ten = 1,
		/obj/item/overmap_distress_beacon = 1,
	)

/datum/outfit/job/hermes/engineer
	name = "Бортинженер «Гермеса»"
	jobtype = /datum/job/away_mission/hermes/engineer
	id_trim = /datum/id_trim/hermes/engineer
	uniform = /obj/item/clothing/under/rank/engineering/engineer
	belt = /obj/item/storage/belt/utility/full/engi
	l_pocket = /obj/item/modular_computer/pda/crew/hermes
	pda_slot = ITEM_SLOT_LPOCKET
	r_pocket = /obj/item/t_scanner
	head = /obj/item/clothing/head/utility/hardhat/welding/up
	gloves = /obj/item/clothing/gloves/color/yellow
	shoes = /obj/item/clothing/shoes/workboots
	glasses = /obj/item/clothing/glasses/meson
	backpack = /obj/item/storage/backpack/industrial
	satchel = /obj/item/storage/backpack/satchel/eng
	duffelbag = /obj/item/storage/backpack/duffelbag/engineering
	messenger = /obj/item/storage/backpack/messenger/eng
	box = /obj/item/storage/box/survival/engineer
	backpack_contents = list(
		/obj/item/construction/rcd/loaded = 1,
		/obj/item/analyzer = 1,
		/obj/item/overmap_distress_beacon = 1,
	)
	skillchips = list(/obj/item/skillchip/job/engineer)

/datum/outfit/job/hermes/loader
	name = "Грузчик «Гермеса»"
	jobtype = /datum/job/away_mission/hermes/loader
	id_trim = /datum/id_trim/hermes/loader
	uniform = /obj/item/clothing/under/rank/cargo/tech
	suit = /obj/item/clothing/suit/toggle/cargo_tech
	belt = /obj/item/storage/belt/utility/full
	l_pocket = /obj/item/modular_computer/pda/crew/hermes
	pda_slot = ITEM_SLOT_LPOCKET
	r_pocket = /obj/item/universal_scanner
	head = /obj/item/clothing/head/beret/cargo
	backpack = /obj/item/storage/backpack/industrial
	gloves = /obj/item/clothing/gloves/fingerless
	shoes = /obj/item/clothing/shoes/workboots
	backpack_contents = list(
		/obj/item/boxcutter = 1,
		/obj/item/hand_labeler = 1,
		/obj/item/stack/package_wrap/small = 1,
		/obj/item/pinpointer/overmap_docking = 1,
		/obj/item/overmap_distress_beacon = 1,
	)

/datum/outfit/job/hermes/security
	name = "Охранник «Гермеса»"
	jobtype = /datum/job/away_mission/hermes/security
	id_trim = /datum/id_trim/hermes/security
	uniform = /obj/item/clothing/under/rank/ship_guard
	suit = /obj/item/clothing/suit/armor/vest/ship_guard
	l_hand = /obj/item/gun/ballistic/shotgun/doublebarrel
	head = /obj/item/clothing/head/ship_guard
	gloves = /obj/item/clothing/gloves/tackler/combat
	shoes = /obj/item/clothing/shoes/jackboots
	glasses = /obj/item/clothing/glasses/hud/security/sunglasses
	belt = /obj/item/storage/belt/security/full
	l_pocket = /obj/item/modular_computer/pda/crew/hermes
	pda_slot = ITEM_SLOT_LPOCKET
	r_pocket = /obj/item/flashlight/seclite
	backpack = /obj/item/storage/backpack/ship_guard
	box = /obj/item/storage/box/survival/security
	backpack_contents = list(
		/obj/item/storage/box/handcuffs = 1,
		/obj/item/ammo_box/c12ga = 1,
		/obj/item/healthanalyzer = 1,
		/obj/item/stack/medical/wrap/gauze = 1,
		/obj/item/overmap_distress_beacon = 1,
	)
