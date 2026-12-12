/// Pick once per board entry so that the advert, ghost poll and assignment agree.
/proc/freight_passenger_profile(corporation, title = null, list/remaining_titles = null)
	var/static/list/profiles = list(
		"Концерн Sable" = list(
			"Инспектор производства" = list("seal", "В прошлой партии помялись калибры. Попросите показать, как здесь крепят груз, и согласуйте с перевозчиком один пункт для акта приёмки."),
			"Профсоюзный делегат" = list("gyro", "Вам жаловались, что ночные погрузки никто не оплачивает. Узнайте, как здесь делят премии, и предложите условие для следующего договора."),
			"Мастер смены" = list("motor", "На заводе спорят, кто отвечает за царапины на стали. Обсудите с экипажем, как передавать груз так, чтобы потом можно было установить причину."),
			"Ученик токаря" = list("motor", "Это ваша первая командировка. Попросите моряка научить вас одному местному выражению и попробуйте употребить его перед высадкой."),
			"Диспетчер литейной" = list("battery", "Печь встанет, если следующая партия опоздает. Спросите, какой запас времени заложить на разгрузку. Решите, что сообщите смене."),
		),
		"Зелёная Экспансия" = list(
			"Переселенец" = list("seal", "Вас встречает сестра, с которой вы не виделись десять лет. Расспросите попутчика о местных обычаях и выберите слова для встречи."),
			"Картограф" = list("calibration", "В старом атласе этот путь назван тихим. Спросите у пилота, с чем он не согласен, и придумайте примечание на полях."),
			"Врач колонии" = list("cold", "Колонии нужен перевозчик для маломобильных пациентов. Обсудите, где в пути разместить носилки и кто встретит их у причала."),
			"Учительница колонии" = list("sample", "Дети прислали вопрос о том, как в космосе узнают дорогу домой. Попросите кого-нибудь из экипажа объяснить это без специальных терминов."),
			"Смотритель оранжереи" = list("flood", "В дороге у вас однажды залило целую партию саженцев. Расскажите об этом и попросите совета, как упаковать следующую."),
		),
		"Ol Corp" = list(
			"Агроном" = list("cold", "Новая зелень хорошо растёт, но её никто не ест. Узнайте, чего не хватает в корабельном меню, и предложите сорт для следующего рейса."),
			"Пасечник" = list("cold", "Пчёлы плохо переносят вибрацию. Попросите показать самое тихое место на борту и обсудите, годится ли оно для перевозки ульев."),
			"Ресторанный критик" = list("sample", "Вы пишете о еде в пути. Расспросите о любимом блюде вахты и придумайте с собеседником название для заметки."),
			"Селекционер" = list("calibration", "Вы обещали назвать новый сорт в честь человека, который его вырастит. Узнайте, какое растение прижилось бы на этом судне, и предложите название."),
			"Координатор ярмарки" = list("sorting", "У двух поставщиков перепутали ящики с фруктами. Спросите, какую маркировку экипаж различит даже после ночной смены."),
		),
		"Верфи Зувийена" = list(
			"Корабельный инженер" = list("cascade", "Верфь готовит новую серию судов. Спросите, какой узел неудобнее всего обслуживать, и обсудите одну переделку."),
			"Оценщик судов" = list("seal", "Ваша фирма оценивает корабли по возрасту корпуса. Узнайте, какую доработку владелец считает бесценной, и решите, как учесть её в отчёте."),
			"Стажёр лоцмана" = list("gyro", "Вам предстоит первый зачёт. Пока пилот свободен, спросите, когда лучше прервать заход на стыковку. Повторите ответ своими словами."),
			"Обивщик кают" = list("smoke", "Заказчик требует красивый салон, а вам важен комфорт. Спросите, где на борту удаётся отдохнуть, и предложите недорогую переделку."),
			"Приёмщик верфи" = list("motor", "Вы разбираете спор по гарантии. Попросите описать необычный звук в полёте и решите вместе, стоит ли вызывать мастера к причалу."),
		),
		"WitherVit" = list(
			"Оценщик артефактов" = list("sample", "На аукционе ценят вещи с историей. С разрешения владельца выберите обычный предмет и придумайте для него убедительное описание лота."),
			"Корреспондент" = list("calibration", "В редакции ждут рассказ о трудовой смене. Попросите назвать самый недооценённый труд на борту и согласуйте с собеседником одну цитату."),
			"Экспедиционный фотограф" = list("seal", "Составьте замысел портрета корабля. Предложите экипажу выбрать место и предмет, без которого снимок потеряет смысл."),
			"Реставратор" = list("flood", "В пути отсырела старая коллекция карт. Спросите, где экипаж держит ценные бумаги, и расскажите, какую карту вам удалось спасти."),
			"Наследник коллекции" = list("sorting", "Вы везёте на торги семейную реликвию и сомневаетесь, стоит ли её продавать. Расскажите её историю и выслушайте совет."),
		),
		"Donk Co." = list(
			"Дегустатор" = list("cold", "После месяца проб вы устали от сладких начинок. Узнайте, какой вкус напоминает собеседнику дом, и предложите рецепт для пробной партии."),
			"Торговый представитель" = list("battery", "У вас остался бюджет на один вид пайка. Выясните, что важнее вахте — горячая еда или долгий срок хранения. Обоснуйте свой выбор."),
			"Курьер с претензией" = list("cold", "Клиент получил холодный обед. Выясните, когда на рейсе удобнее проверять температуру, и предложите мирное решение спора."),
			"Автор упаковки" = list("sorting", "Покупатели путают острые и обычные пайки. Попросите придумать знак, который можно узнать при тусклом свете, и опишите новый пакет."),
			"Бывший повар" = list("flood", "Вы собираете рецепты из трёх продуктов. Спросите, что обычно остаётся в кладовой к концу рейса, и предложите из этого ужин."),
		),
		"Interdyne Pharmaceutics" = list(
			"Клинический исследователь" = list("sample", "Вы готовите памятку о первом полёте. Спросите у желающего, что его удивило в первый раз, и предложите первую строчку памятки."),
			"Специалист по сну" = list("calibration", "Вам поручили улучшить отдых между сменами. Узнайте, какой шум будит вахту, и обсудите, как его уменьшить."),
			"Страховой врач" = list("cold", "Уточните, кто встретит пассажира, если ему станет плохо у трапа. Предложите понятную фразу для вызова помощи."),
			"Координатор доноров" = list("battery", "В клинике хотят провести выездную акцию. Спросите, когда экипаж бывает на узле достаточно долго, и выберите подходящее время."),
			"Фармацевт" = list("cold", "В удалённой аптеке часто задерживают приёмку. Обсудите, кому передать охлаждённую партию, если дежурный не выйдет к причалу."),
		),
		"Nanotrasen" = list(
			"Корпоративный аудитор" = list("sample", "Вам поручили сократить бумажную работу. Узнайте, какое поле накладной чаще всего приходится заполнять повторно, и предложите упрощение."),
			"Архивист" = list("sorting", "В каталоге есть только название корабля. Расспросите о его происхождении и зачитайте собеседнику первую строку будущей записи."),
			"Рекрутер" = list("sample", "Вы составляете объявление для новичков. Спросите, с какой обязанностью труднее всего освоиться, и предложите честное описание вакансии."),
			"Радиоведущий" = list("battery", "В следующем эфире прозвучат приветы моряков. Предложите передать короткое пожелание на узел и уточните, как подписать его в эфире."),
			"Инспектор перевозок" = list("cascade", "Вам поступила жалоба на запутанные объявления. Спросите, как пассажир узнает о высадке, и предложите экипажу короткую формулировку."),
		),
	)
	var/list/pool = profiles[corporation]
	if(!length(pool))
		return null
	if(isnull(title))
		if(islist(remaining_titles))
			if(!length(remaining_titles))
				for(var/available_title in pool)
					remaining_titles += available_title
			title = pick_n_take(remaining_titles)
		else
			title = pick(pool)
	var/list/profile = pool[title]
	if(!length(profile))
		return null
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

/datum/action/innate/freight_ticket
	name = "Билет и личные заметки"
	desc = "Вспомнить цель поездки и уточнить место высадки."
	button_icon = 'icons/mob/actions/actions_silicon.dmi'
	button_icon_state = "camera_jump"
	can_be_shared = FALSE

/datum/action/innate/freight_ticket/Activate()
	var/datum/overmap_freight_contract/trip = target
	if(istype(trip) && !QDELETED(trip))
		trip.show_ticket(owner)

/datum/overmap_freight_contract/proc/show_ticket(mob/passenger)
	if(!passenger || payload_ref?.resolve() != passenger || status != FREIGHT_CONTRACT_ACTIVE)
		return
	to_chat(passenger, span_boldnotice("[passenger_title] · [source_name] → [destination_name]. До высадки [max(0, ceil((deadline - world.time) / (1 MINUTES)))] мин."))
	to_chat(passenger, span_notice("Личные заметки. [passenger_brief]"))

/datum/overmap_freight_contract/proc/brief_passenger(mob/living/passenger, list/offer, undercover, hostile = FALSE)
	if(QDELETED(src) || QDELETED(passenger) || !passenger.mind || status != FREIGHT_CONTRACT_ACTIVE)
		return
	passenger_title = offer["shipment"]
	passenger_specialty = offer["specialty"]
	passenger_brief = offer["brief"]
	ticket_action = new(src)
	ticket_action.Grant(passenger)
	show_ticket(passenger)
	to_chat(passenger, span_notice("Поднимитесь на корабль до отстыковки. В пункте назначения самостоятельно выйдите к грузовому терминалу узла для завершения поездки. После высадки вы сможете оценить обслуживание и оставить отзыв экипажу."))
	if(!undercover)
		return
	var/datum/antagonist/freight_agent/agent = new
	var/list/operations = list("records")
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(ship)
		for(var/datum/mind/member as anything in ship.freight_crew_minds())
			var/mob/living/crew = member.current
			if(istype(crew) && crew.client && crew != passenger && crew.stat == STABLE && freight_payload_on_hull(crew, ship.port))
				operations += list("identity", "courier")
				break
		for(var/datum/overmap_freight_contract/shipment as anything in ship.freight_contracts)
			if(shipment.can_forge_freight_manifest())
				operations += list("invoice", "tag", "survey")
				break
	agent.operation = pick(operations)
	if(hostile)
		configure_hostile_agent(agent, passenger)
	agent.mission = new /datum/objective
	agent.mission.owner = passenger.mind
	switch(agent.operation)
		if("courier")
			agent.mission.explanation_text = "Под видом интервью запишите голос члена экипажа, затем заверьте запись у навигационной консоли или грузовой камеры. Используйте поручение в обоих местах."
		if("survey")
			agent.mission.explanation_text = "Сверьте груз с маршрутом. Во время полёта используйте поручение у ящика или контейнера с накладной, затем у навигационной консоли или грузовой камеры."
		if("tag")
			agent.mission.explanation_text = "Оставьте метку конкурента на грузе с накладной в полёте. Получатель должен принять груз с меткой. При осмотре её можно заметить и снять."
		if("invoice")
			agent.mission.explanation_text = "Во время полёта подмените накладную одного из активных грузов корабля. Если экипаж не обнаружит подлог, перевозчик потеряет 25% оплаты груза."
		if("records")
			agent.mission.explanation_text = "Скопируйте закрытый журнал рейса около навигационной консоли или грузовой камеры."
		if("identity")
			agent.mission.explanation_text = "Снимите образец голоса рядом с членом экипажа вашего судна."
		if("hijack")
			agent.mission.explanation_text = "Угоните корабль: доберитесь до точки блюспейс-перехода, самостоятельно запустите межсистемный прыжок и не дайте экипажу отменить его. После перехода корабль будет потерян для местного флота."
		if("murder")
			var/datum/mind/victim = agent.victim_ref?.resolve()
			agent.mission.explanation_text = "Убейте члена экипажа: [victim?.current?.real_name]."
		if("rob")
			var/datum/mind/captain = agent.victim_ref?.resolve()
			agent.mission.explanation_text = "Ограбьте капитана ([captain?.current?.real_name]): заберите 250 кредитов с личного счёта, используя тайное поручение рядом с обездвиженным капитаном."
	agent.arrival = new /datum/objective("Высадитесь живым через штатную сдачу контракта в пункте [destination_name].")
	if(agent.operation == "hijack")
		agent.arrival.explanation_text = "Покиньте сектор живым вместе с угнанным кораблём через блюспейс-переход."
	else if(agent.hostile)
		agent.arrival.explanation_text = "После выполнения главной цели покиньте судно живым на любом действующем торговом узле."
	agent.arrival.owner = passenger.mind
	agent.objectives += list(agent.mission, agent.arrival)
	if(passenger.mind.add_antag_datum(agent) && !QDELETED(src) && status == FREIGHT_CONTRACT_ACTIVE && !QDELETED(passenger))
		passenger_agent = WEAKREF(agent)
		hostile_passenger = agent.hostile
		covert_action = new(src)
		covert_action.Grant(passenger)

/datum/antagonist/freight_agent
	name = "Агент конкурента"
	roundend_category = "Агенты торговых корпораций"
	show_in_antagpanel = FALSE
	jobban_flag = ROLE_TRAITOR
	var/operation
	var/hostile = FALSE
	var/datum/weakref/victim_ref
	var/datum/weakref/invoice_target_ref
	var/first_recorded = FALSE
	var/datum/objective/mission
	var/datum/objective/arrival

/datum/antagonist/freight_agent/greet()
	if(hostile)
		if(operation == "hijack")
			to_chat(owner.current, span_userdanger("Вы угонщик под видом пассажира. Доберитесь до точки перехода и сами запустите прыжок с блюспейс-терминала. Если прыжок завершится, судно навсегда покинет сектор."))
		else
			to_chat(owner.current, span_userdanger("Вы опасный преступник под видом пассажира. Выполните цель и воспользуйтесь «Тайным поручением» при стыковке с любым торговым узлом, чтобы покинуть судно. Не попадитесь охране."))
		owner.announce_objectives()
		return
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
	if(!agent || agent.owner != user.mind || action_disabled || contract.status != FREIGHT_CONTRACT_ACTIVE || contract.settling || contract.payload_ref?.resolve() != user)
		return
	if(agent.hostile)
		if(agent.mission.completed)
			contract.escape_hostile_passenger(user)
		else if(agent.operation == "rob")
			busy = TRUE
			contract.rob_hostile_captain(user, agent)
			if(!QDELETED(src))
				busy = FALSE
		else
			to_chat(user, span_notice(agent.mission.explanation_text))
		return
	if(agent.mission.completed)
		return
	// Losing the last eligible shipment before any action must not strand the operative.
	if(!agent.first_recorded && !agent.invoice_target_ref && (agent.operation in list("invoice", "tag", "survey")) && !contract.covert_shipment(null, agent))
		agent.operation = "records"
		agent.mission.explanation_text = "Груз недоступен. Скопируйте журнал рейса у навигационной консоли или грузовой камеры."
		to_chat(user, span_notice(agent.mission.explanation_text))
	var/atom/focus = contract.covert_target(user, agent)
	if(!focus)
		var/hint = agent.first_recorded ? "Для передачи подойдите к навигационной консоли или грузовой камере." : agent.mission.explanation_text
		to_chat(user, span_warning("Дождитесь свободного полёта и встаньте рядом с целью. [hint]"))
		return
	busy = TRUE
	user.visible_message(span_notice("[user] сосредоточенно изучает [focus]."), span_notice("Вы начинаете запись…"))
	var/success = do_after(user, 8 SECONDS, target = focus)
	if(QDELETED(src))
		return
	busy = FALSE
	if(!success || QDELETED(user) || owner != user || QDELETED(contract) || QDELETED(agent) || contract.passenger_agent?.resolve() != agent || QDELETED(focus) || agent.mission.completed || contract.covert_target(user, agent, focus) != focus)
		return
	if(!agent.first_recorded && (agent.operation == "courier" || agent.operation == "survey"))
		agent.first_recorded = TRUE
		to_chat(user, span_notice("Запись сохранена. Для передачи используйте поручение у навигационной консоли или грузовой камеры в полёте."))
		return
	if(agent.operation == "tag")
		var/datum/overmap_freight_contract/tagged = contract.covert_shipment(focus, agent)
		if(!tagged)
			return
		tagged.freight_tag_ref = WEAKREF(agent)
		agent.first_recorded = TRUE
		action_disabled = TRUE
		to_chat(user, span_notice("Метка на месте. Результат станет известен при сдаче партии."))
		log_game("[key_name(user)] tagged freight [tagged.operation_id] on [contract.operation_id].")
		return
	if(agent.operation == "invoice")
		var/datum/overmap_freight_contract/shipment = contract.covert_shipment(focus, agent)
		if(!shipment?.forge_freight_manifest(user, agent))
			to_chat(user, span_warning("Накладную не удалось подменить."))
			return
	else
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
	if(agent.operation != "invoice")
		ship.notify_freight_crew("Зафиксирована несанкционированная передача данных с борта.")
	log_game("[key_name(user)] completed [agent.operation] on [ship.port] ([contract.operation_id]).")
	to_chat(user, span_boldnotice(agent.operation == "invoice" ? "Накладная подменена. Успех поручения будет засчитан при оплате груза с необнаруженной подделкой." : "Поручение выполнено. Теперь доберитесь до места назначения."))

/// Resolve only cargo owned by the passenger's ship. A null focus is a feasibility query.
/datum/overmap_freight_contract/proc/covert_shipment(atom/focus, datum/antagonist/freight_agent/agent)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || agent.first_recorded || agent.invoice_target_ref)
		return null
	for(var/datum/overmap_freight_contract/shipment as anything in ship.freight_contracts)
		if(shipment == src || shipment.kind == FREIGHT_KIND_PASSENGER || shipment.status != FREIGHT_CONTRACT_ACTIVE || shipment.accepting || shipment.settling || !shipment.freight_waybill_number)
			continue
		var/atom/movable/cargo = shipment.payload_ref?.resolve()
		if(QDELETED(cargo) || (focus && cargo != focus))
			continue
		if(agent.operation == "invoice" && !shipment.can_forge_freight_manifest())
			continue
		if(agent.operation == "tag" && shipment.freight_tag_ref?.resolve())
			continue
		return shipment
	return null

/datum/overmap_freight_contract/proc/covert_target(mob/living/user, datum/antagonist/freight_agent/agent, atom/required)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(user) || !user.client || user.incapacitated || !user.mind || user.mind != agent.owner || user.mind.has_antag_datum(/datum/antagonist/freight_agent) != agent || payload_ref?.resolve() != user || !isturf(user.loc) || !ship?.navigation?.manual_helm_available() || !freight_payload_on_hull(user, ship.port) || settling || !check_validity())
		return null
	var/step_kind = agent.operation
	if(step_kind == "courier")
		step_kind = agent.first_recorded ? "records" : "identity"
	else if(step_kind == "survey" && agent.first_recorded)
		step_kind = "records"
	for(var/atom/movable/candidate in range(1, user))
		if((required && candidate != required) || !user.Adjacent(candidate) || !freight_payload_on_hull(candidate, ship.port))
			continue
		if(step_kind in list("invoice", "survey", "tag"))
			if(covert_shipment(candidate, agent))
				return candidate
		else if(step_kind == "identity")
			var/mob/living/crew = candidate
			if(istype(crew) && crew != user && crew.mind && crew.client && crew.stat == STABLE && overmap_freight_crew_member(crew.mind, ship.port))
				return crew
		else if(step_kind == "records" && istype(candidate, /obj/machinery/camera/freight_contract))
			var/obj/machinery/camera/freight_contract/freight_camera = candidate
			if(freight_camera.can_use())
				return freight_camera
		else if(step_kind == "records" && istype(candidate, /obj/machinery/computer/overmap_navigation))
			var/obj/machinery/computer/overmap_navigation/navigation_console = candidate
			if(navigation_console.is_operational && !navigation_console.panel_open)
				return navigation_console
	return null

/// Cancel and timeout skip the review. Only a validated delivery may store the result.
/datum/overmap_freight_contract/proc/request_trip_rating(mob/passenger)
	var/list/options = list(
		"5 · Отлично" = 5,
		"4 · Хорошо" = 4,
		"3 · Удовлетворительно" = 3,
		"2 · Плохо" = 2,
		"1 · Очень плохо" = 1,
		"Без оценки" = 0,
	)
	var/choice = tgui_input_list(passenger, "Как прошла поездка? Учтите обслуживание, комфорт и безопасность. Ваша оценка повлияет на оплату перевозчика.", "Оценка поездки", options, timeout = 20 SECONDS)
	return choice in options ? options[choice] : 0

/// Optional plain-text feedback is rendered as text in TGUI, never as HTML or chat markup.
/datum/overmap_freight_contract/proc/request_trip_review(mob/passenger)
	var/review = tgui_input_text(passenger, "Оставьте отзыв о поездке. Экипаж сможет прочитать его в КПК. Отмена не влияет на оплату.", "Отзыв о поездке", max_length = 300, multiline = TRUE, encode = FALSE, timeout = 20 SECONDS)
	if(!istext(review))
		return null
	return trim(review)


/// Choose only feasible target types. The visible passenger profile remains unchanged.
/datum/overmap_freight_contract/proc/configure_hostile_agent(datum/antagonist/freight_agent/agent, mob/living/passenger)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return
	var/list/victims = list()
	var/list/captains = list()
	for(var/datum/mind/member as anything in ship.freight_crew_minds())
		var/mob/living/carbon/human/crew = member.current
		if(!istype(crew) || crew == passenger || crew.stat == DEAD || !freight_payload_on_hull(crew, ship.port))
			continue
		victims += member
		if(ship.freight_is_captain(member) && crew.account_id)
			var/datum/bank_account/account = SSeconomy.bank_accounts_by_id["[crew.account_id]"]
			if(account?.has_money(250))
				captains += member
	var/list/operations = list()
	if(express && ship.freight_can_assign_hijack())
		operations += "hijack"
	if(length(victims))
		operations += "murder"
	if(length(captains))
		operations += "rob"
	if(!length(operations))
		return
	agent.hostile = TRUE
	agent.operation = pick(operations)
	if(agent.operation == "murder")
		var/datum/mind/selected = pick(victims)
		agent.victim_ref = WEAKREF(selected)
	else if(agent.operation == "rob")
		var/datum/mind/selected = pick(captains)
		agent.victim_ref = WEAKREF(selected)

/datum/overmap_freight_contract/proc/hostile_is_detained(mob/living/passenger)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/mob/living/carbon/carbon_passenger = passenger
	if(!hostile_passenger || !ship || !istype(carbon_passenger) || !carbon_passenger.handcuffed)
		return FALSE
	// Handcuffs are the detention state. The prisoner may remain aboard until the crew
	// physically brings them to the destination terminal for surrender.
	if(freight_payload_on_hull(passenger, ship.port))
		return TRUE
	return manual_transport && ship.manual_freight_node(passenger) == destination_name

/datum/overmap_freight_contract/proc/hostile_mission_completed()
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	return hostile_passenger && agent?.hostile && agent.mission?.completed

/// Evaluate real game state, not a client-supplied success flag.
/datum/overmap_freight_contract/proc/update_hostile_objective()
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	var/mob/living/passenger = payload_ref?.resolve()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!agent?.hostile || agent.mission.completed || !ship || !passenger || passenger.stat == DEAD || passenger.mind != agent.owner)
		return
	if(hostile_is_detained(passenger))
		return
	switch(agent.operation)
		if("murder")
			var/datum/mind/victim = agent.victim_ref?.resolve()
			var/mob/living/body = victim?.current
			if(!body || body.stat != DEAD)
				return
		if("hijack")
			// Only the successful native jump transaction may complete this objective.
			return
		else
			return
	agent.mission.completed = TRUE
	to_chat(passenger, span_boldnotice("Главная цель выполнена. При стыковке с любым торговым узлом используйте «Тайное поручение» для высадки."))

/datum/overmap_freight_contract/proc/hostile_robbery_target(mob/living/user, datum/antagonist/freight_agent/agent)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/datum/mind/captain = agent.victim_ref?.resolve()
	var/mob/living/carbon/human/victim = captain?.current
	if(!ship || !istype(victim) || victim.stat == DEAD || !ship.freight_is_captain(captain) || !freight_payload_on_hull(victim, ship.port) || !user.Adjacent(victim) || !victim.incapacitated || !user.can_perform_action(victim) || !ship.navigation?.manual_helm_available() || !check_validity() || user.mind != agent.owner || payload_ref?.resolve() != user || hostile_is_detained(user) || agent.mission.completed)
		return null
	return victim

/datum/overmap_freight_contract/proc/rob_hostile_captain(mob/living/user, datum/antagonist/freight_agent/agent)
	var/mob/living/carbon/human/victim = hostile_robbery_target(user, agent)
	if(!victim)
		to_chat(user, span_warning("Цель должна быть обездвижена и находиться рядом во время полёта."))
		return
	user.visible_message(span_warning("[user] возится с вещами [victim]."))
	if(!do_after(user, 8 SECONDS, target = victim) || QDELETED(src) || QDELETED(agent) || QDELETED(user) || hostile_robbery_target(user, agent) != victim)
		return
	var/datum/bank_account/account = SSeconomy.bank_accounts_by_id["[victim.account_id]"]
	if(!account?.adjust_money(-250, "Кража средств", "freight_robbery", key_name(user), account.account_holder))
		to_chat(user, span_warning("На счёте цели недостаточно денег."))
		return
	var/obj/item/holochip/stolen = new(get_turf(user), 250)
	user.put_in_hands(stolen)
	agent.mission.completed = TRUE
	log_game("[key_name(user)] robbed [key_name(victim)] of 250 credits on a freight voyage.")
	to_chat(user, span_boldnotice("Цель выполнена. Высадитесь на любом торговом узле."))

/// Independent escape after the criminal objective, without cargo camera or crew authorization.
/datum/overmap_freight_contract/proc/escape_hostile_passenger(mob/living/user)
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(agent?.operation == "hijack" || !manual_transport || !hostile_mission_completed() || !ship || settling || user.mind != agent.owner || payload_ref?.resolve() != user || !user.client || user.incapacitated || user.buckled || !isturf(user.loc) || hostile_is_detained(user) || !check_validity())
		return FALSE
	var/mob/living/carbon/human/traveller = user
	if(!istype(traveller) || traveller.handcuffed)
		return FALSE
	var/list/terminal_context = ship.manual_freight_context(TRUE)
	var/obj/machinery/computer/trade_hub/terminal = terminal_context?["terminal"]
	// Escape is allowed at any operational dock. Only paid delivery requires the booked destination.
	if(!ship.manual_freight_context_valid(terminal_context, terminal) || !ship.freight_payload_at_desk(user, terminal, terminal_context))
		to_chat(user, span_warning("Для побега самостоятельно покиньте корабль и подойдите к грузовому терминалу узла."))
		return FALSE
	agent.arrival.completed = TRUE
	fail("Опасный пассажир сбежал на узле [ship.freight_current_outpost()]")
	return TRUE

/// Native shuttle retirement only handles an uncarried, single-deck vessel.
/// Cargo S is station infrastructure and is never a valid hostile passenger objective.
/datum/overmap/ship/proc/freight_can_assign_hijack()
	var/datum/overmap/sector/space/sector = navigation?.sector
	if(!is_registered() || port.shuttle_id == "overmap_cargo_s" || length(port.owned_z_levels) > 1 || !navigation?.jump_drive() || !length(sector?.jump_points) || !length(sector?.jump_routes))
		return FALSE
	if(length(navigation.carrier_tree()) != 1 || navigation.carrier_host())
		return FALSE
	for(var/obj/machinery/computer/overmap_bluespace/terminal as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/computer/overmap_bluespace))
		if(freight_payload_on_hull(terminal, port) && terminal.is_operational && !terminal.panel_open)
			return TRUE
	return FALSE

/// Bind the jump to the actual passenger who operated the terminal, not any
/// criminal merely travelling on the same vessel.
/datum/overmap/ship/proc/freight_hijack_contract_for(mob/living/user)
	if(!user)
		return null
	for(var/datum/overmap_freight_contract/contract as anything in freight_contracts)
		if(contract.hijack_actor_valid(user, navigation))
			return contract
	return null

/datum/overmap_freight_contract/proc/hijack_actor_valid(mob/living/user, datum/overmap/navigation/space/navigation)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	var/mob/living/carbon/human/passenger = user
	return express && hostile_passenger && !accepting && status == FREIGHT_CONTRACT_ACTIVE && world.time < deadline && !settling && !QDELETED(ship) && !QDELETED(navigation) && ship.navigation == navigation && ship.is_registered() && !QDELETED(passenger) && istype(passenger) && passenger == payload_ref?.resolve() && passenger.mind == agent?.owner && agent?.hostile && agent.operation == "hijack" && !agent.mission.completed && passenger.stat == STABLE && !passenger.incapacitated && !passenger.handcuffed && !passenger.buckled && !hostile_is_detained(passenger) && freight_payload_on_hull(passenger, ship.port)

/// An occupied carrier or a multideck hull must never be passed to single-deck
/// retirement. The ordinary jump remains available to non-hijacking pilots.
/datum/overmap_freight_contract/proc/can_retire_hijacked_ship(datum/overmap/navigation/space/navigation)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/mob/living/passenger = payload_ref?.resolve()
	if(!ship || !hijack_actor_valid(passenger, navigation))
		return FALSE
	return ship.port.shuttle_id != "overmap_cargo_s" && length(navigation.vessel.owned_z_levels) <= 1 && length(navigation.carrier_tree()) == 1 && !navigation.carrier_host()

/// Called only by the native jump commit after validating its exact live order,
/// drive, charted route and carrier tree. Never invoked directly by TGUI.
/datum/overmap_freight_contract/proc/finish_freight_hijack(datum/overmap/navigation/space/navigation)
	if(!can_retire_hijacked_ship(navigation))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref.resolve()
	var/obj/docking_port/mobile/overmap_ship/hull = ship.port
	var/datum/antagonist/freight_agent/agent = passenger_agent.resolve()
	var/mob/living/passenger = payload_ref.resolve()
	agent.mission.completed = TRUE
	agent.arrival.completed = TRUE
	log_game("[key_name(passenger)] successfully hijacked [hull.name] ([hull.shuttle_id]) through a bluespace jump.")
	fail("Корабль угнан через блюспейс-переход")
	// Prevent ordinary movement callbacks when stowing characters off-map.
	for(var/datum/overmap_freight_contract/contract as anything in ship.freight_contracts)
		contract.handing_off = TRUE
	for(var/turf/tile as anything in hull.return_turfs())
		if(!hull.shuttle_areas[get_area(tile)])
			continue
		for(var/mob/living/occupant as anything in tile.get_all_contents())
			if(!istype(occupant) || !freight_payload_on_hull(occupant, hull))
				continue
			to_chat(occupant, span_userdanger("Угнанный корабль ушёл за пределы доступного сектора. Ваше участие в текущем рейсе завершено."))
	navigation.clear_flight_order("Корабль угнан через блюспейс-переход")
	ship.withdraw()
	// Use native shuttle retirement: players become observers, bodies are held
	// in nullspace and the single-deck hull is removed from the physical map.
	hull.intoTheSunset()
	return TRUE
