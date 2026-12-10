/// Pick once per board entry so that the advert, ghost poll and assignment agree.
/proc/freight_passenger_profile(corporation)
	var/static/list/profiles = list(
		"Концерн Sable" = list(
			"Инспектор производства" = list("seal", "Попросите показать крепления груза и составьте список нарушений."),
			"Профсоюзный делегат" = list("seal", "Узнайте, кому достаются премии. Добейтесь обещания для грузчиков."),
			"Мастер смены" = list("seal", "Вы ищете пропавшую партию стали. Сверьте манифест с логистом."),
		),
		"Зелёная Экспансия" = list(
			"Переселенец" = list("seal", "Вы летите к семье. Попросите показать колонию на карте и найдите попутчика."),
			"Картограф" = list("sample", "Узнайте у пилота название опасного участка и предложите ему своё."),
			"Врач колонии" = list("cold", "Выбираете перевозчика для эвакуации. Попросите экскурсию в медотсек."),
		),
		"Ol Corp" = list(
			"Агроном" = list("cold", "Проведите опрос о вкусе гидропонных овощей. Найдите худший сорт."),
			"Пасечник" = list("cold", "Вас беспокоит гул в трюме. Убедите логиста проверить груз вместе с вами."),
			"Ресторанный критик" = list("cold", "Попросите приготовить фирменное блюдо корабля и объявите оценку перед высадкой."),
		),
		"Верфи Зувийена" = list(
			"Корабельный инженер" = list("seal", "Попросите механика показать самый капризный узел корабля."),
			"Оценщик судов" = list("seal", "Узнайте цену судна по отдельности у капитана и у рядового матроса."),
			"Стажёр лоцмана" = list("seal", "Уговорите пилота прокомментировать стыковку и запишите порядок действий."),
		),
		"WitherVit" = list(
			"Оценщик артефактов" = list("sample", "Выберите на борту самую странную вещь и предложите владельцу выставить её на торги."),
			"Корреспондент" = list("sample", "Возьмите два интервью о самом неудачном рейсе и сравните версии."),
			"Экспедиционный фотограф" = list("seal", "Соберите экипаж на групповое фото. Договоритесь, кто будет в центре кадра."),
		),
		"Donk Co." = list(
			"Дегустатор" = list("cold", "Проведите слепой опрос о любимой начинке и придумайте новый вкус."),
			"Торговый представитель" = list("cold", "Убедите капитана назвать следующий рейс в честь Donk Co."),
			"Курьер с претензией" = list("cold", "Ваш прошлый заказ остыл. Выясните, кто отвечает за сроки доставки."),
		),
		"Interdyne Pharmaceutics" = list(
			"Клинический исследователь" = list("sample", "Найдите добровольца и сравните его самочувствие до и после прыжка."),
			"Специалист по сну" = list("sample", "Расспросите вахту о режиме сна и предложите график отдыха."),
			"Страховой врач" = list("cold", "Попросите показать аптечку и узнайте, кто оказывает первую помощь."),
		),
		"Nanotrasen" = list(
			"Корпоративный аудитор" = list("sample", "Спросите капитана, за что платят премии. Сверьте ответ с мнением матроса."),
			"Архивист" = list("sample", "Восстановите историю названия корабля по рассказам экипажа."),
			"Рекрутер" = list("sample", "Проведите шуточное собеседование и выберите кандидата в кадровый резерв."),
		),
	)
	var/list/pool = profiles[corporation]
	if(!length(pool))
		return null
	var/title = pick(pool)
	var/list/profile = pool[title]
	return list("title" = title, "specialty" = profile[1], "brief" = profile[2])

/datum/outfit/freight_passenger/business
	uniform = /obj/item/clothing/under/suit/black

/datum/outfit/freight_passenger/field
	uniform = /obj/item/clothing/under/color/green

/datum/outfit/freight_passenger/technical
	uniform = /obj/item/clothing/under/color/blue

/datum/outfit/freight_passenger/traveller
	uniform = /obj/item/clothing/under/color/brown

/proc/freight_passenger_outfit(corporation)
	switch(corporation)
		if("Nanotrasen", "WitherVit")
			return /datum/outfit/freight_passenger/business
		if("Ol Corp", "Зелёная Экспансия")
			return /datum/outfit/freight_passenger/field
		if("Верфи Зувийена", "Концерн Sable")
			return /datum/outfit/freight_passenger/technical
	return /datum/outfit/freight_passenger/traveller

/datum/overmap_freight_contract/proc/brief_passenger(mob/living/passenger, list/offer, undercover)
	if(QDELETED(src) || QDELETED(passenger) || !passenger.mind || status != FREIGHT_CONTRACT_ACTIVE)
		return
	passenger_title = offer["shipment"]
	passenger_specialty = offer["specialty"]
	to_chat(passenger, span_boldnotice("[offer["shipment"]] · [source_name] → [destination_name]. [offer["brief"]]"))
	to_chat(passenger, span_notice("При стыковке оставайтесь в зоне камеры трюма и подтвердите высадку по запросу экипажа. Затем оцените поездку от 1 до 5: выплата составит от 60% до 140% тарифа. Можно пропустить отзыв."))
	var/expertise
	switch(passenger_specialty)
		if("cold")
			expertise = "резервное охлаждение"
		if("seal")
			expertise = "ремонт креплений"
		if("sample")
			expertise = "сбор телеметрии"
	if(expertise)
		to_chat(passenger, span_notice("Ваша специализация — [expertise]. При таком событии используйте Alt+ЛКМ по грузу. Вам нужно 6 секунд вместо 12."))
	if(!undercover)
		return
	var/datum/antagonist/freight_agent/agent = new
	agent.operation = pick("invoice", "records", "identity")
	agent.mission = new /datum/objective
	agent.mission.owner = passenger.mind
	switch(agent.operation)
		if("invoice")
			agent.mission.explanation_text = "У грузовой камеры подмените накладную. Перевозчик потеряет четверть платы за ваш билет."
		if("records")
			agent.mission.explanation_text = "Скопируйте закрытый журнал рейса около навигационной консоли или грузовой камеры."
		if("identity")
			agent.mission.explanation_text = "Снимите образец голоса рядом с членом экипажа вашего судна."
	agent.arrival = new /datum/objective("Высадитесь живым через штатную сдачу контракта в пункте [destination_name].")
	agent.arrival.owner = passenger.mind
	agent.objectives += list(agent.mission, agent.arrival)
	if(passenger.mind.add_antag_datum(agent) && !QDELETED(src) && status == FREIGHT_CONTRACT_ACTIVE && !QDELETED(passenger))
		passenger_agent = WEAKREF(agent)
		covert_action = new(src)
		covert_action.Grant(passenger)

/datum/antagonist/freight_agent
	name = "Агент конкурента"
	roundend_category = "Агенты торговых корпораций"
	show_in_antagpanel = FALSE
	jobban_flag = ROLE_TRAITOR
	var/operation
	var/datum/objective/mission
	var/datum/objective/arrival

/datum/antagonist/freight_agent/greet()
	to_chat(owner.current, span_userdanger("Вы агент конкурента. Ваше задание ограничено этим рейсом. Сохраните прикрытие."))
	to_chat(owner.current, span_notice("После отстыковки подойдите к цели и нажмите «Тайное поручение». Не двигайтесь 8 секунд. Экипаж может заметить ваши действия."))
	owner.announce_objectives()

/datum/action/innate/freight_covert
	name = "Тайное поручение"
	desc = "Выполнить задание у цели во время полёта. Требуется 8 секунд."
	button_icon = 'icons/mob/actions/actions_silicon.dmi'
	button_icon_state = "camera_jump"
	check_flags = AB_CHECK_INCAPACITATED|AB_CHECK_HANDS_BLOCKED|AB_CHECK_CONSCIOUS
	can_be_shared = FALSE
	var/busy = FALSE

/datum/action/innate/freight_covert/Activate()
	var/datum/overmap_freight_contract/contract = target
	var/mob/living/user = owner
	if(busy || !istype(user) || QDELETED(contract))
		return
	var/datum/antagonist/freight_agent/agent = contract.passenger_agent?.resolve()
	if(!agent || agent.owner != user.mind || agent.mission.completed)
		return
	var/atom/focus = contract.covert_target(user, agent)
	if(!focus)
		to_chat(user, span_warning("Дождитесь свободного полёта и встаньте рядом с целью. [agent.mission.explanation_text]"))
		return
	busy = TRUE
	user.visible_message(span_notice("[user] сосредоточенно изучает [focus]."), span_notice("Вы начинаете запись…"))
	var/success = do_after(user, 8 SECONDS, target = focus)
	if(QDELETED(src))
		return
	busy = FALSE
	if(!success || QDELETED(contract) || QDELETED(agent) || QDELETED(focus) || agent.mission.completed || contract.covert_target(user, agent, focus) != focus)
		return
	agent.mission.completed = TRUE
	action_disabled = TRUE
	var/datum/overmap/ship/ship = contract.ship_ref.resolve()
	if(agent.operation == "identity")
		var/mob/living/crew = focus
		to_chat(user, span_notice("Образец передан заказчику. [crew.real_name], [crew.mind.assigned_role?.title]."))
	else if(agent.operation == "records")
		var/list/manifest = list()
		for(var/datum/overmap_freight_contract/shipment as anything in ship.freight_contracts)
			if(!shipment.accepting && shipment.status == FREIGHT_CONTRACT_ACTIVE)
				manifest += "[shipment.source_name] → [shipment.destination_name] ([shipment.reward] кр.)"
		to_chat(user, span_notice("Копия манифеста: [jointext(manifest, ", ")]."))
	if(agent.operation == "invoice")
		contract.reward = round(contract.reward * 0.75)
		ship.notify_freight_crew("Пересчёт пассажирского тарифа. Новая сумма: [contract.reward] кр.")
	else
		ship.notify_freight_crew("Зафиксирована несанкционированная передача данных с борта.")
	log_game("[key_name(user)] completed [agent.operation] on [ship.port] ([contract.operation_id]).")
	to_chat(user, span_boldnotice("Поручение выполнено. Теперь доберитесь до места назначения."))

/datum/overmap_freight_contract/proc/covert_target(mob/living/user, datum/antagonist/freight_agent/agent, atom/required)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(user) || !user.client || user.incapacitated || !user.mind || user.mind != agent.owner || user.mind.has_antag_datum(/datum/antagonist/freight_agent) != agent || payload_ref?.resolve() != user || !isturf(user.loc) || !ship?.navigation?.manual_helm_available() || settling || !check_validity())
		return null
	for(var/atom/movable/candidate in range(1, user))
		if((required && candidate != required) || !user.Adjacent(candidate) || !freight_payload_on_hull(candidate, ship.port))
			continue
		if(agent.operation == "identity")
			var/mob/living/crew = candidate
			if(istype(crew) && crew != user && crew.mind && crew.stat == CONSCIOUS && overmap_freight_crew_member(crew.mind, ship.port))
				return crew
		else if(istype(candidate, /obj/machinery/camera/freight_contract) || (agent.operation == "records" && istype(candidate, /obj/machinery/computer/overmap_navigation)))
			return candidate
	return null

/// Cancel and timeout skip the review. Only a validated delivery may store the result.
/datum/overmap_freight_contract/proc/request_trip_rating(mob/living/passenger)
	var/list/options = list()
	for(var/stars in 1 to 5)
		var/amount = round(reward * (0.4 + 0.2 * stars))
		options["[stars]/5 · [amount] кр. перевозчику"] = stars
	options["Без оценки · [reward] кр. перевозчику"] = 0
	var/choice = tgui_input_list(passenger, "Оцените обслуживание, комфорт и безопасность. От оценки зависит выплата за этот рейс. Отмена или пропуск сохранят тариф [reward] кр.", "Оценка поездки", options, timeout = 20 SECONDS)
	return choice in options ? options[choice] : 0
