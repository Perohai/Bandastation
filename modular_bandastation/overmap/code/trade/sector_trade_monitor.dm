/// Delay between requests for a fresh station-sector trade report.
#define SECTOR_TRADE_REPORT_INTERVAL (5 MINUTES)
/// Maximum age of an unchanged private display projection.
#define SECTOR_TRADE_PROJECTION_INTERVAL (3 SECONDS)

/datum/overmap/sector/space
	/// Last collected trade report, shared by the station's consoles.
	var/list/trade_report
	/// World time at which the last report was collected.
	var/trade_report_at
	/// Increment for each newly collected shared snapshot.
	var/trade_report_revision = 0

/// Fixed items in one shipment. For generated assortments the supplier description is the manifest.
/datum/supply_pack/proc/trade_manifest(list/demand, list/matches)
	var/static/list/variable_packs = typecacheof(list(
		/datum/supply_pack/costumes_toys/randomised,
		/datum/supply_pack/costumes_toys/costume,
		/datum/supply_pack/imports/russian,
		/datum/supply_pack/medical/supplies,
		/datum/supply_pack/organic/randomized,
		/datum/supply_pack/service/randomized,
	))
	var/list/manifest = list()
	if(is_type_in_typecache(src, variable_packs))
		return manifest
	var/list/quantities = list()
	var/list/matched_units = list()
	for(var/atom/movable/item_type as anything in contains)
		// Spawners resolve at delivery, and livestock packs can replace or add animals in generate().
		if(ispath(item_type, /obj/effect/spawner) || ispath(item_type, /mob))
			return list()
		var/amount = contains[item_type] || 1
		if(ispath(item_type, /obj/item/stack))
			var/obj/item/stack/stack_type = item_type
			amount *= initial(stack_type.amount)
		var/item_name = format_text(initial(item_type.name))
		var/display_name = declent_ru_initial(item_name, override_backup = item_name)
		quantities[display_name] += amount
		// Match the pad's subtype check before names are translated and merged.
		for(var/request_id, accepted_type in demand)
			if(ispath(item_type, accepted_type))
				matched_units[request_id] += amount
	// A later spawner can invalidate the entire manifest.
	if(length(matched_units))
		matches += matched_units
	for(var/item_name, amount in quantities)
		manifest += list(list(
			"name" = item_name,
			"amount" = amount,
		))
	return manifest

/// Keep only a DMI reference and state in the report, without spawning the goods.
/proc/trade_report_preview(atom/movable/product_type)
	if(!product_type || !icon_exists(initial(product_type.icon), initial(product_type.icon_state)))
		return null
	return list("icon" = initial(product_type.icon), "icon_state" = initial(product_type.icon_state))

/** Snapshot demand, stock and base prices before applying any individual trading terms. */
/datum/overmap/sector/space/proc/refresh_trade_report()
	if(!isnull(trade_report_at) && world.time < trade_report_at + SECTOR_TRADE_REPORT_INTERVAL)
		return FALSE

	var/static/list/reward_types = list(
		"bounty_cube" = /obj/item/bounty_cube,
		"decrypted_cache" = /obj/structure/closet/crate/secure/bitrunning/decrypted,
	)
	var/list/hubs = list()
	var/list/manifests = list()
	var/list/demand = list()
	for(var/obj/machinery/trade_hub_core/core as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/trade_hub_core))
		if(QDELETED(core))
			continue
		var/turf/location = get_turf(core)
		var/outpost_name = trade_outpost_names?["[location?.z]"]
		if(!outpost_name)
			continue

		var/list/offers = list()
		if(core.ensure_catalog())
			for(var/pack_id in core.stock)
				var/datum/supply_pack/pack = SSshuttle.trade_hub_supply_packs[pack_id]
				if(pack)
					manifests[pack_id] ||= list()
					offers[pack_id] = list(
						"stock" = core.stock[pack_id], "price" = pack.get_cost(),
						"manifest" = manifests[pack_id],
					)

		var/list/requests = list()
		for(var/request_type in core.requests)
			var/datum/trade_hub_request/request = core.requests[request_type]
			if(request.high_demand)
				demand["[request_type]"] = request.item_type
			var/status = "open"
			if(request.renew_at || (!isnull(request.remaining) && request.remaining <= 0))
				status = "renewing"
			else if(request.ready_at)
				status = "restocking"
			requests += list(list(
				"id" = "[request_type]",
				"name" = request.name,
				"preview" = trade_report_preview(request.item_type),
				"status" = status,
				"quantity" = isnull(request.remaining) ? null : min(request.remaining, request.batch_size - request.delivered),
				"unit_reward" = request.unit_reward,
				"high_demand" = request.high_demand,
			))
		var/list/reward_market = core.reward_market_data(reputation = 50)
		for(var/list/quote as anything in reward_market["quotes"])
			requests += list(list(
				"id" = quote["id"],
				"name" = quote["name"],
				"preview" = trade_report_preview(reward_types[quote["id"]]),
				"status" = "open",
				"quantity" = null,
				"rate_percent" = quote["rate"],
				"rate_seconds_left" = reward_market["seconds_left"],
			))
		hubs += list(list(
			"core" = WEAKREF(core),
			"name" = outpost_name,
			"input_problem" = trade_hub_machine_reason(core, "Ядро узла") || core.get_input_reason(),
			"output_problem" = trade_hub_machine_reason(core, "Ядро узла") || core.get_output_reason(),
			"offers" = offers,
			"requests" = requests,
		))
	// All buyers are known now. Resolve each pack once, even if several hubs sell it.
	for(var/pack_id in manifests)
		var/list/manifest = manifests[pack_id]
		var/datum/supply_pack/pack = SSshuttle.trade_hub_supply_packs[pack_id]
		var/list/matches = list()
		manifest["contents"] = pack.trade_manifest(demand, matches)
		var/preview_type = length(manifest["contents"]) ? pack.contains[1] : (pack.storage_override || pack.crate_type)
		manifest["preview"] = trade_report_preview(preview_type)
		manifest["matches"] = matches
	trade_report = hubs
	trade_report_at = world.time
	trade_report_revision++
	return TRUE

/// Collect live display eligibility before building rich rows. Never use this context for a purchase.
/// The key stores values only, not references to another viewer's private report.
/datum/overmap/sector/space/proc/trade_report_projection_context(mob/user)
	var/list/key = list(REF(src), trade_report_revision, trade_report_at, isnull(trade_report), user ? REF(user) : null, user?.mind ? REF(user.mind) : null, user?.mind?.assigned_role?.type)
	var/list/rows = list()
	var/list/context = list("key" = key, "rows" = rows)
	if(!length(trade_report))
		return context
	var/list/department_hubs = list()
	for(var/obj/machinery/computer/trade_hub/terminal as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/trade_hub))
		if(!trade_outpost_names["[terminal.z]"] || trade_hub_cargo_payment_reason(user, terminal))
			continue
		var/obj/machinery/trade_hub_core/core = terminal.get_core()
		if(core)
			department_hubs[core] = TRUE

	var/list/personal_access = trade_hub_cash_access(user)
	// Null access and an empty access list have different meanings to can_trade_pack().
	key += list(isnull(personal_access), length(personal_access))
	for(var/access_value in personal_access)
		key += list(access_value)
	for(var/list/snapshot as anything in trade_report)
		var/datum/weakref/core_ref = snapshot["core"]
		var/obj/machinery/trade_hub_core/core = core_ref.resolve()
		if(!core)
			continue
		var/reputation = core.get_reputation(user)
		var/list/access = department_hubs[core] ? null : personal_access
		var/list/visible_packs = list()
		var/list/stock = snapshot["offers"]
		for(var/pack_id in stock)
			var/datum/supply_pack/pack = SSshuttle.trade_hub_supply_packs[pack_id]
			if((pack_id in core.stock) && core.can_trade_pack(pack, access, reputation))
				visible_packs += pack_id
		// Check the actual eligible set, not just the ID: live pack unlock flags can change.
		key += list(REF(core), reputation, !!department_hubs[core], length(visible_packs))
		key += visible_packs
		rows += list(list("snapshot" = snapshot, "core" = core, "reputation" = reputation, "visible_packs" = visible_packs))
	return context

/** Apply current operator credentials to a private copy of the last sector snapshot. */
/datum/overmap/sector/space/proc/trade_report_for(mob/user, list/context)
	if(isnull(trade_report))
		return null
	if(!context)
		context = trade_report_projection_context(user)
	var/list/hubs = list()
	for(var/list/row as anything in context["rows"])
		var/list/snapshot = row["snapshot"]
		var/obj/machinery/trade_hub_core/core = row["core"]
		var/reputation = row["reputation"]
		var/list/offers = list()
		var/list/stock = snapshot["offers"]
		for(var/pack_id in row["visible_packs"])
			var/datum/supply_pack/pack = SSshuttle.trade_hub_supply_packs[pack_id]
			var/list/offer = stock[pack_id]
			var/list/manifest = offer["manifest"]
			offers += list(list(
				"id" = "[pack_id]", "name" = pack.name, "group" = core.groups[pack_id],
				"stock" = offer["stock"], "price" = core.purchase_price(offer["price"], reputation),
				"preview" = manifest["preview"],
				"description" = pack.desc, "contents" = manifest["contents"],
				"matches" = manifest["matches"],
			))
		var/list/requests = list()
		for(var/list/request as anything in snapshot["requests"])
			var/list/quote = request.Copy()
			var/price_key = isnull(quote["rate_percent"]) ? "unit_reward" : "rate_percent"
			quote[price_key] = core.sale_price(request[price_key], reputation)
			requests += list(quote)
		hubs += list(list(
			"id" = REF(core), "name" = snapshot["name"], "specialization" = core.specialization, "reputation" = reputation,
			"input_problem" = snapshot["input_problem"], "output_problem" = snapshot["output_problem"],
			"offers" = offers, "requests" = requests,
		))
	return hubs

/datum/tgui
	/// Last eligibility key sent to this window only. No cached authorization or shared private rows.
	var/list/sector_trade_projection_key
	var/sector_trade_projection_until = 0

/datum/tgui/proc/reset_sector_trade_projection()
	sector_trade_projection_key = null
	sector_trade_projection_until = 0

/datum/tgui/proc/sector_trade_projection_matches(list/key)
	if(!sector_trade_projection_key || length(sector_trade_projection_key) != length(key))
		return FALSE
	for(var/index in 1 to length(key))
		if(sector_trade_projection_key[index] != key[index])
			return FALSE
	return TRUE

/// Normal ticks still check live access, reputation and the eligible offer set.
/// Only rich report rows have a slower fallback; countdown metadata remains independent.
/datum/overmap/sector/space/proc/trade_report_view_data(mob/user, datum/tgui/ui, can_refresh)
	var/list/data = list(
		"denied" = FALSE,
		"sector" = name,
		"can_refresh" = can_refresh,
		"age_seconds" = isnull(trade_report_at) ? null : floor((world.time - trade_report_at) / (1 SECONDS)),
		"refresh_seconds" = isnull(trade_report_at) ? 0 : max(0, ceil((trade_report_at + SECTOR_TRADE_REPORT_INTERVAL - world.time) / (1 SECONDS))),
	)
	var/list/context = trade_report_projection_context(user)
	var/list/key = context["key"]
	key += list(can_refresh)
	// Initial payload is sent before SStgui.on_open registers the window.
	if(!ui || !ui.initialized || world.time >= ui.sector_trade_projection_until || !ui.sector_trade_projection_matches(key))
		data["hubs"] = trade_report_for(user, context)
		if(ui && ui.initialized)
			ui.sector_trade_projection_key = key
			ui.sector_trade_projection_until = world.time + SECTOR_TRADE_PROJECTION_INTERVAL
	// When unchanged, omit hubs: the TGUI backend preserves the last array on a partial update.
	return data

/// Explicitly replace the previous projection; TGUI updates shallow-merge their data.
/proc/empty_sector_trade_report(datum/tgui/ui, denied = FALSE)
	ui?.reset_sector_trade_projection()
	return list("denied" = denied, "sector" = null, "hubs" = null, "can_refresh" = FALSE, "age_seconds" = null, "refresh_seconds" = 0)

/** Board used to repair or rebuild the station's trade monitor. */
/obj/item/circuitboard/computer/sector_trade_monitor
	name = "консоль торговых заявок"
	build_path = /obj/machinery/computer/sector_trade_monitor

/** Read-only access to the trade report of the sector containing the mapped station. */
/obj/machinery/computer/sector_trade_monitor
	name = "консоль торговых заявок"
	desc = "Показывает закупочные и отпускные цены, спрос и остатки товаров на узлах сектора станции."
	icon_state = MAP_SWITCH("computer", "/obj/machinery/computer/cargo")
	icon_screen = "supply"
	circuit = /obj/item/circuitboard/computer/sector_trade_monitor
	req_one_access = list(ACCESS_CARGO, ACCESS_COMMAND)

/** Match the configured station site to its actual native station berth. */
/obj/machinery/computer/sector_trade_monitor/proc/resolve_station_sector()
	var/station_id = SSmapping.current_map.overmap?["station_id"]
	if(!station_id)
		return null
	for(var/datum/overmap/sector/space/sector as anything in SSovermap.get_sectors())
		if(!sector.ready)
			continue
		var/datum/overmap/site/space/site = sector.sites[station_id]
		if(!QDELETED(site?.berth) && is_station_level(site.berth.z))
			return sector
	return null

/** Check the installation requirements for displaying the sector report. */
/obj/machinery/computer/sector_trade_monitor/proc/is_available()
	return anchored && is_operational && !panel_open && is_station_level(z) \
		&& !istype(get_area(src), /area/shuttle)

/obj/machinery/computer/sector_trade_monitor/can_interact(mob/user)
	return is_available() && ..()

/obj/machinery/computer/sector_trade_monitor/ui_interact(mob/user, datum/tgui/ui)
	. = ..()
	open_overmap_console(user, ui, "SectorTradeMonitor")

/obj/machinery/computer/sector_trade_monitor/ui_status(mob/user, datum/ui_state/state)
	var/can_view = (isobserver(user) && !isAdminGhostAI(user)) ? is_available() : can_interact(user)
	if(!can_view)
		return UI_CLOSE
	return overmap_console_status(user, ..())

/obj/machinery/computer/sector_trade_monitor/ui_data(mob/user)
	var/datum/tgui/ui = SStgui.get_open_ui(user, src)
	var/status = ui_status(user, ui_state(user))
	if(status < UI_UPDATE)
		return empty_sector_trade_report(ui, TRUE)
	var/datum/overmap/sector/space/sector = resolve_station_sector()
	if(!sector)
		return empty_sector_trade_report(ui)
	return sector.trade_report_view_data(user, ui, status == UI_INTERACTIVE && allowed(user))

/obj/machinery/computer/sector_trade_monitor/ui_static_data(mob/user)
	// A full TGUI refresh can rebuild the frontend store. Force a complete next data update.
	var/datum/tgui/ui = SStgui.get_open_ui(user, src)
	ui?.reset_sector_trade_projection()
	return ..()

/obj/machinery/computer/sector_trade_monitor/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(..())
		return TRUE
	if(action != "refresh" || ui_status(ui.user, state) != UI_INTERACTIVE || !allowed(ui.user))
		return FALSE
	var/datum/overmap/sector/space/sector = resolve_station_sector()
	return sector?.refresh_trade_report()

/// Shipboard PDA version of the trade report, issued only to the Hermes trade crew.
/datum/computer_file/program/trader_trade_monitor
	filename = "trader_monitor"
	filedesc = "Торговая сводка"
	extended_desc = "Спрос, закупочные и отпускные цены торговых узлов текущего сектора."
	program_flags = NONE
	can_run_on_flags = PROGRAM_PDA
	size = 1
	tgui_id = "NtosSectorTradeMonitor"
	program_icon = "chart-line"

/// Only a registered Hermes crew member may use this shipboard app.
/datum/computer_file/program/trader_trade_monitor/proc/hermes_ship(mob/user)
	if(!isliving(user) || QDELETED(user) || QDELETED(user.mind) || user.mind.current != user || user.stat == DEAD)
		return null
	var/obj/docking_port/mobile/overmap_ship/hull = user.mind.away_mission_ship?.resolve()
	if(!istype(hull, /obj/docking_port/mobile/overmap_ship/hermes) || !overmap_freight_crew_member(user.mind, hull))
		return null
	var/datum/overmap/ship/ship = hull.overmap_ship
	if(QDELETED(ship) || !ship.is_registered() || ship.navigation?.vessel != hull)
		return null
	return ship

/datum/computer_file/program/trader_trade_monitor/proc/active_trade_sector(mob/user)
	if(QDELETED(computer) || !computer.enabled || computer.active_program != src || !isliving(user) || !user.contains(computer))
		return null
	var/datum/overmap/ship/ship = hermes_ship(user)
	var/datum/overmap/sector/space/sector = ship?.navigation?.sector
	return istype(sector) ? sector : null

/datum/computer_file/program/trader_trade_monitor/can_run(mob/user, loud = FALSE, access_to_check, downloading = FALSE, list/access)
	if(downloading || !hermes_ship(user))
		if(loud && user)
			to_chat(user, span_warning("Торговая сводка доступна только экипажу торгового судна класса «Гермес»."))
		return FALSE
	return ..()

/datum/computer_file/program/trader_trade_monitor/ui_interact(mob/user, datum/tgui/ui)
	// Reused PDA windows may have displayed another app since the last projection.
	ui?.reset_sector_trade_projection()

/datum/computer_file/program/trader_trade_monitor/ui_static_data(mob/user)
	var/datum/tgui/ui = SStgui.get_open_ui(user, computer)
	ui?.reset_sector_trade_projection()
	return ..()

/datum/computer_file/program/trader_trade_monitor/ui_data(mob/user)
	var/datum/tgui/ui = SStgui.get_open_ui(user, computer)
	var/datum/overmap/sector/space/sector = active_trade_sector(user)
	if(!sector)
		return empty_sector_trade_report(ui, TRUE)
	return sector.trade_report_view_data(user, ui, TRUE)

/datum/computer_file/program/trader_trade_monitor/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	if(action != "refresh")
		return FALSE
	var/datum/overmap/sector/space/sector = active_trade_sector(ui?.user)
	if(!sector)
		return FALSE
	sector.refresh_trade_report()
	return TRUE

#undef SECTOR_TRADE_PROJECTION_INTERVAL
#undef SECTOR_TRADE_REPORT_INTERVAL
