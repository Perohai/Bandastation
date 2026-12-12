/// Corporations whose shipments can require active cold-chain handling.
/proc/overmap_freight_has_cold_chain(source_name)
	return source_name in list("Ol Corp", "Donk Co.", "Interdyne Pharmaceutics", "Зелёная Экспансия")

/// Convert a 1..1000 roll into mutually exclusive cargo-event tiers.
/proc/overmap_freight_incident_tier(roll)
	if(!isnum(roll) || roll < 1 || roll > FREIGHT_INCIDENT_ROLL_RANGE)
		return null
	if(roll <= FREIGHT_MAJOR_INCIDENT_ROLL_SLOTS)
		return "major"
	if(roll <= FREIGHT_MAJOR_INCIDENT_ROLL_SLOTS + FREIGHT_MINOR_INCIDENT_ROLL_SLOTS)
		return "minor"
	if(roll <= FREIGHT_MAJOR_INCIDENT_ROLL_SLOTS + FREIGHT_MINOR_INCIDENT_ROLL_SLOTS + FREIGHT_SAMPLE_INCIDENT_ROLL_SLOTS)
		return "bonus"
	return null

/// The roll is armed at acceptance, but occurs only after takeoff with the payload aboard.
/datum/overmap_freight_contract
	var/incident
	var/incident_roll_pending = FALSE
	var/flight_remaining
	var/incident_deadline
	var/next_alarm = 0
	/// A completed first step survives interruption of the second.
	var/secured_at
	var/sorting_lamp
	var/incident_report
	var/incident_original_color
	var/incident_visual_active = FALSE


/// Apply a container-only visual warning without exposing the incident type in chat.
/datum/overmap_freight_contract/proc/set_freight_incident_visual(atom/movable/payload, active)
	if(!payload || QDELETED(payload))
		return
	if(active)
		if(incident_visual_active)
			return
		incident_original_color = payload.color
		incident_visual_active = TRUE
		payload.color = "#ff4444"
		payload.Shake(duration = 0.8 SECONDS)
		playsound(payload, 'sound/items/barcodebeep.ogg', 65, FALSE)
		return
	if(!incident_visual_active)
		return
	payload.color = incident_original_color
	incident_original_color = null
	incident_visual_active = FALSE

/// Append the generic incident status to the standard paper, never replacing its official header.
/datum/overmap_freight_contract/proc/update_freight_manifest_incident_notice(result_text)
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = attached_freight_manifest()
	if(!document)
		document = freight_latest_manifest_ref?.resolve()
	if(!document)
		document = freight_forged_manifest_ref?.resolve()
	if(!document)
		document = freight_original_manifest_ref?.resolve()
	if(!istype(document) || QDELETED(document))
		return FALSE
	if(!document.freight_incident_notice_added)
		document.add_raw_text("<hr/><b>Состояние перевозки:</b> При перевозке груза возникла проблема. Проверьте транспортный груз.", advanced_html = TRUE)
		document.freight_incident_notice_added = TRUE
	if(result_text)
		document.add_raw_text("<br/><b>Отметка по инциденту:</b> [html_encode(result_text)]", advanced_html = TRUE)
	document.update_appearance()
	return TRUE

/datum/overmap_freight_contract/proc/plan_incident()
	var/list/kind_definition = overmap_freight_kind_data(kind)
	if(!kind_definition?["cargo_incidents"] || incident || incident_roll_pending)
		return
	incident_roll_pending = TRUE

/// Resolve the tier and weighted event after the ship has left the berth with the payload aboard.
/datum/overmap_freight_contract/proc/roll_cargo_incident()
	// One global chance decides whether this contract gets an incident at all.
	if(!prob(FREIGHT_INCIDENT_CHANCE))
		return FALSE
	// Once triggered, preserve the existing major/minor/bonus proportions.
	var/tier_weight_total = FREIGHT_MAJOR_INCIDENT_ROLL_SLOTS + FREIGHT_MINOR_INCIDENT_ROLL_SLOTS + FREIGHT_SAMPLE_INCIDENT_ROLL_SLOTS
	var/tier = overmap_freight_incident_tier(rand(1, tier_weight_total))
	var/list/kind_definition = overmap_freight_kind_data(kind)
	var/list/weights
	switch(tier)
		if("major")
			weights = list("pressure" = 2, "seal" = 4, "flood" = 2, "cascade" = 2)
			if(kind_definition?["crate_incidents"])
				weights["ticking"] = 1
				weights["rats"] = 3
				weights["stowaway"] = 2
		if("minor")
			weights = list(
				"leak" = 5, "label" = 9, "motor" = 8, "smoke" = 4,
				"butterflies" = 7, "flour" = 8, "roaches" = 4, "gyro" = 7,
				"magnet" = 7,
			)
			weights["battery"] = 7
			weights["sorting"] = 6
			if(overmap_freight_has_cold_chain(source_name))
				weights["cold"] = 12
				weights["butterflies"] = 10
			else
				weights -= list("butterflies", "flour")
				weights["gyro"] = 12
				weights["motor"] = 12
			if(kind_definition?["crate_incidents"])
				weights["vents"] = 8
				weights["fragile"] = 8
		if("bonus")
			incident = pick("sample", "calibration")
		else
			return FALSE
	if(islist(weights))
		incident = pick_weight(weights)
	if(!incident)
		return FALSE
	flight_remaining = rand(FREIGHT_INCIDENT_DELAY_MIN, FREIGHT_INCIDENT_DELAY_MAX)
	return TRUE

/datum/overmap_freight_contract/proc/incident_description()
	if(!incident_deadline)
		return incident_report
	switch(incident)
		if("battery")
			return "Резервное питание на исходе. Alt+ЛКМ — переключить питание или отключить часть секций. Под угрозой 30% оплаты."
		if("sorting")
			return "Сбилась сортировка. Осмотрите груз и введите номер секции с мигающей лампой через Alt+ЛКМ. Удержание за пересорт — 15%."
		if("cascade")
			return secured_at ? "Резерв включён. Alt+ЛКМ — перезапустить контроллер. Иначе потеряем 35%." : "Отказ контроллера! Alt+ЛКМ — включить резерв, затем перезапустить систему. Без резерва партия погибнет."
		if("flood")
			return secured_at ? "Подача перекрыта. Alt+ЛКМ — осушить отсек. Свободная сторона ускорит слив. Иначе потеряем 30%." : "Затопление упаковки! Alt+ЛКМ — перекрыть подачу, затем осушить отсек. Под угрозой 65% оплаты."
		if("calibration")
			return secured_at ? "После прогрева повторите замер через Alt+ЛКМ. За пару показаний доплатят 15%." : "Заказчик собирает данные. Alt+ЛКМ — снять два показания с интервалом от 10 секунд. Премия 15%."
		if("ticking")
			return "Ящик взорвётся! Выбросьте его за борт. Вскрытие и стыковка не остановят отсчёт."
		if("rats")
			return "Крысы прогрызли обшивку! Alt+ЛКМ — закрыть дыру, пока не разбежались остальные."
		if("stowaway")
			return "Изнутри стучат и просят выпустить. Освободите место рядом с ящиком. Не срывайте пломбу!"
		if("leak")
			return "Течёт хладагент! Осторожно, скользко. Alt+ЛКМ — перекрыть клапан, иначе потеряем 25% оплаты."
		if("pressure")
			return "Давление растёт! В полёте груз может взорваться. Alt+ЛКМ по грузу — сбросить давление."
		if("cold")
			return "Разморозка! Alt+ЛКМ по грузу — включить резервное охлаждение. Иначе оплата снизится вдвое."
		if("sample")
			return "Открыто окно телеметрии. Alt+ЛКМ по грузу — записать данные за дополнительные 25%."
		if("seal")
			return "Разошлись крепления! Alt+ЛКМ по грузу — закрепить обшивку до потери пломбы."

	return cargo_problem_description()

/datum/overmap_freight_contract/proc/process_incident()
	if((!incident && !incident_roll_pending) || settling || status != FREIGHT_CONTRACT_ACTIVE)
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	var/flying = ship.navigation?.manual_helm_available()
	if(!incident)
		if(!incident_roll_pending || !flying || !freight_payload_on_hull(payload, ship.port))
			return
		incident_roll_pending = FALSE
		if(!roll_cargo_incident())
			return
	if(!incident_deadline)
		if(!flying || !freight_payload_on_hull(payload, ship.port))
			return
		flight_remaining -= FREIGHT_AUDIT_INTERVAL
		if(flight_remaining > 0)
			return
		// A second shipment may need attention, but never start both clocks together.
		if(world.time < ship.freight_next_alarm)
			return
		ship.freight_next_alarm = world.time + (25 SECONDS)
		var/duration = 60 SECONDS
		if(incident == "rats" || incident == "leak")
			duration = 30 SECONDS
		else if(incident == "stowaway")
			// Polling returns only after its full duration, on a later subsystem tick.
			duration = FREIGHT_STOWAWAY_POLL_TIME + (5 SECONDS)
		else if(incident == "cascade" || incident == "flood")
			duration = 75 SECONDS
		else if(incident == "label" || incident == "sorting")
			label_code = rand(1002, 9997)
			if(incident == "sorting")
				sorting_lamp = rand(1, 3)
		incident_deadline = world.time + duration
		log_game("Freight incident [incident] on [ship.port] ([operation_id]) at [AREACOORD(payload)].")
		set_freight_incident_visual(payload, TRUE)
		update_freight_manifest_incident_notice()
		var/signal_name = (incident == "sample" || incident == "calibration") ? "Запрос телеметрии" : "Требуется осмотр"
		var/dispatch_message = "Трюм · [freight_waybill_number || operation_id] · [payload_name]. [signal_name]. Осталось [duration / (1 SECONDS)] с."
		ship.notify_freight_crew(dispatch_message, dispatch = TRUE)
		for(var/datum/overmap_freight_contract/trip as anything in ship.freight_contracts)
			if(trip.kind != FREIGHT_KIND_PASSENGER || trip.status != FREIGHT_CONTRACT_ACTIVE || trip.passenger_specialty != incident)
				continue
			var/mob/living/expert = trip.payload_ref?.resolve()
			if(expert?.client && freight_payload_on_hull(expert, ship.port))
				to_chat(expert, span_notice("[dispatch_message] Вам знакомо это оборудование. Предложите экипажу помощь."))
		switch(incident)
			if("ticking")
				var/obj/structure/closet/crate/freight_contract/crate = payload
				crate.freight_countdown(ship_ref, incident_deadline)
			if("rats")
				next_alarm = world.time + (10 SECONDS)
				release_freight_rats(payload, ship, 1)
			if("stowaway")
				INVOKE_ASYNC(src, PROC_REF(invite_stowaway))
	// The crate owns its countdown. A stalled poll must still expire after relocation.
	if(incident == "ticking")
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	if(incident == "stowaway")
		return
	if(incident == "vents" || incident == "fragile")
		check_cargo_placement(payload, ship)
		return
	if(world.time >= next_alarm)
		next_alarm = world.time + (incident_deadline - world.time <= (15 SECONDS) ? (3 SECONDS) : (10 SECONDS))
		if(freight_payload_on_hull(payload, ship.port))
			cargo_problem_pulse(payload, ship)
		if(incident == "rats" || incident == "leak")
			if(freight_payload_on_hull(payload, ship.port))
				if(incident == "leak")
					spill_freight_coolant(payload, ship)
				else
					payload.Shake(duration = 0.6 SECONDS)
					playsound(payload, 'sound/mobs/non-humanoids/mouse/mousesqueek.ogg', 45, TRUE)
			return
		playsound(payload, 'sound/items/barcodebeep.ogg', 45, TRUE)
		payload.Shake(duration = 0.4 SECONDS)

/// Claim the event before notifications, deletion or effects can invoke other handlers.
/datum/overmap_freight_contract/proc/resolve_incident(success, emergency = FALSE)
	if(!incident_deadline || status != FREIGHT_CONTRACT_ACTIVE || settling || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	var/event_kind = incident
	set_freight_incident_visual(payload, FALSE)
	update_freight_manifest_incident_notice(emergency ? "Проблема устранена аварийным способом." : success ? "Проблема устранена." : "Проблема не устранена.")
	incident = null
	incident_deadline = null
	if(emergency && event_kind == "battery")
		reward = round(reward * 0.9)
		incident_report = "Часть секций обесточена. Удержано 10%."
	else if(emergency)
		reward = round(reward * 0.75)
		incident_report = "Аварийный сброс. Потеряно 25% оплаты."
	else if(success)
		if(event_kind == "calibration")
			reward += round(reward * 0.15)
			incident_report = "Оба замера приняты. Начислена премия 15%."
		else if(event_kind == "sample")
			reward += round(reward * 0.25)
			incident_report = "Данные приняты. Премия 25% включена в оплату."
		else
			incident_report = "Груз стабилизирован. Оплата сохранена."
	else
		switch(event_kind)
			if("cascade")
				if(!secured_at)
					fail("Контроллер вышел из строя. Партия забракована.")
					return
				reward = round(reward * 0.65)
				incident_report = "Резерв спас часть партии. Удержано 35%."
			if("flood")
				reward = round(reward * (secured_at ? 0.7 : 0.35))
				incident_report = secured_at ? "Отсек остался сырым. Удержано 30%." : "Партия затоплена. Удержано 65%."
			if("battery")
				reward = round(reward * 0.7)
				incident_report = "Батарея разряжена. Удержано 30%."
			if("sorting")
				reward = round(reward * 0.85)
				incident_report = "Потребовалась пересортировка. Удержано 15%."
			if("calibration")
				incident_report = "Замеры не получены. Основной тариф сохранён."
			if("rats")
				if(freight_payload_on_hull(payload, ship.port))
					release_freight_rats(payload, ship, 3)
				incident_report = "Гнездо опустело. Проверьте трюм и проводку."
			if("leak")
				reward = round(reward * 0.75)
				incident_report = "Хладагент вытек. Потеряно 25% оплаты."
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
			if("stowaway")
				incident_report = "Окно помощи закрылось до выхода безбилетника."
			if("sample")
				incident_report = "Окно телеметрии закрыто. Оплата без премии."
			else
				expire_cargo_problem(event_kind, payload, ship)
	if(!success && (event_kind in list("battery", "sorting", "leak", "cold", "label", "motor", "smoke", "butterflies", "flour", "roaches", "gyro", "magnet", "vents", "fragile")))
		var/previous_standing = ship.freight_reputation_for(source_name)
		var/new_standing = ship.adjust_freight_reputation(source_name, -FREIGHT_MINIGAME_REPUTATION_PENALTY, "Не устранена неисправность груза [freight_waybill_number].", null, count_outcome = FALSE)
		var/reputation_delta = new_standing - previous_standing
		if(reputation_delta)
			incident_report += " Репутация [source_name] [reputation_delta]."
	ship.notify_freight_crew("[freight_waybill_number || operation_id] · [incident_report]", dispatch = TRUE)

/// Only ship crew, a VIEW-authorized operator, or the passenger assigned to this exact incident may resolve it.
/datum/overmap_freight_contract/proc/incident_operator_authorized(mob/user)
	if(!isliving(user) || !user.mind)
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	return ship && (overmap_freight_crew_member(user.mind, ship.port) || ship.freight_has_permission(user.mind, "VIEW") || is_specialist(user))

/datum/overmap_freight_contract/proc/respond_to_incident(mob/user, atom/movable/payload)
	if(!incident_deadline || payload_ref?.resolve() != payload || !isliving(user) || !incident_operator_authorized(user) || !user.can_perform_action(payload) || !user.Adjacent(payload))
		return
	if(incident in list("ticking", "stowaway", "vents", "fragile"))
		to_chat(user, span_warning(incident_description()))
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	var/event_kind = incident
	var/first_step = secured_at
	if(incident == "label" || incident == "sorting")
		var/prompt = incident == "sorting" ? "Введите номер секции с мигающей лампой. Сверьте его на корпусе." : "Введите четыре цифры с уцелевшей части этикетки."
		var/answer = tgui_input_text(user, prompt, "Сверка маркировки", max_length = 4, timeout = 20 SECONDS)
		if(QDELETED(src) || QDELETED(user) || QDELETED(payload) || incident != event_kind || !incident_deadline || payload_ref?.resolve() != payload || !incident_operator_authorized(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
			return
		if(world.time >= incident_deadline)
			resolve_incident(FALSE)
		else if(answer == "[label_code]")
			resolve_incident(TRUE)
		else if(answer)
			to_chat(user, span_warning("Номер не совпал. Осмотрите груз и попробуйте ещё раз."))
		return
	var/emergency = FALSE
	if(incident == "calibration" && secured_at && world.time < secured_at + (10 SECONDS))
		to_chat(user, span_notice("Датчик прогревается. Осталось [ceil((secured_at + (10 SECONDS) - world.time) / (1 SECONDS))] с."))
		return
	if(incident == "battery")
		var/choice = tgui_alert(user, "Переключить все секции за 16 секунд или сохранить основную партию за 3 секунды с удержанием 10%?", "Резервное питание", list("Все секции", "Основная партия", "Отмена"), timeout = 10 SECONDS)
		if(!(choice in list("Все секции", "Основная партия")))
			return
		emergency = choice == "Основная партия"
	else if(incident == "pressure")
		var/choice = tgui_alert(user, "Обычный сброс займёт 12 секунд. Аварийный займёт 3 секунды, но заказчик удержит четверть оплаты.", "Давление растёт", list("Обычный", "Аварийный", "Отмена"), timeout = 10 SECONDS)
		if(!(choice in list("Обычный", "Аварийный")))
			return
		emergency = choice == "Аварийный"
	if(QDELETED(src) || !incident_deadline || incident != event_kind || QDELETED(payload) || QDELETED(user) || !incident_operator_authorized(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
		return
	var/duration = emergency ? (3 SECONDS) : (12 SECONDS)
	if(!emergency && incident == "battery")
		duration = 16 SECONDS
	if(incident == "calibration")
		duration = 6 SECONDS
	if(incident == "flood" && secured_at)
		var/datum/overmap/ship/hull_ship = ship_ref?.resolve()
		if(!hull_ship)
			return
		if(length(cargo_exits(payload, hull_ship)))
			duration = 5 SECONDS
			to_chat(user, span_notice("Есть место для слива. Осушение займёт пять секунд."))
		else
			duration = 18 SECONDS
			to_chat(user, span_notice("Слив перекрыт. Придётся откачивать вручную."))
	if(!emergency && duration > (6 SECONDS) && incident != "pressure" && is_specialist(user))
		duration = 6 SECONDS
		to_chat(user, span_notice("Профессиональный опыт сокращает работу до шести секунд."))
	var/obj/item/tool = user.get_active_held_item()
	var/using_tool = tool && ((incident == "motor" && tool.tool_behaviour == TOOL_WRENCH) || (incident == "smoke" && tool.tool_behaviour == TOOL_SCREWDRIVER) || (incident == "magnet" && tool.tool_behaviour == TOOL_MULTITOOL))
	if(using_tool)
		duration = 4 SECONDS
		to_chat(user, span_notice("С инструментом работа займёт четыре секунды."))
	var/second_latch = incident == "gyro" && first_operator
	if(second_latch && first_operator.resolve() != user)
		duration = 4 SECONDS
	if(!do_after(user, duration, target = payload))
		return
	if(QDELETED(src) || QDELETED(user) || QDELETED(payload) || payload_ref?.resolve() != payload || !incident_deadline || !incident_operator_authorized(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	if(incident != event_kind || secured_at != first_step)
		return
	if(!secured_at && (incident in list("cascade", "flood", "calibration")))
		secured_at = world.time
		payload.visible_message(span_notice("[payload]: [incident_description()]"))
		var/datum/overmap/ship/ship = ship_ref?.resolve()
		ship?.notify_freight_crew("[freight_waybill_number] · [incident_description()]", dispatch = TRUE)
		return
	if(using_tool && (QDELETED(tool) || user.get_active_held_item() != tool))
		return
	// Two people can work in parallel. A solo operator still needs two distinct actions.
	if(incident == "gyro" && !second_latch)
		if(!first_operator)
			first_operator = WEAKREF(user)
			payload.visible_message(span_notice("[payload]: [incident_description()]"))
			return
		if(first_operator.resolve() == user)
			return
	resolve_incident(TRUE, emergency)

/obj/structure/closet/crate/freight_contract/click_alt(mob/user)
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!contract?.incident_deadline)
		if(contract?.freight_waybill_number && contract.inspect_freight_manifest(user, src))
			return CLICK_ACTION_SUCCESS
		return ..()
	contract.respond_to_incident(user, src)
	return CLICK_ACTION_SUCCESS

/obj/structure/shipping_container/freight_contract/click_alt(mob/user)
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!contract?.incident_deadline)
		if(contract?.freight_waybill_number && contract.inspect_freight_manifest(user, src))
			return CLICK_ACTION_SUCCESS
		return ..()
	contract.respond_to_incident(user, src)
	return CLICK_ACTION_SUCCESS

/// Only a passenger travelling on this ship can apply their occupational bonus.
/datum/overmap_freight_contract/proc/is_specialist(mob/user)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return FALSE
	for(var/datum/overmap_freight_contract/trip as anything in ship.freight_contracts)
		if(trip.kind != FREIGHT_KIND_PASSENGER || trip.status != FREIGHT_CONTRACT_ACTIVE || trip.payload_ref?.resolve() != user)
			continue
		return incident && trip.passenger_specialty == incident
	return FALSE
