/// Pick once per board entry so that the advert, ghost poll and assignment agree.
/proc/freight_passenger_profile(corporation, title = null, list/remaining_titles = null)
	var/list/definition = overmap_freight_sender(corporation)
	var/list/pool = definition?["passengers"]
	if(!length(pool))
		return null
	// Shared traveller participates in the same no-repeat rotation as local profiles.
	pool = pool + list("Пассажир-алкоголик" = list("label", "Вы уже слегка навеселе и зависите от алкоголя. В рюкзаке целый бар, два стакана и арахис. Соберите у попутчиков тосты для каждого порта и предложите желающим по стаканчику.", "outfit" = /datum/outfit/freight_passenger/drinker))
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
	return list("title" = title, "specialty" = profile[1], "brief" = profile[2], "outfit" = profile["outfit"], "prop" = profile["prop"])

/datum/outfit/freight_passenger/post_equip(mob/living/carbon/human/user, visuals_only = FALSE)
	. = ..()
	if(visuals_only)
		return
	var/obj/item/card/id/advanced/freight_passenger/pass = user.wear_id
	if(istype(pass))
		pass.registered_name = user.real_name
		pass.registered_age = user.age
		pass.update_label()
		pass.update_appearance()
		user.update_ID_card()
	if(user.back)
		var/souvenir = pick(/obj/item/food/chocolatebar, /obj/item/toy/cards/deck, /obj/item/toy/plush/lizard_plushie, /obj/item/reagent_containers/cup/glass/waterbottle)
		new souvenir(user.back)

/datum/outfit/freight_passenger/business
	back = /obj/item/storage/backpack/satchel/leather
	neck = /obj/item/clothing/neck/tie/red
	backpack_contents = list(/obj/item/pen = 1, /obj/item/paper = 3)
	uniform = /obj/item/clothing/under/suit/black

/datum/outfit/freight_passenger/field
	back = /obj/item/storage/backpack/satchel
	head = /obj/item/clothing/head/soft/grey
	backpack_contents = list(/obj/item/binoculars = 1, /obj/item/flashlight/pen = 1)
	uniform = /obj/item/clothing/under/color/green

/datum/outfit/freight_passenger/technical
	back = /obj/item/storage/backpack/industrial
	backpack_contents = list(/obj/item/flashlight = 1, /obj/item/screwdriver = 1)
	uniform = /obj/item/clothing/under/color/blue

/datum/outfit/freight_passenger/traveller
	head = /obj/item/clothing/head/beret
	backpack_contents = list(/obj/item/camera = 1, /obj/item/pen = 1)
	uniform = /obj/item/clothing/under/color/brown

/datum/outfit/freight_passenger/drinker
	uniform = /obj/item/clothing/under/color/brown
	backpack_contents = list(
		/obj/item/reagent_containers/cup/glass/bottle/beer = 2,
		/obj/item/reagent_containers/cup/glass/bottle/rum = 1,
		/obj/item/reagent_containers/cup/glass/bottle/vodka = 1,
		/obj/item/reagent_containers/cup/glass/bottle/whiskey = 1,
		/obj/item/reagent_containers/cup/glass/bottle/wine = 1,
		/obj/item/reagent_containers/cup/glass/drinkingglass = 2,
		/obj/item/food/peanuts = 1,
	)

/datum/outfit/freight_passenger/clown
	uniform = /obj/item/clothing/under/rank/civilian/clown
	mask = /obj/item/clothing/mask/gas/clown_hat
	shoes = /obj/item/clothing/shoes/clown_shoes
	back = /obj/item/storage/backpack/clown
	backpack_contents = list(
		/obj/item/bikehorn = 1,
		/obj/item/food/grown/banana = 2,
		/obj/item/food/pie/cream = 1,
		/obj/item/toy/waterballoon = 2,
	)

/proc/freight_passenger_outfit(corporation, list/offer)
	if(offer?["outfit"])
		return offer["outfit"]
	var/list/definition = overmap_freight_sender(corporation)
	return definition?["outfit"] || /datum/outfit/freight_passenger/traveller

/datum/overmap_freight_contract
	/// A passenger may witness one shipment. A shipment can have only one condition report.
	var/witnessed_shipment
	var/condition_witness

/datum/action/innate/freight_ticket
	var/inspecting = FALSE
	name = "Билет и личные заметки"
	desc = "Уточнить место высадки. Рядом с грузом можно составить акт осмотра."
	button_icon = 'modular_bandastation/overmap/icons/freight_actions.dmi'
	button_icon_state = "ticket"
	can_be_shared = FALSE

/datum/action/innate/freight_ticket/Activate()
	var/datum/overmap_freight_contract/trip = target
	if(!istype(trip) || QDELETED(trip) || inspecting)
		return
	trip.show_ticket(owner)
	if(trip.witnessed_shipment || !isliving(owner))
		return
	inspecting = TRUE
	trip.offer_condition_report(owner)
	if(!QDELETED(src))
		inspecting = FALSE

/datum/overmap_freight_contract/proc/can_witness(mob/living/witness, datum/overmap_freight_contract/shipment)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || accepting || settling || witnessed_shipment || kind != FREIGHT_KIND_PASSENGER || status != FREIGHT_CONTRACT_ACTIVE || payload_ref?.resolve() != witness)
		return FALSE
	if(QDELETED(shipment) || shipment.ship_ref?.resolve() != ship || shipment.kind == FREIGHT_KIND_PASSENGER || shipment.seized || shipment.accepting || shipment.settling || shipment.status != FREIGHT_CONTRACT_ACTIVE)
		return FALSE
	if(shipment.condition_witness || shipment.incident_deadline || shipment.incident_report || world.time >= min(deadline, shipment.deadline))
		return FALSE
	var/atom/movable/cargo = shipment.payload_ref?.resolve()
	return !QDELETED(witness) && witness.client && !QDELETED(cargo) && witness.Adjacent(cargo) && witness.can_perform_action(cargo) && freight_payload_on_hull(witness, ship.port) && freight_payload_on_hull(cargo, ship.port)

/datum/overmap_freight_contract/proc/offer_condition_report(mob/living/witness)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || QDELETED(witness))
		return
	var/list/options = list()
	for(var/datum/overmap_freight_contract/shipment as anything in ship.freight_contracts)
		if(can_witness(witness, shipment))
			options["[shipment.operation_id] · [shipment.payload_name]"] = shipment
	if(!length(options))
		if(freight_payload_on_hull(witness, ship.port))
			to_chat(witness, span_notice("Рядом нет доступной партии. Для осмотра нужен груз без происшествий и ранее подписанного акта."))
		return
	var/datum/mind/original = witness.mind
	var/choice = tgui_input_list(witness, "За рейс можно осмотреть одну партию. Акт компенсирует половину удержания за происшествие, но не полную потерю груза. Осмотр займёт 6 секунд.", "Акт независимого осмотра", options, timeout = 20 SECONDS, force_tgui = TRUE)
	if(!choice)
		return
	var/datum/overmap_freight_contract/chosen = options[choice]
	if(QDELETED(src) || QDELETED(ship) || QDELETED(witness) || witness.mind != original || !can_witness(witness, chosen))
		return
	var/atom/movable/cargo = chosen.payload_ref.resolve()
	witness.visible_message(span_notice("[witness] осматривает упаковку [cargo] и сверяет маркировку."))
	if(!do_after(witness, 6 SECONDS, target = cargo))
		return
	if(QDELETED(src) || QDELETED(ship) || QDELETED(witness) || witness.mind != original || !can_witness(witness, chosen) || chosen.payload_ref?.resolve() != cargo)
		return
	witnessed_shipment = chosen.operation_id
	chosen.condition_witness = witness.real_name
	to_chat(witness, span_notice("Вы подписали акт осмотра [witnessed_shipment]. Сообщите об этом экипажу."))
	ship.notify_freight_crew("Партия [witnessed_shipment] · [witness.real_name] подтвердил исправность упаковки. При частичной потере оплаты страховка покроет половину удержания за происшествие.", dispatch = TRUE)

/datum/overmap_freight_contract/proc/ticket_markup(mob/passenger)
	if(!passenger || payload_ref?.resolve() != passenger || status != FREIGHT_CONTRACT_ACTIVE)
		return null
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/minutes = max(0, ceil((deadline - world.time) / (1 MINUTES)))
	var/list/rows = list(
		"<h2>[passenger_title]</h2>",
		"[span_info("[source_name] → [destination_name]")] · До высадки [minutes] мин.",
		"<hr/>",
		"<b>Личные заметки</b><br>[span_notice(passenger_brief)]",
		"<hr/>",
	)
	var/list/steps = list()
	if(ship?.freight_current_outpost() == destination_name)
		steps += "Вы прибыли. Встаньте рядом с торговым терминалом узла и попросите экипаж оформить высадку."
	else
		var/on_hull = ship && freight_payload_on_hull(passenger, ship.port)
		if(ship && !on_hull)
			var/boarding_target = ship.port.name
			if(ship.away_ship_name)
				boarding_target = "судна «[ship.away_ship_name]»"
			steps += "До вылета поднимитесь на борт [boarding_target]. Попросите экипаж показать пассажирскую зону."
		else if(ship)
			steps += "Оставайтесь на борту до отстыковки."
		else
			steps += "Поднимитесь на корабль до отстыковки."
		steps += "В пункте назначения самостоятельно выйдите к грузовому терминалу узла для завершения поездки."
	steps += "После высадки роль завершится. Вы вернётесь в наблюдатели и сможете оценить поездку и оставить отзыв экипажу."
	steps += "Ваша именная карта открывает двери пассажирских зон."
	if(witnessed_shipment)
		steps += "Подписан акт осмотра [witnessed_shipment]."
	else
		steps += "По желанию согласуйте с экипажем осмотр одной партии. Встаньте рядом с исправным грузом в трюме и снова откройте билет."
	rows += "<b>Памятка пассажира</b>"
	for(var/step in steps)
		rows += "&bull; [step]"
	return custom_boxed_message("blue_box", jointext(rows, "<br>"))

/datum/overmap_freight_contract/proc/show_ticket(mob/passenger)
	var/markup = ticket_markup(passenger)
	if(!markup)
		return
	to_chat(passenger, markup)

/datum/overmap_freight_contract/proc/brief_passenger(mob/living/passenger, list/offer, undercover, hostile = FALSE, special_role, rowdy = FALSE)
	if(QDELETED(src) || QDELETED(passenger) || !passenger.mind || status != FREIGHT_CONTRACT_ACTIVE)
		return
	// The outfit is equipped before the volunteer takes control and has a mind.
	if(offer["outfit"] == /datum/outfit/freight_passenger/drinker)
		passenger.set_drunk_effect(5)
		passenger.mind.add_addiction_points(/datum/addiction/alcohol, MAX_ADDICTION_POINTS)
	passenger_title = offer["shipment"]
	passenger_specialty = offer["specialty"]
	passenger_brief = offer["brief"]
	ticket_action = new(src)
	ticket_action.Grant(passenger)
	show_ticket(passenger)
	if(!undercover)
		var/mob/living/carbon/human/civilian = passenger
		if(istype(civilian) && civilian.back)
			switch(passenger_title)
				if("Ресторанный критик", "Профсоюзный делегат", "Учительница колонии")
					new /obj/item/taperecorder/freight(civilian.back)
				if("Картограф", "Инспектор производства")
					new /obj/item/camera(civilian.back)
				if("Врач колонии")
					new /obj/item/flashlight/pen(civilian.back)
				else
					if(prob(15))
						new /obj/item/taperecorder/freight(civilian.back)
		return
	if(hostile && (special_role == ROLE_CULTIST || special_role == ROLE_BLOOD_WORM))
		assign_freight_infiltrator(passenger, special_role)
		return
	if(rowdy)
		assign_rowdy_passenger(passenger)
		return
	var/datum/antagonist/freight_agent/agent = new
	var/list/operations = list("records", "vandalism")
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
		if("vandalism")
			agent.mission.explanation_text = "Испачкайте корабль как можно сильнее. Покройте мусором и краской хотя бы [FREIGHT_MESS_GOAL] разных клеток пола одновременно. В рюкзаке есть мусорные гранаты и распылитель краски."
		if("courier")
			agent.mission.explanation_text = "Возьмите интервью у одного члена экипажа на борту. Запишите четыре ответа, затем передайте запись через «Тайное поручение» у навигационной консоли или грузовой камеры в полёте."
		if("survey")
			agent.mission.explanation_text = "Сверьте груз с маршрутом. Во время полёта используйте поручение у ящика или контейнера с накладной, затем у навигационной консоли или грузовой камеры."
		if("tag")
			agent.mission.explanation_text = "Оставьте метку конкурента на грузе с накладной в полёте. Получатель должен принять груз с меткой. При осмотре её можно заметить и снять."
		if("invoice")
			agent.mission.explanation_text = "Во время полёта подмените накладную одного из активных грузов корабля. Если экипаж не обнаружит подлог, перевозчик потеряет 25% оплаты груза."
		if("records")
			agent.mission.explanation_text = "Скопируйте закрытый журнал рейса около навигационной консоли или грузовой камеры."
		if("identity")
			agent.mission.explanation_text = "Запишите на диктофон четыре разных ответа одного члена экипажа в личной беседе на борту."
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
	give_freight_agent(passenger, agent)

/datum/overmap_freight_contract/proc/give_freight_agent(mob/living/passenger, datum/antagonist/freight_agent/agent)
	if(passenger.mind.add_antag_datum(agent) && !QDELETED(src) && status == FREIGHT_CONTRACT_ACTIVE && !QDELETED(passenger))
		passenger_agent = WEAKREF(agent)
		hostile_passenger = agent.hostile
		var/mob/living/carbon/human/traveller = passenger
		if(istype(traveller) && traveller.back)
			agent.pack_luggage(traveller.back)
		covert_action = new(src)
		covert_action.Grant(passenger)

/// Only the interior of the two passenger carriers extends the normal scribing and spirit rules.
/proc/is_freight_cult_deck(area/shuttle/overmap_ship/deck)
	return (istype(deck, /area/shuttle/overmap_ship/hermes) || istype(deck, /area/shuttle/overmap_ship/mule)) && !deck.vacuum_by_design

/// The passenger joins the station antagonist team with its existing objectives.
/datum/overmap_freight_contract/proc/assign_freight_infiltrator(mob/living/carbon/human/passenger, special_role)
	if(!istype(passenger) || !passenger.client || !passenger.mind || payload_ref?.resolve() != passenger || status != FREIGHT_CONTRACT_ACTIVE)
		return
	var/datum/mind/volunteer = passenger.mind
	switch(special_role)
		if(ROLE_CULTIST)
			var/datum/antagonist/cult/cultist = new
			cultist.give_equipment = TRUE
			if(volunteer.add_antag_datum(cultist))
				hostile_passenger = TRUE

		if(ROLE_BLOOD_WORM)
			if(!CAN_HAVE_BLOOD(passenger))
				return
			// The ticket and contract follow the human host. Leaving it kills the host
			// and closes the transport, while the player continues as the worm.
			var/mob/living/basic/blood_worm/hatchling/worm = new(get_turf(passenger))
			volunteer.transfer_to(worm)
			if(!volunteer.add_antag_datum(/datum/antagonist/blood_worm/infestation))
				volunteer.transfer_to(passenger)
				qdel(worm)
				return
			hostile_passenger = TRUE
			worm.enter_host(passenger, silent = TRUE, gain_progress = FALSE)
			to_chat(passenger, span_userdanger("Вы кровяной червь в теле пассажира. Используйте корабль, чтобы проникнуть на станцию. Покиньте носителя до сдачи у терминала, иначе ваша роль завершится вместе с рейсом."))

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
	var/datum/weakref/interviewee
	var/list/answers = list()
	var/question_until = 0
	var/last_answer_at = 0
	var/last_question_hash
	/// Weak references follow decals during shuttle movement without keeping cleaned stains alive.
	var/list/vandalism

/datum/antagonist/freight_agent/proc/pack_luggage(obj/item/bag)
	switch(operation)
		if("vandalism")
			new /obj/item/reagent_containers/spray/freight_paint(bag)
			for(var/index in 1 to 3)
				new /obj/item/grenade/freight_litter(bag)
		if("identity", "courier")
			new /obj/item/taperecorder/freight(bag)
		if("murder", "hijack")
			new /obj/item/gun/energy/e_gun/mini(bag)
			new /obj/item/clothing/suit/armor/vest(bag)
			new /obj/item/clothing/mask/balaclava(bag)
			if(operation == "murder")
				new /obj/item/knife/combat(bag)
			else
				new /obj/item/assembly/flash(bag)
		if("rob")
			new /obj/item/gun/energy/disabler(bag)
			new /obj/item/restraints/handcuffs/cable(bag)
			new /obj/item/assembly/flash(bag)
		if("survey", "records")
			new /obj/item/camera(bag)
			new /obj/item/flashlight/pen(bag)
		if("tag", "invoice")
			new /obj/item/clothing/gloves/color/black(bag)
			new /obj/item/pen(bag)
			new /obj/item/paper(bag)

/// A normal recorder with a fresh cassette. Only live speech heard while recording advances the interview.
/obj/item/taperecorder/freight
	starting_tape_type = /obj/item/tape

/obj/item/taperecorder/freight/Hear(atom/movable/speaker, message_langs, raw_message, radio_freq, radio_freq_name, radio_freq_color, spans, list/message_mods = list(), message_range)
	. = ..()
	var/mob/living/interviewer = loc
	if(!recording || !mytape || !istext(raw_message) || radio_freq || message_mods[MODE_RELAY] || !istype(interviewer) || !interviewer.is_holding(src) || !isliving(speaker))
		return
	var/datum/antagonist/freight_agent/agent = interviewer.mind?.has_antag_datum(/datum/antagonist/freight_agent)
	if(!agent || !(agent.operation in list("identity", "courier")) || agent.first_recorded || agent.mission?.completed)
		return
	var/datum/overmap_freight_contract/trip = interviewer.freight_passenger_contract_ref?.resolve()
	if(!trip || trip.status != FREIGHT_CONTRACT_ACTIVE || trip.passenger_agent?.resolve() != agent || trip.settling || trip.payload_ref?.resolve() != interviewer)
		return
	var/datum/overmap/ship/ship = trip.ship_ref?.resolve()
	if(!ship || interviewer.incapacitated || !freight_payload_on_hull(interviewer, ship.port) || !isturf(interviewer.loc))
		return
	agent.record_exchange(interviewer, speaker, ship, LOWER_TEXT(trim(raw_message)))

/datum/antagonist/freight_agent/proc/record_exchange(mob/living/interviewer, mob/living/speaker, datum/overmap/ship/ship, line)
	if(length_char(line) < 8 || !speaker.client)
		return
	if(speaker == interviewer)
		var/question_hash = md5(line)
		if(question_hash != last_question_hash)
			last_question_hash = question_hash
			question_until = world.time + (30 SECONDS)
		return
	if(!question_until || world.time > question_until || speaker.stat != STABLE || !isturf(speaker.loc) || !overmap_freight_crew_member(speaker.mind, ship.port))
		return
	if(get_dist(interviewer, speaker) > 3 || !freight_payload_on_hull(speaker, ship.port) || !(speaker in view(3, interviewer)))
		return
	var/datum/mind/subject = interviewee?.resolve()
	if(length(answers) && subject != speaker.mind)
		if(subject && world.time < last_answer_at + (1 MINUTES))
			return
		answers.Cut()
	if(length(answers) && world.time < last_answer_at + (5 SECONDS))
		return
	var/answer_hash = md5(line)
	if(answer_hash in answers)
		return
	interviewee = WEAKREF(speaker.mind)
	answers += answer_hash
	last_answer_at = world.time
	question_until = 0
	to_chat(interviewer, span_notice("Диктофон: [speaker] · [length(answers)]/4 ответов."))
	if(length(answers) < 4)
		return
	first_recorded = TRUE
	if(operation == "courier")
		to_chat(interviewer, span_notice("Интервью записано. Передайте запись через «Тайное поручение» у навигационной консоли или грузовой камеры в полёте."))
	else
		mission.completed = TRUE
		to_chat(interviewer, span_notice("Образец голоса получен. Поручение выполнено."))

/datum/antagonist/freight_agent/proc/interview_hint()
	var/datum/mind/subject = interviewee?.resolve()
	var/progress = subject?.current ? "Собеседник — [subject.current]. Получено [length(answers)]/4 ответов. " : ""
	return "[progress]Держите диктофон из сумки в руке и включите запись. Говорите с одним членом экипажа в пределах трёх клеток. Реплики короче 8 символов не учитываются. После каждой своей реплики дождитесь нового ответа в течение 30 секунд. Между ответами нужно 5 секунд. После минуты паузы можно начать заново с другим собеседником."

/datum/antagonist/freight_agent/greet()
	if(hostile)
		if(operation == "hijack")
			to_chat(owner.current, span_userdanger("Вы угонщик под видом пассажира. Доберитесь до точки перехода и сами запустите прыжок с блюспейс-терминала. Если прыжок завершится, судно навсегда покинет сектор."))
		else
			to_chat(owner.current, span_userdanger("Вы опасный преступник под видом пассажира. Выполните цель и воспользуйтесь «Тайным поручением» при стыковке с любым торговым узлом, чтобы покинуть судно. Не попадитесь охране."))
		owner.announce_objectives()
		return
	to_chat(owner.current, span_userdanger("Вы агент конкурента. Ваше задание ограничено этим рейсом. Сохраните прикрытие."))
	if(operation == "vandalism")
		to_chat(owner.current, span_notice("Разбросайте мусор по отсекам и распылите краску на пол. Уборка уменьшает прогресс. Нажмите «Тайное поручение», чтобы проверить результат."))
	else if(operation in list("identity", "courier"))
		to_chat(owner.current, span_notice(interview_hint()))
	else
		to_chat(owner.current, span_notice("После отстыковки подойдите к цели и нажмите «Тайное поручение». Не двигайтесь 8 секунд. Экипаж может заметить ваши действия."))
	owner.announce_objectives()

/datum/action/innate/freight_covert
	name = "Тайное поручение"
	desc = "Уточнить ход интервью или выполнить поручение у цели."
	button_icon = 'modular_bandastation/overmap/icons/freight_actions.dmi'
	button_icon_state = "covert"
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
	if(agent.operation == "vandalism")
		contract.record_passenger_mess(user, null, show_progress = TRUE)
		return
	if(istype(agent, /datum/antagonist/freight_agent/rowdy))
		to_chat(user, span_notice(agent.mission.explanation_text))
		return
	if(!agent.first_recorded && (agent.operation in list("identity", "courier")))
		to_chat(user, span_notice(agent.interview_hint()))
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
	if(!agent.first_recorded && agent.operation == "survey")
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
	if(agent.operation == "records")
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
		if(shipment == src || shipment.seized || shipment.kind == FREIGHT_KIND_PASSENGER || shipment.status != FREIGHT_CONTRACT_ACTIVE || shipment.accepting || shipment.settling || !shipment.freight_waybill_number)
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
	if(step_kind == "courier" && agent.first_recorded)
		step_kind = "records"
	else if(step_kind == "survey" && agent.first_recorded)
		step_kind = "records"
	for(var/atom/movable/candidate in range(1, user))
		if((required && candidate != required) || !user.Adjacent(candidate) || !freight_payload_on_hull(candidate, ship.port))
			continue
		if(step_kind in list("invoice", "survey", "tag"))
			if(covert_shipment(candidate, agent))
				return candidate
		else if(step_kind == "records" && istype(candidate, /obj/machinery/camera/freight_contract))
			var/obj/machinery/camera/freight_contract/freight_camera = candidate
			if(freight_camera.can_use())
				return freight_camera
		else if(step_kind == "records" && istype(candidate, /obj/machinery/computer/overmap_navigation))
			var/obj/machinery/computer/overmap_navigation/navigation_console = candidate
			if(navigation_console.is_operational && !navigation_console.panel_open)
				return navigation_console
	return null

/// Keep the list input's timeout, cancellation and server-side choice validation.
/datum/tgui_list_input/trip_rating
	var/source_name
	var/destination_name
	var/carrier_name

/datum/tgui_list_input/trip_rating/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui && !closed)
		ui = new(user, src, "TripRating")
		if(!ui.open())
			qdel(ui)
			closed = TRUE

/datum/tgui_list_input/trip_rating/ui_static_data(mob/user)
	. = ..()
	.["origin"] = source_name
	.["destination"] = destination_name
	.["carrier"] = carrier_name

/// A skipped rating leaves the fare unchanged. Written feedback is collected separately.
/datum/overmap_freight_contract/proc/request_trip_rating(mob/passenger)
	if(!passenger?.client)
		return 0
	var/list/options = list("Очень плохо", "Плохо", "Удовлетворительно", "Хорошо", "Отлично")
	var/title = "Оценка поездки"
	var/message = "Как прошла поездка?"
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/datum/tgui_list_input/trip_rating/prompt = new(passenger, message, title, options, null, 20 SECONDS, GLOB.always_state)
	prompt.source_name = source_name
	prompt.destination_name = destination_name
	prompt.carrier_name = ship?.port?.name
	prompt.ui_interact(passenger)
	prompt.wait()
	if(QDELETED(prompt))
		return 0
	var/rating = options.Find(prompt.choice)
	qdel(prompt)
	return rating

/// Optional plain-text feedback is rendered as text in TGUI, never as HTML or chat markup.
/datum/overmap_freight_contract/proc/request_trip_review(mob/passenger)
	var/review = tgui_input_text(passenger, "Оставьте отзыв о поездке. Экипаж сможет прочитать его в КПК. Отмена не влияет на оплату.", "Отзыв о поездке", max_length = 300, multiline = TRUE, encode = FALSE, timeout = 20 SECONDS, force_tgui = TRUE)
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
		objective_mind = WEAKREF(selected)
		RegisterSignal(selected, COMSIG_MIND_TRANSFERRED, PROC_REF(track_objective_body))
		track_objective_body(selected)
	else if(agent.operation == "rob")
		var/datum/mind/selected = pick(captains)
		agent.victim_ref = WEAKREF(selected)

/datum/overmap_freight_contract
	var/datum/weakref/objective_mind
	var/objective_death_seen = FALSE

/datum/overmap_freight_contract/proc/track_objective_body(datum/mind/victim, mob/living/previous)
	SIGNAL_HANDLER
	if(previous)
		UnregisterSignal(previous, COMSIG_LIVING_DEATH)
	if(!QDELETED(victim.current))
		RegisterSignal(victim.current, COMSIG_LIVING_DEATH, PROC_REF(objective_body_died))

/datum/overmap_freight_contract/proc/objective_body_died(mob/living/source)
	SIGNAL_HANDLER
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	var/datum/mind/victim = agent?.victim_ref?.resolve()
	if(status == FREIGHT_CONTRACT_ACTIVE && victim?.current == source)
		objective_death_seen = TRUE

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
			if(!objective_death_seen && (!body || body.stat != DEAD))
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
/datum/overmap/ship/proc/freight_can_assign_hijack()
	var/datum/overmap/sector/space/sector = navigation?.sector
	if(!is_registered() || length(port.owned_z_levels) > 1 || !navigation?.jump_drive() || !length(sector?.jump_points) || !length(sector?.jump_routes))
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
	return length(navigation.vessel.owned_z_levels) <= 1 && length(navigation.carrier_tree()) == 1 && !navigation.carrier_host()

/// Native retirement only stows living occupants of the actual vessel area.
/obj/docking_port/mobile/overmap_ship/intoTheSunset()
	for(var/turf/tile as anything in return_turfs())
		if(!shuttle_areas[get_area(tile)])
			continue
		for(var/mob/living/occupant in tile.get_all_contents())
			if(!freight_payload_on_hull(occupant, src))
				continue
			if(occupant.mind && !istype(get_area(occupant), /area/shuttle/escape/brig))
				occupant.mind.force_escaped = TRUE
			ADD_TRAIT(occupant, TRAIT_NO_TRANSFORM, REF(src))
			occupant.ghostize(FALSE)
			if(QDELETED(occupant) || !freight_payload_on_hull(occupant, src))
				continue
			occupant.moveToNullspace()
	jumpToNullSpace()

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
