/// Compartments painted manually in SDMM.
/area/shuttle/overmap_ship/mule
	name = "Мул: корпус"
	icon = 'modular_bandastation/overmap/icons/mule_areas.dmi'
	icon_state = "hull"
	requires_power = TRUE

/area/shuttle/overmap_ship/mule/bridge
	name = "Мул: мостик"
	icon_state = "bridge"

/area/shuttle/overmap_ship/mule/mess
	name = "Мул: кают-компания"
	icon_state = "mess"

/area/shuttle/overmap_ship/mule/armory
	name = "Мул: оружейная"
	icon_state = "armory"

/area/shuttle/overmap_ship/mule/storage
	name = "Мул: склад"
	icon_state = "storage"

/area/shuttle/overmap_ship/mule/cargo
	name = "Мул: грузовой отсек"
	icon_state = "storage"

/area/shuttle/overmap_ship/mule/barracks
	name = "Мул: спальня"
	icon_state = "barracks"

/area/shuttle/overmap_ship/mule/passage
	name = "Мул: коридор"
	icon_state = "passage"

/area/shuttle/overmap_ship/mule/eva
	name = "Мул: шлюз"
	icon_state = "eva"

/area/shuttle/overmap_ship/mule/medbay
	name = "Мул: медотсек"
	icon_state = "medbay"

/area/shuttle/overmap_ship/mule/holding
	name = "Мул: камера содержания"
	icon_state = "holding"

/area/shuttle/overmap_ship/mule/engineering
	name = "Мул: машинное отделение"
	icon_state = "engineering"

/area/shuttle/overmap_ship/mule/reactor
	name = "Мул: реакторная"
	icon_state = "reactor"

/area/shuttle/overmap_ship/mule/exterior
	name = "Мул: наружная обшивка"
	icon_state = "exterior"
	requires_power = FALSE
	monitored_compartment = FALSE
	vacuum_by_design = TRUE

/// The loader derives hull bounds from the mapped Mule areas around this port.
/obj/docking_port/mobile/overmap_ship/mule
	name = "Мул"
	shuttle_id = "merchant_mule"
	ship_class = OVERMAP_SHIP_MEDIUM
	area_type = /area/shuttle/overmap_ship/mule

/datum/roundstart_away_mission/mule
	name = "Торговое судно «Мул»"
	map_path = "_maps/map_files/overmap_ships/pirate_Mule.dmm"
	commander_job = /datum/job/away_mission/mule/captain
	ship_names = list("Мул")
	crew_jobs = list(
		/datum/job/away_mission/mule/captain,
		/datum/job/away_mission/mule/pilot,
		/datum/job/away_mission/mule/engineer,
		/datum/job/away_mission/mule/gunner,
		/datum/job/away_mission/mule/crew,
	)

/// The Mule is crewed exclusively by the midround pirate recruitment.
/datum/roundstart_away_mission/mule/get_instance_limit()
	return 0

/datum/job/away_mission/mule
	abstract_type = /datum/job/away_mission/mule
	policy_index = ROLE_SPACE_PIRATE
	supervisors = "капитаном судна"
	outfit = /datum/outfit/job/mule

/datum/outfit/job/mule
	name = "Mule crew"
	uniform = /obj/item/clothing/under/costume/pirate
	shoes = /obj/item/clothing/shoes/pirate/armored
	head = /obj/item/clothing/head/costume/pirate/bandana/armored
	id = /obj/item/card/id/advanced/chameleon
	id_trim = /datum/id_trim/chameleon/mule
	ear_right = /obj/item/radio/headset/mule
	back = /obj/item/storage/backpack

/datum/job/away_mission/mule/captain
	outfit = /datum/outfit/job/mule/captain
	title = "Капитан «Мула»"
	description = "Командует судном и выбирает курс."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_captain
	name = "Мул: капитан"
	job_type = /datum/job/away_mission/mule/captain

/datum/job/away_mission/mule/engineer
	outfit = /datum/outfit/job/mule/engineer
	title = "Бортинженер «Мула»"
	description = "Обслуживает энергосеть, двигатели и атмосферу."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_engineer
	name = "Мул: бортинженер"
	job_type = /datum/job/away_mission/mule/engineer

/datum/job/away_mission/mule/gunner
	outfit = /datum/outfit/job/mule/gunner
	title = "Оператор вооружения «Мула»"
	description = "Управляет корабельным вооружением."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_gunner
	name = "Мул: оператор вооружения"
	job_type = /datum/job/away_mission/mule/gunner

/datum/job/away_mission/mule/crew
	outfit = /datum/outfit/job/mule/crew
	title = "Член экипажа «Мула»"
	description = "Выполняет поручения капитана и участвует в абордаже."
	spawn_positions = 4
	total_positions = 4

/obj/effect/landmark/away_mission/mule_crew
	name = "Мул: член экипажа"
	job_type = /datum/job/away_mission/mule/crew

/// Neutral identity stored on the Mule's replaceable transponder board.
/obj/item/circuitboard/computer/overmap_transponder/mule
	callsign = "Мул"
	registration_faction = "Независимые торговцы"
	build_path = /obj/machinery/computer/overmap_transponder/mule

/obj/machinery/computer/overmap_transponder/mule
	circuit = /obj/item/circuitboard/computer/overmap_transponder/mule

/datum/job/away_mission/mule/pilot
	title = "Пилот «Мула»"
	description = "Пилотирует судно и выполняет стыковку."
	outfit = /datum/outfit/job/mule/pilot
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_pilot
	name = "Мул: пилот"
	job_type = /datum/job/away_mission/mule/pilot

/datum/outfit/job/mule/captain
	id_trim = /datum/id_trim/chameleon/mule/captain
	name = "Mule captain"
	uniform = /obj/item/clothing/under/costume/pirate
	head = /obj/item/clothing/head/costume/pirate/armored
	gloves = /obj/item/clothing/gloves/combat
	suit = /obj/item/clothing/suit/costume/pirate/captain/armored
	back = /obj/item/mod/control/pre_equipped/traitor
	box = null
	glasses = /obj/item/clothing/glasses/sunglasses

/datum/outfit/job/mule/engineer
	id_trim = /datum/id_trim/chameleon/mule/engineer
	name = "Mule engineer"
	belt = /obj/item/storage/belt/utility/full
	l_pocket = /obj/item/modular_computer/pda/crew
	pda_slot = ITEM_SLOT_LPOCKET
	gloves = /obj/item/clothing/gloves/color/yellow
	glasses = /obj/item/clothing/glasses/welding/up
	skillchips = list(/obj/item/skillchip/job/engineer)

/datum/outfit/job/mule/pilot
	id_trim = /datum/id_trim/chameleon/mule/pilot
	name = "Mule pilot"
	suit = /obj/item/clothing/suit/toggle/jacket/trenchcoat
	glasses = /obj/item/clothing/glasses/sunglasses
	gloves = /obj/item/clothing/gloves/fingerless

/datum/outfit/job/mule/gunner
	id_trim = /datum/id_trim/chameleon/mule/gunner
	name = "Mule gunner"
	suit = /obj/item/clothing/suit/armor/vest
	gloves = /obj/item/clothing/gloves/fingerless

/datum/outfit/job/mule/crew
	id_trim = /datum/id_trim/chameleon/mule/crew
	name = "Mule boarding crew"
	suit = /obj/item/clothing/suit/armor/vest
	gloves = /obj/item/clothing/gloves/fingerless

/// Crew communications use the same tunable frequency as the ship's intercoms.
/obj/item/radio/headset/mule
	name = "гарнитура экипажа «Мула»"
	freerange = TRUE

/obj/item/radio/headset/mule/Initialize(mapload)
	. = ..()
	set_frequency(1231)

/obj/item/radio/intercom/mule
	name = "интерком «Мула»"
	freerange = TRUE

/obj/item/radio/intercom/mule/Initialize(mapload)
	. = ..()
	set_frequency(1231)

/// Agent IDs keep their normal copying and disguise tools with a civilian cover.
/datum/id_trim/chameleon/mule
	assignment = "Член экипажа «Мула»"

/datum/id_trim/chameleon/mule/captain
	assignment = "Капитан «Мула»"

/datum/id_trim/chameleon/mule/engineer
	assignment = "Бортинженер «Мула»"

/datum/id_trim/chameleon/mule/pilot
	assignment = "Пилот «Мула»"

/datum/id_trim/chameleon/mule/gunner
	assignment = "Оператор вооружения «Мула»"

/datum/id_trim/chameleon/mule/crew
	assignment = "Член экипажа «Мула»"
