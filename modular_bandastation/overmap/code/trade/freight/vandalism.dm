/// Score only the passenger's own mess. Decals follow the shuttle and can be cleaned normally.
/datum/overmap_freight_contract/proc/record_passenger_mess(mob/living/user, list/marks, show_progress = FALSE)
	var/datum/antagonist/freight_agent/agent = passenger_agent?.resolve()
	if(QDELETED(user) || agent?.operation != "vandalism" || agent.owner != user.mind || agent.mission.completed || payload_ref?.resolve() != user || settling || !check_validity())
		return
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!ship || (!show_progress && !freight_payload_on_hull(user, ship.port)))
		return
	for(var/obj/effect/decal/cleanable/mark as anything in marks)
		if(freight_payload_on_hull(mark, ship.port))
			LAZYADD(agent.vandalism, WEAKREF(mark))
	var/list/dirty_tiles = list()
	for(var/datum/weakref/mark_ref as anything in agent.vandalism?.Copy())
		var/obj/effect/decal/cleanable/mark = mark_ref.resolve()
		if(!freight_payload_on_hull(mark, ship.port))
			agent.vandalism -= mark_ref
			continue
		dirty_tiles |= get_turf(mark)
	if(length(dirty_tiles) >= FREIGHT_MESS_GOAL)
		agent.mission.completed = TRUE
		agent.vandalism = null
		to_chat(user, span_boldnotice("Вот теперь палуба выглядит как надо! Поручение выполнено. Доберитесь до места назначения."))
	else if(show_progress)
		to_chat(user, span_notice("Испачкано клеток пола: [length(dirty_tiles)] из [FREIGHT_MESS_GOAL]."))

/// A party popper with a deliberately awful choice of confetti.
/obj/item/grenade/freight_litter
	name = "litter grenade"
	desc = "Хлопушка с обрывками упаковки, пластиком и конфетти. На корпусе написано «Уберите за собой»."
	color = "#afdf57"
	var/datum/weakref/primer_ref

/obj/item/grenade/freight_litter/arm_grenade(mob/user, delayoverride, msg = TRUE, volume = 60)
	primer_ref = WEAKREF(user)
	return ..()

/obj/item/grenade/freight_litter/detonate(mob/living/lanced_by)
	. = ..()
	if(!.)
		return
	update_mob()
	var/turf/center = get_turf(src)
	if(center)
		playsound(center, 'sound/items/bikehorn.ogg', 60, TRUE)
		var/list/floors = list()
		for(var/turf/open/floor/tile in view(2, center))
			if(!tile.density && !(locate(/obj/effect/decal/cleanable) in tile))
				floors += tile
		var/list/marks = list()
		while(length(floors) && length(marks) < 8)
			var/turf/tile = pick_n_take(floors)
			var/litter = pick(/obj/effect/decal/cleanable/wrapping, /obj/effect/decal/cleanable/plastic, /obj/effect/decal/cleanable/confetti, /obj/effect/decal/cleanable/food/pie_smudge)
			marks += new litter(tile)
		var/mob/living/user = primer_ref?.resolve()
		if(istype(user))
			var/datum/overmap_freight_contract/trip = user.freight_passenger_contract_ref?.resolve()
			trip?.record_passenger_mess(user, marks)
	qdel(src)

/// The ordinary spray handles movement and collisions. Score only floor actually hit by paint.
/obj/item/reagent_containers/spray/freight_paint
	name = "rainbow paint sprayer"
	desc = "Распылитель смываемой краски. После каждого пшика на полу остаются яркие отметины."
	color = "#f080dd"
	list_reagents = list(/datum/reagent/colorful_reagent = 150)

/obj/item/reagent_containers/spray/freight_paint/do_spray(atom/target, wait_step, obj/effect/decal/chempuff/reagent_puff, range, puff_reagent_left, mob/user)
	if(reagent_puff.reagents.has_reagent(/datum/reagent/colorful_reagent))
		RegisterSignal(reagent_puff.reagents, COMSIG_REAGENTS_EXPOSE_TURF, PROC_REF(paint_floor))
	return ..()

/obj/item/reagent_containers/spray/freight_paint/proc/paint_floor(datum/reagents/source, turf/tile)
	SIGNAL_HANDLER
	if(!isfloorturf(tile) || (locate(/obj/effect/decal/cleanable/crayon) in tile))
		return
	var/obj/effect/decal/chempuff/puff = source.my_atom
	var/obj/effect/decal/cleanable/crayon/paint = new(tile, pick(COLOR_CRAYON_RED, COLOR_CRAYON_ORANGE, COLOR_CRAYON_BLUE), "x", "graffiti", rand(0, 360))
	var/mob/living/user = puff.user
	if(istype(user))
		var/datum/overmap_freight_contract/trip = user.freight_passenger_contract_ref?.resolve()
		trip?.record_passenger_mess(user, list(paint))
