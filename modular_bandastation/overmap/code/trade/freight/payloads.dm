/// Generated passenger ghost roles must never become free ransom or export income.
/mob/living
	var/freight_contract_passenger = FALSE

/// Identity is permanent, including after the contract history has expired.
/proc/overmap_freight_export_cargo(atom/candidate)
	return istype(candidate, /obj/structure/closet/crate/freight_contract) || istype(candidate, /obj/structure/shipping_container/freight_contract)

/// Do not let a recursive or single-object export delete a passenger via their holder.
/proc/overmap_freight_protected_passenger_inside(atom/candidate)
	if(isliving(candidate))
		var/mob/living/passenger = candidate
		if(passenger.freight_contract_passenger)
			return TRUE
	if(!length(candidate?.contents))
		return FALSE
	for(var/mob/living/passenger as anything in candidate.get_all_contents_type(/mob/living))
		if(passenger.freight_contract_passenger)
			return TRUE
	return FALSE

/// A sealed crate is a transport object, not a supply order or a source of free goods.
/obj/structure/closet/crate/freight_contract
	name = "опломбированный транспортный ящик"
	desc = "Коммерческий груз. Вскрытие пломбы аннулирует договор перевозки."
	divable = FALSE
	allow_objects = FALSE
	// Contract cargo is not salvage; cutting an opened crate must not create free iron.
	material_drop = null
	material_drop_amount = 0
	var/seal_broken = FALSE
	var/datum/weakref/freight_contract_ref

/obj/structure/closet/crate/freight_contract/after_open(mob/living/user, force)
	. = ..()
	seal_broken = TRUE
	desc = "Транспортный ящик с нарушенной пломбой."
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract?.fail("Груз вскрыт") && user)
		balloon_alert(user, "контракт провален")
		to_chat(user, span_warning("Пломба вскрыта. Контракт аннулирован, репутация отправителя снижена."))

/obj/structure/shipping_container/freight_contract
	name = "опломбированный транспортный контейнер"
	desc = "Крупная партия коммерческого груза. Занимает три клетки; перевозится вместе с корпусом корабля."
	icon_state = "blue"
	bound_width = 96
	bound_height = 32
	anchored = TRUE
	var/datum/weakref/freight_contract_ref

/datum/outfit/freight_passenger
	name = "Civilian freight passenger"
	uniform = /obj/item/clothing/under/color/grey
	shoes = /obj/item/clothing/shoes/sneakers/black

/proc/freight_payload_on_hull(atom/movable/payload, obj/docking_port/mobile/overmap_ship/hull)
	if(QDELETED(payload) || QDELETED(hull))
		return FALSE
	var/turf/location = get_turf(payload)
	if(!location || !hull.contains_deck(location.z) || !hull.shuttle_areas[get_area(location)])
		return FALSE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		if(!length(container.locs))
			return FALSE
		for(var/turf/part in container.locs)
			if(!hull.contains_deck(part.z) || !hull.shuttle_areas[get_area(part)])
				return FALSE
	return TRUE

/proc/freight_payload_at(atom/movable/payload, turf/tile)
	if(!payload || !tile || !isturf(payload.loc))
		return FALSE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		return tile in payload.locs
	return payload.loc == tile
