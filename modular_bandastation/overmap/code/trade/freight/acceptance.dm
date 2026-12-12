/// Dispose of an unsuccessful spawn only if ownership was never transferred.
/proc/discard_unowned_freight_payload(atom/movable/payload)
	if(QDELETED(payload))
		return
	if(ismob(payload))
		var/mob/body = payload
		if(body.key || body.client)
			return
	qdel(payload)

/// The reservation owns the exact offer and loading tile until this transaction commits.
/// Once a key has moved, never delete its mob or restore the already committed offer.
/datum/overmap/ship/proc/commit_freight_payload(datum/overmap/sector/space/sector, source_name, list/offer, turf/tile, token, atom/movable/payload, mob/dead/observer/chosen)
	var/offer_id = offer["id"]
	var/kind = offer["kind"]
	var/list/reservation = freight_reservations[offer_id]
	var/list/board = freight_offer_boards[source_name]
	var/list/pool = board?["offers"]
	if(QDELETED(src) || QDELETED(payload) || !sector || navigation?.sector != sector || !reservation || reservation["token"] != token || reservation["source"] != source_name || reservation["tile"] != tile || reservation["kind"] != kind || !pool || payload.loc != tile || (reservation["manual"] ? !manual_freight_spawn_valid(tile, kind, offer_id, payload) : !freight_payload_on_hull(payload, port)))
		return FALSE
	var/index = pool.Find(offer)
	if(!index || reservation["express"] != !!offer["express"] || offer["reward"] != freight_quote(kind, reservation["express"]))
		return FALSE
	var/list/kind_definition = overmap_freight_kind_data(kind)
	if(!kind_definition || !istype(payload, kind_definition["payload_type"]))
		return FALSE
	var/mob/living/passenger
	var/passenger_key
	switch(kind)
		if(FREIGHT_KIND_PASSENGER)
			passenger = payload
			if(!istype(passenger) || passenger.key || passenger.client || passenger.stat == DEAD || QDELETED(chosen) || !chosen.client || chosen.client.mob != chosen || !chosen.ckey || !SSpolling.is_eligible(chosen, ROLE_GHOST_ROLE, ROLE_GHOST_ROLE, null) || (chosen.mind && chosen.mind.current != chosen))
				return FALSE

	var/original_payload_name = payload.name
	if(!passenger)
		payload.name = "[payload.name]: [offer["shipment"]] → [offer["destination"]]"
	var/datum/overmap_freight_contract/contract
	var/consumed = FALSE
	var/exception/problem
	try
		contract = new(src, sector, source_name, offer["destination"], kind, freight_quote(kind, reservation["express"]), payload, deferred = TRUE, express = reservation["express"])
		if(!QDELETED(contract))
			contract.manual_transport = !!reservation["manual"]
		if(!QDELETED(contract) && freight_reservations[offer_id] == reservation && (!passenger || (!QDELETED(chosen) && chosen.client && chosen.ckey)))
			consumed = consume_freight_offer(source_name, offer_id)
			if(consumed && passenger)
				passenger_key = chosen.ckey
				// A passenger is a new character, not a body transfer of the observer's former role.
				passenger.PossessByPlayer(passenger_key)
				if(!passenger.mind)
					passenger.mind_initialize()
				if(passenger.mind && passenger.mind.current == passenger && ckey(passenger.mind.key) == passenger_key)
					// A passenger is not a station employee. Use the mind setter so role-change
					// subscribers update the passenger's role-dependent state.
					var/datum/job/unassigned_role = SSjob.get_job_type(/datum/job/unassigned)
					if(unassigned_role)
						passenger.mind.set_assigned_role(unassigned_role)
					passenger.mind.name = passenger.real_name
	catch(var/exception/failure)
		problem = failure
	// PossessByPlayer can run login/logout code. A transferred key, even if disconnected,
	// is a committed role and must retain its contract, not be deleted on rollback.
	var/owned = passenger && !QDELETED(passenger) && passenger.mind && passenger.mind.current == passenger && ckey(passenger.mind.key) == passenger_key
	if(consumed && (owned || (!passenger && !problem && !QDELETED(payload) && !QDELETED(contract))))
		if(!QDELETED(src))
			freight_next_offer = world.time + (30 SECONDS)
		if(!QDELETED(contract))
			contract.start_freight_tracking()
			contract.check_validity()
			if(contract.status == FREIGHT_CONTRACT_ACTIVE)
				if(!passenger)
					contract.shipment_name = offer["shipment"]
					contract.create_freight_manifest()
				if(passenger)
					INVOKE_ASYNC(contract, TYPE_PROC_REF(/datum/overmap_freight_contract, brief_passenger), passenger, offer, reservation["undercover"] == passenger.ckey && !!passenger.ckey, reservation["hostile"])
				else
					contract.plan_incident()
				var/crew_message = passenger ? "Пассажир [contract.payload_name] ожидает у грузового терминала [source_name]. Доставьте его на борт вручную." : "Принят новый контракт: [contract.payload_name] → [contract.destination_name]."
				notify_freight_crew(crew_message, "VIEW")
		if(problem)
			stack_trace("Freight possession raised after ownership transfer: [problem]")
		return TRUE
	if(consumed && passenger && !owned)
		stack_trace("Freight passenger handoff failed for [passenger_key]; the selected observer did not retain the new body.")
	if(consumed && !QDELETED(src) && freight_offer_boards[source_name] == board)
		// Restore the same ID in its original order, never generate a replacement offer.
		pool.Insert(min(index, length(pool) + 1), list(offer))
		board["used"]--
	if(!QDELETED(contract))
		qdel(contract)
	if(!passenger && !QDELETED(payload))
		payload.name = original_payload_name
	if(problem)
		throw problem
	return FALSE

/// Whether the ship-wide contract acceptance cooldown has elapsed.
/datum/overmap/ship/proc/freight_offer_cooldown_ready()
	return world.time >= freight_next_offer

/// Accept one offer using an interface-issued session. This is the only live entry point for acceptance.
/datum/overmap/ship/proc/accept_freight_offer(datum/freight_operation_session/session, offer_id, turf/tile)
	var/mob/living/user = session?.user_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = session?.camera_ref?.resolve()
	if(QDELETED(session) || session.ship_ref?.resolve() != src || !istext(offer_id) || !session.is_valid(user, null, TRUE, "ACCEPT", manual = TRUE))
		return FALSE
	if(!freight_has_permission(user.mind, "ACCEPT"))
		to_chat(user, span_warning("Нет разрешения ACCEPT на принятие контрактов."))
		return FALSE
	var/source_name = freight_current_outpost(TRUE)
	if(!source_name)
		to_chat(user, span_warning("Для получения контракта требуется стыковка с действующим торговым узлом."))
		return FALSE
	if(!freight_offer_cooldown_ready())
		return FALSE
	var/list/routes = freight_routes(source_name, TRUE)
	var/list/offer
	for(var/list/candidate as anything in visible_freight_offers(source_name, routes, overmap_freight_is_station_quartermaster(user.mind, port)))
		if(candidate["id"] == offer_id)
			offer = candidate
			break
	if(!offer || (overmap_freight_is_station_quartermaster(user.mind, port) && offer["kind"] != FREIGHT_KIND_PASSENGER))
		return FALSE
	var/list/kind_definition = overmap_freight_kind_data(offer["kind"])
	if(!kind_definition)
		return FALSE
	var/manual = kind_definition["manual"]
	if(manual)
		tile = manual_freight_spawn_tile(offer["kind"])
		if(!tile && offer["kind"] == FREIGHT_KIND_PASSENGER)
			to_chat(user, span_warning("Нет свободной безопасной клетки для пассажира рядом с терминалом: проверьте атмосферу и освободите пол."))
			return FALSE
	if(!tile || !session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual) || (manual ? !manual_freight_spawn_valid(tile, offer["kind"]) : !overmap_freight_placement_clear(tile, offer["kind"], port, camera, TRUE)) || !reserve_freight_offer(source_name, offer, tile, manual))
		to_chat(user, span_warning("Предложение, место погрузки или свободный слот недоступны."))
		return FALSE
	var/list/reservation = freight_reservations[offer_id]
	var/token = reservation["token"]
	var/success = FALSE
	try
		success = finish_freight_accept(session, source_name, offer, tile, token)
	catch(var/exception/problem)
		if(!QDELETED(src))
			release_freight_offer(offer_id, FALSE, token)
		throw problem
	if(!QDELETED(src))
		release_freight_offer(offer_id, success, token)
	return success

/// Continue acceptance after optional ghost polling; every yield is followed by full session and route validation.
/datum/overmap/ship/proc/finish_freight_accept(datum/freight_operation_session/session, source_name, list/offer, turf/tile, token)
	var/mob/living/user = session?.user_ref?.resolve()
	var/obj/machinery/camera/freight_contract/camera = session?.camera_ref?.resolve()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	var/offer_id = offer["id"]
	var/destination_name = offer["destination"]
	var/kind = offer["kind"]
	var/list/reservation = freight_reservations[offer_id]
	var/manual = !!reservation?["manual"]
	if(!reservation || reservation["token"] != token || !sector || QDELETED(session) || !session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual) || (overmap_freight_is_station_quartermaster(user.mind, port) && kind != FREIGHT_KIND_PASSENGER))
		return FALSE
	var/mob/dead/observer/chosen
	var/datum/mind/chosen_mind
	if(kind == FREIGHT_KIND_PASSENGER)
		var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(question = "Пассажирский контракт: летите из [source_name] в [destination_name]? При включённой роли предателя возможна тайная задача против экипажа.", role = ROLE_GHOST_ROLE, check_jobban = ROLE_GHOST_ROLE, poll_time = 20 SECONDS)
		var/list/eligible = list()
		// The polling subsystem has already enforced ghost-role preferences and bans.
		// Do not filter by prior participation in the current round.
		for(var/mob/dead/observer/ghost in candidates)
			if(QDELETED(ghost) || !ghost.client || !ghost.key || ghost.client.mob != ghost)
				continue
			if(ghost.mind && (QDELETED(ghost.mind) || ghost.mind.current != ghost))
				continue
			eligible += ghost
		if(!length(eligible))
			if(user?.client)
				to_chat(user, span_warning("Никто из подходящих наблюдателей не принял роль или не прошёл штатные ограничения. Предложение сохранено; повторите через минуту."))
			return FALSE
		chosen = pick(eligible)
		chosen_mind = chosen.mind
		var/chosen_key = chosen.ckey
		if(QDELETED(chosen) || !chosen.client || chosen.client.mob != chosen || !chosen.ckey || !SSpolling.is_eligible(chosen, ROLE_GHOST_ROLE, ROLE_GHOST_ROLE, null) || (chosen_mind && chosen_mind.current != chosen))
			return FALSE
		var/list/risk = overmap_freight_passenger_risk(freight_passenger_standing)
		var/roll = rand(1, 100)
		if(roll <= risk[1] + risk[2] && SSpolling.is_eligible(chosen, ROLE_TRAITOR, ROLE_TRAITOR, null))
			if(!QDELETED(chosen) && chosen.client && chosen.ckey == chosen_key)
				reservation["undercover"] = chosen_key
				reservation["hostile"] = roll <= risk[2]
		if(QDELETED(chosen) || !chosen.client || chosen.client.mob != chosen || chosen.ckey != chosen_key || !SSpolling.is_eligible(chosen, ROLE_GHOST_ROLE, ROLE_GHOST_ROLE, null) || (chosen_mind && chosen_mind.current != chosen))
			return FALSE
	// Another operation may have committed while the passenger poll was yielding.
	if(QDELETED(src) || !freight_offer_cooldown_ready())
		return FALSE
	// The session, reservation and physical route must survive every yielding step.
	if(QDELETED(src) || QDELETED(navigation) || navigation != src.navigation || navigation.vessel != port || navigation.sector != sector || QDELETED(session) || !session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual) || freight_current_outpost(TRUE) != source_name || !(destination_name in freight_routes(source_name, TRUE)) || freight_reservations[offer_id] != reservation || (manual ? !manual_freight_spawn_valid(tile, kind, offer_id) : !overmap_freight_placement_clear(tile, kind, port, camera, TRUE)))
		return FALSE
	var/atom/movable/payload
	var/success = FALSE
	try
		if(kind == FREIGHT_KIND_PASSENGER)
			if(QDELETED(chosen) || !chosen.client || chosen.client.mob != chosen || !chosen.ckey || (chosen_mind && chosen_mind.current != chosen))
				return FALSE
			var/mob/living/carbon/human/passenger = new(tile)
			payload = passenger
			passenger.fully_replace_character_name(newname = passenger.generate_random_mob_name())
			passenger.equipOutfit(freight_passenger_outfit(source_name))
		else if(kind == FREIGHT_KIND_HEAVY)
			payload = new /obj/structure/shipping_container/freight_contract(tile)
		else
			payload = new /obj/structure/closet/crate/freight_contract(tile)
		if(!QDELETED(payload) && !QDELETED(src) && !QDELETED(navigation) && navigation == src.navigation && !QDELETED(session) && session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual) && freight_current_outpost(TRUE) == source_name && (destination_name in freight_routes(source_name, TRUE)) && freight_reservations[offer_id] == reservation && (!overmap_freight_is_station_quartermaster(user.mind, port) || kind == FREIGHT_KIND_PASSENGER) && payload.loc == tile && (manual ? manual_freight_spawn_valid(tile, kind, offer_id, payload) : overmap_freight_placement_clear(tile, kind, port, camera, TRUE, except_payload = payload)))
			success = commit_freight_payload(sector, source_name, offer, tile, token, payload, chosen)
	catch(var/exception/problem)
		discard_unowned_freight_payload(payload)
		throw problem
	if(!success)
		if(kind == FREIGHT_KIND_PASSENGER && chosen && user?.client)
			to_chat(user, span_warning("Передача пассажира не завершилась. Контракт не принят, предложение возвращено в список."))
		discard_unowned_freight_payload(payload)
		return FALSE
	if(user?.client)
		var/reward = freight_quote(kind, reservation["express"])
		var/minutes = overmap_freight_contract_duration(kind, reservation["express"]) / (1 MINUTES)
		to_chat(user, span_notice("Контракт принят: [destination_name], [reward] кредитов. Срок: [minutes] мин."))
		if(manual && kind == FREIGHT_KIND_PASSENGER)
			to_chat(user, span_notice("Пассажир [payload.name] ожидает у грузового терминала узла. Доставьте его на борт вручную."))
		else if(manual)
			to_chat(user, span_notice("Груз ожидает у грузового терминала узла. Доставьте его на борт вручную."))
	return TRUE
