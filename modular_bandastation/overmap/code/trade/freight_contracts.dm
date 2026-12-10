#define FREIGHT_CONTRACT_ACTIVE "active"
#define FREIGHT_CONTRACT_FAILED "failed"
#define FREIGHT_CONTRACT_COMPLETED "completed"
#define FREIGHT_CONTRACT_HISTORY (5 MINUTES)
#define FREIGHT_REPUTATION_NEUTRAL 50
#define FREIGHT_REPUTATION_SUCCESS 10
#define FREIGHT_REPUTATION_FAILURE 15
#define FREIGHT_OFFER_REFRESH (5 MINUTES)
#define FREIGHT_AUDIT_INTERVAL (2 SECONDS)

/// Freight state belongs to the registered hull and survives console/user changes.
/datum/overmap/ship
	var/list/freight_contracts = list()
	var/freight_pending = FALSE
	var/freight_passenger_retry_at = 0
	var/list/freight_reservations = list()
	var/freight_next_offer = 0
	var/list/freight_reputation = list()
	var/list/freight_completed_by_corporation = list()
	var/list/freight_failed_by_corporation = list()
	var/list/freight_last_change_by_corporation = list()
	var/list/freight_camera_refs = list()
	var/list/freight_camera_scan_retry = list()
	var/list/freight_offer_boards = list()
	var/list/freight_route_cache = list()
	var/list/freight_route_cache_until = list()
	var/freight_offer_serial = 0
	var/freight_reservation_serial = 0

/datum/overmap/ship/proc/freight_reputation_for(corporation)
	if(!overmap_freight_is_corporation(corporation))
		return FREIGHT_REPUTATION_NEUTRAL
	if(isnull(freight_reputation[corporation]))
		freight_reputation[corporation] = FREIGHT_REPUTATION_NEUTRAL
	return clamp(freight_reputation[corporation], 0, 100)

/datum/overmap/ship/proc/adjust_freight_reputation(corporation, amount, reason)
	if(!overmap_freight_is_corporation(corporation) || !amount)
		return freight_reputation_for(corporation)
	var/old_value = freight_reputation_for(corporation)
	var/new_value = clamp(old_value + amount, 0, 100)
	if(amount > 0)
		var/completed_count = freight_completed_by_corporation[corporation]
		freight_completed_by_corporation[corporation] = (isnull(completed_count) ? 0 : completed_count) + 1
	else
		var/failed_count = freight_failed_by_corporation[corporation]
		freight_failed_by_corporation[corporation] = (isnull(failed_count) ? 0 : failed_count) + 1
	var/applied_delta = new_value - old_value
	freight_last_change_by_corporation[corporation] = list(
		"delta" = applied_delta,
		"reason" = reason,
		"time" = world.time,
	)
	if(!applied_delta)
		return new_value
	freight_reputation[corporation] = new_value
	var/hull_name = port ? port.name : "unknown hull"
	log_game("Freight reputation for [corporation] on [hull_name] changed by [applied_delta] to [new_value]: [reason]")
	return new_value

/datum/overmap/ship/proc/freight_reputation_data()
	var/list/result = list()
	for(var/corporation in overmap_freight_corporations())
		var/list/last_change = freight_last_change_by_corporation[corporation]
		var/reputation = freight_reputation_for(corporation)
		var/completed_count = freight_completed_by_corporation[corporation]
		var/failed_count = freight_failed_by_corporation[corporation]
		if(isnull(completed_count))
			completed_count = 0
		if(isnull(failed_count))
			failed_count = 0
		result += list(list(
			"name" = corporation,
			"value" = reputation,
			"tier" = overmap_freight_reputation_tier(reputation),
			"completed" = completed_count,
			"failed" = failed_count,
			"last_delta" = last_change?["delta"],
			"last_reason" = last_change?["reason"],
		))
	return result

/datum/overmap/ship/proc/active_freight_contract_count()
	var/active_count = 0
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.status == FREIGHT_CONTRACT_ACTIVE)
			active_count++
	return active_count

/// Keep an independently timed, stable candidate order for each corporation.
/// A reputation change adjusts the visible budget, not the random order or consumed IDs.
/datum/overmap/ship/proc/freight_board_reserved(corporation)
	for(var/id in freight_reservations)
		var/list/reservation = freight_reservations[id]
		if(reservation["source"] == corporation)
			return TRUE
	return FALSE

/datum/overmap/ship/proc/freight_board(corporation)
	var/list/board = freight_offer_boards[corporation]
	if(board && (world.time < board["refresh_at"] || freight_board_reserved(corporation)))
		return board
	if(!overmap_freight_is_corporation(corporation))
		return null
	var/list/candidates = list()
	for(var/destination in overmap_freight_corporations())
		if(destination == corporation)
			continue
		for(var/kind in list("crate", "heavy", "passenger"))
			freight_offer_serial++
			candidates += list(list(
				"id" = "[REF(src)]-freight-[freight_offer_serial]",
				"destination" = destination,
				"kind" = kind,
				"reward" = overmap_freight_reward(kind),
			))
	shuffle_inplace(candidates)
	board = list("offers" = candidates, "used" = 0, "refresh_at" = world.time + FREIGHT_OFFER_REFRESH)
	freight_offer_boards[corporation] = board
	return board

/// Project a stable board onto the presently usable routes. The first available ordinary
/// crate is always included, even at zero standing. Reservations consume offer budget.
/datum/overmap/ship/proc/visible_freight_offers(corporation, list/routes)
	var/list/result = list()
	var/list/board = freight_board(corporation)
	if(!board)
		return result
	var/list/pool = board["offers"]
	var/budget = max(0, overmap_freight_offer_count(freight_reputation_for(corporation)) - board["used"])
	if(!budget)
		return result
	for(var/list/offer as anything in pool)
		if(offer["kind"] == "crate" && (offer["destination"] in routes) && !freight_reservations[offer["id"]])
			result += list(offer)
			break
	for(var/list/offer as anything in pool)
		if(length(result) >= budget)
			break
		if(!(offer["destination"] in routes) || (offer in result) || freight_reservations[offer["id"]])
			continue
		result += list(offer)
	// Pending offers count against the budget even though they are no longer displayed.
	var/reserved_count = 0
	for(var/id in freight_reservations)
		var/list/reservation = freight_reservations[id]
		if(reservation["source"] == corporation)
			reserved_count++
	var/remaining = max(0, budget - reserved_count)
	if(length(result) > remaining)
		result.Cut(remaining + 1)
	return result

/datum/overmap/ship/proc/consume_freight_offer(corporation, offer_id)
	var/list/board = freight_offer_boards[corporation]
	var/list/pool = board?["offers"]
	if(!length(pool))
		return FALSE
	for(var/index in 1 to length(pool))
		var/list/offer = pool[index]
		if(offer["id"] == offer_id)
			pool.Cut(index, index + 1)
			board["used"]++
			return TRUE
	return FALSE

/datum/overmap/ship/proc/freight_tile_reserved(turf/tile, kind, except_id)
	if(!tile)
		return TRUE
	var/end_x = tile.x + (kind == "heavy" ? 2 : 0)
	for(var/id in freight_reservations)
		if(id == except_id)
			continue
		var/list/reservation = freight_reservations[id]
		var/turf/other = reservation["tile"]
		if(other && other.z == tile.z && other.y == tile.y && other.x <= end_x && tile.x <= other.x + (reservation["kind"] == "heavy" ? 2 : 0))
			return TRUE
	return FALSE

/datum/overmap/ship/proc/reserve_freight_offer(corporation, list/offer, turf/tile)
	var/id = offer["id"]
	var/kind = offer["kind"]
	if(freight_reservations[id] || freight_tile_reserved(tile, kind) || active_freight_contract_count() + length(freight_reservations) >= 4)
		return FALSE
	if(kind == "passenger" && (freight_pending || world.time < freight_passenger_retry_at))
		return FALSE
	var/token = ++freight_reservation_serial
	freight_reservations[id] = list("source" = corporation, "tile" = tile, "kind" = kind, "token" = token, "timer" = addtimer(CALLBACK(src, PROC_REF(expire_freight_reservation), id, token), 2 MINUTES, TIMER_STOPPABLE))
	if(kind == "passenger")
		freight_pending = TRUE
	return TRUE

/datum/overmap/ship/proc/expire_freight_reservation(offer_id, token)
	var/list/reservation = freight_reservations[offer_id]
	if(reservation && reservation["token"] == token)
		reservation["timer"] = null
		release_freight_offer(offer_id, FALSE, token)

/datum/overmap/ship/proc/release_freight_offer(offer_id, success, token)
	var/list/reservation = freight_reservations[offer_id]
	if(!reservation || (!isnull(token) && reservation["token"] != token))
		return
	if(reservation["timer"])
		deltimer(reservation["timer"])
	if(reservation["kind"] == "passenger")
		freight_pending = FALSE
		if(!success)
			freight_passenger_retry_at = world.time + (1 MINUTES)
	freight_reservations -= offer_id

/// Generated passenger ghost roles must never become free ransom or export income.
/mob/living
	var/freight_contract_passenger = FALSE

/// Identity is permanent, including after the contract history has expired.
/proc/overmap_freight_export_cargo(atom/candidate)
	return istype(candidate, /obj/structure/closet/crate/freight_contract) || istype(candidate, /obj/structure/shipping_container/freight_contract)

/// Do not let a recursive or single-object export delete a passenger via their holder.
/proc/overmap_freight_protected_passenger_inside(atom/candidate)
	if(isliving(candidate))
		var/mob/living/passenger = candidate
		if(passenger.freight_contract_passenger)
			return TRUE
	if(!length(candidate?.contents))
		return FALSE
	for(var/mob/living/passenger as anything in candidate.get_all_contents_type(/mob/living))
		if(passenger.freight_contract_passenger)
			return TRUE
	return FALSE

/datum/overmap_freight_contract
	var/datum/weakref/ship_ref
	var/datum/weakref/sector_ref
	var/datum/weakref/payload_ref
	var/destination_name
	var/source_name
	var/payload_name
	var/reward
	var/kind
	var/deadline
	var/resolved_at
	var/status = FREIGHT_CONTRACT_ACTIVE
	var/failure_reason
	/// Registered before possession, but not settleable until acceptance commits.
	var/accepting = FALSE
	var/settling = FALSE
	var/handing_off = FALSE
	var/deadline_timer
	var/audit_timer
	var/history_timer

/datum/overmap_freight_contract/New(datum/overmap/ship/ship, datum/overmap/sector/space/sector, source_name, destination_name, kind, reward, atom/movable/payload, deferred = FALSE)
	. = ..()
	accepting = deferred
	ship_ref = WEAKREF(ship)
	sector_ref = WEAKREF(sector)
	payload_ref = WEAKREF(payload)
	src.source_name = source_name
	src.destination_name = destination_name
	src.kind = kind
	src.reward = reward
	payload_name = payload?.name
	deadline = world.time + 30 MINUTES
	ship.freight_contracts += src
	RegisterSignal(ship, COMSIG_QDELETING, PROC_REF(ship_deleted))
	if(payload)
		RegisterSignal(payload, COMSIG_QDELETING, PROC_REF(payload_deleted))
		RegisterSignal(payload, COMSIG_MOVABLE_MOVED, PROC_REF(payload_moved))
		if(isliving(payload))
			var/mob/living/passenger = payload
			passenger.freight_contract_passenger = TRUE
			RegisterSignal(payload, COMSIG_LIVING_DEATH, PROC_REF(passenger_died))
		else if(istype(payload, /obj/structure/shipping_container/freight_contract))
			RegisterSignal(payload, COMSIG_ATOM_INTEGRITY_CHANGED, PROC_REF(container_damaged))
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		crate.freight_contract_ref = WEAKREF(src)
	else if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		container.freight_contract_ref = WEAKREF(src)
	if(!accepting)
		start_freight_tracking()

/datum/overmap_freight_contract/proc/start_freight_tracking()
	if(deadline_timer || status != FREIGHT_CONTRACT_ACTIVE)
		return
	accepting = FALSE
	deadline = world.time + (30 MINUTES)
	deadline_timer = addtimer(CALLBACK(src, PROC_REF(expire)), 30 MINUTES, TIMER_STOPPABLE)
	schedule_audit()

/datum/overmap_freight_contract/Destroy()
	stop_tracking()
	if(history_timer)
		deltimer(history_timer)
		history_timer = null
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(ship)
		UnregisterSignal(ship, COMSIG_QDELETING)
		ship.freight_contracts -= src
	if(payload)
		if(istype(payload, /obj/structure/closet/crate/freight_contract))
			var/obj/structure/closet/crate/freight_contract/crate = payload
			if(IS_WEAKREF_OF(src, crate.freight_contract_ref))
				crate.freight_contract_ref = null
		else if(istype(payload, /obj/structure/shipping_container/freight_contract))
			var/obj/structure/shipping_container/freight_contract/container = payload
			if(IS_WEAKREF_OF(src, container.freight_contract_ref))
				container.freight_contract_ref = null
	return ..()

/datum/overmap_freight_contract/proc/ship_deleted(datum/overmap/ship/source)
	SIGNAL_HANDLER
	source.freight_contracts -= src
	qdel(src)

/datum/overmap_freight_contract/proc/payload_deleted(atom/source)
	SIGNAL_HANDLER
	fail("Груз уничтожен или потерян")

/// Only active contracts own timers. Movement is deferred because native shuttle moves
/// update the hull and its turfs in multiple steps; the periodic audit also sees
/// movement of a container holding a passenger.
/datum/overmap_freight_contract/proc/schedule_audit(delay = FREIGHT_AUDIT_INTERVAL)
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE || audit_timer)
		return
	audit_timer = addtimer(CALLBACK(src, PROC_REF(audit)), delay, TIMER_STOPPABLE)

/datum/overmap_freight_contract/proc/payload_moved(atom/movable/source)
	SIGNAL_HANDLER
	if(status != FREIGHT_CONTRACT_ACTIVE || handing_off)
		return
	if(check_validity())
		schedule_audit()

/datum/overmap_freight_contract/proc/container_damaged(atom/source, old_integrity, new_integrity)
	SIGNAL_HANDLER
	if(new_integrity <= source.max_integrity * 0.5)
		fail("Тяжёлый контейнер серьёзно повреждён")

/datum/overmap_freight_contract/proc/passenger_died(mob/living/source)
	SIGNAL_HANDLER
	fail("Пассажир погиб")

/datum/overmap_freight_contract/proc/expire()
	deadline_timer = null
	fail("Истёк срок доставки")

/datum/overmap_freight_contract/proc/audit()
	audit_timer = null
	if(check_validity())
		schedule_audit()

/datum/overmap_freight_contract/proc/stop_tracking()
	if(deadline_timer)
		deltimer(deadline_timer)
		deadline_timer = null
	if(audit_timer)
		deltimer(audit_timer)
		audit_timer = null
	var/atom/movable/payload = payload_ref?.resolve()
	if(payload)
		UnregisterSignal(payload, list(COMSIG_QDELETING, COMSIG_MOVABLE_MOVED, COMSIG_LIVING_DEATH, COMSIG_ATOM_INTEGRITY_CHANGED))

/datum/overmap_freight_contract/proc/finish_tracking()
	stop_tracking()
	history_timer = addtimer(CALLBACK(src, PROC_REF(expire_history)), FREIGHT_CONTRACT_HISTORY, TIMER_STOPPABLE)

/datum/overmap_freight_contract/proc/expire_history()
	history_timer = null
	qdel(src)

/datum/overmap_freight_contract/proc/check_validity()
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	if(world.time >= deadline)
		fail("Истёк срок доставки")
		return FALSE
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload))
		fail("Груз уничтожен или потерян")
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(passenger.stat == DEAD)
			fail("Пассажир погиб")
			return FALSE
	else if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		if(crate.seal_broken || crate.opened || crate.broken)
			fail("Груз вскрыт или повреждён")
			return FALSE
	else if(istype(payload, /obj/structure/shipping_container/freight_contract) && payload.get_integrity() <= payload.max_integrity * 0.5)
		fail("Тяжёлый контейнер серьёзно повреждён")
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(handing_off)
		return TRUE
	if(QDELETED(ship) || QDELETED(ship.port))
		fail("Корабль потерян")
		return FALSE
	// A material shipment cannot be put inside a container even during native movement.
	if(!isliving(payload) && !isturf(payload.loc))
		fail("Груз убран внутрь другого объекта")
		return FALSE
	// Only the native hull relocation can temporarily make deck ownership inconsistent.
	// Berth approach/departure delays and inter-sector chart jumps do not move physical turfs.
	if(ship.navigation?.relocating)
		return TRUE
	if(!freight_payload_on_hull(payload, ship.port))
		fail("Груз покинул корабль")
		return FALSE
	return TRUE

/datum/overmap_freight_contract/proc/valid()
	return check_validity()

/datum/overmap_freight_contract/proc/fail(reason)
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	status = FREIGHT_CONTRACT_FAILED
	failure_reason = reason
	resolved_at = world.time
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	ship?.adjust_freight_reputation(source_name, -FREIGHT_REPUTATION_FAILURE, reason)
	finish_tracking()
	ship?.notify_freight_crew("Контракт [payload_name] провален: [reason].")
	return TRUE

/datum/overmap_freight_contract/proc/complete()
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	status = FREIGHT_CONTRACT_COMPLETED
	resolved_at = world.time
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	ship?.adjust_freight_reputation(source_name, FREIGHT_REPUTATION_SUCCESS, "Доставка в [destination_name] завершена")
	finish_tracking()
	ship?.notify_freight_crew("Контракт [payload_name] завершён. Награда: [reward] кредитов.")
	return TRUE

/datum/overmap/ship/proc/notify_freight_crew(message)
	for(var/datum/weakref/mind_ref as anything in port?.away_crew)
		var/datum/mind/crew_mind = mind_ref.resolve()
		if(crew_mind?.away_mission_ship?.resolve() == port && crew_mind.current?.client)
			to_chat(crew_mind.current, span_notice(message))
	if(port?.shuttle_id == "overmap_cargo_s")
		for(var/datum/record/locked/record as anything in GLOB.manifest.locked)
			var/datum/mind/crew_mind = record.mind_ref?.resolve()
			if(crew_mind?.current?.client && !crew_mind.away_mission_ship && overmap_freight_crew_member(crew_mind, port))
				to_chat(crew_mind.current, span_notice(message))

/datum/overmap/ship/proc/prune_freight_contracts()
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if(contract.status == FREIGHT_CONTRACT_ACTIVE)
			contract.check_validity()
		else if(!isnull(contract.resolved_at) && world.time >= contract.resolved_at + FREIGHT_CONTRACT_HISTORY)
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
	if(contract?.fail("Груз вскрыт") && user)
		balloon_alert(user, "контракт провален")
		to_chat(user, span_warning("Пломба вскрыта. Контракт аннулирован, репутация отправителя снижена."))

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
	var/freight_cached_view
	var/turf/freight_cached_origin
	var/freight_cached_until = 0
	name = "камера грузового отсека"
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
	var/datum/weakref/session_hull_ref
	var/datum/weakref/session_camera_ref
	var/session_generation = 0
	var/datum/freight_reputation_view/reputation_view

/obj/machinery/computer/camera_advanced/freight_contract/Initialize(mapload)
	. = ..()
	actions += new /datum/action/innate/freight_contract_offer(src)
	actions += new /datum/action/innate/freight_contract_delivery(src)
	actions += new /datum/action/innate/freight_reputation(src)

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

/obj/machinery/computer/camera_advanced/freight_contract/proc/hull_docked_at_this_outpost(obj/docking_port/mobile/overmap_ship/hull)
	if(!istype(hull) || QDELETED(hull) || !hull.overmap_ship?.is_registered())
		return FALSE
	var/datum/overmap/navigation/space/navigation = hull.overmap_ship.navigation
	if(navigation?.vessel != hull || !overmap_freight_physical_dock(navigation) || navigation.docked.berth.z != z)
		return FALSE
	var/datum/overmap/sector/space/sector = navigation.sector
	return istype(sector) && overmap_freight_is_corporation(sector.trade_outpost_names?["[z]"])

/// A registered away-mission seat is authoritative. Cargo S is a station-owned supply shuttle
/// with no away roster; its mapped supply access corresponds to the supply department's jobs.
/proc/overmap_freight_crew_member(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	if(!crew_mind || QDELETED(hull))
		return FALSE
	if(crew_mind.away_mission_ship)
		return crew_mind.away_mission_ship.resolve() == hull && (WEAKREF(crew_mind) in hull.away_crew)
	return hull.shuttle_id == "overmap_cargo_s" && istype(crew_mind.assigned_role) && (/datum/job_department/cargo in crew_mind.assigned_role.departments_list)

/obj/machinery/computer/camera_advanced/freight_contract/proc/hull_contains(atom/position, obj/docking_port/mobile/overmap_ship/hull)
	var/turf/tile = get_turf(position)
	return tile && hull && hull.contains_deck(tile.z) && hull.shuttle_areas[get_area(tile)]

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_hull(mob/living/user)
	RETURN_TYPE(/obj/docking_port/mobile/overmap_ship)
	if(session_hull_ref)
		var/obj/docking_port/mobile/overmap_ship/pinned = session_hull_ref.resolve()
		if(pinned?.overmap_ship?.is_registered() && (hull_contains(src, pinned) || hull_docked_at_this_outpost(pinned)))
			return pinned
		return null
	var/obj/docking_port/mobile/overmap_ship/local_hull = linked_hull_ref?.resolve()
	if(local_hull?.overmap_ship?.is_registered() && hull_contains(src, local_hull))
		return local_hull
	linked_hull_ref = null
	// Only acquisition uses the linear native containment lookup; never rebind an active session.
	local_hull = SSshuttle.get_containing_shuttle(src)
	if(istype(local_hull) && local_hull.overmap_ship?.is_registered() && hull_contains(src, local_hull))
		linked_hull_ref = WEAKREF(local_hull)
		return local_hull
	if(!user?.mind)
		return null
	var/obj/docking_port/mobile/overmap_ship/crew_hull = user.mind.away_mission_ship?.resolve()
	if(crew_hull)
		return hull_docked_at_this_outpost(crew_hull) ? crew_hull : null
	var/obj/docking_port/mobile/overmap_ship/found
	// Typed iteration filters ordinary shuttles; never cast heterogeneous entries with as anything.
	for(var/obj/docking_port/mobile/overmap_ship/candidate in SSshuttle.mobile_docking_ports)
		if(!overmap_freight_crew_member(user.mind, candidate) || !hull_docked_at_this_outpost(candidate))
			continue
		if(found)
			return null
		found = candidate
	return found

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_cargo_camera(obj/docking_port/mobile/overmap_ship/hull = get_hull())
	RETURN_TYPE(/obj/machinery/camera/freight_contract)
	var/datum/overmap/ship/ship = hull?.overmap_ship
	if(!ship || !cargo_link)
		return null
	if(session_camera_ref)
		var/obj/machinery/camera/freight_contract/pinned = session_camera_ref.resolve()
		return pinned?.can_use() && pinned.cargo_link == cargo_link && hull_contains(pinned, hull) ? pinned : null
	var/datum/weakref/camera_ref = ship.freight_camera_refs[cargo_link]
	var/obj/machinery/camera/freight_contract/cached_camera = camera_ref?.resolve()
	if(cached_camera && cached_camera.can_use() && cached_camera.cargo_link == cargo_link && hull_contains(cached_camera, hull))
		return cached_camera
	ship.freight_camera_refs -= cargo_link
	if(world.time < ship.freight_camera_scan_retry[cargo_link])
		return null
	var/obj/machinery/camera/freight_contract/found
	for(var/obj/machinery/camera/freight_contract/camera as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/camera/freight_contract))
		if(camera.cargo_link != cargo_link || !hull_contains(camera, hull) || !camera.can_use())
			continue
		if(found)
			ship.freight_camera_scan_retry[cargo_link] = world.time + (2 SECONDS)
			return null
		found = camera
	if(found)
		ship.freight_camera_refs[cargo_link] = WEAKREF(found)
		ship.freight_camera_scan_retry -= cargo_link
	else
		ship.freight_camera_scan_retry[cargo_link] = world.time + (2 SECONDS)
	return found

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_access(mob/living/user, obj/docking_port/mobile/overmap_ship/hull)
	return istype(user) && user.client && Adjacent(user) && !panel_open && can_interact(user) && (!issilicon(user) || HAS_SILICON_ACCESS(user)) && overmap_freight_crew_member(user.mind, hull)

/obj/machinery/computer/camera_advanced/freight_contract/can_use(mob/living/user)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull(user)
	return operator_access(user, hull) && !!get_cargo_camera(hull)

/obj/machinery/computer/camera_advanced/freight_contract/process()
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!session_valid(current_user, hull, camera) || !camera_covers(get_turf(eyeobj), hull, camera))
		unset_machine()
		return PROCESS_KILL

/obj/machinery/computer/camera_advanced/freight_contract/CreateEye()
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera()
	if(!camera)
		return FALSE
	eyeobj = new /mob/eye/camera/remote/freight_contract(get_turf(camera), src)
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/attack_hand(mob/user, list/modifiers)
	if(current_user && !session_valid(current_user))
		unset_machine()
	if(current_user || !isliving(user))
		return
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull(user)
	if(!operator_access(user, hull))
		balloon_alert(user, "нет доступа экипажа")
		return
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!camera)
		balloon_alert(user, "грузовая камера недоступна")
		return
	session_hull_ref = WEAKREF(hull)
	session_camera_ref = WEAKREF(camera)
	session_generation++
	if(!eyeobj)
		eyeobj = new /mob/eye/camera/remote/freight_contract(get_turf(camera), src)
		SEND_SIGNAL(src, COMSIG_ADVANCED_CAMERA_EYE_CREATED, eyeobj)
	eyeobj.setLoc(get_turf(camera), TRUE)
	give_eye_control(user)
	if(!session_valid(user))
		unset_machine()
		return
	ui_interact(user)

/obj/machinery/computer/camera_advanced/freight_contract/proc/get_cached_camera_view(obj/machinery/camera/freight_contract/camera)
	var/turf/origin = get_turf(camera)
	if(camera.freight_cached_origin != origin || world.time >= camera.freight_cached_until)
		camera.freight_cached_view = camera.can_see()
		camera.freight_cached_origin = origin
		camera.freight_cached_until = world.time + (1 SECONDS)
	return camera.freight_cached_view

/obj/machinery/computer/camera_advanced/freight_contract/proc/camera_covers(turf/tile, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE, sight_tiles)
	if(!tile || !camera || !hull_contains(tile, hull) || tile.z != camera.z || get_area(tile) != get_area(camera))
		return FALSE
	if(tile == get_turf(camera))
		return TRUE
	if(isnull(sight_tiles))
		sight_tiles = fresh ? camera.can_see() : get_cached_camera_view(camera)
	return tile in sight_tiles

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
/proc/overmap_freight_clear_tile(turf/tile, atom/movable/except_payload)
	if(!istype(tile, /turf/open/floor) || tile.density)
		return FALSE
	for(var/atom/movable/occupant as anything in tile)
		if(occupant == except_payload)
			continue
		if(istype(occupant, /mob/eye) || iseffect(occupant) || isobserver(occupant) || istype(occupant, /obj/structure/cable) || (istype(occupant, /obj/machinery/atmospherics/pipe) && !occupant.density))
			continue
		if(ismob(occupant) || isobj(occupant))
			return FALSE
	// Multi-tile objects can overlap this turf without having their loc here.
	for(var/obj/structure/shipping_container/container in range(2, tile))
		if(container != except_payload && (tile in container.locs))
			return FALSE
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/placement_clear(turf/tile, kind, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE, anchor_checked = FALSE, sight_tiles, atom/movable/except_payload)
	if(!camera)
		return FALSE
	if(isnull(sight_tiles))
		sight_tiles = fresh ? camera.can_see() : get_cached_camera_view(camera)
	if(!anchor_checked && (!camera_covers(tile, hull, camera, fresh, sight_tiles) || !overmap_freight_clear_tile(tile, except_payload)))
		return FALSE
	if(kind != "heavy")
		return TRUE
	for(var/offset in 1 to 2)
		var/turf/part = locate(tile.x + offset, tile.y, tile.z)
		if(!camera_covers(part, hull, camera, fresh, sight_tiles) || !overmap_freight_clear_tile(part, except_payload))
			return FALSE
	return TRUE

/obj/machinery/computer/camera_advanced/freight_contract/proc/session_valid(mob/living/user, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull))
	return !QDELETED(src) && !QDELETED(user) && !QDELETED(eyeobj) && session_hull_ref && session_camera_ref && current_user == user && user.client?.eye == eyeobj && user.remote_control == eyeobj && operator_access(user, hull) && !!camera

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_valid(mob/living/user, turf/tile, obj/docking_port/mobile/overmap_ship/hull = get_hull(), obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull), fresh = FALSE)
	return session_valid(user, hull, camera) && get_turf(eyeobj) == tile && camera_covers(tile, hull, camera, fresh)

/// A weak cache avoids scanning every trade core on each TGUI refresh.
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

/// The passenger exit is resolved once per level and revalidated when used.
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

/// Use the completed native docking state, never radar selection or mere proximity.
/obj/machinery/computer/camera_advanced/freight_contract/proc/current_outpost(datum/overmap/navigation/space/navigation)
	if(!overmap_freight_physical_dock(navigation))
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

/obj/machinery/computer/camera_advanced/freight_contract/proc/available_destinations(datum/overmap/navigation/space/navigation, source_name)
	var/list/destinations = list()
	var/datum/overmap/sector/space/sector = navigation?.sector
	for(var/site_id in sector?.sites)
		var/datum/overmap/site/space/site = sector.sites[site_id]
		if(QDELETED(site?.berth) || site.failed || !navigation.vessel.permits_docking(site) || (site.berth_reservation && site.berth_reservation.ship != navigation))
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
			if(slot.active_berth || !slot.accepts(navigation.vessel))
				continue
		else if(site.berth.get_docked())
			continue
		destinations |= destination_name
	return destinations

/// Route checks are shared by consoles on the ship for display; acceptance always rechecks.
/obj/machinery/computer/camera_advanced/freight_contract/proc/freight_routes(datum/overmap/ship/ship, datum/overmap/navigation/space/navigation, corporation, fresh = FALSE)
	if(!fresh && world.time < ship.freight_route_cache_until[corporation])
		return ship.freight_route_cache[corporation]
	var/list/routes = available_destinations(navigation, corporation)
	ship.freight_route_cache[corporation] = routes
	ship.freight_route_cache_until[corporation] = world.time + (2 SECONDS)
	return routes

/obj/machinery/computer/camera_advanced/freight_contract/proc/choose_contract(mob/living/user, offer_id, turf/tile, requested_generation)
	if(!isnull(requested_generation) && requested_generation != session_generation)
		return
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/datum/overmap/navigation/space/navigation = ship?.navigation
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(!ship || !istext(offer_id) || !operator_valid(user, tile, hull, camera, TRUE))
		return
	var/source_name = current_outpost(navigation)
	if(!source_name)
		to_chat(user, span_warning("Для получения контракта требуется стыковка с действующим торговым узлом."))
		return
	if(world.time < ship.freight_next_offer)
		return
	var/list/routes = freight_routes(ship, navigation, source_name, TRUE)
	var/list/offer
	for(var/list/candidate as anything in ship.visible_freight_offers(source_name, routes))
		if(candidate["id"] == offer_id)
			offer = candidate
			break
	if(!offer || !placement_clear(tile, offer["kind"], hull, camera, TRUE) || !ship.reserve_freight_offer(source_name, offer, tile))
		to_chat(user, span_warning("Предложение, место погрузки или свободный слот недоступны."))
		return
	var/list/reservation = ship.freight_reservations[offer_id]
	var/token = reservation["token"]
	var/success = FALSE
	try
		success = finish_freight_accept(user, hull, ship, navigation, camera, source_name, offer, tile, session_generation, token)
	catch(var/exception/problem)
		if(!QDELETED(ship))
			ship.release_freight_offer(offer_id, FALSE, token)
		throw problem
	if(!QDELETED(ship))
		ship.release_freight_offer(offer_id, success, token)

/obj/machinery/computer/camera_advanced/freight_contract/proc/finish_freight_accept(mob/living/user, obj/docking_port/mobile/overmap_ship/hull, datum/overmap/ship/ship, datum/overmap/navigation/space/navigation, obj/machinery/camera/freight_contract/camera, source_name, list/offer, turf/tile, generation, token)
	var/offer_id = offer["id"]
	var/destination_name = offer["destination"]
	var/kind = offer["kind"]
	var/reward = offer["reward"]
	var/datum/overmap/sector/space/sector = navigation.sector
	var/list/reservation = ship.freight_reservations[offer_id]
	if(reservation?["token"] != token)
		return FALSE
	var/mob/dead/observer/chosen
	if(kind == "passenger")
		var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(question = "Отправиться пассажиром из [source_name] в [destination_name]?", role = ROLE_GHOST_ROLE, check_jobban = ROLE_GHOST_ROLE, poll_time = 20 SECONDS, role_name_text = "Пассажир торгового судна")
		var/list/eligible = list()
		for(var/mob/dead/observer/ghost in candidates)
			if(ghost.client && ghost.key)
				eligible += ghost
		if(!length(eligible))
			to_chat(user, span_warning("Никто из наблюдателей не принял роль пассажира. Повторите через минуту."))
			return FALSE
		chosen = pick(eligible)
	// The original session, reservation and physical route must survive every yielding step.
	if(QDELETED(ship) || QDELETED(navigation) || session_generation != generation || get_hull() != hull || get_cargo_camera(hull) != camera || !operator_valid(user, tile, hull, camera, TRUE) || navigation.sector != sector || current_outpost(navigation) != source_name || !(destination_name in freight_routes(ship, navigation, source_name, TRUE)) || ship.freight_reservations[offer_id] != reservation || !placement_clear(tile, kind, hull, camera, TRUE))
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
		if(!QDELETED(payload) && !QDELETED(ship) && !QDELETED(navigation) && session_generation == generation && get_hull() == hull && get_cargo_camera(hull) == camera && operator_valid(user, tile, hull, camera, TRUE) && navigation.sector == sector && current_outpost(navigation) == source_name && (destination_name in freight_routes(ship, navigation, source_name, TRUE)) && ship.freight_reservations[offer_id] == reservation && payload.loc == tile && placement_clear(tile, kind, hull, camera, TRUE, except_payload = payload))
			success = ship.commit_freight_payload(sector, source_name, offer, tile, token, payload, chosen)
	catch(var/exception/problem)
		discard_unowned_freight_payload(payload)
		throw problem
	if(!success)
		discard_unowned_freight_payload(payload)
		return FALSE
	if(isliving(payload) && !QDELETED(payload))
		to_chat(payload, span_boldnotice("Вы гражданский пассажир. Пункт назначения: [destination_name]. Договор не требует участия в боях. Сойдите с корабля через грузовую консоль по прибытии."))
	to_chat(user, span_notice("Контракт принят: [destination_name], [reward] кредитов. Срок: 30 минут."))
	return TRUE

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
	if(!core?.is_operational || core.panel_open || terminal.get_core() != core)
		return null
	for(var/turf/tile in range(1, terminal))
		if(get_area(tile) == get_area(terminal) && overmap_freight_clear_tile(tile))
			return tile
	return null

/obj/machinery/computer/camera_advanced/freight_contract/proc/deliver_contract(mob/living/user, contract_id, turf/selected_tile, requested_generation)
	if(!isnull(requested_generation) && requested_generation != session_generation)
		return
	var/turf/tile = selected_tile ? selected_tile : get_turf(eyeobj)
	var/obj/docking_port/mobile/overmap_ship/hull = get_hull()
	var/datum/overmap/ship/ship = hull?.overmap_ship
	var/datum/overmap/navigation/space/navigation = ship?.navigation
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	var/generation = session_generation
	if(!ship || !operator_valid(user, tile, hull, camera, TRUE))
		return
	var/destination_name = current_outpost(navigation)
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return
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
			var/consent
			try
				consent = tgui_alert(passenger, "Высадиться на узле [destination_name]?", "Прибытие", list("Да", "Нет"), timeout = 20 SECONDS)
			catch(var/exception/problem)
				if(!QDELETED(contract))
					contract.settling = FALSE
				throw problem
			if(QDELETED(contract))
				return
			if(consent != "Да" || QDELETED(passenger) || QDELETED(navigation) || session_generation != generation || get_hull() != hull || get_cargo_camera(hull) != camera || !operator_valid(user, tile, hull, camera, TRUE))
				contract.settling = FALSE
				return
			settle_freight_delivery(user, contract, navigation, tile, exit_tile)
		else
			settle_freight_delivery(user, contract, navigation, tile)
		return
	to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))

/// Server-side settlement shared by the material and consented passenger delivery paths.
/// The UI caller must first validate the live operator session and fresh camera visibility.
/obj/machinery/computer/camera_advanced/freight_contract/proc/settle_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	if(QDELETED(contract))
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

/obj/machinery/computer/camera_advanced/freight_contract/proc/commit_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile, turf/exit_tile)
	var/turf/counter = get_turf(src)
	if(!counter || QDELETED(navigation) || QDELETED(navigation.vessel) || contract.ship_ref?.resolve() != navigation.vessel.overmap_ship || contract.sector_ref?.resolve() != navigation.sector || current_outpost(navigation) != contract.destination_name || !contract.check_validity())
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(!freight_payload_at(payload, tile))
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(!exit_tile || passenger_exit(navigation) != exit_tile || !overmap_freight_clear_tile(exit_tile) || passenger.loc != tile || !passenger.client || IS_UNCONSCIOUS_OR_CRIT(passenger) || passenger.buckled)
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
		to_chat(user, span_warning("Груз загрязнён посторонними предметами. Контракт провален."))
		return FALSE
	if(!contract.complete())
		return FALSE
	// Mark the contract completed before creating the actual payout; a second call cannot pay again.
	trade_hub_give_cash(user, counter, contract.reward)
	if(!isliving(payload))
		qdel(payload)
	to_chat(user, span_notice("Доставка завершена. Репутация [contract.source_name] повышена. Выплачено [contract.reward] кредитов."))
	return TRUE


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
	var/turf/location = get_turf(payload)
	if(!location || !hull.contains_deck(location.z) || !hull.shuttle_areas[get_area(location)])
		return FALSE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		if(!length(container.locs))
			return FALSE
		for(var/turf/part in container.locs)
			if(!hull.contains_deck(part.z) || !hull.shuttle_areas[get_area(part)])
				return FALSE
	return TRUE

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
	if(!isliving(user) || !session_valid(user))
		return UI_CLOSE
	return UI_INTERACTIVE

/obj/machinery/computer/camera_advanced/freight_contract/ui_interact(mob/user, datum/tgui/ui)
	if(ui_status(user, ui_state(user)) != UI_INTERACTIVE)
		return
	. = ..()
	open_freight_window(user, "FreightContracts", "Транспортные контракты")

/// The cargo console owns only its contract window; reputation uses a separate datum.
/obj/machinery/computer/camera_advanced/freight_contract/proc/open_freight_window(mob/user, interface, title)
	if(ui_status(user, ui_state(user)) < UI_UPDATE)
		return null
	var/datum/tgui/ui
	for(var/datum/tgui/open_ui as anything in open_uis)
		if(QDELETED(open_ui) || open_ui.user != user || open_ui.interface != interface)
			continue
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
	var/active_count = 0
	var/obj/machinery/camera/freight_contract/camera = get_cargo_camera(hull)
	if(ship && operator_valid(user, tile, hull, camera))
		active_count = ship.active_freight_contract_count()
		if(source_name)
			var/list/board_offers = ship.visible_freight_offers(source_name, freight_routes(ship, navigation, source_name))
			if(length(board_offers))
				// operator_valid already checked the anchor visibility against this camera.
				var/clear_small = overmap_freight_clear_tile(tile)
				var/clear_heavy
				var/small_reserved = ship.freight_tile_reserved(tile, "crate")
				var/heavy_reserved
				for(var/list/offer as anything in board_offers)
					if(offer["kind"] == "heavy" && isnull(clear_heavy))
						clear_heavy = clear_small && placement_clear(tile, "heavy", hull, camera, anchor_checked = TRUE)
						heavy_reserved = ship.freight_tile_reserved(tile, "heavy")
					offers += list(list(
						"id" = offer["id"],
						"destination" = offer["destination"],
						"kind" = offer["kind"],
						"reward" = offer["reward"],
						"ready" = (offer["kind"] == "heavy" ? clear_heavy : clear_small) && !(offer["kind"] == "heavy" ? heavy_reserved : small_reserved) && (offer["kind"] != "passenger" || (!ship.freight_pending && world.time >= ship.freight_passenger_retry_at)),
					))
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(contract.accepting)
				continue
			var/atom/movable/payload = contract.payload_ref?.resolve()
			var/payload_display_name = payload ? payload.name : contract.payload_name
			var/selected = payload && freight_payload_at(payload, tile)
			contracts += list(list(
				"id" = REF(contract),
				"name" = payload_display_name,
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
		"reserved_count" = ship ? length(ship.freight_reservations) : 0,
		"passenger_cooldown" = ship ? max(0, ceil((ship.freight_passenger_retry_at - world.time) / (1 SECONDS))) : 0,
		"offers" = offers,
		"contracts" = contracts,
	)

/// Reputation has its own TGUI source: it never builds offers or scans cargo tiles.
/datum/freight_reputation_view
	var/datum/weakref/console_ref

/datum/freight_reputation_view/New(obj/machinery/computer/camera_advanced/freight_contract/console)
	. = ..()
	console_ref = WEAKREF(console)

/datum/freight_reputation_view/Destroy()
	SStgui.close_uis(src)
	console_ref = null
	return ..()

/datum/freight_reputation_view/ui_host(mob/user)
	return console_ref?.resolve()

/datum/freight_reputation_view/ui_state(mob/user)
	return GLOB.always_state

/datum/freight_reputation_view/ui_status(mob/user, datum/ui_state/state)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref?.resolve()
	return console?.session_valid(user) ? UI_INTERACTIVE : UI_CLOSE

/datum/freight_reputation_view/ui_interact(mob/user, datum/tgui/ui)
	if(ui_status(user) != UI_INTERACTIVE)
		return
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "FreightReputation", "Репутация корпораций")
		if(!ui.open())
			qdel(ui)

/datum/freight_reputation_view/ui_data(mob/user)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = console_ref?.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = console?.get_hull()
	if(!console || !console.session_valid(user, hull, console.get_cargo_camera(hull)))
		return list("reputation" = list())
	return list("reputation" = hull.overmap_ship.freight_reputation_data())

/obj/machinery/computer/camera_advanced/freight_contract/proc/open_reputation(mob/user)
	if(!session_valid(user))
		return
	if(!reputation_view)
		reputation_view = new(src)
	reputation_view.ui_interact(user)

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
			INVOKE_ASYNC(src, PROC_REF(choose_contract), user, params["id"], tile, session_generation)
			return TRUE
		if("deliver")
			if(params["tile"] != "[tile.x], [tile.y]" || !istext(params["id"]))
				return TRUE
			INVOKE_ASYNC(src, PROC_REF(deliver_contract), user, params["id"], tile, session_generation)
			return TRUE
		if("reputation")
			open_reputation(user)
			return TRUE
	return FALSE

/obj/machinery/computer/camera_advanced/freight_contract/GrantActions(mob/living/user)
	. = ..()
	RegisterSignal(user, COMSIG_MOB_CTRL_CLICKED, PROC_REF(select_freight_tile))
	RegisterSignal(user, COMSIG_MOB_LOGOUT, PROC_REF(operator_logout))

/obj/machinery/computer/camera_advanced/freight_contract/proc/operator_logout(mob/living/user)
	SIGNAL_HANDLER
	unset_machine()

/obj/machinery/computer/camera_advanced/freight_contract/unset_machine()
	if(current_user)
		remove_eye_control(current_user)
	else
		session_hull_ref = null
		session_camera_ref = null
		session_generation++
		QDEL_NULL(reputation_view)
	end_processing()

/obj/machinery/computer/camera_advanced/freight_contract/remove_eye_control(mob/living/user)
	if(user != current_user)
		return
	if(user)
		UnregisterSignal(user, list(COMSIG_MOB_CTRL_CLICKED, COMSIG_MOB_LOGOUT))
		for(var/datum/action/action as anything in actions)
			action.Remove(user)
	if(!QDELETED(eyeobj))
		eyeobj.assign_user(null)
	if(user && user.remote_control == eyeobj)
		user.remote_control = null
	if(user?.client && should_supress_view_changes)
		user.client.view_size.unsupress()
	current_user = null
	session_hull_ref = null
	session_camera_ref = null
	session_generation++
	SStgui.close_uis(src)
	QDEL_NULL(reputation_view)
	end_processing()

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
#undef FREIGHT_AUDIT_INTERVAL
