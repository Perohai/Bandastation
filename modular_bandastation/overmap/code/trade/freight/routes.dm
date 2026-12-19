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

/// Resolve a unique core. Cached display lookups expire; critical actions bypass the cache.
/proc/overmap_freight_core_at_level(level, fresh = FALSE)
	if(!level)
		return null
	var/static/list/cache = list()
	var/cache_key = "[level]"
	var/list/entry = cache[cache_key]
	if(!fresh && entry && world.time < entry["until"])
		var/datum/weakref/cached_ref = entry["machine"]
		if(!cached_ref)
			return null
		var/obj/machinery/trade_hub_core/cached = cached_ref.resolve()
		if(cached && cached.z == level)
			return cached
	// Absent and ambiguous lookups expire too. A deleted or moved machine is rescanned.
	entry = list("until" = world.time + FREIGHT_INFRASTRUCTURE_CACHE_TTL)
	cache[cache_key] = entry
	var/obj/machinery/trade_hub_core/found
	for(var/obj/machinery/trade_hub_core/core as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/trade_hub_core))
		if(QDELETED(core) || core.z != level)
			continue
		if(found)
			return null
		found = core
	if(found)
		entry["machine"] = WEAKREF(found)
	return found

/// Resolve the unique terminal connected to the unique core. No core means no valid terminal.
/proc/overmap_freight_terminal_at_level(level, fresh = FALSE, obj/machinery/trade_hub_core/resolved_core = null)
	var/obj/machinery/trade_hub_core/core = resolved_core
	if(!core)
		core = overmap_freight_core_at_level(level, fresh)
	if(QDELETED(core) || core.z != level)
		return null
	var/static/list/cache = list()
	var/cache_key = "[level]"
	var/list/entry = cache[cache_key]
	if(!fresh && entry && world.time < entry["until"])
		var/datum/weakref/cached_ref = entry["machine"]
		if(!cached_ref)
			return null
		var/obj/machinery/computer/trade_hub/cached = cached_ref.resolve()
		if(cached && cached.z == level && cached.get_core() == core)
			return cached
	// Absent and ambiguous lookups expire too. A deleted or moved machine is rescanned.
	entry = list("until" = world.time + FREIGHT_INFRASTRUCTURE_CACHE_TTL)
	cache[cache_key] = entry
	var/obj/machinery/computer/trade_hub/found
	for(var/obj/machinery/computer/trade_hub/terminal as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/trade_hub))
		if(QDELETED(terminal) || terminal.z != level || terminal.get_core() != core)
			continue
		if(found)
			return null
		found = terminal
	if(found)
		entry["machine"] = WEAKREF(found)
	return found

/// Resolve the current core and its unique terminal with one scan per machine type.
/proc/overmap_freight_resolve_infrastructure(level, fresh = FALSE)
	if(!level)
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level, fresh)
	if(QDELETED(core))
		return null
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level, fresh, core)
	if(QDELETED(terminal) || terminal.get_core() != core)
		return null
	return list("core" = core, "terminal" = terminal)

/// The registered ship is the source of truth for current docking and commercial routes.
/datum/overmap/ship/proc/freight_current_outpost(fresh = FALSE)
	var/datum/overmap/navigation/space/navigation = src.navigation
	if(!is_registered() || !navigation || navigation.vessel != port || !overmap_freight_physical_dock(navigation))
		return null
	var/datum/overmap/sector/space/sector = navigation.sector
	var/level = navigation.docked.berth.z
	var/outpost = sector?.trade_outpost_names?["[level]"]
	if(!overmap_freight_is_corporation(outpost))
		return null
	var/list/infrastructure = overmap_freight_resolve_infrastructure(level, fresh)
	var/obj/machinery/trade_hub_core/core = infrastructure?["core"]
	var/obj/machinery/computer/trade_hub/terminal = infrastructure?["terminal"]
	if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
		return null
	return outpost

/// A physical arrival is distinct from the availability of the receiving infrastructure.
/datum/overmap/ship/proc/freight_destination_outage(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || !is_registered() || !navigation || navigation.vessel != port || contract.ship_ref?.resolve() != src || contract.sector_ref?.resolve() != navigation.sector || !overmap_freight_physical_dock(navigation))
		return FALSE
	var/level = navigation.docked.berth.z
	var/datum/overmap/sector/space/sector = navigation.sector
	return sector?.trade_outpost_names?["[level]"] == contract.destination_name && !freight_current_outpost(TRUE)

/// Return valid corporate destinations for this hull, independent of the active UI.
/datum/overmap/ship/proc/freight_available_destinations(fresh = FALSE)
	var/list/destinations = list()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	if(!port?.freight_carrier || !is_registered() || !navigation || navigation.vessel != port)
		return destinations
	for(var/site_id in sector?.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth) || site.failed || !port.permits_docking(site) || (site.berth_reservation && site.berth_reservation.ship != navigation))
			continue
		var/destination_name = sector.trade_outpost_names?["[site.berth.z]"]
		if(!overmap_freight_is_corporation(destination_name))
			continue
		var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(site.berth.z, fresh)
		var/obj/machinery/computer/trade_hub/terminal = core ? overmap_freight_terminal_at_level(site.berth.z, fresh, core) : null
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

/// A navigation transition invalidates every corporation's display routes together.
/datum/overmap/ship/proc/invalidate_freight_route_cache()
	freight_manager_views = null
	freight_route_cache.Cut()
	freight_route_cache_until = 0

/// Cached route display is shared by every client; acceptance always asks for fresh routes.
/datum/overmap/ship/proc/freight_routes(corporation, fresh = FALSE)
	if(!port?.freight_carrier || !is_registered() || !navigation || navigation.vessel != port || !overmap_freight_is_corporation(corporation))
		return list()
	var/datum/overmap/sector/space/sector = navigation.sector
	var/obj/docking_port/stationary/berth = navigation.docked?.berth
	var/transitioning = !!(navigation.relocating || navigation.berth_operation || navigation.ship_docking)
	if(freight_route_sector_ref?.resolve() != sector || freight_route_berth_ref?.resolve() != berth || freight_route_transitioning != transitioning)
		invalidate_freight_route_cache()
		freight_route_sector_ref = sector ? WEAKREF(sector) : null
		freight_route_berth_ref = berth ? WEAKREF(berth) : null
		freight_route_transitioning = transitioning
	// Every source uses the same docking checks. Only the source itself is excluded.
	if(fresh || world.time >= freight_route_cache_until)
		freight_route_cache = freight_available_destinations(fresh)
		freight_route_cache_until = world.time + FREIGHT_ROUTE_CACHE_TTL
	return freight_route_cache - corporation

/// Discover only operational trade hubs in the current sector that pass the native SecurEye communications check.
/// Remote boards are informational; accept_freight_offer still requires a physical source dock.
/datum/overmap/ship/proc/freight_trade_nodes(atom/communications_origin, include_offers = TRUE)
	var/list/nodes = list()
	if(!port?.freight_carrier || !communications_origin || QDELETED(communications_origin))
		return nodes
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	if(!is_registered() || !navigation || navigation.vessel != port || QDELETED(sector))
		return nodes
	var/current_outpost = freight_current_outpost()
	var/current_level = overmap_freight_physical_dock(navigation) ? navigation.docked.berth.z : null
	var/list/seen_levels = list()
	for(var/site_id in sector.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth) || site.failed)
			continue
		var/level = site.berth.z
		var/level_key = "[level]"
		if(seen_levels[level_key])
			continue
		var/corporation = sector.trade_outpost_names?[level_key]
		if(!overmap_freight_is_corporation(corporation))
			continue
		var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
		var/obj/machinery/computer/trade_hub/terminal = core ? overmap_freight_terminal_at_level(level, FALSE, core) : null
		if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
			continue
		if(!overmap_comms_in_range(communications_origin, terminal))
			continue
		seen_levels[level_key] = TRUE
		var/list/routes = freight_routes(corporation)
		var/list/offers = visible_freight_offers(corporation, routes)
		var/list/node_offers = list()
		if(include_offers)
			for(var/list/offer as anything in offers)
				node_offers += list(public_freight_offer(offer))
		var/active_count = 0
		for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
			if(contract.status == FREIGHT_CONTRACT_ACTIVE && (contract.source_name == corporation || contract.destination_name == corporation))
				active_count++
		nodes += list(list(
			"id" = "[REF(sector)]#[level_key]#[corporation]",
			"name" = corporation,
			"level" = level,
			"connected" = TRUE,
			"infrastructure" = "Исправна",
			"current" = current_outpost == corporation && current_level == level,
			"offerCount" = length(offers),
			"routeCount" = length(routes),
			"reputation" = freight_reputation_for(corporation),
			"activeCount" = active_count,
			"routes" = include_offers ? routes.Copy() : list(),
			"offers" = node_offers,
		))
	return nodes
