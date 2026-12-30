/proc/overmap_freight_contract_duration(kind, express)
	var/list/definition = overmap_freight_kind_data(kind)
	if(!definition)
		return express ? FREIGHT_EXPRESS_DURATION : FREIGHT_STANDARD_DURATION
	return definition[express ? "express_duration" : "standard_duration"]

/datum/overmap_freight_contract
	var/datum/weakref/ship_ref
	var/datum/weakref/sector_ref
	var/datum/weakref/payload_ref
	var/destination_name
	var/source_name
	var/payload_name
	var/shipment_name
	var/reward
	var/quoted_reward
	/// Read-only tariff definition fixed at booking, independent of later grade changes.
	var/list/service_terms
	/// Signed amounts on the settled receipt. Never reveal an invoice issue before acceptance.
	var/paperwork_delta = 0
	var/invoice_delta = 0
	/// A boarding resale has no delivery deadline or carrier bonuses.
	var/seized = FALSE
	var/route_bonus_pending = FALSE
	var/route_bonus = 0
	var/operation_id
	var/reward_paid = FALSE
	/// Late salvage does not turn the original failure into a completed contract.
	var/late_paid_amount = 0
	var/detention_bonus_paid = FALSE
	var/detention_bonus_amount = 0
	var/kind
	/// Ordinary cargo and passengers travel through the physical berth, not the camera.
	var/manual_transport = FALSE
	/// Any freight payload may also be physically handed in at its destination terminal.
	/// manual_transport still controls its initial spawn and camera-delivery path.
	var/terminal_handoff_allowed = TRUE
	var/deadline
	var/express = FALSE
	var/deadline_warning_sent = FALSE
	var/trip_rating = 0
	var/trip_rating_locked = FALSE
	var/trip_review
	/// Actual change after clamping corporate standing to 0..100.
	var/reputation_delta = 0
	/// Original fare is retained after payment for the receipt and round-trip retries.
	var/fare_before_rating
	var/passenger_title
	var/passenger_brief
	var/datum/action/innate/freight_ticket/ticket_action
	var/passenger_specialty
	var/hostile_passenger = FALSE
	var/datum/weakref/passenger_agent
	var/datum/action/innate/freight_covert/covert_action
	var/resolved_at
	var/status = FREIGHT_CONTRACT_ACTIVE
	var/failure_reason
	/// Registered before possession, but not settleable until acceptance commits.
	var/accepting = FALSE
	var/settling = FALSE
	/// A single asynchronous ghost poll owns this incident until it returns.
	var/list/stowaway_claim
	/// The short possession step must finish before the incident timeout reports its result.
	var/stowaway_transfer_pending = FALSE
	var/handing_off = FALSE
	var/deadline_timer
	var/audit_timer
	var/history_timer
	/// Movement subscriptions for every movable container holding a passenger.
	var/list/payload_holder_refs = list()
	/// Passengers protected by this contract, including incident stowaways that are not the payload.
	var/list/freight_protected_passenger_refs = list()

/datum/overmap_freight_contract/New(datum/overmap/ship/ship, datum/overmap/sector/space/sector, source_name, destination_name, kind, reward, atom/movable/payload, deferred = FALSE, express = FALSE)
	. = ..()
	accepting = deferred
	ship_ref = WEAKREF(ship)
	sector_ref = WEAKREF(sector)
	payload_ref = WEAKREF(payload)
	src.source_name = source_name
	src.destination_name = destination_name
	src.kind = kind
	src.reward = reward
	quoted_reward = reward
	ship.freight_contract_serial++
	operation_id = "freight-[ship.freight_contract_serial]"
	payload_name = payload?.name
	src.express = express
	ship.freight_contracts += src
	RegisterSignal(ship, COMSIG_QDELETING, PROC_REF(ship_deleted))
	if(payload)
		RegisterSignal(payload, COMSIG_QDELETING, PROC_REF(payload_deleted))
		RegisterSignal(payload, COMSIG_MOVABLE_MOVED, PROC_REF(payload_moved))
		if(isliving(payload))
			var/mob/living/passenger = payload
			register_freight_protected_passenger(passenger)
			RegisterSignal(payload, COMSIG_LIVING_DEATH, PROC_REF(passenger_died))
			refresh_payload_holder_signals()
		else if(istype(payload, /obj/structure/shipping_container/freight_contract))
			RegisterSignal(payload, COMSIG_ATOM_INTEGRITY_CHANGED, PROC_REF(container_damaged))
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		crate.freight_contract_ref = WEAKREF(src)
		crate.mark_sender(source_name)
	else if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		container.freight_contract_ref = WEAKREF(src)
		container.mark_sender(source_name)
	if(!accepting)
		start_freight_tracking()

/datum/overmap_freight_contract/proc/register_freight_protected_passenger(mob/living/passenger)
	if(QDELETED(passenger))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	passenger.freight_contract_passenger = TRUE
	passenger.freight_passenger_ship_ref = ship?.port ? WEAKREF(ship.port) : null
	passenger.freight_passenger_contract_ref = WEAKREF(src)
	freight_protected_passenger_refs += WEAKREF(passenger)
	return TRUE

/// Re-evaluate protected passengers after contract shutdown or destruction.
/datum/overmap_freight_contract/proc/update_freight_protected_passengers()
	for(var/datum/weakref/passenger_ref as anything in freight_protected_passenger_refs)
		var/mob/living/passenger = passenger_ref?.resolve()
		if(!QDELETED(passenger))
			passenger.update_freight_passenger_protection()
	freight_protected_passenger_refs.Cut()

/datum/overmap_freight_contract/proc/start_freight_tracking()
	if(deadline_timer || status != FREIGHT_CONTRACT_ACTIVE)
		return
	accepting = FALSE
	var/duration = overmap_freight_contract_duration(kind, express)
	deadline = world.time + duration
	deadline_timer = addtimer(CALLBACK(src, PROC_REF(expire)), duration, TIMER_STOPPABLE)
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

/// Track every movable ancestor so briefly moving a container cannot hide its passenger off-hull.
/datum/overmap_freight_contract/proc/refresh_payload_holder_signals()
	var/list/new_holders = list()
	var/atom/movable/payload = payload_ref?.resolve()
	var/atom/current_location = payload?.loc
	while(ismovable(current_location))
		var/atom/movable/holder = current_location
		new_holders += WEAKREF(holder)
		current_location = holder.loc
	if(freight_holder_chain_unchanged(payload_holder_refs, new_holders))
		return
	for(var/datum/weakref/holder_ref as anything in payload_holder_refs)
		var/atom/movable/old_holder = holder_ref?.resolve()
		if(old_holder)
			UnregisterSignal(old_holder, COMSIG_MOVABLE_MOVED)
	payload_holder_refs = new_holders
	for(var/datum/weakref/holder_ref as anything in new_holders)
		var/atom/movable/holder = holder_ref?.resolve()
		if(holder)
			RegisterSignal(holder, COMSIG_MOVABLE_MOVED, PROC_REF(payload_holder_moved))

/datum/overmap_freight_contract/proc/payload_holder_moved(atom/movable/source)
	SIGNAL_HANDLER
	if(status != FREIGHT_CONTRACT_ACTIVE || handing_off)
		return
	if(check_validity())
		refresh_payload_holder_signals()
		schedule_audit()

/// Reuse one timer for the contract lifetime. TIMER_DELETE_ME lets stop_tracking()
/// cancel the loop even when the current audit itself resolves the contract.
/datum/overmap_freight_contract/proc/schedule_audit()
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE || audit_timer)
		return
	audit_timer = addtimer(CALLBACK(src, PROC_REF(audit)), FREIGHT_AUDIT_INTERVAL, TIMER_STOPPABLE | TIMER_LOOP | TIMER_DELETE_ME)

/datum/overmap_freight_contract/proc/payload_moved(atom/movable/source)
	SIGNAL_HANDLER
	if(status != FREIGHT_CONTRACT_ACTIVE || handing_off)
		return
	if(incident == "fragile" && incident_deadline)
		stable_since = null
	if(check_validity())
		refresh_payload_holder_signals()
		schedule_audit()

/datum/overmap_freight_contract/proc/container_damaged(atom/source, old_integrity, new_integrity)
	SIGNAL_HANDLER
	if(new_integrity <= source.max_integrity * 0.5)
		fail("Тяжёлый контейнер серьёзно повреждён")

/datum/overmap_freight_contract/proc/passenger_died(mob/living/source)
	SIGNAL_HANDLER
	if(hostile_passenger)
		neutralize_hostile("Пассажир погиб")
	else
		fail("Пассажир погиб")

/datum/overmap_freight_contract/proc/expire()
	deadline_timer = null
	var/mob/living/passenger = payload_ref?.resolve()
	if(hostile_passenger && istype(passenger) && hostile_is_detained(passenger))
		check_validity()
		return
	resolve_freight_deadline()

/datum/overmap_freight_contract/proc/audit()
	if(!check_validity())
		return
	if(hostile_passenger)
		update_hostile_objective()
	else if(passenger_agent)
		var/datum/antagonist/freight_agent/rowdy/troublemaker = passenger_agent.resolve()
		if(istype(troublemaker) && !troublemaker.mission.completed)
			troublemaker.check_antics(src)
	if(kind != FREIGHT_KIND_PASSENGER && !incident_report)
		process_incident()
		if(status != FREIGHT_CONTRACT_ACTIVE)
			return
	if(!deadline_warning_sent && deadline - world.time <= (5 MINUTES))
		deadline_warning_sent = TRUE
		var/datum/overmap/ship/ship = ship_ref?.resolve()
		ship?.notify_freight_crew("До сдачи осталось 5 минут. [payload_name] → [destination_name], тариф [reward] кр.", dispatch = TRUE)

/datum/overmap_freight_contract/proc/stop_tracking()
	var/datum/mind/target_mind = objective_mind?.resolve()
	if(target_mind)
		UnregisterSignal(target_mind, COMSIG_MIND_TRANSFERRED)
		if(target_mind.current)
			UnregisterSignal(target_mind.current, COMSIG_LIVING_DEATH)
	objective_mind = null
	QDEL_NULL(covert_action)
	QDEL_NULL(ticket_action)
	var/atom/movable/payload = payload_ref?.resolve()
	if(incident_deadline)
		update_freight_manifest_incident_notice("Проблема не устранена до завершения контракта.")
	if(payload)
		set_freight_incident_visual(payload, FALSE)
	incident_deadline = null
	incident = null
	incident_roll_pending = FALSE
	stowaway_claim = null
	stowaway_transfer_pending = FALSE
	if(deadline_timer)
		deltimer(deadline_timer)
		deadline_timer = null
	if(audit_timer)
		deltimer(audit_timer)
		audit_timer = null
	if(payload)
		UnregisterSignal(payload, list(COMSIG_QDELETING, COMSIG_MOVABLE_MOVED, COMSIG_LIVING_DEATH, COMSIG_ATOM_INTEGRITY_CHANGED, COMSIG_LIVING_DISARM_HIT))
	for(var/datum/weakref/holder_ref as anything in payload_holder_refs)
		var/atom/movable/holder = holder_ref?.resolve()
		if(holder)
			UnregisterSignal(holder, COMSIG_MOVABLE_MOVED)
	payload_holder_refs.Cut()
	update_freight_protected_passengers()

/datum/overmap_freight_contract/proc/finish_tracking()
	stop_tracking()
	history_timer = addtimer(CALLBACK(src, PROC_REF(expire_history)), FREIGHT_CONTRACT_HISTORY, TIMER_STOPPABLE)

/datum/overmap_freight_contract/proc/expire_history()
	history_timer = null
	qdel(src)

/datum/overmap_freight_contract/proc/check_validity()
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload))
		fail("Груз уничтожен или потерян")
		return FALSE
	if(isliving(payload))
		var/mob/living/passenger = payload
		if(passenger.stat == DEAD)
			if(hostile_passenger)
				neutralize_hostile("Пассажир погиб")
			else
				fail("Пассажир погиб")
			return FALSE
		if(hostile_passenger && hostile_is_detained(passenger))
			// A cuffed criminal is held, not delivered. Keep the contract alive until
			// the crew hands the prisoner over at the physical trade terminal.
			return TRUE
	else if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		if(crate.seal_broken || crate.opened || crate.broken)
			fail("Груз вскрыт или повреждён")
			return FALSE
	else if(istype(payload, /obj/structure/shipping_container/freight_contract) && payload.get_integrity() <= payload.max_integrity * 0.5)
		fail("Тяжёлый контейнер серьёзно повреждён")
		return FALSE
	if(world.time >= deadline)
		resolve_freight_deadline()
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
	// Manual freight may wait at the source or an intermediate docked node;
	// non-manual payloads may offload only at their destination terminal.
	if(!freight_payload_on_hull(payload, ship.port))
		var/current_node = ship.manual_freight_node(payload)
		if(!(terminal_handoff_allowed && (current_node == destination_name || ((manual_transport || seized) && current_node))))
			fail("Груз оставлен вне корабля или потерян")
			return FALSE
	return TRUE

/// No reputation penalty for an intact shipment that arrived but cannot be accepted by an offline destination.
/datum/overmap_freight_contract/proc/resolve_freight_deadline()
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!QDELETED(ship) && !QDELETED(payload) && !incident_deadline && ship.freight_destination_outage(src) && (freight_payload_on_hull(payload, ship.port) || (terminal_handoff_allowed && ship.manual_freight_node(payload) == destination_name)))
		if(isliving(payload))
			var/mob/living/passenger = payload
			if(passenger.stat == DEAD)
				return fail("Пассажир погиб")
		else if(!isturf(payload.loc) || overmap_freight_payload_has_unexpected_contents(payload))
			return fail("Груз повреждён или загрязнён")
		if(istype(payload, /obj/structure/closet/crate/freight_contract))
			var/obj/structure/closet/crate/freight_contract/crate = payload
			if(crate.seal_broken || crate.opened || crate.broken)
				return fail("Груз вскрыт или повреждён")
		else if(istype(payload, /obj/structure/shipping_container/freight_contract) && payload.get_integrity() <= payload.max_integrity * 0.5)
			return fail("Тяжёлый контейнер серьёзно повреждён")
		return fail("Узел назначения недоступен к моменту сдачи. Контракт закрыт без штрафа и оплаты", FALSE)
	// Only a clean deadline failure can leave a late delivery claim. Check the physical
	// location here too: the deadline callback can run before the ordinary movement audit.
	var/obj/structure/closet/crate/freight_contract/crate = payload
	var/allow_late = FALSE
	if(kind == FREIGHT_KIND_CRATE && !seized && !reward_paid && !settling && !incident_deadline && terminal_handoff_allowed && !QDELETED(ship) && !QDELETED(ship.port) && istype(crate) && crate.freight_late_intact() && sector_ref?.resolve())
		var/current_node = ship.manual_freight_node(crate)
		allow_late = freight_payload_on_hull(crate, ship.port) || (current_node && (manual_transport || current_node == destination_name))
	return fail("Истёк срок доставки", allow_late = allow_late)

/datum/overmap_freight_contract/proc/fail(reason, apply_penalty = TRUE, allow_late = FALSE)
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	status = FREIGHT_CONTRACT_FAILED
	if(kind != FREIGHT_KIND_PASSENGER && freight_invoice_sabotaged)
		mark_freight_forgery_detected()
	failure_reason = reason
	resolved_at = world.time
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/penalty = kind == FREIGHT_KIND_PASSENGER ? FREIGHT_PASSENGER_REPUTATION_FAILURE : FREIGHT_REPUTATION_FAILURE
	if(service_terms?["contraband"])
		penalty *= 1.5
	if(ship && apply_penalty && !seized)
		if(kind == FREIGHT_KIND_PASSENGER)
			reputation_delta = ship.adjust_passenger_standing(-penalty, reason, FALSE)
		else
			var/previous_standing = ship.freight_reputation_for(source_name)
			reputation_delta = ship.adjust_freight_reputation(source_name, -penalty, reason, FALSE) - previous_standing
	if(allow_late && apply_penalty && !seized && !reward_paid && !incident_deadline && kind == FREIGHT_KIND_CRATE)
		var/obj/structure/closet/crate/freight_contract/crate = payload_ref?.resolve()
		if(istype(crate) && !QDELETED(ship) && crate.freight_late_intact() && IS_FINITE(quoted_reward) && quoted_reward >= 5 && !crate.freight_late_delivery)
			crate.freight_late_delivery = list(
				"ship" = WEAKREF(ship),
				"sector" = sector_ref,
				"source" = source_name,
				"destination" = destination_name,
				"number" = operation_id,
				"waybill" = freight_waybill_number,
				"quoted" = quoted_reward,
				"amount" = round(quoted_reward / 5),
				"reputation" = reputation_delta,
			)
			ship.freight_late_crates |= WEAKREF(crate)
			var/list/documents = list()
			var/obj/item/paper/fluff/jobs/cargo/manifest/freight/attached = attached_freight_manifest()
			var/obj/item/paper/fluff/jobs/cargo/manifest/freight/original = freight_original_manifest_ref?.resolve()
			var/obj/item/paper/fluff/jobs/cargo/manifest/freight/latest = freight_latest_manifest_ref?.resolve()
			if(istype(attached))
				documents |= attached
			if(istype(original))
				documents |= original
			if(istype(latest))
				documents |= latest
			for(var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document as anything in documents)
				document.add_raw_text("<hr/><b>Просрочен.</b> Поздняя сдача: [html_encode(destination_name)], [crate.freight_late_delivery["amount"]] кр. (20% тарифа). Штраф репутации уже применён: [reputation_delta]. Право на выплату проверяется по самому ящику.", advanced_html = TRUE)
				document.update_appearance()
	finish_tracking()
	ship?.notify_freight_crew("Контракт [payload_name] провален: [reason].", dispatch = TRUE)
	return TRUE

/datum/overmap_freight_contract/proc/documented_freight_reward()
	if(kind == FREIGHT_KIND_PASSENGER || !freight_paperwork_done || seized)
		return reward
	return max(1, round(reward * (100 + 5 * freight_paperwork_result) / 100))

/datum/overmap_freight_contract/proc/pay_route_fare(datum/overmap/ship/ship, detention_bonus_amount = 0, list/payment_receipt)
	if(route_bonus_pending)
		route_bonus = FREIGHT_ROUTE_BONUS
		reward += route_bonus
	if(!ship?.pay_freight_contract(src, detention_bonus_amount, payment_receipt))
		reward -= route_bonus
		route_bonus = 0
		return FALSE
	for(var/datum/overmap_freight_contract/trip as anything in ship.freight_contracts)
		if(trip != src && !trip.accepting && trip.status == FREIGHT_CONTRACT_ACTIVE && trip.destination_name == destination_name && trip.sector_ref?.resolve() == sector_ref?.resolve())
			trip.route_bonus_pending = TRUE
	return TRUE

/datum/overmap_freight_contract/proc/complete(pay_reward = TRUE, mob/living/operator)
	if(accepting || status != FREIGHT_CONTRACT_ACTIVE || hostile_mission_completed())
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/list/payment_receipt = list()
	if(seized)
		var/node = ship?.freight_current_outpost(TRUE)
		if(!pay_reward || !node || !settling || reward_paid)
			return FALSE
		destination_name = node
		if(!ship.pay_freight_contract(src, payment_receipt = payment_receipt))
			destination_name = "Любой торговый узел"
			return FALSE
		status = FREIGHT_CONTRACT_COMPLETED
		resolved_at = world.time
		finish_tracking()
		var/receipt = "Узел [node] выкупил [payload_name]. Цена выкупа: [payment_receipt["gross"]] кр."
		ship.notify_freight_payment(receipt, payment_receipt, operator, operator_direct = TRUE)
		return TRUE
	var/old_reward = reward
	if(pay_reward)
		reward = documented_freight_reward()
	var/after_paperwork = reward
	var/manifest_status
	if(pay_reward && kind != FREIGHT_KIND_PASSENGER)
		manifest_status = freight_manifest_status()
		// Only a matching, non-duplicate document can establish correction.
		if(freight_invoice_sabotaged && manifest_status == "original")
			freight_invoice_corrected = TRUE
			mark_freight_forgery_detected()
			manifest_status = "corrected"
	var/invoice_penalty = pay_reward && kind != FREIGHT_KIND_PASSENGER && freight_invoice_penalty_due(manifest_status)
	if(invoice_penalty)
		reward = max(1, round(reward * 0.75))
	if(pay_reward && !pay_route_fare(ship, payment_receipt = payment_receipt))
		reward = old_reward
		return FALSE
	paperwork_delta = after_paperwork - old_reward
	invoice_delta = reward - route_bonus - after_paperwork
	if(invoice_penalty)
		confirm_freight_forgery()
		ship?.notify_freight_crew("Приёмка [payload_name]: расхождения в накладной. Удержано 25% тарифа.", dispatch = TRUE)
	else if(kind != FREIGHT_KIND_PASSENGER && freight_invoice_sabotaged)
		mark_freight_forgery_detected()
	status = FREIGHT_CONTRACT_COMPLETED
	if(pay_reward && service_terms?["charter"] && !ship.freight_charters[source_name])
		ship.freight_charters[source_name] = TRUE
		ship.notify_freight_crew("[source_name] выдал приоритетный допуск. До конца смены новые заказы этого отправителя пополняются за минуту.", dispatch = TRUE)
	if(kind != FREIGHT_KIND_PASSENGER && pay_reward)
		var/datum/antagonist/freight_agent/tag_owner = freight_tag_ref?.resolve()
		if(tag_owner?.operation == "tag" && tag_owner.mission)
			tag_owner.mission.completed = TRUE
			log_game("Freight [operation_id] arrived with a competitor tag.")
		var/stamp_result = stamp_freight_delivery_manifest(manifest_status)
		if(stamp_result == "duplicate_created")
			ship?.notify_freight_crew("Приёмка [payload_name]: оформлен официальный дубликат. Ранее зафиксированный саботаж учитывается отдельно.", dispatch = TRUE)
		else if(stamp_result == "reattached_original")
			ship?.notify_freight_crew("Приёмка [payload_name]: оригинальная накладная восстановлена и сверена.", dispatch = TRUE)
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	if(agent?.owner?.current && agent.owner.current == payload_ref?.resolve() && agent.owner.current.stat != DEAD && (!agent.hostile || agent.mission?.completed))
		agent.arrival.completed = TRUE
	resolved_at = world.time
	if(ship)
		if(kind == FREIGHT_KIND_PASSENGER)
			var/rating_label = trip_rating ? "[trip_rating]/5" : "без оценки"
			reputation_delta = ship.adjust_passenger_standing(overmap_freight_passenger_reputation(trip_rating), "Пассажир доставлен в [destination_name]: [rating_label]", TRUE)
		else
			var/previous_standing = ship.freight_reputation_for(source_name)
			reputation_delta = ship.adjust_freight_reputation(source_name, FREIGHT_REPUTATION_SUCCESS, "Доставка в [destination_name] завершена", TRUE) - previous_standing
	finish_tracking()
	if(kind == FREIGHT_KIND_PASSENGER && pay_reward && (trip_rating || length(trip_review)))
		ship?.record_freight_passenger_review(src)
		var/review = trip_rating ? "[trip_rating]/5" : "без оценки"
		var/standing_label = reputation_delta > 0 ? "+[reputation_delta]" : "[reputation_delta]"
		ship?.notify_freight_crew("Оценка поездки: [review]. Пассажирская репутация: [standing_label]. Исходный тариф [fare_before_rating] кр., итоговый тариф [reward] кр.")
		var/mob/living/passenger = payload_ref?.resolve()
		if(passenger?.client)
			to_chat(passenger, span_notice("Поездка завершена. [review]. Итоговый тариф перевозчика: [reward] кр."))
	var/standing_label = reputation_delta > 0 ? "+[reputation_delta]" : "[reputation_delta]"
	var/message = "Контракт [payload_name] завершён. Репутация: [standing_label]."
	if(pay_reward)
		message += " Итоговый тариф: [payment_receipt["gross"]] кр."
	if(kind == FREIGHT_KIND_PASSENGER && pay_reward && !trip_rating)
		message += " Оценка пассажира может изменить итоговый тариф."
	// One completion message per recipient, with financial details only for authorised crew.
	if(!QDELETED(ship))
		ship.notify_freight_payment(message, payment_receipt, operator)
	else if(operator?.client)
		to_chat(operator, span_notice(message))
	return TRUE

/// Arresting and handing over a hostile passenger pays the ordinary fare plus a half-fare bonus.
/// Death and other neutralization paths keep their no-payout behavior.
/datum/overmap_freight_contract/proc/neutralize_hostile(reason, reward_fraction = 0)
	if(!hostile_passenger || accepting || status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(ship))
		return FALSE
	var/paid_reward = 0
	var/paid_bonus = 0
	var/list/payment_receipt = list()
	if(reward_fraction)
		if(!isnum(reward_fraction) || reward_fraction <= 0 || reward_fraction > 1)
			return FALSE
		var/full_fare = reward
		fare_before_rating = full_fare
		var/bonus_amount = round(full_fare * reward_fraction)
		var/was_settling = settling
		settling = TRUE
		if(!pay_route_fare(ship, bonus_amount, payment_receipt))
			reward = full_fare
			fare_before_rating = null
			settling = was_settling
			return FALSE
		settling = was_settling
		paid_reward = reward
		paid_bonus = detention_bonus_amount
	else
		reward = 0
	status = FREIGHT_CONTRACT_NEUTRALIZED
	failure_reason = reason
	resolved_at = world.time
	trip_rating_locked = TRUE
	trip_rating = 0
	trip_review = null
	// Detention grants normal unrated standing plus the bonus; other neutralizations grant none.
	var/base_standing = overmap_freight_passenger_reputation(0)
	reputation_delta = reward_fraction ? ship.neutralize_passenger_standing(reason, base_standing + round(base_standing * reward_fraction)) : ship.neutralize_passenger_standing(reason)
	finish_tracking()
	var/standing_label = reputation_delta > 0 ? "+[reputation_delta]" : "[reputation_delta]"
	if(paid_reward)
		ship.notify_freight_payment("[payload_name]: [reason]. Контракт нейтрализован. Тариф: [paid_reward] кр. + премия за задержание: [paid_bonus] кр. (50% тарифа), пассажирская репутация [standing_label].", payment_receipt, dispatch = FALSE)
	else
		ship.notify_freight_crew("[payload_name]: [reason]. Контракт нейтрализован без выплаты.")
	return TRUE

/datum/overmap_freight_contract/proc/resale_price()
	return seized ? reward : round(quoted_reward * 40 / 100)

/datum/overmap_freight_contract/proc/can_redirect(obj/docking_port/mobile/overmap_ship/victim)
	if(accepting || settling || handing_off || reward_paid || status != FREIGHT_CONTRACT_ACTIVE || incident_deadline || ship_ref?.resolve() != victim.overmap_ship || world.time >= deadline)
		return FALSE
	var/atom/movable/payload = payload_ref?.resolve()
	if(!(kind in list(FREIGHT_KIND_CRATE, FREIGHT_KIND_HEAVY)) || (!istype(payload, /obj/structure/closet/crate/freight_contract) && !istype(payload, /obj/structure/shipping_container/freight_contract)))
		return FALSE
	return isturf(payload.loc) && freight_payload_on_hull(payload, victim) && !overmap_freight_payload_has_unexpected_contents(payload)

/datum/overmap_freight_contract/proc/accepts_node(node, datum/overmap/sector/space/sector)
	return node && (seized || (destination_name == node && sector_ref?.resolve() == sector))
