/// Native berth and overmap reservation must agree; a chart marker alone is insufficient.
/proc/overmap_freight_physical_dock(datum/overmap/navigation/space/navigation)
	if(QDELETED(navigation) || navigation.relocating || navigation.berth_operation || navigation.ship_docking || QDELETED(navigation.docked?.berth))
		return FALSE
	var/obj/docking_port/mobile/overmap_ship/hull = navigation.vessel
	if(QDELETED(hull) || navigation.docked.berth_reservation?.ship != navigation)
		return FALSE
	var/obj/docking_port/stationary/physical_berth = hull.get_docked()
	if(istype(navigation.docked.berth, /obj/docking_port/stationary/overmap_berth/standard))
		var/obj/docking_port/stationary/overmap_berth/standard/slot = navigation.docked.berth
		return !QDELETED(slot.active_berth) && physical_berth == slot.active_berth && physical_berth.get_docked() == hull
	return physical_berth == navigation.docked.berth && physical_berth?.get_docked() == hull

/// Resolve the unique trade-hub core on a level without scanning machines on every UI refresh.
/proc/overmap_freight_core_at_level(level)
	var/static/list/core_refs = list()
	var/static/list/core_scan_retry = list()
	var/cache_key = "[level]"
	var/datum/weakref/cached_ref = core_refs[cache_key]
	var/obj/machinery/trade_hub_core/cached_core = cached_ref?.resolve()
	if(cached_core && cached_core.z == level)
		return cached_core
	core_refs -= cache_key
	if(world.time < core_scan_retry[cache_key])
		return null
	var/obj/machinery/trade_hub_core/found
	for(var/obj/machinery/trade_hub_core/core as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/trade_hub_core))
		if(core.z != level)
			continue
		if(found)
			core_scan_retry[cache_key] = world.time + (2 SECONDS)
			return null
		found = core
	if(found)
		core_refs[cache_key] = WEAKREF(found)
		core_scan_retry -= cache_key
	else
		core_scan_retry[cache_key] = world.time + (2 SECONDS)
	return found

/// Resolve the unique operational trade terminal connected to the core on a level.
/proc/overmap_freight_terminal_at_level(level)
	var/static/list/terminal_refs = list()
	var/static/list/terminal_scan_retry = list()
	var/cache_key = "[level]"
	var/datum/weakref/cached_ref = terminal_refs[cache_key]
	var/obj/machinery/computer/trade_hub/cached_terminal = cached_ref?.resolve()
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(cached_terminal && cached_terminal.z == level && cached_terminal.get_core() == core)
		return cached_terminal
	terminal_refs -= cache_key
	if(world.time < terminal_scan_retry[cache_key])
		return null
	var/obj/machinery/computer/trade_hub/found
	for(var/obj/machinery/computer/trade_hub/terminal as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/trade_hub))
		if(terminal.z != level || terminal.get_core() != core)
			continue
		if(found)
			terminal_scan_retry[cache_key] = world.time + (2 SECONDS)
			return null
		found = terminal
	if(found)
		terminal_refs[cache_key] = WEAKREF(found)
		terminal_scan_retry -= cache_key
	else
		terminal_scan_retry[cache_key] = world.time + (2 SECONDS)
	return found

/// The registered ship is the source of truth for current docking and commercial routes.
/datum/overmap/ship/proc/freight_current_outpost()
	var/datum/overmap/navigation/space/navigation = src.navigation
	if(!is_registered() || !navigation || navigation.vessel != port || !overmap_freight_physical_dock(navigation))
		return null
	var/datum/overmap/sector/space/sector = navigation.sector
	var/level = navigation.docked.berth.z
	var/outpost = sector?.trade_outpost_names?["[level]"]
	if(!overmap_freight_is_corporation(outpost))
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level)
	if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
		return null
	return outpost

/// Return valid corporate destinations for this hull, independent of the active UI.
/datum/overmap/ship/proc/freight_available_destinations(source_name)
	var/list/destinations = list()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	if(!is_registered() || !navigation || navigation.vessel != port || !overmap_freight_is_corporation(source_name))
		return destinations
	for(var/site_id in sector?.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth) || site.failed || !port.permits_docking(site) || (site.berth_reservation && site.berth_reservation.ship != navigation))
			continue
		var/destination_name = sector.trade_outpost_names?["[site.berth.z]"]
		if(!overmap_freight_is_corporation(destination_name) || destination_name == source_name)
			continue
		var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(site.berth.z)
		var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(site.berth.z)
		if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
			continue
		if(istype(site.berth, /obj/docking_port/stationary/overmap_berth/standard))
			var/obj/docking_port/stationary/overmap_berth/standard/slot = site.berth
			if(slot.active_berth || !slot.accepts(port))
				continue
		else if(site.berth.get_docked())
			continue
		destinations |= destination_name
	return destinations

/// Cached route display is shared by every client; acceptance always asks for fresh routes.
/datum/overmap/ship/proc/freight_routes(corporation, fresh = FALSE)
	if(!is_registered() || !navigation || navigation.vessel != port || !overmap_freight_is_corporation(corporation))
		return list()
	if(!fresh && world.time < freight_route_cache_until[corporation])
		return freight_route_cache[corporation]
	var/list/routes = freight_available_destinations(corporation)
	freight_route_cache[corporation] = routes
	freight_route_cache_until[corporation] = world.time + (2 SECONDS)
	return routes

/// Lazily create an account that is deliberately excluded from the station's personal-account registry.
/datum/overmap/ship/proc/get_freight_account()
	if(QDELETED(src) || QDELETED(port))
		return null
	if(!freight_account || QDELETED(freight_account))
		var/ship_name = port.name || "Неизвестный корабль"
		freight_account = new /datum/bank_account/remote("Счёт корабля «[ship_name]»", null, 1, FALSE)
		freight_account.pay_token = null
	return freight_account

/// Credit one completed contract exactly once and append the ship-specific finance ledger.
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_COMPLETED || contract.ship_ref?.resolve() != src || !IS_FINITE(contract.reward) || contract.reward <= 0)
		return FALSE
	var/operation_id = REF(contract)
	if(freight_paid_contracts[operation_id])
		return FALSE
	var/datum/bank_account/remote/account = get_freight_account()
	if(!account || !account.adjust_money(contract.reward, "Транспортный контракт: [contract.payload_name]", "freight_delivery", null, contract.source_name, contract.destination_name, operation_id))
		return FALSE
	freight_paid_contracts[operation_id] = TRUE
	if(length(freight_finance_history) >= 100)
		freight_finance_history.Cut(1, 2)
	freight_finance_history += list(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "income",
		"contract" = contract.payload_name,
		"source" = contract.source_name,
		"destination" = contract.destination_name,
		"amount" = contract.reward,
		"balance" = account.account_balance,
		"id" = operation_id,
	))
	return TRUE

/// Read model for the future PDA finance page; callers receive copies of ledger entries.
/datum/overmap/ship/proc/freight_finance_data()
	var/datum/bank_account/remote/account = get_freight_account()
	var/list/history = list()
	for(var/list/entry as anything in freight_finance_history)
		history += list(entry.Copy())
	return list(
		"balance" = account?.account_balance || 0,
		"history" = history,
	)
