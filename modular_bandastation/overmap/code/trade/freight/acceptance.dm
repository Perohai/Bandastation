/// Dispose of an unsuccessful spawn only if ownership was never transferred.
/proc/discard_unowned_freight_payload(atom/movable/payload)
	if(QDELETED(payload))
		return
	if(ismob(payload))
		var/mob/body = payload
		if(body.key || body.client)
			return
	qdel(payload)

/// Observers retain the former body's mind until they leave it or take a new role.
/proc/freight_observer_available(mob/dead/observer/ghost)
	if(!istype(ghost) || QDELETED(ghost))
		return FALSE
	var/mob/former_body = ghost.mind?.current
	return !ghost.mind || (!QDELETED(ghost.mind) && (QDELETED(former_body) || former_body.stat == DEAD))

/// Recheck identity after polling and any yielding ban lookup.
/proc/freight_volunteer_matches(mob/dead/observer/ghost, expected_key, datum/mind/expected_mind)
	return freight_observer_available(ghost) && ghost.client && ghost.client.mob == ghost && expected_key && ghost.ckey == expected_key && ghost.mind == expected_mind

/// The reservation owns the exact offer and loading tile until this transaction commits.
/// Once a key has moved, never delete its mob or restore the already committed offer.
/datum/overmap/ship/proc/commit_freight_payload(datum/overmap/sector/space/sector, source_name, list/offer, turf/tile, token, atom/movable/payload, mob/dead/observer/chosen, chosen_key, datum/mind/chosen_mind)
	var/offer_id = offer["id"]
	var/kind = offer["kind"]
	var/list/reservation = freight_reservations[offer_id]
	var/list/board = freight_offer_boards[source_name]
	var/list/pool = board?["offers"]
	if(QDELETED(src) || !port?.freight_carrier || QDELETED(payload) || !sector || navigation?.sector != sector || !reservation || reservation["token"] != token || reservation["source"] != source_name || reservation["tile"] != tile || reservation["kind"] != kind || !pool || payload.loc != tile || (reservation["manual"] ? !manual_freight_spawn_valid(tile, kind, offer_id, payload) : !freight_payload_on_hull(payload, port)))
		return FALSE
	var/index = pool.Find(offer)
	if(!index || !freight_service_available(source_name, offer))
		return FALSE
	var/list/terms = overmap_freight_service(offer["service"], offer["passenger_fare"])
	if(!terms || terms["kind"] != kind || (kind == FREIGHT_KIND_PASSENGER && !!terms["express"] != !!offer["express"]) || reservation["express"] != !!offer["express"] || offer["reward"] != freight_quote(kind, reservation["express"], offer["distance"]) + terms["delta"])
		return FALSE
	var/list/kind_definition = overmap_freight_kind_data(kind)
	if(!kind_definition || !istype(payload, kind_definition["payload_type"]))
		return FALSE
	var/mob/living/passenger
	var/passenger_key
	switch(kind)
		if(FREIGHT_KIND_PASSENGER)
			passenger = payload
			if(!istype(passenger) || passenger.key || passenger.client || passenger.stat == DEAD || !freight_volunteer_matches(chosen, chosen_key, chosen_mind))
				return FALSE

	var/original_payload_name = payload.name
	if(!passenger)
		payload.name = "[payload.name]: [offer["shipment"]] → [offer["destination"]]"
	var/datum/overmap_freight_contract/contract
	var/consumed = FALSE
	var/exception/problem
	try
		contract = new(src, sector, source_name, offer["destination"], kind, offer["reward"], payload, deferred = TRUE, express = reservation["express"])
		if(!QDELETED(contract))
			contract.manual_transport = !!reservation["manual"]
			contract.service_terms = terms
		if(!QDELETED(contract) && freight_reservations[offer_id] == reservation && (!passenger || freight_volunteer_matches(chosen, chosen_key, chosen_mind)))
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
			freight_next_offer = world.time + FREIGHT_OFFER_ACCEPT_COOLDOWN
			if(board)
				if(!islist(board["refills"]))
					board["refills"] = list()
				board["refills"][offer["slot"]] = world.time + (freight_charters[source_name] ? FREIGHT_BOARD_REFILL_MIN : rand(FREIGHT_BOARD_REFILL_MIN, FREIGHT_BOARD_REFILL_MAX))
		if(!QDELETED(contract))
			contract.start_freight_tracking()
			contract.check_validity()
			if(contract.status == FREIGHT_CONTRACT_ACTIVE)
				if(!passenger)
					contract.shipment_name = offer["shipment"]
					contract.freight_paperwork_task = offer["paperwork"]
					contract.create_freight_manifest()
				if(passenger)
					INVOKE_ASYNC(contract, TYPE_PROC_REF(/datum/overmap_freight_contract, brief_passenger), passenger, offer, reservation["undercover"] == passenger.ckey && !!passenger.ckey, reservation["hostile"], reservation["special_role"], reservation["rowdy"])
				else
					if(kind == FREIGHT_KIND_CRATE)
						var/obj/structure/closet/crate/freight_contract/crate = payload
						if(terms["contraband"])
							crate.pack_contraband()
						else
							crate.pack_sender_trap(freight_reputation_for(source_name), freight_active_crew_count(aboard_only = FALSE))
					contract.plan_incident()
				var/crew_message = "[contract.operation_id] · [contract.payload_name]. Контейнер в трюме. В пункте назначения выберите его камерой и откройте манифест."
				if(passenger)
					crew_message = "[contract.operation_id] · [contract.payload_name] ждёт у терминала [source_name]. Проводите пассажира на борт. Высадка на узле [contract.destination_name]."
				else if(contract.manual_transport)
					crew_message = "[contract.operation_id] · [contract.payload_name]. Заберите ящик у терминала [source_name]. В пункте назначения поставьте его у торгового терминала и нажмите Alt+ЛКМ по терминалу."
				notify_freight_crew(crew_message, dispatch = TRUE)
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
		to_chat(user, span_warning("Нет разрешения на принятие контрактов."))
		return FALSE
	var/source_name = freight_current_outpost(TRUE)
	if(!source_name)
		to_chat(user, span_warning("Для получения контракта требуется стыковка с действующим торговым узлом."))
		return FALSE
	if(!freight_offer_cooldown_ready())
		return FALSE
	var/list/routes = freight_routes(source_name, TRUE)
	var/list/offer
	for(var/list/candidate as anything in visible_freight_offers(source_name, routes))
		if(candidate["id"] == offer_id)
			offer = candidate
			break
	if(!offer)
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

/// Both sides of spawning must validate the same reservation, operator and physical route.
/datum/overmap/ship/proc/freight_reservation_valid(datum/freight_operation_session/session, mob/living/user, datum/overmap/navigation/space/nav, datum/overmap/sector/space/sector, list/offer, list/reservation, atom/movable/except_payload)
	var/offer_id = offer["id"]
	// The poll already reserved a slot before yielding. A later cargo order must not cancel boarding.
	if(freight_reservations[offer_id] != reservation || (offer["kind"] != FREIGHT_KIND_PASSENGER && !freight_offer_cooldown_ready()))
		return FALSE
	if(QDELETED(nav) || nav != navigation || nav.vessel != port || nav.sector != sector)
		return FALSE
	var/turf/tile = reservation["tile"]
	var/manual = reservation["manual"]
	if(!tile || QDELETED(session) || !session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual))
		return FALSE
	var/kind = offer["kind"]
	if(!port?.freight_carrier)
		return FALSE
	var/source_name = reservation["source"]
	if(!freight_service_available(source_name, offer) || freight_current_outpost(TRUE) != source_name || !(offer["destination"] in freight_routes(source_name, TRUE)))
		return FALSE
	if(manual)
		return manual_freight_spawn_valid(tile, kind, offer_id, except_payload)
	return overmap_freight_placement_clear(tile, kind, port, session.camera_ref?.resolve(), TRUE, except_payload = except_payload)

/// Continue acceptance after optional ghost polling; every yield is followed by full session and route validation.
/datum/overmap/ship/proc/finish_freight_accept(datum/freight_operation_session/session, source_name, list/offer, turf/tile, token)
	var/mob/living/user = session?.user_ref?.resolve()
	var/datum/overmap/navigation/space/navigation = src.navigation
	var/datum/overmap/sector/space/sector = navigation?.sector
	var/offer_id = offer["id"]
	var/destination_name = offer["destination"]
	var/kind = offer["kind"]
	var/list/reservation = freight_reservations[offer_id]
	var/manual = !!reservation?["manual"]
	if(!reservation || reservation["token"] != token || !sector || QDELETED(session) || !session.is_valid(user, manual ? null : tile, TRUE, "ACCEPT", manual) || !port?.freight_carrier)
		return FALSE
	var/mob/dead/observer/chosen
	var/datum/mind/chosen_mind
	var/chosen_key
	if(kind == FREIGHT_KIND_PASSENGER)
		to_chat(user, span_notice("Идёт опрос пассажиров. Не закрывайте программу или консоль в течение 20 секунд."))
		var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(question = "[offer["shipment"]]. Рейс [source_name] → [destination_name], до [offer["durationMinutes"]] мин. Принять место пассажира? После высадки вы вернётесь в наблюдатели. Возможны роль дебошира или агента (предатель), культиста или кровяного червя по вашим настройкам.", check_jobban = ROLE_GHOST_ROLE, poll_time = 20 SECONDS, role_name_text = "Пассажир грузового контракта")
		// Ban lookups can yield. Finish them before spawning and try the other volunteers
		// if the selected ghost disconnects or takes a different role meanwhile.
		var/volunteered = FALSE
		while(length(candidates))
			chosen = pick_n_take(candidates)
			if(QDELETED(chosen))
				continue
			chosen_mind = chosen.mind
			chosen_key = chosen.ckey
			if(!freight_volunteer_matches(chosen, chosen_key, chosen_mind) || !SSpolling.is_eligible(chosen, null, ROLE_GHOST_ROLE, null))
				continue
			if(QDELETED(src) || freight_reservations[offer_id] != reservation)
				return FALSE
			if(!freight_volunteer_matches(chosen, chosen_key, chosen_mind))
				continue
			var/list/terms = overmap_freight_service(offer["service"], offer["passenger_fare"])
			var/role_kind = overmap_freight_passenger_role(terms, rand(1, 100))
			var/list/roles = list()
			if(role_kind != "civilian")
				if(SSpolling.is_eligible(chosen, ROLE_TRAITOR, ROLE_TRAITOR, null))
					roles += ROLE_TRAITOR
				if(role_kind == "hostile")
					if(freight_volunteer_matches(chosen, chosen_key, chosen_mind) && SSpolling.is_eligible(chosen, ROLE_CULTIST, ROLE_CULTIST, null))
						roles += ROLE_CULTIST
					if(freight_volunteer_matches(chosen, chosen_key, chosen_mind) && SSpolling.is_eligible(chosen, ROLE_BLOOD_WORM, ROLE_BLOOD_WORM, null))
						roles += ROLE_BLOOD_WORM
			if(!freight_volunteer_matches(chosen, chosen_key, chosen_mind))
				continue
			if(length(roles))
				reservation["undercover"] = chosen_key
				reservation["hostile"] = role_kind == "hostile"
				reservation["rowdy"] = role_kind == "rowdy"
				reservation["special_role"] = pick(roles)
			volunteered = TRUE
			break
		if(QDELETED(src) || freight_reservations[offer_id] != reservation)
			return FALSE
		if(!volunteered)
			reservation["no_volunteers"] = TRUE
			if(user?.client)
				to_chat(user, span_warning("Нет доступных добровольцев. Предложение сохранено. Повторите запрос через минуту."))
			return FALSE
		// The original tile may have become occupied during the poll.
		var/obj/machinery/computer/trade_hub/terminal = manual_freight_terminal(TRUE)
		tile = terminal ? manual_freight_spawn_tile(kind, terminal, offer_id) : null
		if(!tile)
			if(user?.client)
				to_chat(user, span_warning("Посадка отменена. Проверьте стыковку и освободите безопасную клетку у терминала."))
			return FALSE
		reservation["tile"] = tile
	if(QDELETED(src) || !freight_reservation_valid(session, user, navigation, sector, offer, reservation))
		if(kind == FREIGHT_KIND_PASSENGER && user?.client)
			to_chat(user, span_warning("Посадка отменена. Проверьте права, стыковку и маршрут. Держите программу или консоль открытой до конца опроса."))
		return FALSE
	var/atom/movable/payload
	var/success = FALSE
	try
		if(kind == FREIGHT_KIND_PASSENGER)
			if(!freight_volunteer_matches(chosen, chosen_key, chosen_mind))
				return FALSE
			var/mob/living/carbon/human/passenger = new(tile)
			payload = passenger
			passenger.fully_replace_character_name(newname = passenger.generate_random_mob_name())
			passenger.equipOutfit(freight_passenger_outfit(source_name, offer))
			var/prop = offer["prop"]
			if(prop && passenger.back)
				new prop(passenger.back)
		else
			var/list/definition = overmap_freight_kind_data(kind)
			var/payload_type = definition?["payload_type"]
			if(!ispath(payload_type, /obj/structure/closet/crate/freight_contract) && !ispath(payload_type, /obj/structure/shipping_container/freight_contract))
				return FALSE
			payload = new payload_type(tile)
		if(!QDELETED(src) && !QDELETED(payload) && payload.loc == tile && freight_reservation_valid(session, user, navigation, sector, offer, reservation, payload))
			success = commit_freight_payload(sector, source_name, offer, tile, token, payload, chosen, chosen_key, chosen_mind)
	catch(var/exception/problem)
		discard_unowned_freight_payload(payload)
		throw problem
	if(!success)
		if(kind == FREIGHT_KIND_PASSENGER && chosen && user?.client)
			to_chat(user, span_warning("Передача пассажира не завершилась. Контракт не принят, предложение возвращено в список."))
		discard_unowned_freight_payload(payload)
		return FALSE
	if(user?.client)
		var/reward = offer["reward"]
		var/minutes = overmap_freight_contract_duration(kind, reservation["express"]) / (1 MINUTES)
		to_chat(user, span_notice("Контракт принят: [destination_name], [reward] кредитов. Срок: [minutes] мин."))
	return TRUE
