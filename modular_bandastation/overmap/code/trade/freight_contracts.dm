/// Independent freight jobs belong to the native hull, not to its console, callsign or current crew.
/datum/overmap/ship
	var/list/freight_contracts = list()
	var/freight_pending = FALSE
	var/freight_next_offer = 0

/datum/overmap_freight_contract
	var/datum/weakref/ship_ref
	var/datum/weakref/sector_ref
	var/datum/weakref/payload_ref
	var/destination_name
	var/source_name
	var/reward
	var/kind
	var/deadline
	var/settling = FALSE

/datum/overmap_freight_contract/New(datum/overmap/ship/ship, datum/overmap/sector/space/sector, source_name, destination_name, kind, reward, atom/movable/payload)
	. = ..()
	ship_ref = WEAKREF(ship)
	sector_ref = WEAKREF(sector)
	payload_ref = WEAKREF(payload)
	src.source_name = source_name
	src.destination_name = destination_name
	src.kind = kind
	src.reward = reward
	deadline = world.time + 30 MINUTES
	ship.freight_contracts += src
	RegisterSignal(ship, COMSIG_QDELETING, PROC_REF(ship_deleted))

/datum/overmap_freight_contract/Destroy()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(ship)
		UnregisterSignal(ship, COMSIG_QDELETING)
		ship.freight_contracts -= src
	return ..()

/datum/overmap_freight_contract/proc/ship_deleted(datum/source)
	SIGNAL_HANDLER
	qdel(src)

/// Only the original physical payload can complete a contract.
/datum/overmap_freight_contract/proc/valid()
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload) || world.time >= deadline)
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		return passenger.stat != DEAD
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		return TRUE
	var/obj/structure/closet/crate/freight_contract/crate = payload
	return istype(crate) && !crate.seal_broken && !crate.opened && !crate.broken

/datum/overmap/ship/proc/prune_freight_contracts()
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if(!contract.settling && !contract.valid())
			qdel(contract)

/// A sealed crate is a transport object, not a supply order or a source of free goods.
/obj/structure/closet/crate/freight_contract
	name = "опломбированный транспортный ящик"
	desc = "Коммерческий груз. Вскрытие пломбы аннулирует договор перевозки."
	divable = FALSE
	allow_objects = FALSE
	var/seal_broken = FALSE
	var/datum/weakref/freight_contract_ref

/obj/structure/closet/crate/freight_contract/after_open(mob/living/user, force)
	. = ..()
	seal_broken = TRUE
	desc = "Транспортный ящик с нарушенной пломбой."
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	contract?.fail("Груз вскрыт")

/obj/structure/shipping_container/freight_contract
	name = "опломбированный транспортный контейнер"
	desc = "Крупная партия коммерческого груза. Занимает три клетки; перевозится вместе с корпусом корабля."
	icon_state = "blue"
	bound_width = 96
	bound_height = 32
	anchored = TRUE
	var/datum/weakref/freight_contract_ref

/// Map this camera and the console with the same cargo_link on each ship.
/// The runtime hull check prevents equal mapper keys from connecting two ships.
/obj/machinery/camera/freight_contract
	name = "камера грузового отсека"
	c_tag = "Freight cargo bay"
	start_active = TRUE
	network = list("freight_contract")
	var/cargo_link = "freight"

/obj/item/circuitboard/computer/freight_contract
	name = "Freight contract console"
	build_path = /obj/machinery/computer/camera_advanced/freight_contract

/obj/machinery/computer/camera_advanced/freight_contract
	name = "консоль транспортных контрактов"
	desc = "Приём заказов на перевозку грузов и пассажиров между торговыми узлами."
	icon_screen = "supply"
	icon_keyboard = "security_key"
	circuit = /obj/item/circuitboard/computer/freight_contract
	networks = list("freight_contract")
	jump_action = null
	move_up_action = null
	move_down_action = null
	add_usb_port = FALSE
	var/cargo_link = "freight"
	/// Weak links are revalidated on every use; outpost consoles resolve the ship currently docked here.
	var/datum/weakref/linked_hull_ref
	var/datum/weakref/outpost_core_ref
	var/freight_hull_scan_retry_at = 0

/obj/machinery/computer/camera_advanced/freight_contract/Initialize(mapload)
	. = ..()
	actions += new /datum/action/innate/freight_contract_offer(src)
	actions += new /datum/action/innate/freight_contract_delivery(src)
	actions += new /datum/action/innate/freight_reputation(src)

/obj/machinery/computer/camera_advanced/freight_contract/proc/hull_docked_at_this_outpost(obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(hull) || !hull.overmap_ship?.is_registered())
		return FALSE
	var/datum/overmap/navigation/space/navigation = hull.overmap_ship.navigation
	if(QDELETED(navigation) || navigation.vessel != hull || !navigation.docked || navigation.berth_operation || navigation.ship_docking)
		return FALSE
	var/datum/overmap/sector/space/sector = navigation.sector
	var/outpost_name = sector?.trade_outpost_names?["[z]"]
	if(!overmap_freight_is_corporation(outpost_name) || navigation.docked.berth?.z != z)
		return FALSE
	var/obj/docking_port/stationary/physical_berth = hull.get_docked()
	if(istype(navigation.docked.berth, /obj/docking_port/stationary/overmap_berth/standard))
		var/obj/docking_port/stationary/overmap_berth/standard/slot = navigation.docked.berth
		return !QDELETED(slot.active_berth) && physical_berth == slot.active_berth && physical_berth.get_docked() == hull
	return physical_berth == navigation.docked.berth && physical_berth?.get_docked() == hull

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_hull()
	RETURN_TYPE(/obj/docking_port/mobile/overmap_ship)
	var/obj/docking_port/mobile/overmap_ship/local_hull = SSshuttle.get_containing_shuttle(src)
	if(istype(local_hull) && local_hull.overmap_ship?.is_registered() && (get_area(src) in local_hull.shuttle_areas))
		linked_hull_ref = WEAKREF(local_hull)
		return local_hull
	var/obj/docking_port/mobile/overmap_ship/cached_hull = linked_hull_ref?.resolve()
	if(cached_hull && hull_docked_at_this_outpost(cached_hull))
		return cached_hull
	linked_hull_ref = null
	if(world.time < freight_hull_scan_retry_at)
		return null
	var/datum/overmap/sector/space/home/home_sector = SSovermap.get_sector("epsilon_eridani")
	if(!overmap_freight_is_corporation(home_sector?.trade_outpost_names?["[z]"]))
		return null
	var/obj/docking_port/mobile/overmap_ship/found
	for(var/obj/docking_port/mobile/overmap_ship/candidate as anything in SSshuttle.mobile_docking_ports)
		if(!hull_docked_at_this_outpost(candidate))
			continue
		if(found)
			freight_hull_scan_retry_at = world.time + (2 SECONDS)
			return null
		found = candidate
	if(!found)
		freight_hull_scan_retry_at = world.time + (2 SECONDS)
		return null
	linked_hull_ref = WEAKREF(found)
	return found

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_cargo_camera()
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(!ship || !cargo_link)
		return null
	var/datum/weakref/camera_ref = ship.freight_camera_refs[cargo_link]
	var/obj/machinery/camera/freight_contract/cached_camera = camera_ref?.resolve()
	if(cached_camera && cached_camera.can_use() && cached_camera.cargo_link == cargo_link && SSshuttle.get_containing_shuttle(cached_camera) == hull && (get_area(cached_camera) in hull.shuttle_areas))
		return cached_camera
	ship.freight_camera_refs -= cargo_link
	var/obj/machinery/camera/freight_contract/found
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.cargo_link != cargo_link || !(get_area(camera) in hull.shuttle_areas) || SSshuttle.get_containing_shuttle(camera) != hull || !camera.can_use())
			continue
		if(found)
			return null
		found = camera
	if(found)
		ship.freight_camera_refs[cargo_link] = WEAKREF(found)
	return found

/obj/machinery/computer/camera_advanced/freight_contract/can_use(mob/living/user)
	return istype(user) && user.client && Adjacent(user) && !panel_open && ..() && !!get_cargo_camera()

/// Outpost consoles intentionally control a docked ship across the berth, not only nearby cameras.
/obj/machinery/computer/camera_advanced/freight_contract/process()
	if(!current_user || QDELETED(current_user) || !can_use(current_user) || QDELETED(eyeobj) || !get_cargo_camera())
		unset_machine()
		return PROCESS_KILL

/obj/machinery/computer/camera_advanced/freight_contract/CreateEye()
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera()
	if(!camera)
		return FALSE
	eyeobj = new /mob/eye/camera/remote/freight_contract(get_turf(camera), src)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/attack_hand(mob/user, list/modifiers)
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera()
	if(!camera)
		balloon_alert(user, "грузовая камера недоступна")
		return
	if(!isliving(user) || !can_use(user) || !QDELETED(current_user))
		return
	if(!eyeobj && !CreateEye())
		return
	eyeobj.setLoc(get_turf(camera), TRUE)
	give_eye_control(user)
	ui_interact(user)

/obj/machinery/computer/camera_advanced/freight_contract/proc/camera_covers(turf/tile)
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera()
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	return tile && camera && hull && tile.z == camera.z && get_area(tile) == get_area(camera) && (get_area(tile) in hull.shuttle_areas) && (tile == get_turf(camera) || length(camera.can_see() & list(tile)))

/mob/eye/camera/remote/freight_contract
	visible_to_user = TRUE

/mob/eye/camera/remote/freight_contract/setLoc(turf/destination, force_update = FALSE)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = origin_ref?.resolve()
	if(!console?.camera_covers(destination))
		return
	return ..()

/mob/eye/camera/remote/freight_contract/can_z_move(direction, turf/start, turf/destination, z_move_flags = NONE, mob/living/rider)
	return FALSE

/// Strictly empty floor. Effects and the remote eye are not freight.
/proc/overmap_freight_clear_tile(turf/tile)
	if(!istype(tile, /turf/open/floor) || tile.density)
		return FALSE
	for(var/atom/movable/occupant as anything in tile)
		if(istype(occupant, /mob/eye) || iseffect(occupant) || isobserver(occupant) || istype(occupant, /obj/structure/cable) || (istype(occupant, /obj/machinery/atmospherics/pipe) && !occupant.density))
			continue
		if(ismob(occupant) || isobj(occupant))
			return FALSE
	// Multi-tile objects can overlap this turf without having their loc here.
	for(var/obj/structure/shipping_container/container in range(2, tile))
		if(tile in container.locs)
			return FALSE
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/placement_clear(turf/tile, kind)
	if(!camera_covers(tile) || !overmap_freight_clear_tile(tile))
		return FALSE
	if(kind != "heavy")
		return TRUE
	for(var/offset in 1 to 2)
		var/turf/part = locate(tile.x + offset, tile.y, tile.z)
		if(!camera_covers(part) || !overmap_freight_clear_tile(part))
			return FALSE
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_valid(mob/living/user, turf/tile)
	return !QDELETED(src) && !QDELETED(user) && !QDELETED(eyeobj) && current_user == user && user.client?.eye == eyeobj && user.remote_control == eyeobj && can_use(user) && get_turf(eyeobj) == tile && camera_covers(tile)

/// A weak cache avoids scanning every trade core on each TGUI refresh.
/proc/overmap_freight_core_at_level(level)
	var/static/list/core_refs = list()
	var/cache_key = "[level]"
	var/datum/weakref/cached_ref = core_refs[cache_key]
	var/obj/machinery/trade_hub_core/cached_core = cached_ref?.resolve()
	if(cached_core && cached_core.z == level)
		return cached_core
	core_refs -= cache_key
	var/obj/machinery/trade_hub_core/found
	for(var/obj/machinery/trade_hub_core/core as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/trade_hub_core))
		if(core.z != level)
			continue
		if(found)
			return null
		found = core
	if(found)
		core_refs[cache_key] = WEAKREF(found)
	return found

/// The passenger exit is resolved once per level and revalidated when used.
/proc/overmap_freight_terminal_at_level(level)
	var/static/list/terminal_refs = list()
	var/cache_key = "[level]"
	var/datum/weakref/cached_ref = terminal_refs[cache_key]
	var/obj/machinery/computer/trade_hub/cached_terminal = cached_ref?.resolve()
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(cached_terminal && cached_terminal.z == level && cached_terminal.get_core() == core)
		return cached_terminal
	terminal_refs -= cache_key
	var/obj/machinery/computer/trade_hub/found
	for(var/obj/machinery/computer/trade_hub/terminal as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/trade_hub))
		if(terminal.z != level || terminal.get_core() != core)
			continue
		if(found)
			return null
		found = terminal
	if(found)
		terminal_refs[cache_key] = WEAKREF(found)
	return found

/// Use the completed native docking state, never radar selection or mere proximity.
/obj/machinery/computer/camera_advanced/freight_contract/proc/current_outpost(datum/overmap/navigation/space/navigation)
	if(!navigation || !navigation.docked || navigation.berth_operation || navigation.ship_docking || QDELETED(navigation.docked.berth))
		return null
	var/datum/overmap/sector/space/sector = navigation.sector
	var/level = navigation.docked.berth.z
	var/outpost = sector?.trade_outpost_names?["[level]"]
	if(!overmap_freight_is_corporation(outpost))
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(!core?.is_operational || core.panel_open)
		return null
	outpost_core_ref = WEAKREF(core)
	return outpost

/obj/machinery/computer/camera_advanced/freight_contract/proc/available_destinations(datum/overmap/navigation/space/navigation, source_name)
	var/list/destinations = list()
	var/datum/overmap/sector/space/sector = navigation?.sector
	for(var/site_id in sector?.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth) || site.berth.z == z || (site.berth_reservation && site.berth_reservation.ship != navigation))
			continue
		var/destination_name = sector.trade_outpost_names?["[site.berth.z]"]
		if(!overmap_freight_is_corporation(destination_name) || destination_name == source_name)
			continue
		var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(site.berth.z)
		if(!core?.is_operational || core.panel_open)
			continue
		if(istype(site.berth, /obj/docking_port/stationary/overmap_berth/standard))
			var/obj/docking_port/stationary/overmap_berth/standard/slot = site.berth
			if(slot.active_berth || !slot.accepts(navigation.vessel))
				continue
		else if(site.berth.get_docked())
			continue
		destinations |= destination_name
	return destinations

/obj/machinery/computer/camera_advanced/freight_contract/proc/choose_contract(mob/living/user, offer_id, turf/selected_tile)
	var/turf/tile = selected_tile
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/datum/overmap/navigation/space/navigation = ship?.navigation
	if(!operator_valid(user, tile) || !ship || !istext(offer_id))
		return
	var/source_name = current_outpost(navigation)
	if(!source_name)
		to_chat(user, span_warning("Для получения контракта требуется стыковка с действующим торговым узлом."))
		return
	ship.prune_freight_contracts()
	if(ship.freight_pending || ship.active_freight_contract_count() >= 4 || world.time < ship.freight_next_offer)
		to_chat(user, span_warning("Достигнут лимит активных контрактов или действует задержка между заказами."))
		return
	if(ship.freight_offer_board_needs_refresh(source_name))
		ship.refresh_freight_offer_board(source_name, available_destinations(navigation, source_name))
	var/list/offer = ship.find_freight_offer(offer_id)
	if(!offer)
		to_chat(user, span_warning("Предложение уже недоступно. Обновите список контрактов."))
		return
	var/destination_name = offer["destination"]
	var/kind = offer["kind"]
	var/reward = offer["reward"]
	if(!(destination_name in available_destinations(navigation, source_name)) || !reward || !placement_clear(tile, kind))
		to_chat(user, span_warning("Маршрут или место погрузки больше недоступны."))
		return
	var/datum/overmap/sector/space/sector = navigation.sector
	var/atom/movable/payload
	if(kind == "passenger")
		ship.freight_pending = TRUE
		var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(question = "Отправиться пассажиром из [source_name] в [destination_name]?", role = ROLE_GHOST_ROLE, check_jobban = ROLE_GHOST_ROLE, poll_time = 20 SECONDS, role_name_text = "Пассажир торгового судна")
		if(!QDELETED(ship))
			ship.freight_pending = FALSE
		if(QDELETED(ship) || QDELETED(navigation) || !operator_valid(user, tile) || get_hull() != hull || navigation.sector != sector || current_outpost(navigation) != source_name || !placement_clear(tile, kind))
			return
		if(ship.freight_offer_board_needs_refresh(source_name))
			ship.refresh_freight_offer_board(source_name, available_destinations(navigation, source_name))
		if(!ship.find_freight_offer(offer_id))
			to_chat(user, span_warning("Предложение изменилось, пока ожидался пассажир."))
			return
		var/list/eligible = list()
		for(var/mob/dead/observer/ghost in candidates)
			if(ghost.client && ghost.key)
				eligible += ghost
		if(!length(eligible))
			to_chat(user, span_warning("Никто из наблюдателей не принял роль пассажира."))
			return
		var/mob/dead/observer/chosen = pick(eligible)
		var/mob/living/carbon/human/passenger = new(tile)
		passenger.equipOutfit(/datum/outfit/freight_passenger)
		passenger.key = chosen.key
		if(!passenger.client)
			qdel(passenger)
			return
		to_chat(passenger, span_boldnotice("Вы гражданский пассажир. Пункт назначения: [destination_name]. Договор не требует участия в боях. Сойдите с корабля через грузовую консоль по прибытии."))
		payload = passenger
	else if(kind == "heavy")
		payload = new /obj/structure/shipping_container/freight_contract(tile)
	else
		payload = new /obj/structure/closet/crate/freight_contract(tile)
	if(QDELETED(payload) || QDELETED(ship) || QDELETED(navigation) || get_hull() != hull || current_outpost(navigation) != source_name || !ship.find_freight_offer(offer_id))
		if(payload && !isliving(payload))
			qdel(payload)
		return
	if(!isliving(payload))
		payload.name = "[payload.name] — [destination_name]"
	var/datum/overmap_freight_contract/contract = new(ship, sector, source_name, destination_name, kind, reward, payload)
	if(QDELETED(contract) || !ship.consume_freight_offer(offer_id))
		if(!isliving(payload))
			qdel(payload)
		qdel(contract)
		return
	ship.freight_next_offer = world.time + 30 SECONDS
	to_chat(user, span_notice("Контракт принят: [destination_name], [reward] кредитов. Срок: 30 минут."))

/datum/outfit/freight_passenger
	name = "Civilian freight passenger"
	uniform = /obj/item/clothing/under/color/grey
	shoes = /obj/item/clothing/shoes/sneakers/black

/// Passengers leave alive on a clear public floor by a terminal of the receiving hub.
/obj/machinery/computer/camera_advanced/freight_contract/proc/passenger_exit(datum/overmap/navigation/space/navigation)
	var/level = navigation.docked?.berth?.z
	var/obj/machinery/computer/trade_hub/terminal = overmap_freight_terminal_at_level(level)
	if(!terminal || !terminal.is_operational || terminal.panel_open)
		return null
	var/obj/machinery/trade_hub_core/core = overmap_freight_core_at_level(level)
	if(!core?.is_operational || terminal.get_core() != core)
		return null
	for(var/turf/tile in range(1, terminal))
		if(get_area(tile) == get_area(terminal) && overmap_freight_clear_tile(tile))
			return tile
	return null

/obj/machinery/computer/camera_advanced/freight_contract/proc/deliver_contract(mob/living/user, contract_id, turf/selected_tile)
	var/turf/tile = selected_tile || get_turf(eyeobj)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/datum/overmap/navigation/space/navigation = ship?.navigation
	if(!operator_valid(user, tile) || !ship)
		return
	var/destination_name = current_outpost(navigation)
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return
	ship.prune_freight_contracts()
	for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts.Copy())
		if((contract_id && REF(contract) != contract_id) || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.settling || contract.destination_name != destination_name || contract.sector_ref?.resolve() != navigation.sector)
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		if(!payload || !freight_payload_at(payload, tile) || !contract.check_validity())
			continue
		contract.settling = TRUE
		if(isliving(payload))
			var/mob/living/passenger = payload
			var/turf/exit_tile = passenger_exit(navigation)
			if(!exit_tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
				contract.settling = FALSE
				to_chat(user, span_warning("Пассажир должен быть в сознании, свободен и иметь место для высадки."))
				return
			var/consent = tgui_alert(passenger, "Высадиться на узле [destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
			if(QDELETED(contract))
				return
			if(consent != "Да" || QDELETED(navigation) || !operator_valid(user, tile) || get_hull() != hull || current_outpost(navigation) != destination_name || contract.sector_ref?.resolve() != navigation.sector || !contract.check_validity() || passenger.loc != tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled || !overmap_freight_clear_tile(exit_tile) || passenger_exit(navigation) != exit_tile)
				contract.settling = FALSE
				return
			passenger.forceMove(exit_tile)
			if(passenger.loc != exit_tile || !contract.complete())
				contract.settling = FALSE
				return
		else
			if(length(payload.contents))
				contract.fail("В транспортный груз добавлены посторонние предметы")
				to_chat(user, span_warning("Груз загрязнён посторонними предметами. Контракт провален."))
				return
			if(istype(payload, /obj/structure/shipping_container/freight_contract))
				for(var/turf/part in payload.locs)
					if(!(get_area(part) in hull.shuttle_areas))
						contract.fail("Контейнер покинул грузовой отсек")
						return
			if(!contract.complete())
				contract.settling = FALSE
				return
			qdel(payload)
		var/reward = contract.reward
		trade_hub_give_cash(user, get_turf(src), reward)
		to_chat(user, span_notice("Доставка завершена. Репутация [contract.source_name] повышена. Выплачено [reward] кредитов."))
		return
	to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))


/datum/action/innate/freight_contract_offer
	name = "Транспортные контракты"
	button_icon = 'icons/mob/actions/actions_silicon.dmi'
	button_icon_state = "slime_down"

/datum/action/innate/freight_contract_offer/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.ui_interact(owner)

/datum/action/innate/freight_contract_delivery
	name = "Сдать груз / высадить пассажира"
	button_icon = 'icons/mob/actions/actions_silicon.dmi'
	button_icon_state = "slime_up"

/datum/action/innate/freight_contract_delivery/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.deliver_contract(owner)

/datum/action/innate/freight_reputation
	name = "Репутация корпораций"
	button_icon = 'icons/mob/actions/actions_silicon.dmi'
	button_icon_state = "camera_jump"

/datum/action/innate/freight_reputation/Activate()
	var/obj/machinery/computer/camera_advanced/freight_contract/console = target
	if(istype(console) && isliving(owner))
		console.open_reputation(owner)

/proc/overmap_freight_corporations()
	var/static/list/corporations = list(
		"Концерн Sable",
		"Зелёная Экспансия",
		"Ol Corp",
		"Верфи Зувийена",
		"WitherVit",
		"Donk Co.",
		"Interdyne Pharmaceutics",
		"Nanotrasen",
	)
	return corporations

/proc/overmap_freight_is_corporation(corporation)
	return istext(corporation) && (corporation in overmap_freight_corporations())

/proc/overmap_freight_offer_count(reputation)
	if(reputation >= 80)
		return 5
	if(reputation >= 60)
		return 4
	if(reputation >= 40)
		return 3
	if(reputation >= 20)
		return 2
	return 1

/proc/overmap_freight_reputation_tier(reputation)
	if(reputation >= 80)
		return "Приоритетный партнёр"
	if(reputation >= 60)
		return "Надёжный перевозчик"
	if(reputation >= 40)
		return "Нейтральные отношения"
	if(reputation >= 20)
		return "Низкое доверие"
	return "Нежелательный перевозчик"

/proc/freight_payload_on_hull(atom/movable/payload, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(payload) || QDELETED(hull))
		return FALSE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		if(!length(container.locs))
			return FALSE
		for(var/turf/part in container.locs)
			if(!(get_area(part) in hull.shuttle_areas))
				return FALSE
		return TRUE
	return get_area(payload) in hull.shuttle_areas

/proc/overmap_freight_reward(kind)
	switch(kind)
		if("crate")
			return 500
		if("heavy")
			return 1200
		if("passenger")
			return 800
	return 0

/proc/freight_payload_at(atom/movable/payload, turf/tile)
	if(!payload || !tile || !isturf(payload.loc))
		return FALSE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		return tile in payload.locs
	return payload.loc == tile

/obj/machinery/computer/camera_advanced/freight_contract/ui_status(mob/user, datum/ui_state/state)
	if(!isliving(user) || !operator_valid(user, get_turf(eyeobj)))
		return UI_CLOSE
	return UI_INTERACTIVE

/obj/machinery/computer/camera_advanced/freight_contract/ui_interact(mob/user, datum/tgui/ui)
	if(ui_status(user, ui_state(user)) != UI_INTERACTIVE)
		return
	. = ..()
	open_freight_window(user, "FreightContracts", "Транспортные контракты")

/// A single machinery source can host both the manifest and the separate reputation window.
/obj/machinery/computer/camera_advanced/freight_contract/proc/open_freight_window(mob/user, interface, title)
	if(ui_status(user, ui_state(user)) < UI_UPDATE)
		return null
	var/datum/tgui/ui
	for(var/datum/tgui/open_ui as anything in open_uis)
		if(open_ui.user == user && open_ui.interface == interface)
			ui = open_ui
			break
	if(ui)
		ui.process_status()
		if(ui.status <= UI_CLOSE)
			ui.close()
			ui = null
		else
			ui.send_update()
			return ui
	ui = new(user, src, interface, title)
	ui.window_key = "[REF(src)]-[interface]"
	if(!ui.open())
		qdel(ui)
		return null
	return ui

/obj/machinery/computer/camera_advanced/freight_contract/ui_data(mob/user)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/datum/overmap/navigation/space/navigation = ship?.navigation
	var/turf/tile = get_turf(eyeobj)
	var/source_name = current_outpost(navigation)
	var/list/offers = list()
	var/list/contracts = list()
	var/list/reputation = list()
	var/active_count = 0
	if(ship && operator_valid(user, tile))
		ship.prune_freight_contracts()
		active_count = ship.active_freight_contract_count()
		reputation = ship.freight_reputation_data()
		if(source_name)
			if(ship.freight_offer_board_needs_refresh(source_name))
				ship.refresh_freight_offer_board(source_name, available_destinations(navigation, source_name))
			var/clear_small = placement_clear(tile, "crate")
			var/clear_heavy = clear_small && placement_clear(tile, "heavy")
			for(var/list/offer as anything in ship.freight_offer_board)
				offers += list(list(
					"id" = offer["id"],
					"destination" = offer["destination"],
					"kind" = offer["kind"],
					"reward" = offer["reward"],
					"ready" = (offer["kind"] == "heavy" ? clear_heavy : clear_small),
				))
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			var/atom/movable/payload = contract.payload_ref?.resolve()
			var/selected = payload && freight_payload_at(payload, tile)
			contracts += list(list(
				"id" = REF(contract),
				"name" = payload?.name || contract.payload_name,
				"destination" = contract.destination_name,
				"source" = contract.source_name,
				"kind" = contract.kind,
				"reward" = contract.reward,
				"seconds" = max(0, ceil((contract.deadline - world.time) / (1 SECONDS))),
				"selected" = selected,
				"status" = contract.status,
				"failure_reason" = contract.failure_reason,
				"ready" = contract.status == FREIGHT_CONTRACT_ACTIVE && selected && !contract.settling && source_name == contract.destination_name && contract.sector_ref?.resolve() == navigation.sector,
			))
	return list(
		"outpost" = source_name,
		"tile" = tile ? "[tile.x], [tile.y]" : null,
		"pending" = !!ship?.freight_pending,
		"cooldown" = ship ? max(0, ceil((ship.freight_next_offer - world.time) / (1 SECONDS))) : 0,
		"limit" = 4,
		"active_count" = active_count,
		"offers" = offers,
		"contracts" = contracts,
		"reputation" = reputation,
	)

/obj/machinery/computer/camera_advanced/freight_contract/proc/open_reputation(mob/user)
	if(!operator_valid(user, get_turf(eyeobj)))
		return
	return open_freight_window(user, "FreightReputation", "Репутация корпораций")

/obj/machinery/computer/camera_advanced/freight_contract/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(..())
		return TRUE
	var/mob/living/user = ui.user
	var/turf/tile = get_turf(eyeobj)
	if(!operator_valid(user, tile))
		return FALSE
	switch(action)
		if("accept")
			if(params["tile"] != "[tile.x], [tile.y]" || !istext(params["id"]))
				return TRUE
			INVOKE_ASYNC(src, PROC_REF(choose_contract), user, params["id"], tile)
			return TRUE
		if("deliver")
			if(params["tile"] != "[tile.x], [tile.y]" || !istext(params["id"]))
				return TRUE
			INVOKE_ASYNC(src, PROC_REF(deliver_contract), user, params["id"], tile)
			return TRUE
		if("reputation")
			open_reputation(user)
			return TRUE
	return FALSE

/obj/machinery/computer/camera_advanced/freight_contract/GrantActions(mob/living/user)
	. = ..()
	RegisterSignal(user, COMSIG_MOB_CTRL_CLICKED, PROC_REF(select_freight_tile))

/obj/machinery/computer/camera_advanced/freight_contract/remove_eye_control(mob/living/user)
	if(user)
		UnregisterSignal(user, COMSIG_MOB_CTRL_CLICKED)
	return ..()

/obj/machinery/computer/camera_advanced/freight_contract/proc/select_freight_tile(mob/living/user, atom/target)
	SIGNAL_HANDLER
	if(operator_valid(user, get_turf(eyeobj)))
		var/turf/tile = get_turf(target)
		if(camera_covers(tile))
			eyeobj.setLoc(tile, TRUE)
	return COMSIG_MOB_CANCEL_CLICKON

#undef FREIGHT_CONTRACT_ACTIVE
#undef FREIGHT_CONTRACT_FAILED
#undef FREIGHT_CONTRACT_COMPLETED
#undef FREIGHT_CONTRACT_HISTORY
#undef FREIGHT_REPUTATION_NEUTRAL
#undef FREIGHT_REPUTATION_SUCCESS
#undef FREIGHT_REPUTATION_FAILURE
#undef FREIGHT_OFFER_REFRESH
