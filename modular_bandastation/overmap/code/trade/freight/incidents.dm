/// One roll per accepted shipment. Only count time spent in free flight.
/datum/overmap_freight_contract
	var/incident
	var/flight_remaining
	var/incident_deadline
	var/next_alarm = 0
	var/incident_report

/datum/overmap_freight_contract/proc/plan_incident()
	if(kind == "passenger" || !prob(express ? 40 : 25))
		return
	var/list/weights = list("pressure" = 2, "sample" = 3, "seal" = 3)
	if(source_name in list("Ol Corp", "Donk Co.", "Interdyne Pharmaceutics"))
		weights["cold"] = 4
	else
		weights["seal"] = 7
	incident = pick_weight(weights)
	flight_remaining = rand(20, 60) SECONDS

/datum/overmap_freight_contract/proc/incident_description()
	if(!incident_deadline)
		return incident_report
	switch(incident)
		if("pressure")
			return "Давление растёт! В полёте груз может взорваться. Alt+ЛКМ по грузу — сбросить давление."
		if("cold")
			return "Разморозка! Alt+ЛКМ по грузу — включить резервное охлаждение. Иначе оплата снизится вдвое."
		if("sample")
			return "Открыто окно телеметрии. Alt+ЛКМ по грузу — записать данные за дополнительные 25%."
		if("seal")
			return "Разошлись крепления! Alt+ЛКМ по грузу — закрепить обшивку до потери пломбы."

/datum/overmap_freight_contract/proc/process_incident()
	if(!incident || settling || status != FREIGHT_CONTRACT_ACTIVE)
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	var/flying = ship.navigation?.manual_helm_available()
	if(!incident_deadline)
		if(!flying)
			return
		flight_remaining -= FREIGHT_AUDIT_INTERVAL
		if(flight_remaining > 0)
			return
		incident_deadline = world.time + (60 SECONDS)
		log_game("Freight incident [incident] on [ship.port] ([operation_id]) at [AREACOORD(payload)].")
		ship.notify_freight_crew("[payload_name] · [incident_description()] Осталась минута.")
		payload.visible_message(span_warning("[payload]: [incident_description()]"))
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	if(world.time >= next_alarm)
		next_alarm = world.time + (incident_deadline - world.time <= (15 SECONDS) ? (3 SECONDS) : (10 SECONDS))
		playsound(payload, 'sound/items/barcodebeep.ogg', 45, TRUE)
		payload.visible_message(span_warning("[payload] пищит. Осталось [ceil((incident_deadline - world.time) / (1 SECONDS))] сек. [incident_description()]"))

/// Claim the event before notifications, deletion or effects can invoke other handlers.
/datum/overmap_freight_contract/proc/resolve_incident(success, emergency = FALSE)
	if(!incident_deadline || status != FREIGHT_CONTRACT_ACTIVE || settling || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	var/event_kind = incident
	incident = null
	incident_deadline = null
	if(emergency)
		reward = round(reward * 0.75)
		incident_report = "Аварийный сброс. Потеряно 25% оплаты."
	else if(success)
		if(event_kind == "sample")
			reward += round(reward * 0.25)
			incident_report = "Данные приняты. Премия 25% включена в оплату."
		else
			incident_report = "Груз стабилизирован. Оплата сохранена."
	else
		switch(event_kind)
			if("pressure")
				var/turf/origin = get_turf(payload)
				var/burst = ship.navigation?.manual_helm_available() && freight_payload_on_hull(payload, ship.port)
				fail("Контейнер разрушен избыточным давлением")
				if(burst && !QDELETED(payload) && get_turf(payload) == origin && ship.navigation?.manual_helm_available())
					explosion(origin, devastation_range = -1, heavy_impact_range = -1, light_impact_range = 2, flash_range = 2, flame_range = 0)
				if(!QDELETED(payload))
					qdel(payload)
				return
			if("seal")
				fail("Пломба сорвана из-за ослабших креплений")
				return
			if("cold")
				reward = round(reward * 0.5)
				incident_report = "Часть груза разморожена. Оплата снижена вдвое."
			if("sample")
				incident_report = "Окно телеметрии закрыто. Оплата без премии."
	ship.notify_freight_crew("[payload_name] · [incident_report] К выплате [reward] кр.")

/datum/overmap_freight_contract/proc/respond_to_incident(mob/user, atom/movable/payload)
	if(!incident_deadline || !isliving(user) || !user.can_perform_action(payload) || !user.Adjacent(payload))
		return
	var/emergency = FALSE
	if(incident == "pressure")
		var/choice = tgui_alert(user, "Обычный сброс займёт 12 секунд. Аварийный займёт 3 секунды, но заказчик удержит четверть оплаты.", "Давление растёт", list("Обычный", "Аварийный", "Отмена"), timeout = 10 SECONDS)
		if(!(choice in list("Обычный", "Аварийный")))
			return
		emergency = choice == "Аварийный"
	if(QDELETED(src) || !incident_deadline || QDELETED(payload) || QDELETED(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
		return
	var/duration = emergency ? (3 SECONDS) : (12 SECONDS)
	if(incident != "pressure" && is_specialist(user))
		duration = 6 SECONDS
		to_chat(user, span_notice("Профессиональный опыт сокращает работу до шести секунд."))
	if(!do_after(user, duration, target = payload))
		return
	if(QDELETED(src) || QDELETED(user) || QDELETED(payload) || payload_ref?.resolve() != payload || !incident_deadline || !user.Adjacent(payload) || !user.can_perform_action(payload))
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	resolve_incident(TRUE, emergency)

/obj/structure/closet/crate/freight_contract/click_alt(mob/user)
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!contract?.incident_deadline)
		return ..()
	contract.respond_to_incident(user, src)
	return CLICK_ACTION_SUCCESS

/obj/structure/shipping_container/freight_contract/click_alt(mob/user)
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!contract?.incident_deadline)
		return ..()
	contract.respond_to_incident(user, src)
	return CLICK_ACTION_SUCCESS

/// Only a passenger travelling on this ship can apply their occupational bonus.
/datum/overmap_freight_contract/proc/is_specialist(mob/user)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return FALSE
	for(var/datum/overmap_freight_contract/trip as anything in ship.freight_contracts)
		if(trip.kind != "passenger" || trip.status != FREIGHT_CONTRACT_ACTIVE || trip.payload_ref?.resolve() != user)
			continue
		return trip.passenger_specialty == incident
	return FALSE
