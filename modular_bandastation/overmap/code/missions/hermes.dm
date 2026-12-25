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

/// Default callsign before the mission assigns a round name.
/obj/item/circuitboard/computer/overmap_transponder/hermes
	callsign = "Гермес"
	registration_faction = "Независимые торговцы"
	build_path = /obj/machinery/computer/overmap_transponder/hermes

/obj/machinery/computer/overmap_transponder/hermes
	circuit = /obj/item/circuitboard/computer/overmap_transponder/hermes
