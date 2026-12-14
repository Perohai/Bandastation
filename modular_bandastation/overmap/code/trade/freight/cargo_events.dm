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

/// The stowaway is a free civilian role. Never replace a player with an unattended human.
/datum/overmap_freight_contract/proc/invite_stowaway()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!payload || incident != "stowaway")
		return
	payload.Shake(duration = 1 SECONDS)
	playsound(payload, 'sound/effects/glass/glassknock.ogg', 65, TRUE)
	var/list/mob/dead/observer/candidates = SSpolling.poll_ghost_candidates(
		question = "После попойки вы очнулись в ящике на пути в [destination_name]. Сыграть пьяного безбилетника? Мирная роль.",
		check_jobban = ROLE_GHOST_ROLE,
		poll_time = FREIGHT_STOWAWAY_POLL_TIME,
		role_name_text = "Пьяный безбилетник",
	)
	var/mob/dead/observer/ghost
	var/chosen_key
	var/datum/mind/chosen_mind
	while(length(candidates) && world.time < incident_deadline)
		var/mob/dead/observer/candidate = pick_n_take(candidates)
		if(!freight_observer_available(candidate) || !candidate.client)
			continue
		chosen_key = candidate.ckey
		chosen_mind = candidate.mind
		if(SSpolling.is_eligible(candidate, null, ROLE_GHOST_ROLE, null) && freight_volunteer_matches(candidate, chosen_key, chosen_mind))
			ghost = candidate
			break
	if(QDELETED(src) || incident != "stowaway" || !incident_deadline || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || QDELETED(ship.port) || payload_ref?.resolve() != payload)
		return
	if(world.time >= incident_deadline)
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
	set_freight_incident_visual(payload, FALSE)
	update_freight_manifest_incident_notice("Инцидент завершён.")
	incident = null
	incident_deadline = null
	incident_report = "Стук утих. Внутри перекатываются пустые бутылки."
	if(!ghost)
		return
	var/mob/living/carbon/human/drunk = new(exit_tile)
	drunk.fully_replace_character_name(newname = drunk.generate_random_mob_name())
	drunk.equipOutfit(/datum/outfit/freight_passenger)
	drunk.set_drunk_effect(45)
	if(!freight_volunteer_matches(ghost, chosen_key, chosen_mind))
		discard_unowned_freight_payload(drunk)
		return
	drunk.PossessByPlayer(chosen_key)
	if(!drunk.key)
		discard_unowned_freight_payload(drunk)
		return
	// This is not the contract payload; the contract still owns its export-protection lifecycle.
	register_freight_protected_passenger(drunk)
	incident_report = "Из потайного отсека вывалился пьяный безбилетник. Основная пломба цела."
	drunk.visible_message(span_warning(incident_report))
	var/memory = pick("Вы поспорили, что сможете бесплатно добраться до [destination_name].", "Последнее, что вы помните — прятки с грузчиками.", "Вы искали туалет в баре и перепутали двери.")
	to_chat(drunk, span_notice("[memory] Вы мирный безбилетник. Объяснитесь с экипажем и договоритесь о высадке."))
