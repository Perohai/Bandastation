/// The public warning is a history of complaints, never proof of a hidden role.
/datum/antagonist/freight_agent/rowdy
	name = "Дебошир"
	roundend_category = "Буйные пассажиры"
	var/datum/weakref/shoes_ref
	var/datum/weakref/hat_ref
	var/holding_since

/datum/overmap_freight_contract/proc/assign_rowdy_passenger(mob/living/passenger)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship)
		return
	var/datum/antagonist/freight_agent/rowdy/agent = new
	var/list/stunts = list(
		"vandalism" = "Испачкайте [FREIGHT_MESS_GOAL] клеток корабля одновременно. В рюкзаке краска и мусорные гранаты. Проверьте результат через «Тайное поручение».",
		"bridge" = "Проберитесь на мостик и пристегнитесь к креслу. Не мешайте управлять судном.",
		"cuffs" = "Устройте скандал и добейтесь, чтобы на борту вас заковали в наручники.",
		"hideout" = "Забаррикадируйтесь в карцере, выдвиньте требования экипажу и продержитесь там без наручников 15 секунд.",
	)
	if(length(ship.freight_routes(source_name) - destination_name))
		stunts["detour"] = "Уговорите капитана перед высадкой сделать остановку на другом торговом узле."
	for(var/datum/mind/member as anything in ship.freight_crew_minds())
		var/mob/living/carbon/human/crew = member.current
		if(!istype(crew) || !crew.client || crew.stat != STABLE || !freight_payload_on_hull(crew, ship.port))
			continue
		stunts["revel"] = "Устройте пьяный дебош. Доберитесь до мостика навеселе и привлеките внимание члена экипажа рядом."
		if(istype(member.assigned_role, /datum/job/away_mission/hermes/security))
			stunts["scuffle"] = "Спровоцируйте перепалку с охраной и добейтесь, чтобы охранник толкнул вас на борту. Не применяйте оружие."
		if(crew.head && !agent.hat_ref)
			agent.hat_ref = WEAKREF(crew.head)
			stunts["hat"] = "Спрячьте в своём рюкзаке головной убор, в котором сейчас [html_encode(crew.real_name)]."
		stunts["toast"] = "Уговорите члена экипажа выпить вместе с вами. Оба должны быть навеселе и стоять рядом."
		stunts["party"] = "Соберите вечеринку в кают-компании. Сядьте рядом с членом экипажа и выпейте за рейс."
		if(crew.shoes && ship.freight_is_captain(member))
			stunts["shoes"] = "Утащите обувь капитана и подержите её в руках на борту. Как это сделать, решайте сами."
			agent.shoes_ref = WEAKREF(crew.shoes)
	agent.operation = pick(stunts)
	agent.mission = new /datum/objective(stunts[agent.operation])
	agent.mission.owner = passenger.mind
	agent.arrival = new /datum/objective("Высадитесь живым в пункте [destination_name] через штатную сдачу контракта.")
	agent.arrival.owner = passenger.mind
	agent.objectives += list(agent.mission, agent.arrival)
	give_freight_agent(passenger, agent)
	if(!QDELETED(src) && !QDELETED(passenger) && passenger_agent?.resolve() == agent && agent.operation == "scuffle")
		RegisterSignal(passenger, COMSIG_LIVING_DISARM_HIT, PROC_REF(rowdy_shoved))

/datum/overmap_freight_contract/proc/rowdy_shoved(mob/living/passenger, mob/living/attacker)
	SIGNAL_HANDLER
	var/datum/antagonist/freight_agent/rowdy/agent = passenger_agent?.resolve()
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || !istype(agent) || agent.operation != "scuffle" || agent.mission.completed || accepting || settling || status != FREIGHT_CONTRACT_ACTIVE)
		return
	if(!istype(attacker?.mind?.assigned_role, /datum/job/away_mission/hermes/security) || !overmap_freight_crew_member(attacker.mind, ship.port))
		return
	if(passenger == agent.owner?.current && freight_payload_on_hull(passenger, ship.port) && freight_payload_on_hull(attacker, ship.port))
		agent.mission.completed = TRUE
		to_chat(passenger, span_notice("Охранник не выдержал! Теперь доберитесь до места назначения."))

/datum/antagonist/freight_agent/rowdy/greet()
	to_chat(owner.current, span_userdanger("Вы дебошир. Разыграйте конфликт с экипажем в рамках задания. Ваша роль не разрешает убийства, угон или вывод корабля из строя."))
	owner.announce_objectives()

/datum/antagonist/freight_agent/rowdy/pack_luggage(obj/item/bag)
	. = ..()
	if(operation in list("toast", "revel", "party"))
		new /obj/item/reagent_containers/cup/glass/bottle/rum(bag)
		new /obj/item/reagent_containers/cup/glass/bottle/beer(bag)

/// Check on the existing contract audit so that handcuffs do not prevent completion.
/datum/antagonist/freight_agent/rowdy/proc/check_antics(datum/overmap_freight_contract/trip)
	var/mob/living/carbon/human/user = owner?.current
	var/datum/overmap/ship/ship = trip.ship_ref?.resolve()
	if(!ship || !istype(user) || user != trip.payload_ref?.resolve() || user.stat == DEAD || !freight_payload_on_hull(user, ship.port))
		holding_since = null
		return
	var/area/room = get_area(user)
	var/on_bridge = istype(room, /area/shuttle/overmap_ship/hermes/bridge) || istype(room, /area/shuttle/overmap_ship/mule/bridge)
	switch(operation)
		if("cuffs")
			mission.completed = !!user.handcuffed
		if("bridge")
			mission.completed = on_bridge && istype(user.buckled, /obj/structure/chair)
		if("detour")
			var/node = ship.freight_current_outpost()
			mission.completed = node && node != trip.source_name && node != trip.destination_name
		if("hideout")
			if(user.handcuffed || !(istype(room, /area/shuttle/overmap_ship/hermes/holding) || istype(room, /area/shuttle/overmap_ship/mule/holding)))
				holding_since = null
				return
			if(isnull(holding_since))
				holding_since = world.time
			mission.completed = world.time >= holding_since + (15 SECONDS)
		if("hat")
			var/obj/item/hat = hat_ref?.resolve()
			mission.completed = hat && user.back?.contains(hat)
		if("shoes")
			var/obj/item/shoes = shoes_ref?.resolve()
			mission.completed = shoes && user.is_holding(shoes)
		if("revel", "toast", "party")
			if(user.get_drunk_amount() < 10 || (operation == "revel" && !on_bridge))
				return
			if(operation == "party" && (!user.buckled || !(istype(room, /area/shuttle/overmap_ship/hermes/mess) || istype(room, /area/shuttle/overmap_ship/mule/mess))))
				return
			for(var/mob/living/crew in view(2, user))
				if(crew.stat != STABLE || !overmap_freight_crew_member(crew.mind, ship.port) || !freight_payload_on_hull(crew, ship.port))
					continue
				if(operation != "toast" || crew.get_drunk_amount() >= 10)
					mission.completed = TRUE
					break
	if(mission.completed)
		to_chat(user, span_notice("Вы выполнили выходку! Осталось живым добраться до места назначения."))
