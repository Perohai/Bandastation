#define ACCESS_HERMES "hermes"
#define ACCESS_HERMES_ARMORY "hermes_armory"

/**
 * Compartments painted manually in SDMM.
 * The hull is the trade.dmm layout; pirate areas from that layout are replaced by these.
 */

/area/shuttle/overmap_ship/hermes
	name = "Гермес: корпус"
	icon = 'modular_bandastation/overmap/icons/mule_areas.dmi'
	icon_state = "hull"
	requires_power = TRUE

/area/shuttle/overmap_ship/hermes/bridge
	name = "Гермес: мостик"
	icon_state = "bridge"

/area/shuttle/overmap_ship/hermes/mess
	name = "Гермес: кают-компания"
	icon_state = "mess"

/area/shuttle/overmap_ship/hermes/armory
	name = "Гермес: оружейная"
	icon_state = "armory"

/area/shuttle/overmap_ship/hermes/storage
	name = "Гермес: склад"
	icon_state = "storage"

/area/shuttle/overmap_ship/hermes/cargo
	name = "Гермес: грузовой отсек"
	icon_state = "storage"

/area/shuttle/overmap_ship/hermes/barracks
	name = "Гермес: спальня"
	icon_state = "barracks"

/area/shuttle/overmap_ship/hermes/passage
	name = "Гермес: коридор"
	icon_state = "passage"

/area/shuttle/overmap_ship/hermes/eva
	name = "Гермес: шлюз"
	icon_state = "eva"

/area/shuttle/overmap_ship/hermes/medbay
	name = "Гермес: медотсек"
	icon_state = "medbay"

/area/shuttle/overmap_ship/hermes/holding
	name = "Гермес: камера содержания"
	icon_state = "holding"

/area/shuttle/overmap_ship/hermes/engineering
	name = "Гермес: машинное отделение"
	icon_state = "engineering"

/area/shuttle/overmap_ship/hermes/exterior
	name = "Гермес: наружная обшивка"
	icon_state = "exterior"
	requires_power = FALSE
	monitored_compartment = FALSE
	vacuum_by_design = TRUE

/// Trade hull entered into the freight carrier registry through this subtype.
/obj/docking_port/mobile/overmap_ship/hermes
	name = "Гермес"
	shuttle_id = "trade_hermes"
	freight_carrier = TRUE
	freight_starting_balance = 2000
	spawn_sector_x = 1200
	spawn_sector_y = -900
	ship_class = OVERMAP_SHIP_MEDIUM
	area_type = /area/shuttle/overmap_ship/hermes

/// Civilian trade crew offered next to the patrol in the automatic roundstart pool.
/datum/roundstart_away_mission/hermes
	name = "Торговый корабль класса «Гермес»"
	map_path = "_maps/map_files/overmap_ships/hermes/hermes.dmm"
	commander_job = /datum/job/away_mission/hermes/captain
	ship_names = list("Пилигрим", "Странник", "Попутчик", "Горизонт", "Альбатрос", "Меридиан", "Одиссей")
	crew_jobs = list(
		/datum/job/away_mission/hermes/captain,
		/datum/job/away_mission/hermes/pilot,
		/datum/job/away_mission/hermes/engineer,
		/datum/job/away_mission/hermes/loader,
		/datum/job/away_mission/hermes/security,
	)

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

/// Default callsign before the mission assigns a round name.
/obj/item/circuitboard/computer/overmap_transponder/hermes
	callsign = "Гермес"
	registration_faction = "Независимые торговцы"
	build_path = /obj/machinery/computer/overmap_transponder/hermes

/obj/machinery/computer/overmap_transponder/hermes
	circuit = /obj/item/circuitboard/computer/overmap_transponder/hermes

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

/// Hermes command PDA keeps the second ID slot and the trader monitor app.
/obj/item/modular_computer/pda/crew/hermes/command
	starting_programs = list(
		/datum/computer_file/program/freight_manager,
		/datum/computer_file/program/trader_trade_monitor,
	)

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

#undef ACCESS_HERMES
#undef ACCESS_HERMES_ARMORY
