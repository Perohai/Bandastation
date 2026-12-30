/// Keep ticking even if opening the lid or hiding the crate has already failed the delivery.
/obj/structure/closet/crate/freight_contract/proc/freight_countdown(datum/weakref/vessel_ref, detonation_time)
	var/datum/overmap/ship/ship = vessel_ref.resolve()
	if(!ship || QDELETED(ship.port))
		return
	if(ship.navigation?.relocating)
		addtimer(CALLBACK(src, PROC_REF(freight_countdown), vessel_ref, detonation_time), 1 SECONDS)
		return
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!freight_payload_on_hull(src, ship.port))
		contract?.fail("Опасный ящик сброшен за борт")
		dump_contents()
		qdel(src)
		return
	var/remaining = detonation_time - world.time
	if(remaining <= 0)
		var/turf/origin = get_turf(src)
		contract?.fail("Ящик взорвался на борту")
		if(!QDELETED(src) && get_turf(src) == origin && freight_payload_on_hull(src, ship.port))
			dump_contents()
			explosion(origin, devastation_range = -1, heavy_impact_range = 1, light_impact_range = 3, flash_range = 3, flame_range = 0)
			if(!QDELETED(src))
				qdel(src)
		return
	playsound(src, 'sound/items/barcodebeep.ogg', remaining <= (10 SECONDS) ? 80 : 65, FALSE)
	src.Shake(duration = 0.4 SECONDS)
	var/interval = remaining <= (10 SECONDS) ? (1 SECONDS) : (5 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(freight_countdown), vessel_ref, detonation_time), min(interval, remaining))

/// Use only reachable tiles on this deck. Never send a mob through a wall or an airlock.
/datum/overmap_freight_contract/proc/cargo_exits(atom/movable/payload, datum/overmap/ship/ship)
	var/turf/origin = get_turf(payload)
	var/list/exits = list()
	for(var/turf/open/tile as anything in get_adjacent_open_turfs(origin))
		if(ship.port.shuttle_areas[get_area(tile)] && origin.Adjacent(tile) && !tile.is_blocked_turf(exclude_mobs = TRUE))
			exits += tile
	return exits

/datum/overmap_freight_contract/proc/release_freight_rats(atom/movable/payload, datum/overmap/ship/ship, count)
	payload.Shake(duration = 0.8 SECONDS)
	playsound(payload, 'sound/mobs/non-humanoids/mouse/mousesqueek.ogg', 65, TRUE)
	var/turf/origin = get_turf(payload)
	var/list/exits = cargo_exits(payload, ship)
	for(var/index in 1 to count)
		var/turf/exit_tile = length(exits) ? pick_n_take(exits) : origin
		var/mob/living/basic/mouse/rat/rat = new(exit_tile)
		rat.pixel_x += (origin.x - exit_tile.x) * world.icon_size
		rat.pixel_y += (origin.y - exit_tile.y) * world.icon_size + 8
		animate(rat, pixel_x = initial(rat.pixel_x), pixel_y = initial(rat.pixel_y), time = 0.4 SECONDS, easing = QUAD_EASING | EASE_OUT)

/datum/overmap_freight_contract/proc/spill_freight_coolant(atom/movable/payload, datum/overmap/ship/ship)
	var/list/tiles = cargo_exits(payload, ship)
	if(!length(tiles))
		return
	var/turf/open/puddle = pick(tiles)
	puddle.MakeSlippery(TURF_WET_WATER, min_wet_time = 30 SECONDS, wet_time_to_add = 5 SECONDS)
	playsound(payload, 'sound/effects/bubbles/bubbles.ogg', 45, TRUE)

/datum/overmap_freight_contract/proc/douse_packing(atom/source)
	SIGNAL_HANDLER
	if(incident == "fire" && world.time < incident_deadline)
		fire_extinguished = TRUE

/datum/overmap_freight_contract/proc/release_freight_animals(event_kind, atom/movable/payload, datum/overmap/ship/ship, count)
	var/list/tiles = cargo_exits(payload, ship)
	for(var/index in 1 to min(count, length(tiles)))
		var/turf/open/tile = pick_n_take(tiles)
		switch(event_kind)
			if("monkeys")
				new /mob/living/carbon/human/species/monkey(tile, null, TRUE)
			if("spiders")
				new /mob/living/basic/spider/maintenance(tile)
			if("organism")
				new /mob/living/basic/slime(tile)

/// The true identity of an occupant is private until someone takes the role.
/datum/overmap_freight_contract/proc/invite_stowaway()
	var/atom/movable/payload = payload_ref?.resolve()
	var/occupant = incident
	var/poll_deadline = incident_deadline
	if(stowaway_claim || !payload || !poll_deadline || status != FREIGHT_CONTRACT_ACTIVE || !(occupant in list("stowaway", "cryo", "fugitive")))
		return
	var/list/claim = list()
	stowaway_claim = claim
	try
		poll_stowaway(payload, occupant, poll_deadline, claim)
	catch(var/exception/problem)
		stack_trace("Freight stowaway poll failed: [problem]")
	if(!QDELETED(src) && stowaway_claim == claim)
		stowaway_transfer_pending = FALSE
		stowaway_claim = null

/// Keep a poll tied to the exact shipment and alarm, not merely the incident kind.
/datum/overmap_freight_contract/proc/stowaway_incident_current(atom/movable/payload, occupant, poll_deadline, list/claim)
	return !QDELETED(src) && !QDELETED(payload) && islist(claim) && poll_deadline && stowaway_claim == claim && status == FREIGHT_CONTRACT_ACTIVE && !settling && incident == occupant && incident_deadline == poll_deadline && payload_ref?.resolve() == payload

/// A client disconnect does not undo a successful transfer to this new mind.
/// The observer's old mind is deliberately not transferred to the new character.
/proc/freight_stowaway_possessed(mob/living/body, expected_key)
	return !QDELETED(body) && expected_key && body.mind?.current == body && ckey(body.mind.key) == expected_key

/// Never delete a body if login/logout left any evidence of player ownership.
/proc/freight_stowaway_has_owner(mob/living/body)
	return !QDELETED(body) && (body.key || body.client || body.mind?.key)

/datum/overmap_freight_contract/proc/finish_stowaway_incident(atom/movable/payload, occupant, poll_deadline, list/claim, mob/living/body, expected_key)
	if(!stowaway_incident_current(payload, occupant, poll_deadline, claim))
		return FALSE
	set_freight_incident_visual(payload, FALSE)
	update_freight_manifest_incident_notice("Инцидент завершён.")
	incident = null
	incident_deadline = null
	if(freight_stowaway_possessed(body, expected_key))
		incident_report = occupant == "stowaway" ? "Из потайного отсека вывалился пьяный безбилетник. Основная пломба цела." : "Из отсека вышел человек. Пломба цела."
	else
		incident_report = freight_stowaway_has_owner(body) ? "Отсек закрыт. Передача роли не подтверждена." : "Отсек пуст. Пломба цела."
	return TRUE

/datum/overmap_freight_contract/proc/poll_stowaway(atom/movable/payload, occupant, poll_deadline, list/claim)
	payload.Shake(duration = 1 SECONDS)
	playsound(payload, 'sound/effects/glass/glassknock.ogg', 65, TRUE)
	var/title = "Пьяный безбилетник"
	var/prompt = "После попойки вы очнулись в ящике на пути в [destination_name]. Сыграть пьяного безбилетника? Мирная роль."
	if(occupant == "fugitive")
		title = "Беглец"
		prompt = "Вы в розыске. У вас пистолет, патруль получит ваши приметы. Скройтесь от правосудия. Сыграть беглеца?"
	else if(occupant == "cryo")
		title = "Пассажир криокапсулы"
		prompt = "После долгого криосна вы проснулись в грузовом отсеке. Сыграть мирного пассажира?"
	var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(
		question = prompt,
		role = occupant == "fugitive" ? ROLE_TRAITOR : null,
		check_jobban = ROLE_GHOST_ROLE,
		poll_time = FREIGHT_STOWAWAY_POLL_TIME,
		role_name_text = title,
	)
	var/mob/dead/observer/ghost
	var/chosen_key
	var/datum/mind/chosen_mind
	while(length(candidates) && world.time < poll_deadline && stowaway_incident_current(payload, occupant, poll_deadline, claim))
		var/mob/dead/observer/candidate = pick_n_take(candidates)
		if(!freight_observer_available(candidate) || !candidate.client)
			continue
		chosen_key = candidate.ckey
		chosen_mind = candidate.mind
		if(!SSpolling.is_eligible(candidate, null, ROLE_GHOST_ROLE, null) || !freight_volunteer_matches(candidate, chosen_key, chosen_mind))
			continue
		if(occupant == "fugitive" && !SSpolling.is_eligible(candidate, ROLE_TRAITOR, ROLE_TRAITOR, null))
			continue
		if(freight_volunteer_matches(candidate, chosen_key, chosen_mind))
			ghost = candidate
			break
	if(!stowaway_incident_current(payload, occupant, poll_deadline, claim) || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(QDELETED(ship) || QDELETED(ship.port))
		return
	if(world.time >= poll_deadline)
		resolve_incident(FALSE)
		return
	var/turf/exit_tile
	if(ghost && !ship.navigation?.relocating && freight_payload_on_hull(payload, ship.port))
		for(var/turf/open/tile as anything in cargo_exits(payload, ship))
			if(is_safe_turf(tile))
				exit_tile = tile
				break
	// Leave the incident running until timeout if the volunteer cannot exit.
	if(ghost && !exit_tile)
		return
	if(!ghost)
		finish_stowaway_incident(payload, occupant, poll_deadline, claim)
		return
	var/mob/living/carbon/human/traveller
	var/description
	var/exception/possession_problem
	try
		traveller = new(exit_tile)
		if(occupant == "fugitive")
			description = disguise_freight_fugitive(traveller)
		traveller.fully_replace_character_name(newname = traveller.generate_random_mob_name())
		traveller.equipOutfit(/datum/outfit/freight_passenger)
		if(occupant == "stowaway")
			traveller.set_drunk_effect(45)
		// Recheck the live location, identity and lifetime immediately before assignment.
		if(stowaway_incident_current(payload, occupant, poll_deadline, claim) && world.time < poll_deadline && check_validity() && !QDELETED(ship) && !QDELETED(ship.port) && !ship.navigation?.relocating && freight_payload_on_hull(payload, ship.port) && !QDELETED(traveller) && traveller.loc == exit_tile && (exit_tile in cargo_exits(payload, ship)) && is_safe_turf(exit_tile) && freight_volunteer_matches(ghost, chosen_key, chosen_mind))
			stowaway_transfer_pending = TRUE
			register_freight_protected_passenger(traveller)
			traveller.PossessByPlayer(chosen_key)
			if(!QDELETED(traveller) && !traveller.mind && traveller.ckey == chosen_key)
				traveller.mind_initialize()
	catch(var/exception/problem)
		possession_problem = problem
	// Login/logout can invoke other handlers. Never delete a transferred body on rollback.
	var/owned = freight_stowaway_possessed(traveller, chosen_key)
	if(!QDELETED(src) && stowaway_claim == claim)
		stowaway_transfer_pending = FALSE
	if(!owned)
		var/has_owner = freight_stowaway_has_owner(traveller)
		if(!has_owner)
			discard_unowned_freight_payload(traveller)
		if(stowaway_incident_current(payload, occupant, poll_deadline, claim) && check_validity())
			finish_stowaway_incident(payload, occupant, poll_deadline, claim, traveller, chosen_key)
		if(possession_problem)
			stack_trace("Freight stowaway possession failed: [possession_problem]")
		return
	// If the contract ended during possession, leave its terminal state untouched.
	if(finish_stowaway_incident(payload, occupant, poll_deadline, claim, traveller, chosen_key) && occupant == "stowaway")
		traveller.visible_message(span_warning(incident_report))
	if(possession_problem)
		stack_trace("Freight stowaway possession raised after ownership transfer: [possession_problem]")
	if(QDELETED(traveller))
		return
	if(occupant == "fugitive")
		traveller.mind?.add_antag_datum(/datum/antagonist/freight_fugitive)
		if(!QDELETED(traveller) && traveller.mind?.has_antag_datum(/datum/antagonist/freight_fugitive))
			new /obj/item/gun/ballistic/automatic/pistol/m1911(traveller.back || exit_tile)
			send_freight_warrant(traveller, description)
		return
	if(occupant == "cryo")
		to_chat(traveller, span_notice("Вы проснулись после многолетнего криосна. Узнайте, какой сейчас год, и договоритесь о высадке. Вы мирный пассажир."))
		return
	if(QDELETED(src) || status != FREIGHT_CONTRACT_ACTIVE)
		return
	var/memory = pick("Вы поспорили, что сможете бесплатно добраться до [destination_name].", "Последнее, что вы помните — прятки с грузчиками.", "Вы искали туалет в баре и перепутали двери.")
	to_chat(traveller, span_notice("[memory] Вы мирный безбилетник. Объяснитесь с экипажем и договоритесь о высадке."))

/datum/antagonist/freight_fugitive
	name = "Беглец"
	roundend_category = "Беглецы"
	jobban_flag = ROLE_TRAITOR
	show_in_antagpanel = FALSE

/datum/antagonist/freight_fugitive/on_gain()
	var/datum/objective/escape = new /datum/objective/survive/freight_fugitive
	escape.owner = owner
	escape.explanation_text = "Доживите до конца смены на свободе. Избегайте задержания патрулём."
	objectives += escape
	return ..()

/datum/objective/survive/freight_fugitive
	admin_grantable = FALSE

/datum/objective/survive/freight_fugitive/check_completion()
	var/mob/living/carbon/suspect = owner?.current
	return ..() && istype(suspect) && !suspect.handcuffed

/datum/antagonist/freight_fugitive/greet()
	to_chat(owner.current, span_userdanger("Вы в розыске. Патруль получит ваши приметы. В рюкзаке пистолет. Ваша цель — скрыться, у вас нет задания убивать экипаж."))
	owner.announce_objectives()

/// Pick visible features and their Russian descriptions together.
/proc/disguise_freight_fugitive(mob/living/carbon/human/suspect)
	var/static/list/styles = list("Crewcut" = "ёжик", "Mohawk" = "ирокез", "Ponytail" = "хвост", "Afro" = "афро", "Bedhead" = "взъерошенные волосы")
	var/static/list/colors = list("#a44122" = "рыжий", "#402b21" = "каштановый", "#e3c377" = "светло-русый", "#222222" = "чёрный", "#bfbfbf" = "седой")
	var/style = pick(styles)
	var/color = pick(colors)
	suspect.age = rand(23, 57)
	suspect.set_haircolor(color, update = FALSE)
	suspect.set_hairstyle(style)
	return "Причёска — [styles[style]]. Цвет волос — [colors[color]]."

/// No tracking data, transport, origin or destination belongs in this bulletin.
/proc/send_freight_warrant(mob/living/carbon/human/suspect, description)
	var/obj/item/paper/warrant = new(null)
	var/sex = suspect.gender == FEMALE ? "женский" : "мужской"
	warrant.add_raw_text("<h2>Розыск · патруль НТ</h2>В системе разыскивается [html_encode(suspect.real_name)].<br>Пол — [sex]. Возраст — [suspect.age].<br>[html_encode(description)]<br>Одежда — серый комбинезон и чёрная обувь. Может быть вооружён.", advanced_html = TRUE)
	warrant.update_appearance()
	if(!send_fax_to_area(warrant, /area/shuttle/overmap_ship/nt_patrol/bridge, "Служба розыска НТ"))
		qdel(warrant)
