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
		var/ship_name = port.name ? port.name : "Неизвестный корабль"
		freight_account = new /datum/bank_account/remote("Счёт корабля «[ship_name]»", null, 1, FALSE)
		freight_account.pay_token = null
	return freight_account

/// Credit one completed contract exactly once and append the ship-specific finance ledger.
/datum/overmap/ship/proc/pay_freight_contract(datum/overmap_freight_contract/contract)
	if(QDELETED(contract) || contract.status != "active" || !contract.settling || contract.ship_ref?.resolve() != src || !IS_FINITE(contract.reward) || contract.reward <= 0)
		return FALSE
	var/operation_id = contract.operation_id
	if(contract.reward_paid || !operation_id)
		return FALSE
	var/datum/bank_account/remote/account = get_freight_account()
	if(!account || !account.adjust_money(contract.reward, "Транспортный контракт: [contract.payload_name]", "freight_delivery", null, contract.source_name, contract.destination_name, operation_id))
		return FALSE
	contract.reward_paid = TRUE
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

/// Read model for the PDA finance page; callers receive copies of ledger entries.
/datum/overmap/ship/proc/freight_finance_data(datum/mind/viewer)
	if(!freight_has_permission(viewer, "FINANCE_VIEW"))
		return null
	var/datum/bank_account/remote/account = get_freight_account()
	var/list/history = list()
	for(var/list/entry as anything in freight_finance_history)
		history += list(entry.Copy())
	return list(
		"balance" = account ? account.account_balance : 0,
		"history" = history,
	)


/// Cached camera sight is shared by both interfaces; fresh validation always asks the camera again.
/proc/overmap_freight_camera_view(obj/machinery/camera/freight_contract/camera, fresh = FALSE)
	if(QDELETED(camera))
		return list()
	if(fresh)
		return camera.can_see()
	var/turf/origin = get_turf(camera)
	if(camera.freight_cached_origin != origin || world.time >= camera.freight_cached_until || isnull(camera.freight_cached_view))
		camera.freight_cached_view = camera.can_see()
		camera.freight_cached_origin = origin
		camera.freight_cached_until = world.time + (1 SECONDS)
	return camera.freight_cached_view

/// The selected tile must belong to the ship, the camera's cargo area, and its current sight cone.
/proc/overmap_freight_camera_covers(turf/tile, obj/docking_port/mobile/overmap_ship/hull, obj/machinery/camera/freight_contract/camera, fresh = FALSE, sight_tiles)
	if(!tile || QDELETED(hull) || QDELETED(camera) || !camera.can_use() || !hull.contains_deck(tile.z) || !hull.shuttle_areas[get_area(tile)] || tile.z != camera.z || get_area(tile) != get_area(camera))
		return FALSE
	if(tile == get_turf(camera))
		return TRUE
	if(isnull(sight_tiles))
		sight_tiles = overmap_freight_camera_view(camera, fresh)
	return tile in sight_tiles

/// Validate the entire footprint, not only the anchor tile. Heavy containers occupy three horizontal tiles.
/proc/overmap_freight_placement_clear(turf/tile, kind, obj/docking_port/mobile/overmap_ship/hull, obj/machinery/camera/freight_contract/camera, fresh = FALSE, anchor_checked = FALSE, sight_tiles, atom/movable/except_payload)
	if(!camera)
		return FALSE
	if(isnull(sight_tiles))
		sight_tiles = overmap_freight_camera_view(camera, fresh)
	if(!anchor_checked && (!overmap_freight_camera_covers(tile, hull, camera, fresh, sight_tiles) || !overmap_freight_clear_tile(tile, except_payload)))
		return FALSE
	if(kind != "heavy")
		return TRUE
	for(var/offset in 1 to 2)
		var/turf/part = locate(tile.x + offset, tile.y, tile.z)
		if(!overmap_freight_camera_covers(part, hull, camera, fresh, sight_tiles) || !overmap_freight_clear_tile(part, except_payload))
			return FALSE
	return TRUE

/// A short-lived capability issued by an interface after its own login/session checks.
/// The service revalidates the user, hull, camera and selected turf after every yield.
/datum/freight_operation_session
	var/datum/weakref/user_ref
	var/datum/weakref/ship_ref
	var/datum/weakref/camera_ref
	var/active = TRUE
	var/require_on_hull = FALSE
	var/cargo_link
	var/datum/weakref/console_ref
	var/datum/weakref/program_ref

/datum/freight_operation_session/New(mob/living/user, datum/overmap/ship/ship, obj/machinery/camera/freight_contract/camera, require_on_hull = FALSE, datum/interface_owner)
	. = ..()
	user_ref = WEAKREF(user)
	ship_ref = WEAKREF(ship)
	camera_ref = WEAKREF(camera)
	src.require_on_hull = require_on_hull
	cargo_link = camera?.cargo_link
	if(istype(interface_owner, /obj/machinery/computer/camera_advanced/freight_contract))
		console_ref = WEAKREF(interface_owner)
	else if(istype(interface_owner, /datum/computer_file/program/freight_manager))
		program_ref = WEAKREF(interface_owner)

/datum/freight_operation_session/proc/is_valid(mob/living/user, turf/tile, fresh = FALSE, permission = "VIEW")
	if(QDELETED(user) || !user.client || !is_authorized(user, tile, fresh, permission))
		return FALSE
	if(console_ref)
		var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref.resolve()
		if(QDELETED(console) || console.freight_session != src || !console.session_valid(user))
			return FALSE
	if(program_ref)
		var/datum/computer_file/program/freight_manager/program = program_ref.resolve()
		if(QDELETED(program) || program.freight_session != src || !program.application_session_valid(user))
			return FALSE
	return TRUE

/// Domain checks are independently testable without creating a real BYOND client.
/datum/freight_operation_session/proc/is_authorized(mob/living/user, turf/tile, fresh = FALSE, permission = "VIEW")
	if(QDELETED(src) || !active || QDELETED(user) || user_ref?.resolve() != user)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship?.port
	var/obj/machinery/camera/freight_contract/camera = camera_ref?.resolve()
	if(QDELETED(ship) || !ship.is_registered() || QDELETED(hull) || hull.overmap_ship != ship || !overmap_freight_crew_member(user.mind, hull))
		return FALSE
	if(!ship.freight_has_permission(user.mind, "VIEW") || !ship.freight_has_permission(user.mind, permission))
		return FALSE
	if(require_on_hull)
		var/turf/user_turf = get_turf(user)
		if(!user_turf || !hull.contains_deck(user_turf.z) || !hull.shuttle_areas[get_area(user_turf)])
			return FALSE
	if(QDELETED(camera) || !camera.can_use() || camera.cargo_link != cargo_link || !overmap_freight_camera_belongs_to_hull(camera, hull))
		return FALSE
	if(fresh && ship.get_freight_camera_for_deck(cargo_link, camera.z, TRUE) != camera)
		return FALSE
	if(tile && !overmap_freight_camera_covers(tile, hull, camera, fresh))
		return FALSE
	return TRUE

/datum/freight_operation_session/proc/invalidate()
	active = FALSE
	user_ref = null
	ship_ref = null
	camera_ref = null
	console_ref = null
	program_ref = null

/datum/freight_operation_session/Destroy()
	invalidate()
	return ..()

/// Dispose of an unsuccessful spawn only if ownership was never transferred.
/proc/discard_unowned_freight_payload(atom/movable/payload)
	if(QDELETED(payload))
		return
	if(ismob(payload))
		var/mob/body = payload
		if(body.key || body.client)
			return
	qdel(payload)


/// The reservation owns the exact offer and loading tile until this transaction commits.
/// Once a key has moved, never delete its mob or restore the already committed offer.
/datum/overmap/ship/proc/commit_freight_payload(datum/overmap/sector/space/sector, source_name, list/offer, turf/tile, token, atom/movable/payload, mob/dead/observer/chosen)
	var/offer_id = offer["id"]
	var/kind = offer["kind"]
	var/list/reservation = freight_reservations[offer_id]
	var/list/board = freight_offer_boards[source_name]
	var/list/pool = board?["offers"]
	if(QDELETED(src) || QDELETED(payload) || !sector || navigation?.sector != sector || !reservation || reservation["token"] != token || reservation["source"] != source_name || reservation["tile"] != tile || reservation["kind"] != kind || !pool || payload.loc != tile || !freight_payload_on_hull(payload, port))
		return FALSE
	var/index = pool.Find(offer)
	if(!index || offer["reward"] != overmap_freight_reward(kind))
		return FALSE
	var/mob/living/passenger
	switch(kind)
		if("passenger")
			passenger = payload
			if(!istype(passenger) || passenger.key || passenger.client || passenger.stat == DEAD || QDELETED(chosen) || !chosen.client || !chosen.ckey)
				return FALSE
		if("heavy")
			if(!istype(payload, /obj/structure/shipping_container/freight_contract))
				return FALSE
		if("crate")
			if(!istype(payload, /obj/structure/closet/crate/freight_contract))
				return FALSE
		else
			return FALSE
	if(!passenger)
		payload.name = "[payload.name] — [offer["destination"]]"
	var/datum/overmap_freight_contract/contract
	var/consumed = FALSE
	var/exception/problem
	try
		contract = new(src, sector, source_name, offer["destination"], kind, offer["reward"], payload, deferred = TRUE)
		if(!QDELETED(contract) && freight_reservations[offer_id] == reservation && (!passenger || (!QDELETED(chosen) && chosen.client && chosen.ckey)))
			consumed = consume_freight_offer(source_name, offer_id)
			if(consumed && passenger)
				passenger.PossessByPlayer(chosen.ckey)
	catch(var/exception/failure)
		problem = failure
	// PossessByPlayer can run login/logout code. A transferred key, even if disconnected,
	// is a committed role and must retain its contract, not be deleted on rollback.
	var/owned = passenger && !QDELETED(passenger) && (passenger.key || passenger.client)
	if(consumed && (owned || (!passenger && !problem && !QDELETED(payload) && !QDELETED(contract))))
		if(!QDELETED(contract))
			contract.start_freight_tracking()
			contract.check_validity()
			if(contract.status == "active")
				notify_freight_crew("Принят новый контракт: [contract.payload_name] → [contract.destination_name].", "VIEW")
		if(!QDELETED(src))
			freight_next_offer = world.time + (30 SECONDS)
		if(problem)
			stack_trace("Freight possession raised after ownership transfer: [problem]")
		return TRUE
	if(consumed && !QDELETED(src) && freight_offer_boards[source_name] == board)
		// Restore the same ID in its original order, never generate a replacement offer.
		pool.Insert(min(index, length(pool) + 1), list(offer))
		board["used"]--
	if(!QDELETED(contract))
		qdel(contract)
	if(problem)
		throw problem
	return FALSE



/// Accept one offer using an interface-issued session. This is the only live entry point for acceptance.
/datum/overmap/ship/proc/freight_offer_cooldown_ready()
	return world.time >= freight_next_offer

/// Accept one offer using an interface-issued session. This is the only live entry point for acceptance.
/datum/overmap/ship/proc/accept_freight_offer(datum/freight_operation_session/session, offer_id, turf/tile)
	var/mob/living/user = session?.user_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = session?.camera_ref?.resolve()
	if(!tile || QDELETED(session) || session.ship_ref?.resolve() != src || !istext(offer_id) || !session.is_valid(user, tile, TRUE))
		return FALSE
	if(!freight_has_permission(user.mind, "ACCEPT"))
		to_chat(user, span_warning("Нет разрешения ACCEPT на принятие контрактов."))
		return FALSE
	var/source_name = freight_current_outpost()
	if(!source_name)
		to_chat(user, span_warning("Для получения контракта требуется стыковка с действующим торговым узлом."))
		return FALSE
	if(!freight_offer_cooldown_ready())
		return FALSE
	var/list/routes = freight_routes(source_name, TRUE)
	var/list/offer
	for(var/list/candidate as anything in visible_freight_offers(source_name, routes))
		if(candidate["id"] == offer_id)
			offer = candidate
			break
	if(!offer || !overmap_freight_placement_clear(tile, offer["kind"], port, camera, TRUE) || !reserve_freight_offer(source_name, offer, tile))
		to_chat(user, span_warning("Предложение, место погрузки или свободный слот недоступны."))
		return FALSE
	var/list/reservation = freight_reservations[offer_id]
	var/token = reservation["token"]
	var/success = FALSE
	try
		success = finish_freight_accept(session, source_name, offer, tile, token)
	catch(var/exception/problem)
		if(!QDELETED(src))
			release_freight_offer(offer_id, FALSE, token)
		throw problem
	if(!QDELETED(src))
		release_freight_offer(offer_id, success, token)
	return success

/// Continue acceptance after optional ghost polling; every yield is followed by full session and route validation.
/datum/overmap/ship/proc/finish_freight_accept(datum/freight_operation_session/session, source_name, list/offer, turf/tile, token)
	var/mob/living/user = session?.user_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = session?.camera_ref?.resolve()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	var/offer_id = offer["id"]
	var/destination_name = offer["destination"]
	var/kind = offer["kind"]
	var/reward = offer["reward"]
	var/list/reservation = freight_reservations[offer_id]
	if(!reservation || reservation["token"] != token || !sector || QDELETED(session) || !session.is_valid(user, tile, TRUE, "ACCEPT"))
		return FALSE
	var/mob/dead/observer/chosen
	if(kind == "passenger")
		var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(question = "Отправиться пассажиром из [source_name] в [destination_name]?", role = ROLE_GHOST_ROLE, check_jobban = ROLE_GHOST_ROLE, poll_time = 20 SECONDS, role_name_text = "Пассажир торгового судна")
		var/list/eligible = list()
		for(var/mob/dead/observer/ghost in candidates)
			if(ghost.client && ghost.key)
				eligible += ghost
		if(!length(eligible))
			if(user?.client)
				to_chat(user, span_warning("Никто из наблюдателей не принял роль пассажира. Повторите через минуту."))
			return FALSE
		chosen = pick(eligible)
	// Another operation may have committed while the passenger poll was yielding.
	if(!freight_offer_cooldown_ready())
		return FALSE
	// The session, reservation and physical route must survive every yielding step.
	if(QDELETED(src) || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || navigation.sector != sector || QDELETED(session) || !session.is_valid(user, tile, TRUE, "ACCEPT") || freight_current_outpost() != source_name || !(destination_name in freight_routes(source_name, TRUE)) || freight_reservations[offer_id] != reservation || !overmap_freight_placement_clear(tile, kind, port, camera, TRUE))
		return FALSE
	var/atom/movable/payload
	var/success = FALSE
	try
		if(kind == "passenger")
			if(QDELETED(chosen) || !chosen.client || !chosen.ckey)
				return FALSE
			var/mob/living/carbon/human/passenger = new(tile)
			payload = passenger
			passenger.equipOutfit(/datum/outfit/freight_passenger)
		else if(kind == "heavy")
			payload = new /obj/structure/shipping_container/freight_contract(tile)
		else
			payload = new /obj/structure/closet/crate/freight_contract(tile)
		if(!QDELETED(payload) && !QDELETED(src) && !QDELETED(navigation) && navigation == src.navigation && !QDELETED(session) && session.is_valid(user, tile, TRUE, "ACCEPT") && freight_current_outpost() == source_name && (destination_name in freight_routes(source_name, TRUE)) && freight_reservations[offer_id] == reservation && payload.loc == tile && overmap_freight_placement_clear(tile, kind, port, camera, TRUE, except_payload = payload))
			success = commit_freight_payload(sector, source_name, offer, tile, token, payload, chosen)
	catch(var/exception/problem)
		discard_unowned_freight_payload(payload)
		throw problem
	if(!success)
		discard_unowned_freight_payload(payload)
		return FALSE
	if(isliving(payload) && !QDELETED(payload))
		to_chat(payload, span_boldnotice("Вы гражданский пассажир. Пункт назначения: [destination_name]. Договор не требует участия в боях. Сойдите с корабля через интерфейс доставки по прибытии."))
	if(user?.client)
		to_chat(user, span_notice("Контракт принят: [destination_name], [reward] кредитов. Срок: 30 минут."))
	return TRUE

/datum/overmap/ship/proc/freight_passenger_exit()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/level = navigation?.docked?.berth?.z
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level)
	if(!terminal || !terminal.is_operational || terminal.panel_open)
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(!core?.is_operational || core.panel_open || terminal.get_core() != core)
		return null
	for(var/turf/tile in range(1, terminal))
		if(get_area(tile) == get_area(terminal) && overmap_freight_clear_tile(tile))
			return tile
	return null

/// Deliver one selected payload. Passenger consent may yield; the session is revalidated afterward.
/datum/overmap/ship/proc/deliver_freight_contract(datum/freight_operation_session/session, contract_id, turf/tile)
	var/mob/living/user = session?.user_ref?.resolve()
	if(!tile || QDELETED(session) || session.ship_ref?.resolve() != src || !session.is_valid(user, tile, TRUE, "DELIVER"))
		return FALSE
	if(!freight_has_permission(user.mind, "DELIVER"))
		to_chat(user, span_warning("Нет разрешения DELIVER на сдачу грузов."))
		return FALSE
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/destination_name = freight_current_outpost()
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if((contract_id && REF(contract) != contract_id) || contract.status != "active" || contract.settling || contract.destination_name != destination_name || contract.sector_ref?.resolve() != navigation.sector)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		if(!payload || !freight_payload_at(payload, tile) || !contract.check_validity())
			continue
		contract.settling = TRUE
		if(isliving(payload))
			var/mob/living/passenger = payload
			var/turf/exit_tile = freight_passenger_exit()
			if(!exit_tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
				contract.settling = FALSE
				to_chat(user, span_warning("Пассажир должен быть в сознании, свободен и иметь место для высадки."))
				return FALSE
			var/consent
			try
				consent = tgui_alert(passenger, "Высадиться на узле [destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
			catch(var/exception/problem)
				if(!QDELETED(contract))
					contract.settling = FALSE
				throw problem
			if(QDELETED(contract))
				return FALSE
			if(consent != "Да" || QDELETED(passenger) || QDELETED(navigation) || navigation != src.navigation || QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER") || freight_current_outpost() != destination_name)
				contract.settling = FALSE
				return FALSE
			return settle_freight_delivery(session, user, contract, navigation, tile, exit_tile)
		return settle_freight_delivery(session, user, contract, navigation, tile)
	if(user?.client)
		to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))
	return FALSE

/// Settlement is ship-owned and independent of which UI requested the delivery.
/datum/overmap/ship/proc/settle_freight_delivery(datum/freight_operation_session/session, mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	if(QDELETED(contract))
		return FALSE
	if(QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER"))
		contract.settling = FALSE
		return FALSE
	var/success = FALSE
	try
		success = commit_freight_delivery(user, contract, navigation, tile, exit_tile)
	catch(var/exception/problem)
		if(!QDELETED(contract))
			contract.handing_off = FALSE
			contract.settling = FALSE
			contract.check_validity()
		throw problem
	if(!QDELETED(contract))
		contract.settling = FALSE
	return success

/// Low-level delivery commit. Callers must hold a valid freight operation session before invoking it.
/datum/overmap/ship/proc/commit_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	if(QDELETED(src) || QDELETED(contract) || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || contract.ship_ref?.resolve() != src || contract.sector_ref?.resolve() != navigation.sector || freight_current_outpost() != contract.destination_name || !contract.check_validity())
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(!freight_payload_at(payload, tile))
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(!exit_tile || freight_passenger_exit() != exit_tile || !overmap_freight_clear_tile(exit_tile) || passenger.loc != tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
			return FALSE
		contract.handing_off = TRUE
		passenger.forceMove(exit_tile)
		if(QDELETED(contract))
			return FALSE
		contract.handing_off = FALSE
		if(QDELETED(passenger) || passenger.loc != exit_tile)
			contract.check_validity()
			return FALSE
	else if(length(payload.contents))
		contract.fail("В транспортный груз добавлены посторонние предметы")
		if(user?.client)
			to_chat(user, span_warning("Груз загрязнён посторонними предметами. Контракт провален."))
		return FALSE
	if(!contract.complete(TRUE))
		if(isliving(payload) && exit_tile && !QDELETED(payload) && payload.loc == exit_tile)
			payload.forceMove(tile)
			contract.check_validity()
		return FALSE
	if(!isliving(payload))
		qdel(payload)
	if(user?.client)
		to_chat(user, span_notice("Доставка завершена. Репутация [contract.source_name] повышена. На счёт корабля поступило [contract.reward] кредитов."))
	return TRUE



/// Resolve the crew roster from the ship's away seats and the authoritative station manifest.
/datum/overmap/ship/proc/freight_crew_minds()
	var/list/minds = list()
	if(QDELETED(port))
		return minds
	for(var/datum/weakref/mind_ref as anything in port.away_crew)
		var/datum/mind/mind = mind_ref?.resolve()
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	for(var/datum/record/crew/record as anything in GLOB.manifest.general)
		var/datum/mind/mind = GLOB.command_tablets?.record_mind(record)
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	for(var/datum/record/locked/record as anything in GLOB.manifest.locked)
		var/datum/mind/mind = record.mind_ref?.resolve()
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	return minds

/datum/overmap/ship/proc/freight_resolve_crew_mind(member_id)
	if(!istext(member_id))
		return null
	for(var/datum/mind/mind as anything in freight_crew_minds())
		if(REF(mind) == member_id)
			return mind
	return null

/// The mission's declared commander job is authoritative for away crews; ordinary captains use the native job helper.
/datum/overmap/ship/proc/freight_is_captain(datum/mind/mind)
	if(!mind || !overmap_freight_crew_member(mind, port))
		return FALSE
	var/datum/job/job = mind.assigned_role
	if(is_captain_job(job))
		return TRUE
	// The Cargo S has no away-mission commander; its cargo department head is the Quartermaster.
	if(port?.shuttle_id == "overmap_cargo_s" && job?.type == /datum/job/quartermaster)
		return TRUE
	if(istype(job, /datum/job/away_mission))
		var/datum/job/away_mission/away_job = job
		var/datum/roundstart_away_mission/mission = away_job.get_away_mission()
		return mission?.commander_job == away_job.type
	return FALSE

/// Captains always have all rights. Other assignments are stored against the mind, never against a PDA.
/datum/overmap/ship/proc/freight_permissions_for(datum/mind/mind)
	if(!mind || !overmap_freight_crew_member(mind, port))
		return list()
	if(freight_is_captain(mind))
		return list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW", "MANAGE_ACCESS")
	var/list/entry = freight_access[REF(mind)]
	if(!entry || entry["mind_ref"]?.resolve() != mind)
		return list()
	var/list/permissions = entry["permissions"]
	return islist(permissions) ? permissions.Copy() : list()

/datum/overmap/ship/proc/freight_has_permission(datum/mind/mind, permission)
	if(!(permission in list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW", "MANAGE_ACCESS")))
		return FALSE
	return permission in freight_permissions_for(mind)

/// The access page is visible only to the current ship commander.
/datum/overmap/ship/proc/freight_access_data(datum/mind/viewer)
	if(!freight_is_captain(viewer))
		return null
	var/list/members = list()
	for(var/datum/mind/mind as anything in freight_crew_minds())
		var/datum/record/crew/record = GLOB.command_tablets?.find_member(mind)
		var/mob/current = mind.current
		var/turf/current_turf = get_turf(current)
		var/onboard = current_turf && port.contains_deck(current_turf.z) && port.shuttle_areas[get_area(current_turf)]
		var/status = !current ? "Нет тела" : current.stat == DEAD ? "Мёртв" : onboard ? "На борту" : "Вне борта"
		var/member_name = record?.name
		if(!member_name)
			member_name = current?.real_name
		if(!member_name)
			member_name = "Неизвестный член экипажа"
		var/member_role = mind.assigned_role?.title
		if(!member_role)
			member_role = "Без должности"
		members += list(list(
			"id" = REF(mind),
			"name" = member_name,
			"role" = member_role,
			"status" = status,
			"isCaptain" = freight_is_captain(mind),
			"permissions" = freight_permissions_for(mind),
		))
	var/list/history = list()
	for(var/list/entry as anything in freight_access_history)
		history += list(entry.Copy())
	return list(
		"members" = members,
		"history" = history,
		"profiles" = list(
			list("id" = "observer", "name" = "Наблюдатель", "permissions" = list("VIEW")),
			list("id" = "logistician", "name" = "Логист", "permissions" = list("VIEW", "ACCEPT", "DELIVER")),
			list("id" = "financial", "name" = "Финансовый наблюдатель", "permissions" = list("VIEW", "FINANCE_VIEW")),
		),
	)

/datum/overmap/ship/proc/set_freight_access(datum/mind/actor, member_id, list/requested_permissions)
	if(!freight_is_captain(actor) || !islist(requested_permissions) || length(requested_permissions) > 4)
		return FALSE
	var/datum/mind/target = freight_resolve_crew_mind(member_id)
	if(!target || target == actor || freight_is_captain(target))
		return FALSE
	var/list/allowed = list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW")
	var/list/permissions = list()
	for(var/permission in requested_permissions)
		if(!istext(permission) || !(permission in allowed))
			return FALSE
		if(!(permission in permissions))
			permissions += permission
	if(length(permissions) && !("VIEW" in permissions))
		return FALSE
	var/list/previous = freight_permissions_for(target)
	var/unchanged = length(previous) == length(permissions)
	if(unchanged)
		for(var/permission in previous)
			if(!(permission in permissions))
				unchanged = FALSE
				break
	if(unchanged)
		return TRUE
	var/list/old_permissions = previous.Copy()
	if(length(permissions))
		freight_access[REF(target)] = list(
			"mind_ref" = WEAKREF(target),
			"permissions" = permissions.Copy(),
		)
	else
		freight_access -= REF(target)
	var/event = !length(old_permissions) && length(permissions) ? "Выдан доступ" : length(old_permissions) && !length(permissions) ? "Доступ отозван" : "Права изменены"
	var/datum/record/crew/actor_record = GLOB.command_tablets?.find_member(actor)
	var/datum/record/crew/target_record = GLOB.command_tablets?.find_member(target)
	var/actor_name = actor_record?.name
	if(!actor_name)
		actor_name = actor.current?.real_name
	var/target_name = target_record?.name
	if(!target_name)
		target_name = target.current?.real_name
	var/history_actor_name = actor_name ? actor_name : "Неизвестный капитан"
	var/history_target_name = target_name ? target_name : "Неизвестный член экипажа"
	var/notification_actor_name = actor_name ? actor_name : "Капитан"
	var/notification_target_name = target_name ? target_name : "члена экипажа"
	freight_access_history += list(list(
		"time" = round_timestamp("hh:mm"),
		"event" = event,
		"actor" = history_actor_name,
		"target" = history_target_name,
		"before" = old_permissions,
		"after" = permissions.Copy(),
	))
	if(length(freight_access_history) > 100)
		freight_access_history.Cut(1, 2)
	notify_freight_crew("[event]: [notification_actor_name] изменил права доступа для [notification_target_name].", "MANAGE_ACCESS")
	if(freight_has_permission(target, "VIEW"))
		notify_freight_member(target, "Капитан изменил ваши разрешения корабельной логистики.", "VIEW")
	return TRUE



/// Discover only operational trade hubs in the current sector that pass the native SecurEye communications check.
/// Remote boards are informational; accept_freight_offer still requires a physical source dock.
/datum/overmap/ship/proc/freight_trade_nodes(atom/communications_origin)
	var/list/nodes = list()
	if(!communications_origin || QDELETED(communications_origin))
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
		var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level)
		if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
			continue
		if(!overmap_comms_in_range(communications_origin, terminal))
			continue
		seen_levels[level_key] = TRUE
		var/list/routes = freight_routes(corporation)
		var/list/offers = visible_freight_offers(corporation, routes)
		var/list/node_offers = list()
		for(var/list/offer as anything in offers)
			node_offers += list(offer.Copy())
		var/active_count = 0
		for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
			if(contract.status == "active" && (contract.source_name == corporation || contract.destination_name == corporation))
				active_count++
		nodes += list(list(
			"id" = "[REF(sector)]#[level_key]#[corporation]",
			"name" = corporation,
			"level" = level,
			"connected" = TRUE,
			"infrastructure" = "Исправна",
			"current" = current_outpost == corporation && current_level == level,
			"offerCount" = length(node_offers),
			"routeCount" = length(routes),
			"reputation" = freight_reputation_for(corporation),
			"activeCount" = active_count,
			"routes" = routes.Copy(),
			"offers" = node_offers,
		))
	return nodes



/// Notify one authorized crew member and set the Freight Manager's native PDA alert flag.
/datum/overmap/ship/proc/notify_freight_member(datum/mind/recipient, message, required_permission = "VIEW")
	if(!recipient?.current?.client || !freight_has_permission(recipient, required_permission))
		return FALSE
	try
		to_chat(recipient.current, span_notice(message))
		for(var/obj/item/modular_computer/computer in recipient.current.GetAllContents())
			var/datum/computer_file/program/program = computer.find_file_by_name("freight_manager")
			if(!istype(program, /datum/computer_file/program/freight_manager))
				continue
			program.alert_pending = TRUE
			if(computer.enabled)
				computer.alert_call(program, "Новое событие корабельной логистики.")
			break
	catch(var/exception/problem)
		stack_trace("Freight notification failed for [REF(recipient)]: [problem]")
		return FALSE
	return TRUE

/// Broadcast only to crew with the relevant ship permission. Alert silencing remains user-controlled.
/datum/overmap/ship/proc/notify_freight_crew(message, required_permission = "VIEW")
	var/notified = 0
	for(var/datum/mind/crew_mind as anything in freight_crew_minds())
		if(notify_freight_member(crew_mind, message, required_permission))
			notified++
	return notified

