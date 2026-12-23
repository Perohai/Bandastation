/// Camera delivery is reserved for physical cargo. Passengers always use manual terminal handoff.
/datum/overmap/ship/proc/deliver_freight_contract(datum/freight_operation_session/session, contract_id, turf/tile)
	var/mob/living/user = session?.user_ref?.resolve()
	if(!istext(contract_id) || !length(contract_id) || !tile || QDELETED(session) || session.ship_ref?.resolve() != src || !session.is_valid(user, tile, TRUE, "DELIVER"))
		return FALSE
	if(!freight_has_permission(user.mind, "DELIVER"))
		to_chat(user, span_warning("Попросите капитана разрешить сдачу грузов в КПК."))
		return FALSE
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/destination_name = freight_current_outpost(TRUE)
	if(!destination_name)
		to_chat(user, span_warning("Сначала пристыкуйтесь к торговому узлу назначения."))
		return FALSE
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts.Copy())
		if(REF(contract) != contract_id || contract.manual_transport || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.settling || !contract.accepts_node(destination_name, navigation.sector))
			continue
		var/atom/movable/payload = contract.payload_ref?.resolve()
		// Fail closed if a passenger ever reaches the camera path; no mob is force-moved by this interface.
		if(!payload || isliving(payload) || !freight_payload_at(payload, tile) || !contract.check_validity())
			continue
		if(contract.incident_deadline)
			to_chat(user, span_warning(contract.incident_description()))
			return FALSE
		contract.settling = TRUE
		return settle_freight_delivery(session, user, contract, navigation, tile)
	if(user?.client)
		to_chat(user, span_warning("На выбранном тайле нет активного контракта для этого узла."))
	return FALSE

/// Settlement is ship-owned and independent of which UI requested the delivery.
/datum/overmap/ship/proc/settle_freight_delivery(datum/freight_operation_session/session, mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile)
	if(QDELETED(contract))
		return FALSE
	if(QDELETED(session) || !session.is_valid(user, tile, TRUE, "DELIVER"))
		contract.settling = FALSE
		return FALSE
	var/success = FALSE
	try
		success = commit_freight_delivery(user, contract, navigation, tile)
	catch(var/exception/problem)
		if(!QDELETED(contract))
			contract.settling = FALSE
			contract.check_validity()
		throw problem
	if(!QDELETED(contract))
		contract.settling = FALSE
	return success

/// Low-level camera commit accepts only non-living cargo payloads.
/datum/overmap/ship/proc/commit_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, datum/overmap/navigation/space/navigation, turf/tile)
	if(QDELETED(src) || QDELETED(contract) || contract.manual_transport || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || contract.ship_ref?.resolve() != src || !contract.accepts_node(freight_current_outpost(TRUE), navigation.sector) || contract.incident_deadline || !contract.check_validity())
		return FALSE
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(!payload || isliving(payload) || !freight_payload_at(payload, tile) || !freight_payload_on_hull(payload, port))
		return FALSE
	return finish_freight_cargo_delivery(user, contract, payload)

/// Both validated entry paths share the same cargo settlement. No yielding work here.
/datum/overmap/ship/proc/finish_freight_cargo_delivery(mob/living/user, datum/overmap_freight_contract/contract, atom/movable/payload)
	if(QDELETED(contract) || QDELETED(payload) || isliving(payload) || contract.payload_ref?.resolve() != payload)
		return FALSE
	if(overmap_freight_payload_has_unexpected_contents(payload))
		contract.fail("В транспортный груз добавлены посторонние предметы")
		if(user?.client)
			to_chat(user, span_warning("Груз загрязнён посторонними предметами. Контракт провален."))
		return FALSE
	if(!contract.complete(TRUE, user))
		return FALSE
	// The receiver consumes the packaging; the stamped waybill stays behind as paper.
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = contract.attached_freight_manifest()
	var/turf/drop_tile = get_turf(payload)
	if(manifest && drop_tile)
		manifest.forceMove(drop_tile)
	if(!QDELETED(payload))
		qdel(payload)
	return TRUE

/// Resolve one physical-dock snapshot for a manual delivery operation.
/datum/overmap/ship/proc/manual_freight_context(fresh = FALSE)
	var/datum/overmap/navigation/space/nav = navigation
	if(!is_registered() || !nav || nav.vessel != port || !overmap_freight_physical_dock(nav) || QDELETED(nav.docked?.berth))
		return null
	var/datum/overmap/sector/space/sector = nav.sector
	var/level = nav.docked.berth.z
	var/outpost = sector?.trade_outpost_names?["[level]"]
	if(!overmap_freight_is_corporation(outpost))
		return null
	var/list/infrastructure = overmap_freight_resolve_infrastructure(level, fresh)
	var/obj/machinery/trade_hub_core/core = infrastructure?["core"]
	var/obj/machinery/computer/trade_hub/terminal = infrastructure?["terminal"]
	if(!core?.is_operational || core.panel_open || !terminal?.is_operational || terminal.panel_open || terminal.get_core() != core)
		return null
	return list("outpost" = outpost, "core" = core, "terminal" = terminal, "level" = level, "sector" = sector)

/// Validate a resolved context without repeating global machine-list searches.
/datum/overmap/ship/proc/manual_freight_context_valid(list/terminal_context, obj/machinery/computer/trade_hub/terminal, destination_name)
	if(!islist(terminal_context) || QDELETED(terminal) || terminal_context["terminal"] != terminal)
		return FALSE
	var/datum/overmap/navigation/space/nav = navigation
	var/datum/overmap/sector/space/sector = terminal_context["sector"]
	var/obj/machinery/trade_hub_core/core = terminal_context["core"]
	var/level = terminal_context["level"]
	if(!is_registered() || !nav || nav.vessel != port || nav.sector != sector || QDELETED(nav.docked?.berth) || nav.docked.berth.z != level)
		return FALSE
	if(sector?.trade_outpost_names?["[level]"] != terminal_context["outpost"] || (destination_name && terminal_context["outpost"] != destination_name))
		return FALSE
	if(QDELETED(core) || !core.is_operational || core.panel_open || !terminal.is_operational || terminal.panel_open || terminal.get_core() != core)
		return FALSE
	return TRUE

/// The current physical trade terminal, independent of the onboard cargo camera.
/datum/overmap/ship/proc/manual_freight_terminal(fresh = FALSE)
	var/list/terminal_context = manual_freight_context(fresh)
	return terminal_context?["terminal"]

/// During berth manoeuvres the recorded dock remains authoritative until native relocation finishes.
/// Power loss must not make a physically present shipment disappear.
/datum/overmap/ship/proc/manual_freight_node(atom/movable/payload)
	var/datum/overmap/navigation/space/nav = navigation
	var/datum/overmap/sector/space/sector = nav?.sector
	var/turf/tile = get_turf(payload)
	if(!tile || istype(tile, /turf/open/space) || !sector || QDELETED(nav?.docked?.berth) || nav.vessel != port || tile.z != nav.docked.berth.z)
		return null
	if(!overmap_freight_physical_dock(nav) && !nav.berth_operation)
		return null
	// Transit across the physically docked node is valid even if its terminal is offline.
	// Delivery itself still requires the exact terminal area and one-tile proximity.
	var/area/tile_area = get_area(tile)
	for(var/obj/docking_port/mobile/other as anything in SSshuttle.mobile_docking_ports)
		if(other != port && other.shuttle_areas?[tile_area])
			return null
	var/node = sector.trade_outpost_names?["[tile.z]"]
	return overmap_freight_is_corporation(node) ? node : null

/// Conservative spawn envelope for an unprotected human. Values are in kPa and kelvin.
/proc/overmap_freight_passenger_air_safe(datum/gas_mixture/air)
	if(!air || air.volume <= 0)
		return FALSE
	var/pressure = air.return_pressure()
	if(pressure < 80 || pressure > 120 || air.temperature < 270 || air.temperature > 320)
		return FALSE
	var/partial_factor = R_IDEAL_GAS_EQUATION * air.temperature / air.volume
	var/oxygen_pressure = air.moles[/datum/gas/oxygen] * partial_factor
	if(oxygen_pressure < 16 || oxygen_pressure > 30 || air.moles[/datum/gas/carbon_dioxide] * partial_factor > 1)
		return FALSE
	for(var/gas_type in air.moles)
		if(gas_type in list(/datum/gas/oxygen, /datum/gas/nitrogen, /datum/gas/carbon_dioxide))
			continue
		if(air.moles[gas_type] * partial_factor > 0.05)
			return FALSE
	return TRUE

/// Small shipments use only free floor next to the actual terminal, never a shuttle tile.
/datum/overmap/ship/proc/manual_freight_spawn_valid(turf/tile, kind, except_id, atom/movable/except_payload, obj/machinery/computer/trade_hub/resolved_terminal)
	var/obj/machinery/computer/trade_hub/terminal = resolved_terminal ? resolved_terminal : manual_freight_terminal(TRUE)
	if(!tile || QDELETED(terminal) || get_area(tile) != get_area(terminal) || get_dist(tile, terminal) != 1 || !overmap_freight_clear_tile(tile, except_payload) || freight_tile_reserved(tile, kind, except_id))
		return FALSE
	if(kind == FREIGHT_KIND_PASSENGER && !overmap_freight_passenger_air_safe(tile.return_air()))
		return FALSE
	if(port.contains_deck(tile.z) && port.shuttle_areas[get_area(tile)])
		return FALSE
	return !SSshuttle.get_containing_shuttle(tile)

/datum/overmap/ship/proc/manual_freight_spawn_tile(kind, obj/machinery/computer/trade_hub/resolved_terminal)
	var/obj/machinery/computer/trade_hub/terminal = resolved_terminal ? resolved_terminal : manual_freight_terminal()
	if(!terminal)
		return null
	for(var/turf/tile in range(1, terminal))
		if(manual_freight_spawn_valid(tile, kind, resolved_terminal = terminal))
			return tile
	return null

/// A payload must have physically left its own ship and arrived at the local desk.
/datum/overmap/ship/proc/manual_freight_at_terminal(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, list/terminal_context)
	if(QDELETED(contract) || !contract.terminal_handoff_allowed || contract.ship_ref?.resolve() != src || !contract.accepts_node(terminal_context?["outpost"], navigation?.sector) || !manual_freight_context_valid(terminal_context, terminal, terminal_context["outpost"]))
		return FALSE
	return freight_payload_at_desk(contract.payload_ref?.resolve(), terminal, terminal_context)

/// Physical presence at a validated local desk is shared by delivery and independent escape.
/datum/overmap/ship/proc/freight_payload_at_desk(atom/movable/payload, obj/machinery/computer/trade_hub/terminal, list/terminal_context)
	if(QDELETED(payload) || !isturf(payload.loc) || freight_payload_on_hull(payload, port) || manual_freight_node(payload) != terminal_context["outpost"])
		return FALSE
	var/turf/tile = payload.loc
	if(!istype(payload, /obj/structure/shipping_container/freight_contract))
		return get_area(tile) == get_area(terminal) && get_dist(tile, terminal) == 1
	var/obj/structure/shipping_container/freight_contract/container = payload
	var/near_terminal = FALSE
	for(var/turf/occupied as anything in container.locs)
		// A partial overlap fails the all-on-hull check but is not a completed unload.
		if(port.contains_deck(occupied.z) && port.shuttle_areas[get_area(occupied)])
			return FALSE
		if(get_area(occupied) == get_area(terminal) && get_dist(occupied, terminal) == 1)
			near_terminal = TRUE
	return near_terminal

/datum/overmap/ship/proc/manual_freight_hostile_surrender_valid(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, list/terminal_context)
	if(QDELETED(contract))
		return FALSE
	if(!terminal_context)
		terminal_context = manual_freight_context(TRUE)
	if(!contract.hostile_passenger || contract.kind != FREIGHT_KIND_PASSENGER || !contract.manual_transport || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.incident_deadline || !manual_freight_at_terminal(contract, terminal, terminal_context))
		return FALSE
	var/mob/living/carbon/passenger = contract.payload_ref?.resolve()
	return istype(passenger) && passenger.handcuffed && passenger.stat != DEAD && contract.hostile_is_detained(passenger) && contract.check_validity()

/datum/overmap/ship/proc/complete_manual_hostile_surrender(datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, list/terminal_context)
	if(!manual_freight_hostile_surrender_valid(contract, terminal, console, terminal_context))
		return FALSE
	return contract.neutralize_hostile("Опасный пассажир сдан торговому узлу [contract.destination_name]", 0.5)

/datum/overmap/ship/proc/manual_freight_delivery_valid(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, list/terminal_context)
	if(QDELETED(contract) || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.incident_deadline)
		return FALSE
	if(!terminal_context)
		terminal_context = manual_freight_context(TRUE)
	if(console && (!console.base_session_valid(user) || console.freight_session.ship_ref?.resolve() != src))
		return FALSE
	var/atom/interaction_point = console ? console : terminal
	if(QDELETED(user) || !user.client || QDELETED(terminal) || QDELETED(interaction_point) || !interaction_point.Adjacent(user) || !user.can_perform_action(interaction_point) || !freight_has_permission(user.mind, "DELIVER") || !freight_has_permission(user.mind, "VIEW"))
		return FALSE
	if(contract.hostile_passenger)
		var/mob/living/passenger = contract.payload_ref?.resolve()
		if(contract.hostile_is_detained(passenger))
			return manual_freight_hostile_surrender_valid(contract, terminal, console, terminal_context)
	if(!contract.manual_passenger_handoff_ready())
		return FALSE
	return manual_freight_at_terminal(contract, terminal, terminal_context) && contract.check_validity()

/// Display only observable conditions. Cuffed passengers may be presented for surrender.
/datum/overmap_freight_contract/proc/public_handoff_ready()
	if(kind != FREIGHT_KIND_PASSENGER)
		return TRUE
	var/mob/living/carbon/passenger = payload_ref?.resolve()
	if(QDELETED(passenger) || passenger.stat == DEAD)
		return FALSE
	return (istype(passenger) && passenger.handcuffed) || (!passenger.buckled && (!passenger.client || !IS_UNCONSCIOUS_OR_CRIT(passenger)))

/// A disconnected passenger can be settled neutrally, but never removed from the world.
/// Hidden hostile status never changes public handoff readiness; role rules stay in settlement.
/datum/overmap_freight_contract/proc/manual_passenger_handoff_ready()
	if(kind != FREIGHT_KIND_PASSENGER)
		return TRUE
	var/mob/living/passenger = payload_ref?.resolve()
	if(QDELETED(passenger) || passenger.stat == DEAD || passenger.buckled)
		return FALSE
	if(!passenger.client)
		return TRUE
	return !IS_UNCONSCIOUS_OR_CRIT(passenger)

/// Neutral payment is not a successful voluntary handoff. It closes only the
/// transport obligation; the original passenger remains in the world, including on reconnect.
/// Hidden hostile passengers use the same public closure while secret objectives stay server-side.
/datum/overmap/ship/proc/settle_unconsented_passenger(datum/overmap_freight_contract/contract, mob/living/passenger, reason)
	if(QDELETED(contract) || QDELETED(passenger) || contract.kind != FREIGHT_KIND_PASSENGER || !contract.settling || contract.accepting || contract.reward_paid || contract.payload_ref?.resolve() != passenger)
		return FALSE
	// Unrated fare and no reputation change. The normal payment guard also prevents
	// simultaneous or repeated settlement of the same operation.
	contract.trip_rating = 0
	contract.trip_review = null
	if(!contract.pay_route_fare(src))
		return FALSE
	contract.trip_rating_locked = TRUE
	contract.status = FREIGHT_CONTRACT_NEUTRALIZED
	contract.failure_reason = reason
	contract.resolved_at = world.time
	contract.reputation_delta = neutralize_passenger_standing(reason)
	var/datum/antagonist/freight_agent/agent = contract.passenger_agent?.resolve()
	if(agent?.owner?.current == passenger && agent.arrival && (!agent.hostile || agent.mission?.completed))
		agent.arrival.completed = TRUE
	contract.finish_tracking()
	notify_freight_crew("[contract.payload_name]: [reason]. Перевозка закрыта без оценки, начислено [contract.reward] кр. (100% тарифа), репутация не изменена.", dispatch = TRUE)
	if(passenger.client)
		to_chat(passenger, span_notice("Перевозка оплачена и закрыта без оценки. Вы можете остаться на узле."))
	return TRUE

/// Manual settlement never forceMoves a passenger. The client may only request a contract
/// that is already physically present at the correct terminal.
/datum/overmap/ship/proc/deliver_manual_freight(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console)
	if(QDELETED(contract) || contract.settling)
		return FALSE
	var/list/terminal_context = manual_freight_context(TRUE)
	if(console)
		terminal = terminal_context?["terminal"]
	if(!terminal_context || !manual_freight_delivery_valid(user, contract, terminal, console, terminal_context))
		if(user?.client)
			to_chat(user, span_warning("Сдача недоступна: проверьте статус контракта, разрешения, узел и положение груза. Проверьте состояние пассажира и отстегните ремни."))
		return FALSE
	contract.settling = TRUE
	var/success = FALSE
	try
		success = finish_manual_freight_delivery(user, contract, terminal, console, terminal_context)
	catch(var/exception/problem)
		if(!QDELETED(contract))
			contract.settling = FALSE
			contract.consent_started_at = null
			contract.consent_grace_until = null
			contract.check_validity()
		throw problem
	if(!QDELETED(contract))
		contract.settling = FALSE
		contract.consent_started_at = null
		contract.consent_grace_until = null
		if(!success)
			contract.check_validity()
	if(!success && user?.client)
		to_chat(user, span_warning("Сдача не завершена. Проверьте состояние контракта и повторите попытку."))
	return success

/datum/overmap/ship/proc/finish_manual_freight_delivery(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, list/terminal_context)
	// deliver_manual_freight performed the synchronous validation immediately before entering this proc.
	var/atom/movable/payload = contract.payload_ref?.resolve()
	if(isliving(payload))
		return finish_manual_passenger_delivery(user, contract, terminal, console, payload, terminal_context)
	return finish_freight_cargo_delivery(user, contract, payload)

/datum/overmap/ship/proc/finish_hostile_prisoner_handoff(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, mob/living/passenger, list/terminal_context)
	if(!complete_manual_hostile_surrender(contract, terminal, console, terminal_context))
		to_chat(user, span_warning("Для сдачи опасного пассажира доставьте его к терминалу живым и в наручниках."))
		return FALSE
	if(!QDELETED(passenger))
		passenger.ghostize(FALSE, TRUE)
		qdel(passenger)
	to_chat(user, span_notice("Пленный передан торговому узлу. Начислена премия за задержание."))
	return TRUE

/// Consent and post-yield revalidation remain in one passenger-specific transaction.
/datum/overmap/ship/proc/finish_manual_passenger_delivery(mob/living/user, datum/overmap_freight_contract/contract, obj/machinery/computer/trade_hub/terminal, obj/machinery/computer/camera_advanced/freight_contract/console, mob/living/passenger, list/terminal_context)
	if(contract.hostile_passenger && contract.hostile_is_detained(passenger))
		return finish_hostile_prisoner_handoff(user, contract, terminal, console, passenger, terminal_context)
	if(!contract.manual_passenger_handoff_ready())
		return FALSE
	if(contract.hostile_mission_completed())
		contract.settling = FALSE
		if(contract.escape_hostile_passenger(passenger))
			return TRUE
		contract.settling = TRUE
		return settle_unconsented_passenger(contract, passenger, "Пассажир не подтвердил прибытие")
	var/datum/mind/passenger_mind = passenger.mind
	var/passenger_key = passenger.ckey
	if(!passenger.client)
		return settle_unconsented_passenger(contract, passenger, "Пассажир не подтвердил прибытие")
	// The physical handoff was validated above. Keep the original deadline intact;
	// allow only the existing 20-second prompt plus a small callback scheduling margin.
	if(world.time < contract.deadline)
		contract.consent_started_at = world.time
		contract.consent_grace_until = world.time + 25 SECONDS
	var/from_console = !isnull(console)
	var/datum/freight_operation_session/original_session = console?.freight_session
	var/datum/mind/operator_mind = user.mind
	var/consent = tgui_alert(passenger, "Вы прибыли на узел [contract.destination_name]. Можно остаться и оставить отзыв или завершить роль и перейти в наблюдатели. Без ответа вы останетесь на узле, рейс оплатят без оценки.", "Завершение перевозки", list("Остаться", "Остаться и оценить", "Завершить роль"), timeout = 20 SECONDS, force_tgui = TRUE)
	if(QDELETED(contract) || QDELETED(src) || QDELETED(passenger))
		return FALSE
	if(QDELETED(user) || user.mind != operator_mind)
		return FALSE
	if(from_console && (QDELETED(console) || QDELETED(original_session) || console.freight_session != original_session))
		return FALSE
	// Revalidate the exact passenger and physical destination after the prompt,
	// including on logout. An expired or moved shipment cannot be paid this way.
	terminal_context = manual_freight_context(TRUE)
	if(passenger.mind != passenger_mind || contract.payload_ref?.resolve() != passenger || !manual_freight_delivery_valid(user, contract, terminal, console, terminal_context))
		if(user?.client)
			to_chat(user, span_warning("Условия сдачи изменились. Подведите пассажира к терминалу и повторите запрос."))
		return FALSE
	if(contract.hostile_passenger && contract.hostile_is_detained(passenger))
		return finish_hostile_prisoner_handoff(user, contract, terminal, console, passenger, terminal_context)
	if(!passenger.client || passenger.ckey != passenger_key)
		return settle_unconsented_passenger(contract, passenger, "Подтверждение высадки не получено")
	if(consent != "Завершить роль" && consent != "Остаться и оценить")
		var/reason = consent == "Остаться" ? "Пассажир остался на узле" : "Пассажир не ответил на запрос"
		return settle_unconsented_passenger(contract, passenger, reason)
	if(!contract.complete(TRUE, user))
		return FALSE
	// Only explicit consent to leave the round permits removing the character.
	var/mob/reviewer = passenger
	if(consent == "Завершить роль" && !QDELETED(passenger))
		reviewer = passenger.ghostize(FALSE, TRUE)
		qdel(passenger)
	if(!QDELETED(reviewer))
		INVOKE_ASYNC(contract, TYPE_PROC_REF(/datum/overmap_freight_contract, collect_trip_review_after_delivery), reviewer, passenger_key)
	else
		contract.trip_rating_locked = TRUE
	return TRUE

/// A late crate has no active contract. Validate the original owner, sector, destination,
/// physical placement and delivery permission immediately before paying.
/datum/overmap/ship/proc/late_freight_at_terminal(obj/structure/closet/crate/freight_contract/crate, mob/living/operator, obj/machinery/computer/trade_hub/terminal, list/terminal_context)
	if(QDELETED(crate) || !crate.freight_late_intact() || QDELETED(operator) || !operator.client || QDELETED(terminal) || !terminal.Adjacent(operator) || !operator.can_perform_action(terminal))
		return FALSE
	if(!freight_has_permission(operator.mind, "DELIVER") || !freight_has_permission(operator.mind, "VIEW"))
		return FALSE
	var/list/claim = crate.freight_late_delivery
	var/datum/weakref/owner_ref = claim?["ship"]
	var/datum/weakref/sector_ref = claim?["sector"]
	if(!claim || owner_ref?.resolve() != src || !terminal_context || sector_ref?.resolve() != navigation?.sector || terminal_context["outpost"] != claim["destination"])
		return FALSE
	if(!manual_freight_context_valid(terminal_context, terminal, claim["destination"]))
		return FALSE
	return freight_payload_at_desk(crate, terminal, terminal_context)

/datum/overmap/ship/proc/deliver_late_freight(mob/living/operator, obj/structure/closet/crate/freight_contract/crate, obj/machinery/computer/trade_hub/terminal)
	var/list/terminal_context = manual_freight_context(TRUE)
	if(!late_freight_at_terminal(crate, operator, terminal, terminal_context))
		to_chat(operator, span_warning("Поздняя сдача недоступна. Проверьте пломбу, место доставки и разрешения."))
		return FALSE
	var/list/claim = crate.freight_late_delivery
	var/amount = claim["amount"]
	var/datum/bank_account/remote/account = get_freight_account()
	if(QDELETED(account) || !isnum(amount) || !IS_FINITE(amount) || amount <= 0)
		return FALSE
	var/balance_before = account.account_balance
	var/debt_before = account.account_debt
	var/operation_id = "[claim["number"]]-late"
	// Claim is consumed before payment. There is no sleep or input before the credit;
	// only an unsuccessful bank adjustment restores the claim.
	crate.clear_freight_late_delivery()
	if(!account.adjust_money(amount, "Поздняя сдача: [crate.name]", "freight_late", operator.real_name, claim["source"], claim["destination"], operation_id))
		crate.freight_late_delivery = claim
		freight_late_crates |= WEAKREF(crate)
		return FALSE
	record_freight_transaction(list(
		"time" = round_timestamp("hh:mm"),
		"type" = "freight_late",
		"contract" = crate.name,
		"source" = claim["source"],
		"destination" = claim["destination"],
		"amount" = amount,
		"posted_amount" = account.account_balance - balance_before,
		"balance" = account.account_balance,
		"debt_collected" = max(0, debt_before - account.account_debt),
		"debt_change" = account.account_debt - debt_before,
		"debt" = account.account_debt,
		"id" = operation_id,
	))
	var/datum/overmap_freight_contract/original = crate.freight_contract_ref?.resolve()
	if(original?.status == FREIGHT_CONTRACT_FAILED && original.operation_id == claim["number"])
		original.late_paid_amount = amount
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = crate.manifest?.resolve()
	var/turf/drop_tile = get_turf(crate)
	if(!QDELETED(manifest) && drop_tile)
		manifest.add_raw_text("<hr/><b>Поздняя сдача оплачена:</b> [amount] кр. (20% тарифа). Первоначальный контракт провален; репутация не восстановлена.", advanced_html = TRUE)
		manifest.update_appearance()
		manifest.forceMove(drop_tile)
	qdel(crate)
	var/message = "Просроченный ящик принят. Начислено [amount] кр. (20% тарифа); репутация не изменена."
	to_chat(operator, span_notice(message))
	notify_freight_crew(message, "VIEW", operator.mind, TRUE)
	return TRUE

/// The actual desk provides physical handover even when the ship camera or PDA is broken.
/obj/machinery/computer/trade_hub/examine(mob/user)
	. = ..()
	. += span_notice("Разместите груз или пассажира рядом с терминалом. Выберите «Сдать перевозку» или нажмите Alt+ЛКМ по терминалу.")

/obj/machinery/computer/trade_hub/click_alt(mob/user)
	if(!isliving(user))
		return ..()
	return choose_freight_handoff(user)

/obj/machinery/computer/trade_hub/proc/choose_freight_handoff(mob/living/operator)
	if(!isliving(operator) || !Adjacent(operator) || !operator.can_perform_action(src))
		return CLICK_ACTION_SUCCESS
	var/list/options = list()
	for(var/obj/docking_port/mobile/overmap_ship/hull in SSshuttle.mobile_docking_ports)
		var/datum/overmap/ship/ship = hull.overmap_ship
		if(!ship?.is_registered() || !ship.freight_has_permission(operator.mind, "DELIVER") || !ship.freight_has_permission(operator.mind, "VIEW"))
			continue
		var/list/terminal_context = ship.manual_freight_context()
		if(!terminal_context || terminal_context["terminal"] != src)
			continue
		for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
			if(contract.accepting || contract.settling || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.incident_deadline || !contract.public_handoff_ready() || !ship.manual_freight_at_terminal(contract, src, terminal_context))
				continue
			options["[hull.name]: [contract.payload_name] ([contract.operation_id])"] = contract
	// Check only crates in the terminal's immediate neighbourhood, never a global scan.
	for(var/obj/structure/closet/crate/freight_contract/crate in range(1, src))
		var/list/claim = crate.freight_late_delivery
		var/datum/weakref/owner_ref = claim?["ship"]
		var/datum/overmap/ship/owner = owner_ref?.resolve()
		if(!owner || !owner.late_freight_at_terminal(crate, operator, src, owner.manual_freight_context()))
			continue
		options["[owner.port.name]: [crate.name] ([claim["number"]]) — Просрочен, [claim["amount"]] кр."] = crate
	if(!length(options))
		to_chat(operator, span_notice("Нет подходящих доставок. Подведите груз или пассажира к терминалу назначения. Требуется разрешение на сдачу контрактов."))
		return CLICK_ACTION_SUCCESS
	var/choice = tgui_input_list(operator, "Выберите физически доставленный груз или пассажира.", "Сдача транспортного контракта", options, timeout = 20 SECONDS, force_tgui = TRUE)
	if(!choice)
		return CLICK_ACTION_SUCCESS
	var/obj/structure/closet/crate/freight_contract/late_crate = options[choice]
	if(istype(late_crate))
		var/datum/weakref/owner_ref = late_crate.freight_late_delivery?["ship"]
		var/datum/overmap/ship/owner = owner_ref?.resolve()
		if(owner)
			owner.deliver_late_freight(operator, late_crate, src)
		return CLICK_ACTION_SUCCESS
	var/datum/overmap_freight_contract/selected = options[choice]
	var/datum/overmap/ship/selected_ship = selected?.ship_ref?.resolve()
	if(!QDELETED(selected) && selected_ship)
		selected_ship.deliver_manual_freight(operator, selected, src)
	return CLICK_ACTION_SUCCESS
