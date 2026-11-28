/// Broadcast reception is added automatically on the maps that can host this studio.
/proc/radio_station_map_exists()
	var/static/has_map = fexists(RADIO_STATION_MAP)
	return has_map

/// Load a mapper-provided station before the home sector registers physical berths.
/datum/stationtrauma_overmap_sector/space/home/proc/load_radio_station()
	if(!SSmapping.current_map?.space_overmap || !radio_station_map_exists())
		return null
	var/datum/map_template/stationtrauma_space/template = new(RADIO_STATION_MAP, "Радиостанция")
	var/datum/space_level/level = template.load_new_z()
	qdel(template)
	if(!level)
		log_mapping("Could not load radio station template [RADIO_STATION_MAP]")
		return null
	for(var/obj/machinery/computer/stationtrauma_dock_controller/controller as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/stationtrauma_dock_controller))
		if(controller.z == level.z_value && controller.site_id && !istype(controller, /obj/machinery/computer/stationtrauma_dock_controller/station))
			return level
	log_mapping("Radio station template [RADIO_STATION_MAP] has no mapped dock controller")
	return null

/// Powered and atmospherically simulated rooms on the radio station.
/area/awaymission/radio_station
	name = "Радиостанция"
	requires_power = TRUE
	area_flags = UNIQUE_AREA

/area/awaymission/radio_station/studio
	name = "Радиостанция — студия"

/area/awaymission/radio_station/engineering
	name = "Радиостанция — инженерный отсек"

/area/awaymission/radio_station/quarters
	name = "Радиостанция — жилой отсек"

/area/awaymission/radio_station/dock
	name = "Радиостанция — стыковочный шлюз"

/area/awaymission/radio_station/control
	name = "Радиостанция — аппаратная"

/area/awaymission/radio_station/archive
	name = "Радиостанция — фонотека"

/area/awaymission/radio_station/guest
	name = "Радиостанция — гостевая"

/area/awaymission/radio_station/washroom
	name = "Радиостанция — санузел"

/area/awaymission/radio_station/telecomms
	name = "Радиостанция — узел связи"

/area/awaymission/radio_station/antenna
	name = "Радиостанция — антенна"
	default_gravity = ZERO_GRAVITY
