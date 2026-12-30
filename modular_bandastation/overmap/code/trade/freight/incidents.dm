/// Corporations whose shipments can require active cold-chain handling.
/proc/overmap_freight_has_cold_chain(source_name)
	var/list/definition = overmap_freight_sender(source_name)
	return !!definition?["cold_chain"]

/// Keep the positive share constant. Short-handed crews never accrue extra bad rolls.
/proc/overmap_freight_incident_tier(roll, quiet_legs, crew_count)
	if(!isnum(roll) || roll < 1 || roll > 100)
		return null
	var/major = FREIGHT_MAJOR_CHANCE
	var/minor = FREIGHT_MINOR_CHANCE
	if(crew_count < FREIGHT_FULL_CREW_MIN)
		major /= FREIGHT_SMALL_CREW_DIVISOR
		minor /= FREIGHT_SMALL_CREW_DIVISOR
	else if(quiet_legs >= 2)
		minor += 25
	else if(quiet_legs == 1)
		minor += 10
	if(roll <= major)
		return "major"
	if(roll <= major + FREIGHT_BONUS_CHANCE)
		return "bonus"
	if(roll <= major + FREIGHT_BONUS_CHANCE + minor)
		return "minor"
	return null

/datum/overmap/ship
	var/freight_quiet_legs = 0
	var/freight_leg_origin
	/// Snapshot once at departure. A passenger joining or a crew disconnect cannot reroll cargo.
	var/freight_leg_crew
	var/freight_leg_alarm = FALSE

/datum/overmap/ship/proc/has_freight_cargo()
	for(var/datum/overmap_freight_contract/load as anything in freight_contracts)
		if(load.status == FREIGHT_CONTRACT_ACTIVE && !load.accepting && load.kind != FREIGHT_KIND_PASSENGER && freight_payload_on_hull(load.payload_ref?.resolve(), port))
			return TRUE
	return FALSE

/// Count the voyage once per hull, even if the crew carries several consignments.
/datum/overmap/ship/proc/freight_departed(node)
	freight_leg_crew = freight_active_crew_count()
	if(!node || !has_freight_cargo())
		freight_leg_origin = null
		return
	freight_leg_origin = node
	freight_leg_alarm = FALSE

/datum/overmap/ship/proc/freight_arrived(node)
	if(!node || !freight_leg_origin)
		return
	if(node != freight_leg_origin && freight_leg_crew >= FREIGHT_FULL_CREW_MIN && !freight_leg_alarm && has_freight_cargo())
		freight_quiet_legs = min(3, freight_quiet_legs + 1)
	freight_leg_origin = null

/datum/overmap/ship/proc/freight_alarm_available()
	if(world.time < freight_next_alarm)
		return FALSE
	var/active_alarm_count = 0
	for(var/datum/overmap_freight_contract/load as anything in freight_contracts)
		if(load.status == FREIGHT_CONTRACT_ACTIVE && load.incident_deadline)
			active_alarm_count++
			if(active_alarm_count >= FREIGHT_MAX_ALARMS)
				return FALSE
	return TRUE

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
	var/fire_extinguished = FALSE
	var/mutable_appearance/packing_fire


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
	if(packing_fire)
		UnregisterSignal(payload, COMSIG_ATOM_EXTINGUISH)
		payload.cut_overlay(packing_fire)
		packing_fire = null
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
	// A rigged shipment replaces the ordinary roll, never adding a second incident.
	var/obj/structure/closet/crate/freight_contract/crate = payload_ref?.resolve()
	if(istype(crate) && crate.sender_trap)
		incident = crate.sender_trap
	else
		incident = pick_random_cargo_incident()
	if(!incident)
		return FALSE
	flight_remaining = rand(FREIGHT_INCIDENT_DELAY_MIN, FREIGHT_INCIDENT_DELAY_MAX)
	return TRUE

/datum/overmap_freight_contract/proc/pick_random_cargo_incident()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return FALSE
	var/crew_count = isnull(ship.freight_leg_crew) ? ship.freight_active_crew_count() : ship.freight_leg_crew
	var/tier = overmap_freight_incident_tier(rand(1, 100), ship.freight_quiet_legs, crew_count)
	if(!tier)
		return FALSE
	return pick_freight_event(tier)

/datum/overmap_freight_contract/proc/pick_freight_event(tier)
	var/list/kind_definition = overmap_freight_kind_data(kind)
	var/list/weights = freight_incident_pool(tier, kind_definition?["crate_incidents"], overmap_freight_has_cold_chain(source_name))
	if(!length(weights))
		return FALSE
	return pick_weight(weights)

/datum/overmap_freight_contract/proc/incident_description()
	if(!incident_deadline)
		return incident_report
	var/list/event = freight_incident_definition(incident)
	if(event?["followup"] && (incident == "gyro" ? first_operator : secured_at))
		return event["followup"]
	return event?["description"]

/datum/overmap_freight_contract/proc/process_incident()
	if(settling || status != FREIGHT_CONTRACT_ACTIVE || kind == FREIGHT_KIND_PASSENGER || incident_report)
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	if(!incident_deadline)
		var/guaranteed = ship.freight_quiet_legs >= 3 && ship.freight_leg_crew >= FREIGHT_FULL_CREW_MIN && ship.freight_leg_origin && !ship.freight_leg_alarm
		if(!incident && !incident_roll_pending && !guaranteed)
			return
		if(!ship.navigation?.manual_helm_available() || !freight_payload_on_hull(payload, ship.port))
			return
		if(incident_roll_pending)
			incident_roll_pending = FALSE
			roll_cargo_incident()
		// After three quiet voyages start one alarm immediately, including on carried-over cargo.
		if(!incident && !guaranteed)
			return
		if(incident)
			flight_remaining -= FREIGHT_AUDIT_INTERVAL
		if((!guaranteed && flight_remaining > 0) || !ship.freight_alarm_available())
			return
		if(!incident)
			incident = pick_freight_event("minor")
		ship.freight_quiet_legs = 0
		ship.freight_leg_alarm = TRUE
		ship.freight_next_alarm = world.time + FREIGHT_INCIDENT_SPACING
		var/duration = 60 SECONDS
		if(incident == "rats" || incident == "leak")
			duration = 30 SECONDS
		else if(incident in list("stowaway", "cryo", "fugitive"))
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
		var/signal_name = (incident == "sample" || incident == "calibration") ? "Запрос телеметрии." : "Требуется осмотр."
		if(incident in list("fire", "radiation", "surplus", "cache", "monkeys", "spiders", "organism", "cryo", "stowaway", "fugitive"))
			signal_name = incident_description()
		var/obj/structure/closet/crate/freight_contract/crate_payload = payload
		if(istype(crate_payload) && crate_payload.sender_trap)
			signal_name = "Обнаружены следы подмены груза отправителем [source_name]. Требуется осмотр."
		var/dispatch_message = "Трюм · [freight_waybill_number || operation_id] · [payload_name]. [signal_name] Осталось [duration / (1 SECONDS)] с."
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
			if("stowaway", "cryo", "fugitive")
				INVOKE_ASYNC(src, PROC_REF(invite_stowaway))
			if("monkeys", "spiders")
				release_freight_animals(incident, payload, ship, 1)
			if("fire")
				// Only the wrapping burns. Damage to the sealed crate would fail the contract immediately.
				packing_fire = GLOB.fire_overlay
				payload.add_overlay(packing_fire)
				RegisterSignal(payload, COMSIG_ATOM_EXTINGUISH, PROC_REF(douse_packing))
	// The crate owns its countdown. A stalled poll must still expire after relocation.
	if(incident == "ticking")
		return
	if(incident == "fire" && fire_extinguished)
		resolve_incident(TRUE)
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	if(incident in list("stowaway", "cryo", "fugitive"))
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
	// A possession callback may run login/logout before the caller can determine ownership.
	// Only that final handoff is protected; the ghost poll itself still expires normally.
	if(stowaway_transfer_pending || !incident_deadline || status != FREIGHT_CONTRACT_ACTIVE || settling || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!ship || !payload || ship.navigation?.relocating)
		return
	var/event_kind = incident
	var/previous_reward = reward
	set_freight_incident_visual(payload, FALSE)
	var/result = emergency ? "Проблема устранена аварийным способом." : success ? "Проблема устранена." : "Проблема не устранена."
	if(event_kind == "cache")
		result = emergency ? "Незаявленный товар изъят экипажем." : success ? "Тайник задекларирован." : "Тайник опечатан до приёмки."
	update_freight_manifest_incident_notice(result)
	incident = null
	incident_deadline = null
	if(event_kind == "cache" && emergency)
		var/goods = pick(/obj/item/card/emag, /obj/item/grenade/empgrenade, /obj/item/gun/ballistic/automatic/pistol)
		new goods(get_turf(payload))
		incident_report = "Содержимое тайника извлечено. Тариф без премии."
	else if(emergency && event_kind == "cold")
		reward = round(reward * 0.85)
		incident_report = "Тёплая секция изолирована. Удержано 15%."
	else if(emergency && event_kind == "battery")
		reward = round(reward * 0.9)
		incident_report = "Часть секций обесточена. Удержано 10%."
	else if(emergency)
		reward = round(reward * 0.75)
		incident_report = "Аварийный сброс. Потеряно 25% оплаты."
	else if(success)
		if(event_kind == "surplus")
			var/extra = pick(/obj/item/mod/module/jetpack, /obj/item/mod/module/magboot, /obj/item/mod/module/storage/large_capacity)
			new extra(get_turf(payload))
			incident_report = "Лишний модуль MOD снят с упаковки."
		else if(event_kind == "cache")
			reward += round(reward * 0.2)
			incident_report = "Таможня опечатала тайник. За декларацию начислена премия 20%."
		else if(event_kind == "calibration")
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
			if("fire")
				reward = round(reward * 0.6)
				incident_report = "Упаковка выгорела. Удержано 40% оплаты."
			if("radiation")
				if(freight_payload_on_hull(payload, ship.port))
					radiation_pulse(payload, max_range = 3, threshold = 0.3)
				incident_report = "Аварийный экран закрылся после выброса. Проверьте дозиметры."
			if("monkeys", "spiders", "organism")
				if(freight_payload_on_hull(payload, ship.port))
					release_freight_animals(event_kind, payload, ship, event_kind == "organism" ? 1 : 2)
				incident_report = "Живой груз на свободе. Осмотрите трюм."
			if("cache")
				incident_report = "Тайник опечатан до сдачи груза."
			if("surplus")
				incident_report = "Дополнительный комплект остался у отправителя."
			if("stowaway", "cryo", "fugitive")
				incident_report = "Отсек закрылся. Никто не вышел."
			if("sample")
				incident_report = "Окно телеметрии закрыто. Оплата без премии."
			else
				expire_cargo_problem(event_kind, payload, ship)
	if(condition_witness && reward > 0 && reward < previous_reward)
		var/compensation = round((previous_reward - reward) / 2)
		reward += compensation
		incident_report += " Страховое возмещение по акту осмотра +[compensation] кр. Текущий тариф [reward] кр."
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
	if(incident in list("ticking", "stowaway", "cryo", "fugitive", "fire", "vents", "fragile"))
		to_chat(user, span_warning(incident_description()))
		return
	if(world.time >= incident_deadline)
		resolve_incident(FALSE)
		return
	var/event_kind = incident
	var/first_step = secured_at
	if(incident == "label" || incident == "sorting")
		var/prompt = incident == "sorting" ? "Введите номер секции с мигающей лампой. Сверьте его на корпусе." : "Введите четыре цифры с уцелевшей части этикетки."
		var/answer = tgui_input_text(user, prompt, "Сверка маркировки", max_length = 4, timeout = 20 SECONDS, force_tgui = TRUE)
		if(QDELETED(src) || QDELETED(user) || QDELETED(payload) || incident != event_kind || !incident_deadline || payload_ref?.resolve() != payload || !incident_operator_authorized(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
			return
		if(world.time >= incident_deadline)
			resolve_incident(FALSE)
		else if(answer == "[label_code]")
			resolve_incident(TRUE)
		else if(answer)
			to_chat(user, span_warning("Номер не совпал. Осмотрите груз и попробуйте ещё раз."))
		return
	if(event_kind == "cache")
		var/choice = tgui_alert(user, "Задекларируйте находку за 20% премии или заберите содержимое без премии.", "Незаявленный груз", list("Декларация", "Забрать", "Отмена"), timeout = 15 SECONDS, force_tgui = TRUE)
		if(QDELETED(src) || QDELETED(payload) || QDELETED(user) || incident != event_kind || !incident_deadline || world.time >= incident_deadline || payload_ref?.resolve() != payload || !incident_operator_authorized(user) || !user.Adjacent(payload) || !user.can_perform_action(payload))
			return
		if(choice == "Декларация")
			resolve_incident(TRUE)
		else if(choice == "Забрать")
			resolve_incident(TRUE, emergency = TRUE)
		return
	var/emergency = FALSE
	if(incident == "calibration" && secured_at && world.time < secured_at + (10 SECONDS))
		to_chat(user, span_notice("Датчик прогревается. Осталось [ceil((secured_at + (10 SECONDS) - world.time) / (1 SECONDS))] с."))
		return
	if(incident == "cold")
		var/choice = tgui_alert(user, "Полное охлаждение займёт 12 секунд. За 3 секунды можно изолировать тёплую секцию с потерей 15% тарифа. Бездействие обойдётся в 50%.", "Холодовая цепь", list("Охладить", "Изолировать", "Отмена"), timeout = 10 SECONDS, force_tgui = TRUE)
		if(!(choice in list("Охладить", "Изолировать")))
			return
		emergency = choice == "Изолировать"
	else if(incident == "battery")
		var/choice = tgui_alert(user, "Переключить все секции за 16 секунд или сохранить основную партию за 3 секунды с удержанием 10%?", "Резервное питание", list("Все секции", "Основная партия", "Отмена"), timeout = 10 SECONDS, force_tgui = TRUE)
		if(!(choice in list("Все секции", "Основная партия")))
			return
		emergency = choice == "Основная партия"
	else if(incident == "pressure")
		var/choice = tgui_alert(user, "Обычный сброс займёт 12 секунд. Аварийный займёт 3 секунды, но заказчик удержит четверть оплаты.", "Давление растёт", list("Обычный", "Аварийный", "Отмена"), timeout = 10 SECONDS, force_tgui = TRUE)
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
	var/list/event = freight_incident_definition(incident)
	var/using_tool = tool && event?["tool"] && tool.tool_behaviour == event["tool"]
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
