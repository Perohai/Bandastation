/// Powered transmitter for the public entertainment frequency.
/obj/machinery/radio_station_antenna
	name = "broadcast antenna"
	desc = "Подпространственная антенна публичного эфира. Передаёт сигнал на узлы связи в пределах системы."
	icon = 'icons/obj/machines/telecomms.dmi'
	icon_state = "broadcaster"
	density = TRUE
	use_power = IDLE_POWER_USE
	idle_power_usage = BASE_MACHINE_IDLE_CONSUMPTION
	circuit = /obj/item/circuitboard/machine/radio_station_antenna

/obj/machinery/radio_station_antenna/screwdriver_act(mob/living/user, obj/item/tool)
	return default_deconstruction_screwdriver(user, tool)

/obj/machinery/radio_station_antenna/crowbar_act(mob/living/user, obj/item/tool)
	return default_deconstruction_crowbar(user, tool)

/// A disabled, open or jammed antenna cannot put packets into the network.
/obj/machinery/radio_station_antenna/proc/can_transmit()
	return is_operational && !panel_open && isturf(loc) && !is_within_radio_jammer_range(src, FREQ_ENTERTAINMENT)

/**
 * Ship nodes cover their connected levels. A hub and broadcaster supply station coverage
 * either directly on a station deck or through their local relay.
 */
/obj/machinery/radio_station_antenna/proc/downlink_levels(datum/signal/signal, intersector = FALSE)
	intersector = intersector && istype(src, /obj/machinery/radio_station_antenna/long_range) && can_transmit()
	var/list/local_levels = SSmapping.get_connected_levels(get_turf(src))
	var/list/levels = local_levels.Copy()
	var/has_station_downlink = FALSE
	for(var/obj/machinery/telecomms/node as anything in GLOB.telecomm_machines)
		if(!node.on || !node.is_operational || !node.is_freq_listening(signal) || is_within_radio_jammer_range(node, FREQ_ENTERTAINMENT))
			continue
		var/ship_node = istype(node, /obj/machinery/telecomms/allinone/ship)
		if(!stationtrauma_comms_in_range(src, node) && !(intersector && ship_node && istype(stationtrauma_comms_sector(node), /datum/stationtrauma_overmap_sector/space)))
			continue
		if(ship_node)
			if(!is_station_level(node.z))
				levels |= SSmapping.get_connected_levels(get_turf(node))
			continue
		if(istype(node, /obj/machinery/telecomms/broadcaster))
			if(is_station_level(node.z) && find_broadcast_hub(node, signal))
				has_station_downlink = TRUE
			continue
		var/obj/machinery/telecomms/relay/relay = node
		if(!istype(relay) || !relay.can_send(signal))
			continue
		if(!find_broadcast_hub(relay, signal))
			continue
		if(is_station_level(relay.z))
			has_station_downlink = TRUE
		else
			levels |= SSmapping.get_connected_levels(get_turf(relay))
	if(has_station_downlink)
		for(var/station_z in SSmapping.levels_by_trait(ZTRAIT_STATION))
			levels |= SSmapping.get_connected_levels(station_z)
	return levels

/// Accept a direct station broadcaster or a relay linked to a working broadcaster via its hub.
/obj/machinery/radio_station_antenna/proc/find_broadcast_hub(obj/machinery/telecomms/node, datum/signal/signal)
	for(var/obj/machinery/telecomms/hub/hub as anything in node.links_by_telecomms_type?[/obj/machinery/telecomms/hub])
		if(!hub.on || !hub.is_operational || !hub.is_freq_listening(signal))
			continue
		if(istype(node, /obj/machinery/telecomms/broadcaster))
			return hub
		for(var/obj/machinery/telecomms/broadcaster/broadcaster as anything in hub.links_by_telecomms_type?[/obj/machinery/telecomms/broadcaster])
			if(broadcaster.on && broadcaster.is_operational && broadcaster.is_freq_listening(signal) && !is_within_radio_jammer_range(broadcaster, FREQ_ENTERTAINMENT))
				return hub
	return null

/obj/item/circuitboard/machine/radio_station_antenna
	name = "Broadcast Antenna"
	build_path = /obj/machinery/radio_station_antenna
	req_components = list(/datum/stock_part/capacitor = 2, /datum/stock_part/scanning_module = 1)

/// Upgraded antenna capable of opening a public downlink to ships outside the local sector.
/obj/machinery/radio_station_antenna/long_range
	name = "long-range broadcast antenna"
	desc = "Антенна вещания на корабли овермапы. Межсекторный режим включается на пульте студии."
	idle_power_usage = BASE_MACHINE_IDLE_CONSUMPTION * 2
	circuit = /obj/item/circuitboard/machine/radio_station_antenna/long_range

/obj/item/circuitboard/machine/radio_station_antenna/long_range
	name = "Long-Range Broadcast Antenna"
	build_path = /obj/machinery/radio_station_antenna/long_range
	req_components = list(/datum/stock_part/capacitor = 3, /datum/stock_part/scanning_module = 2)
