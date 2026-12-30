/// Freight passengers cannot be exported while their contract is active or while they remain aboard the originating ship.
/mob/living
	var/freight_contract_passenger = FALSE
	var/datum/weakref/freight_passenger_ship_ref
	var/datum/weakref/freight_passenger_contract_ref
	/// Movement sources watched after the owning contract stops tracking the passenger.
	var/list/freight_passenger_holder_refs

/// Remove this mob's movement subscriptions from its current holders and originating hull.
/mob/living/proc/stop_freight_passenger_movement_tracking()
	if(!length(freight_passenger_holder_refs))
		return
	for(var/datum/weakref/holder_ref as anything in freight_passenger_holder_refs)
		var/atom/movable/holder = holder_ref?.resolve()
		if(holder)
			UnregisterSignal(holder, list(COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	freight_passenger_holder_refs = null

/// Compare only the identities of subscribed holders, not their current physical state.
/proc/freight_holder_chain_unchanged(list/old_holders, list/new_holders)
	if(length(old_holders) != length(new_holders))
		return FALSE
	for(var/index in 1 to length(new_holders))
		if(old_holders[index] != new_holders[index])
			return FALSE
	return TRUE

/// Watch the passenger, every movable container holding it, and its originating hull.
/mob/living/proc/refresh_freight_passenger_movement_tracking()
	if(!freight_contract_passenger)
		stop_freight_passenger_movement_tracking()
		return
	var/list/new_holders = list(WEAKREF(src))
	var/atom/current_location = loc
	while(ismovable(current_location))
		var/atom/movable/holder = current_location
		new_holders |= WEAKREF(holder)
		current_location = holder.loc
	var/obj/docking_port/mobile/overmap_ship/hull = freight_passenger_ship_ref?.resolve()
	if(!QDELETED(hull))
		new_holders |= WEAKREF(hull)
	if(freight_holder_chain_unchanged(freight_passenger_holder_refs, new_holders))
		return
	stop_freight_passenger_movement_tracking()
	freight_passenger_holder_refs = new_holders
	RegisterSignal(src, COMSIG_QDELETING, PROC_REF(freight_passenger_deleted))
	for(var/datum/weakref/holder_ref as anything in new_holders)
		var/atom/movable/holder = holder_ref?.resolve()
		if(holder)
			RegisterSignal(holder, COMSIG_MOVABLE_MOVED, PROC_REF(freight_passenger_moved))
	if(!QDELETED(hull))
		RegisterSignal(hull, COMSIG_QDELETING, PROC_REF(freight_passenger_hull_deleted))

/// Apply the contract-active OR still-on-origin-hull rule without periodic polling.
/mob/living/proc/update_freight_passenger_protection()
	if(!freight_contract_passenger)
		stop_freight_passenger_movement_tracking()
		freight_passenger_ship_ref = null
		freight_passenger_contract_ref = null
		return
	var/obj/docking_port/mobile/overmap_ship/hull = freight_passenger_ship_ref?.resolve()
	var/datum/overmap_freight_contract/owner = freight_passenger_contract_ref?.resolve()
	var/contract_active = !QDELETED(owner) && owner.status == FREIGHT_CONTRACT_ACTIVE
	var/still_aboard = !QDELETED(hull) && freight_payload_on_hull(src, hull)
	if(contract_active)
		stop_freight_passenger_movement_tracking()
		return
	if(still_aboard)
		if(!length(freight_passenger_holder_refs))
			refresh_freight_passenger_movement_tracking()
		return
	freight_contract_passenger = FALSE
	freight_passenger_ship_ref = null
	freight_passenger_contract_ref = null
	stop_freight_passenger_movement_tracking()

/// Once the contract ends, movement of the passenger or any enclosing container releases protection after leaving the origin hull.
/mob/living/proc/freight_passenger_moved(atom/movable/source)
	SIGNAL_HANDLER
	if(!freight_contract_passenger)
		stop_freight_passenger_movement_tracking()
		return
	var/obj/docking_port/mobile/overmap_ship/hull = freight_passenger_ship_ref?.resolve()
	var/datum/overmap_freight_contract/owner = freight_passenger_contract_ref?.resolve()
	if(!QDELETED(owner) && owner.status == FREIGHT_CONTRACT_ACTIVE)
		stop_freight_passenger_movement_tracking()
		return
	if(QDELETED(hull) || !freight_payload_on_hull(src, hull))
		update_freight_passenger_protection()
		return
	var/atom/movable/current_parent = ismovable(loc) ? loc : null
	var/atom/movable/tracked_parent
	if(length(freight_passenger_holder_refs) > 1)
		var/datum/weakref/tracked_parent_ref = freight_passenger_holder_refs[2]
		tracked_parent = tracked_parent_ref?.resolve()
		if(tracked_parent == hull && !current_parent)
			tracked_parent = null
	if(source != src || current_parent != tracked_parent)
		refresh_freight_passenger_movement_tracking()

/// A deleted origin hull cannot leave a permanent export-protection flag behind.
/mob/living/proc/freight_passenger_hull_deleted(obj/docking_port/mobile/overmap_ship/source)
	SIGNAL_HANDLER
	freight_contract_passenger = FALSE
	freight_passenger_ship_ref = null
	freight_passenger_contract_ref = null
	stop_freight_passenger_movement_tracking()

/// Clean up subscriptions on enclosing containers if the passenger is deleted.
/mob/living/proc/freight_passenger_deleted(mob/living/source)
	SIGNAL_HANDLER
	stop_freight_passenger_movement_tracking()

/// Identity is permanent, including after the contract history has expired.
/proc/overmap_freight_export_cargo(atom/candidate)
	return istype(candidate, /obj/structure/closet/crate/freight_contract) || istype(candidate, /obj/structure/shipping_container/freight_contract)

/// Check only this atom, including immediately before deletion by cargo export.
/proc/overmap_freight_protected_passenger(atom/candidate)
	var/mob/living/passenger = candidate
	return istype(passenger) && passenger.freight_contract_passenger

/// Protected export atoms include contract cargo and its attached freight manifest.
/proc/overmap_freight_protected_export(atom/candidate)
	if(overmap_freight_protected_passenger(candidate) || overmap_freight_export_cargo(candidate))
		return TRUE
	return istype(candidate, /obj/item/paper/fluff/jobs/cargo/manifest/freight) && overmap_freight_export_cargo(candidate.loc)

/// Check a root and its contents for protected passengers. A caller may pass its already-built contents list.
/proc/overmap_freight_protected_passenger_inside(atom/candidate, list/precomputed_contents)
	if(QDELETED(candidate))
		return FALSE
	if(overmap_freight_protected_passenger(candidate))
		return TRUE
	if(islist(precomputed_contents))
		for(var/atom/movable/contained as anything in precomputed_contents)
			if(overmap_freight_protected_passenger(contained))
				return TRUE
		return FALSE
	if(!length(candidate.contents))
		return FALSE
	for(var/mob/living/passenger as anything in candidate.get_all_contents_type(/mob/living))
		if(passenger.freight_contract_passenger)
			return TRUE
	return FALSE

/// Check a root and its contents for any protected freight export atom.
/proc/overmap_freight_protected_export_inside(atom/candidate, list/precomputed_contents)
	if(QDELETED(candidate))
		return FALSE
	if(overmap_freight_protected_export(candidate))
		return TRUE
	if(islist(precomputed_contents))
		for(var/atom/movable/contained as anything in precomputed_contents)
			if(overmap_freight_protected_export(contained))
				return TRUE
		return FALSE
	if(!length(candidate.contents))
		return FALSE
	for(var/atom/movable/contained as anything in candidate.get_all_contents())
		if(overmap_freight_protected_export(contained))
			return TRUE
	return FALSE

/// A sealed crate is a transport object, not a supply order or a source of free goods.
/obj/structure/closet/crate/freight_contract
	name = "опломбированный транспортный ящик"
	desc = "Коммерческий груз под замком отправителя. Вскрытие пломбы аннулирует договор перевозки."
	icon = 'modular_bandastation/overmap/icons/freight_crates.dmi'
	icon_state = "nt"
	base_icon_state = "nt"
	secure = TRUE
	locked = TRUE
	paint_jobs = FALSE
	can_install_electronics = FALSE
	max_integrity = 300
	armor_type = /datum/armor/crate_secure
	divable = FALSE
	allow_objects = FALSE
	// A broken shipment yields its cargo once, never replacement lock electronics or iron.
	material_drop = null
	material_drop_amount = 0
	var/seal_broken = FALSE
	/// Hidden in the physical crate, including after a boarding transfer.
	var/sender_trap
	var/datum/weakref/freight_contract_ref
	/// Immutable salvage claim kept on this physical crate only, not on the expired contract.
	var/list/freight_late_delivery

/obj/structure/closet/crate/freight_contract/proc/freight_late_intact()
	return !QDELETED(src) && isturf(loc) && !seal_broken && !opened && !broken && locked && get_integrity() > 0 && !overmap_freight_payload_has_unexpected_contents(src)

/obj/structure/closet/crate/freight_contract/proc/clear_freight_late_delivery()
	if(!freight_late_delivery)
		return
	var/datum/weakref/owner_ref = freight_late_delivery["ship"]
	var/datum/overmap/ship/owner = owner_ref?.resolve()
	if(owner)
		owner.freight_late_crates -= WEAKREF(src)
	freight_late_delivery = null

/obj/structure/closet/crate/freight_contract/Destroy()
	clear_freight_late_delivery()
	return ..()

/obj/structure/closet/crate/freight_contract/Initialize(mapload)
	obj_flags |= NO_DEBRIS_AFTER_DECONSTRUCTION
	return ..()

/// The sender seals the lock before departure. Local crew IDs cannot authorize opening.
/obj/structure/closet/crate/freight_contract/can_unlock(mob/living/user, obj/item/card/id/player_id, obj/item/card/id/registered_id)
	return FALSE

/proc/overmap_freight_brand(sender)
	var/list/definition = overmap_freight_sender(sender)
	return definition?["brand"]

/obj/structure/closet/crate/freight_contract/proc/mark_sender(sender)
	if(contraband_marked)
		return
	var/brand = overmap_freight_brand(sender)
	if(!brand)
		return
	base_icon_state = brand
	desc = "[initial(desc)] Отправитель — [sender]."
	update_appearance()

/proc/freight_trap_chance(standing, crew_count)
	var/cap = crew_count < FREIGHT_FULL_CREW_MIN ? 30 / FREIGHT_SMALL_CREW_DIVISOR : 30
	return cap * clamp(1 - standing / FREIGHT_REPUTATION_NEUTRAL_MIN, 0, 1)

/// Roll once on committed issuance. At 40 standing the sender trusts the ship again.
/obj/structure/closet/crate/freight_contract/proc/pack_sender_trap(standing, crew_count)
	if(prob(freight_trap_chance(standing, crew_count)))
		sender_trap = pick("smoke", "leak")

/// The caller must have claimed the active contract's failure before releasing anything.
/obj/structure/closet/crate/freight_contract/proc/release_sender_trap(datum/overmap_freight_contract/contract)
	var/datum/overmap/ship/ship = contract.ship_ref?.resolve()
	var/turf/open/tile = get_turf(src)
	if(!istype(tile))
		return
	visible_message(span_warning("Из ящика вылетает резаная бумага! Отправитель подложил ловушку вместо товара."))
	tile.spawn_unique_cleanable(/obj/effect/decal/cleanable/confetti)
	// A crate opened at a public terminal must not disrupt the outpost.
	if(!freight_payload_on_hull(src, ship?.port))
		return
	switch(sender_trap)
		if("smoke")
			do_smoke(1, src, tile)
		if("leak")
			tile.MakeSlippery(TURF_WET_WATER, min_wet_time = 30 SECONDS, wet_time_to_add = 5 SECONDS)
			playsound(src, 'sound/effects/bubbles/bubbles.ogg', 45, TRUE)

/// Only physical damage releases concealed goods. Deletion and delivery never generate loot.
/obj/structure/closet/crate/freight_contract/bust_open()
	clear_freight_late_delivery()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	var/turf/drop_tile = get_turf(src)
	var/sender
	var/hidden_item
	if(contraband_type && drop_tile && !seal_broken && !broken && !opened && !contract?.settling)
		hidden_item = contraband_type
		contraband_type = null
	if(drop_tile && !seal_broken && !broken && !opened && contract && !contract.accepting && !contract.settling)
		if(contract.status == FREIGHT_CONTRACT_ACTIVE && contract.payload_ref?.resolve() == src && world.time < contract.deadline)
			seal_broken = TRUE
			if(contract.fail("Корпус транспортного ящика взломан"))
				if(sender_trap)
					release_sender_trap(contract)
				else
					sender = contract.source_name
	. = ..()
	if(hidden_item)
		var/obj/item/loot = new hidden_item(drop_tile)
		ADD_TRAIT(loot, TRAIT_CONTRABAND, INNATE_TRAIT)
		return
	if(!sender)
		return
	var/list/definition = overmap_freight_sender(sender)
	var/list/options = definition?["merchandise"]
	if(length(options))
		var/item_type = pick(options)
		new item_type(drop_tile)

/obj/structure/closet/crate/freight_contract/after_open(mob/living/user, force)
	. = ..()
	clear_freight_late_delivery()
	seal_broken = TRUE
	desc = "Транспортный ящик с нарушенной пломбой."
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(!contract?.fail("Груз вскрыт"))
		return
	if(sender_trap)
		release_sender_trap(contract)
	if(user)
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
	var/datum/weakref/freight_manifest_ref

/// Use the native 96x64 liveries where the manufacturer already has a shipping container.
/obj/structure/shipping_container/freight_contract/proc/mark_sender(sender)
	var/brand = overmap_freight_brand(sender)
	if(!brand)
		return
	icon = initial(icon)
	switch(brand)
		if("nt")
			icon_state = "nanotrasen"
		if("donk")
			icon_state = "donk_co"
		if("interdyne")
			icon_state = "interdyne_reefer"
		else
			icon = 'modular_bandastation/overmap/icons/freight_containers.dmi'
			icon_state = brand
	desc = "[initial(desc)] Отправитель — [sender]."
	update_appearance()

/obj/structure/shipping_container/freight_contract/Destroy()
	freight_manifest_ref = null
	return ..()

/obj/structure/shipping_container/freight_contract/update_overlays(list/new_overlays)
	. = ..()
	if(freight_manifest_ref?.resolve())
		. += mutable_appearance('icons/obj/storage/crates.dmi', "manifest")

/obj/structure/shipping_container/freight_contract/attack_hand(mob/user, list/modifiers)
	if(tear_freight_manifest(user))
		return TRUE
	return ..()

/obj/structure/shipping_container/freight_contract/proc/tear_freight_manifest(mob/user)
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = freight_manifest_ref?.resolve()
	if(QDELETED(manifest))
		freight_manifest_ref = null
		return FALSE
	if(user)
		to_chat(user, span_notice("You tear the manifest off of [src]."))
	playsound(src, 'sound/items/poster/poster_ripped.ogg', 75, TRUE)
	manifest.forceMove(drop_location(src))
	if(ishuman(user))
		user.put_in_hands(manifest)
	freight_manifest_ref = null
	update_appearance()
	return TRUE

/// A freight invoice is the only allowed item inside a sealed shipment.
/proc/overmap_freight_payload_has_unexpected_contents(atom/movable/payload)
	if(QDELETED(payload))
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/allowed_manifest
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		allowed_manifest = crate.manifest?.resolve()
	else if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		allowed_manifest = container.freight_manifest_ref?.resolve()
	for(var/atom/movable/content as anything in payload.contents)
		if(content == allowed_manifest)
			continue
		return TRUE
	return FALSE

/datum/overmap_freight_contract
	/// Round-unique identity of the issued waybill; never reset when the paper is lost.
	var/freight_original_operation
	var/freight_waybill_number
	var/freight_seal_code
	var/datum/weakref/freight_original_manifest_ref
	var/datum/weakref/freight_latest_manifest_ref
	var/datum/weakref/freight_forged_manifest_ref
	var/datum/weakref/freight_invoice_agent_ref
	var/datum/weakref/freight_tag_ref
	var/freight_invoice_sabotaged = FALSE
	var/freight_invoice_detected = FALSE
	/// A reported readable discrepancy outside the scripted sabotage path.
	var/datum/weakref/freight_reported_discrepancy_ref
	var/freight_invoice_corrected = FALSE
	/// Immutable official values captured at issuance, independent of paper and later fare changes.
	var/list/freight_expected_fields
	var/freight_invoice_penalty_applied = FALSE
	var/freight_forged_destination
	var/freight_forged_seal
	var/freight_paperwork_task
	var/freight_paperwork_busy = FALSE
	var/freight_paperwork_done = FALSE
	var/freight_paperwork_result = 0

/// Resolve the paper currently attached to the cargo, not a loose paper in its contents.
/datum/overmap_freight_contract/proc/attached_freight_manifest()
	var/atom/movable/payload = payload_ref?.resolve()
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		manifest = crate.manifest?.resolve()
	else if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		manifest = container.freight_manifest_ref?.resolve()
	if(!QDELETED(manifest) && manifest.loc == payload)
		return manifest
	return null

/// Compare the issued official fields and the actual printed block, never paper identity.
/datum/overmap_freight_contract/proc/freight_manifest_matches(obj/item/paper/fluff/jobs/cargo/manifest/freight/document)
	if(!istype(document) || !document.freight_header_valid() || !length(freight_expected_fields))
		return FALSE
	for(var/field in freight_expected_fields)
		if(document.freight_fields[field] != freight_expected_fields[field])
			return FALSE
	return TRUE

/datum/overmap_freight_contract/proc/freight_manifest_status()
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest = attached_freight_manifest()
	if(QDELETED(manifest))
		return "missing"
	if(!istype(manifest) || !manifest.freight_header_valid())
		return "damaged"
	if(freight_manifest_matches(manifest))
		if(manifest.freight_reissued)
			return "duplicate"
		return freight_invoice_corrected ? "corrected" : "original"
	return freight_invoice_detected || freight_reported_discrepancy_ref?.resolve() == manifest ? "detected" : "substituted"

/obj/structure/closet/crate/freight_contract/examine(mob/user)
	. = ..()
	if(contraband_marked)
		. += span_warning("Красная лента опечатывает обнаруженный в ящике тайник.")
	if(freight_late_delivery)
		var/datum/weakref/owner_ref = freight_late_delivery["ship"]
		if(owner_ref?.resolve() && freight_late_intact())
			. += span_warning("Просрочен. Поздняя сдача на узле [freight_late_delivery["destination"]]: [freight_late_delivery["amount"]] кр. (20% тарифа). Штраф репутации уже применён: [freight_late_delivery["reputation"]].")
		else
			. += span_warning("Просрочен. Поздняя сдача недоступна.")
		return
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract)
		. += contract.freight_examine_notes()

/obj/structure/shipping_container/freight_contract/examine(mob/user)
	. = ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract)
		. += contract.freight_examine_notes()

/datum/overmap_freight_contract/proc/freight_examine_notes()
	var/list/notes = list()
	if(seized)
		notes += span_notice("Перенаправленная партия. Выкуп на любом торговом узле за [reward] кр.")
	else if(status == FREIGHT_CONTRACT_ACTIVE && freight_tag_ref?.resolve())
		notes += span_warning("Под краем накладной видна тонкая серебристая полоска без заводского клейма. Её можно снять через меню груза.")
	if(incident_deadline)
		notes += span_warning(incident_description())
		if(incident == "sorting")
			var/first_number = label_code - sorting_lamp + 1
			var/lamp = sorting_lamp == 1 ? "левая" : (sorting_lamp == 2 ? "средняя" : "правая")
			notes += span_notice("Секции слева направо: [first_number], [first_number + 1], [first_number + 2]. Мигает [lamp] лампа.")
		if(incident == "label")
			notes += span_notice("На уцелевшем краю этикетки виден номер [label_code].")
	if(!seized && freight_waybill_number)
		notes += span_notice("Контрольный код пломбы: [freight_seal_code]. Накладную можно снять, прочитать и прикрепить обратно.")
		if(!attached_freight_manifest())
			notes += span_warning("Транспортная накладная отсутствует.")
	return notes

/// Corporate handling instructions depend on both the shipper and the cargo class.
/datum/overmap_freight_contract/proc/freight_manifest_instructions()
	var/list/definition = overmap_freight_sender(source_name)
	var/list/instructions = definition?["instructions"]
	return instructions?.Copy() || list("Коммерческое снабжение", "Сохранять целостность отправления.")

/// Freight invoices retain native crate attachment and paper stamping, but are not Cargo orders.
/obj/item/paper/fluff/jobs/cargo/manifest/freight
	// Native manifest export predicates must never match these papers, even after stamping.
	can_become_message_in_bottle = FALSE
	default_raw_text = null
	var/list/freight_fields
	/// Reissued papers cannot prove that the missing original was not substituted.
	var/freight_reissued = FALSE
	/// Prevent repeated incident notes when the same paper is detached and reattached.
	var/freight_incident_notice_added = FALSE

/obj/item/paper/fluff/jobs/cargo/manifest/freight/proc/freight_header()
	var/header = "<h2>Межкорпоративная транспортная накладная</h2><hr/>"
	for(var/field in freight_fields)
		header += "<b>[html_encode(field)]:</b> [html_encode("[freight_fields[field]]")]<br/>"
	return header

/// Only the first printed block is official. Pens and stamps may append notes, not edit it.
/obj/item/paper/fluff/jobs/cargo/manifest/freight/proc/freight_header_valid()
	if(!length(freight_fields) || !length(raw_text_inputs))
		return FALSE
	var/datum/paper_input/header = raw_text_inputs[1]
	return !QDELETED(header) && header.raw_text == freight_header() && !length(header.children)

/obj/item/paper/fluff/jobs/cargo/manifest/freight/is_approved()
	return FALSE

/obj/item/paper/fluff/jobs/cargo/manifest/freight/is_denied()
	return FALSE

/// Snapshot official values when the shipment is first issued.
/datum/overmap_freight_contract/proc/freight_issue_fields(waybill_number, seal_code)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/list/instructions = freight_manifest_instructions()
	return list(
		"Номер отправления" = waybill_number,
		"Номер контракта" = "[operation_id]",
		"Контрольный код пломбы" = seal_code,
		"Отправитель" = source_name,
		"Получатель" = destination_name,
		"Пункт отправления" = "торговый узел [source_name]",
		"Пункт назначения" = "торговый узел [destination_name]",
		"Груз" = shipment_name,
		"Тип" = kind == FREIGHT_KIND_HEAVY ? "Крупногабаритный контейнер" : "Опломбированный ящик",
		"Категория" = instructions[1],
		"Перевозчик" = ship?.port?.name || "неизвестное судно",
		"Тариф" = "[reward] кредитов",
		"Режим" = express ? "Срочная перевозка" : "Стандартная перевозка",
		"Срок доставки" = "[overmap_freight_contract_duration(kind, express) / (1 MINUTES)] мин.",
	)

/// Render official fields from one structured source. Only the sabotage mechanic changes them.
/datum/overmap_freight_contract/proc/build_freight_manifest(waybill_number, seal_code, declared_destination)
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest = new(null, waybill_number, 0, FALSE)
	manifest.name = "транспортная накладная — [waybill_number]"
	manifest.freight_fields = freight_expected_fields ? freight_expected_fields.Copy() : freight_issue_fields(waybill_number, seal_code)
	manifest.freight_fields["Контрольный код пломбы"] = seal_code
	manifest.freight_fields["Получатель"] = declared_destination
	manifest.freight_fields["Пункт назначения"] = "торговый узел [declared_destination]"
	manifest.add_raw_text(manifest.freight_header(), advanced_html = TRUE)
	var/list/instructions = freight_manifest_instructions()
	var/manifest_text = "<b>Оформлено:</b> [server_timestamp(ic_time = TRUE)] ([round_timestamp()])<br/>"
	manifest_text += "<hr/><i>Настоящий документ подтверждает приём отправления перевозчиком и ответственность за сохранность груза. Пломба должна оставаться неповреждённой.</i>"
	manifest_text += "<hr/><b>Особые условия:</b> [instructions[2]]<br/>"
	manifest_text += kind == FREIGHT_KIND_HEAVY ? "<b>Обращение:</b> крупногабаритный груз, не нарушать крепления.<br/>" : "<b>Обращение:</b> опломбированная тара, не вскрывать.<br/>"
	manifest_text += express ? "<b>Пометка логиста:</b> приоритетное отправление; не задерживать приёмку.<br/>" : "<b>Пометка логиста:</b> стандартная очередь приёмки.<br/>"
	manifest_text += "<b>Отметка о принятии:</b> оформлено при выдаче перевозчику.<br/>"
	manifest_text += "<b>Отметка о доставке:</b> ____________________<br/><i>Рукописные пометки не меняют официальные реквизиты выше.</i>"
	manifest.add_raw_text(manifest_text, advanced_html = TRUE)
	manifest.update_appearance()
	return manifest

/datum/overmap_freight_contract/proc/attach_freight_manifest(obj/item/paper/fluff/jobs/cargo/manifest/manifest)
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(manifest) || QDELETED(payload) || attached_freight_manifest())
		return FALSE
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		manifest.forceMove(crate)
		crate.manifest = WEAKREF(manifest)
		freight_latest_manifest_ref = WEAKREF(manifest)
		if(incident_deadline)
			update_freight_manifest_incident_notice()
		crate.update_appearance()
		return TRUE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		manifest.forceMove(container)
		container.freight_manifest_ref = WEAKREF(manifest)
		freight_latest_manifest_ref = WEAKREF(manifest)
		if(incident_deadline)
			update_freight_manifest_incident_notice()
		container.update_appearance()
		return TRUE
	return FALSE

/// Issue exactly one genuine document per shipment.
/// Reattach the same valid paper if it was detached but not destroyed before settlement.
/datum/overmap_freight_contract/proc/reattach_latest_freight_manifest()
	if(attached_freight_manifest())
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = freight_latest_manifest_ref?.resolve()
	if(QDELETED(document) || !isturf(document.loc) || document.loc != get_turf(payload_ref?.resolve()) || !freight_manifest_matches(document))
		return FALSE
	return attach_freight_manifest(document)

/datum/overmap_freight_contract/proc/create_freight_manifest()
	if(kind == FREIGHT_KIND_PASSENGER || !shipment_name || freight_waybill_number)
		return FALSE
	var/static/waybill_serial = 0
	waybill_serial++
	var/waybill_number = "TN-[waybill_serial]"
	var/seal_code = "[rand(1000, 9999)]-[waybill_serial]"
	freight_expected_fields = freight_issue_fields(waybill_number, seal_code)
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = build_freight_manifest(waybill_number, seal_code, destination_name)
	if(!attach_freight_manifest(manifest))
		qdel(manifest)
		return FALSE
	freight_waybill_number = waybill_number
	freight_seal_code = seal_code
	freight_original_manifest_ref = WEAKREF(manifest)
	if(freight_paperwork_task)
		var/datum/overmap/ship/ship = ship_ref?.resolve()
		ship?.notify_freight_crew("Отправление [freight_waybill_number]: назначено дополнительное оформление — [freight_paperwork_label()]. Alt+ЛКМ по грузу. Доплата 5% за сверку, удержание 5% за ошибку. По желанию.", dispatch = TRUE)
	return TRUE

/datum/overmap_freight_contract/proc/can_forge_freight_manifest()
	return kind != FREIGHT_KIND_PASSENGER && !seized && !accepting && !settling && status == FREIGHT_CONTRACT_ACTIVE && freight_waybill_number && !freight_invoice_sabotaged && freight_manifest_matches(attached_freight_manifest())

/datum/overmap_freight_contract/proc/forge_freight_manifest(mob/living/user, datum/antagonist/freight_agent/agent)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(user) || QDELETED(agent) || !ship || QDELETED(payload) || agent.owner != user.mind || agent.operation != "invoice" || agent.invoice_target_ref || !can_forge_freight_manifest() || !user.Adjacent(payload) || !user.can_perform_action(payload) || !freight_payload_on_hull(payload, ship.port) || !freight_payload_on_hull(user, ship.port) || !ship.navigation?.manual_helm_available())
		return FALSE
	var/datum/overmap_freight_contract/trip
	for(var/datum/overmap_freight_contract/candidate as anything in ship.freight_contracts)
		if(candidate.kind == FREIGHT_KIND_PASSENGER && candidate.status == FREIGHT_CONTRACT_ACTIVE && candidate.payload_ref?.resolve() == user && candidate.passenger_agent?.resolve() == agent)
			trip = candidate
			break
	if(!trip || !trip.check_validity())
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/original = attached_freight_manifest()
	var/declared_destination = destination_name
	var/declared_seal = freight_seal_code
	if(prob(50))
		var/list/other_destinations = assoc_to_keys(overmap_freight_catalog())
		other_destinations -= list(destination_name, source_name)
		declared_destination = pick(other_destinations)
	else
		declared_seal = "[freight_seal_code]-1"
	var/obj/item/paper/fluff/jobs/cargo/manifest/forgery = build_freight_manifest(freight_waybill_number, declared_seal, declared_destination)
	original.forceMove(get_turf(payload))
	if(!attach_freight_manifest(forgery))
		qdel(forgery)
		attach_freight_manifest(original)
		return FALSE
	freight_invoice_sabotaged = TRUE
	freight_invoice_agent_ref = WEAKREF(agent)
	freight_forged_manifest_ref = WEAKREF(forgery)
	freight_forged_destination = declared_destination
	freight_forged_seal = declared_seal
	agent.invoice_target_ref = WEAKREF(src)
	user.put_in_hands(original)
	return TRUE

/datum/overmap_freight_contract/proc/mark_freight_forgery_detected()
	if(!freight_invoice_sabotaged || freight_invoice_detected || freight_invoice_penalty_applied)
		return FALSE
	freight_invoice_detected = TRUE
	var/datum/antagonist/freight_agent/agent = freight_invoice_agent_ref?.resolve()
	if(agent?.mission)
		agent.mission.completed = FALSE
	return TRUE

/datum/overmap_freight_contract/proc/freight_invoice_penalty_due(manifest_status)
	if(freight_invoice_penalty_applied)
		return FALSE
	// Destroying or reissuing the evidence cannot clear an already recorded sabotage.
	if(freight_invoice_sabotaged)
		return !freight_invoice_detected && !freight_invoice_corrected
	// A readable but unreported mismatch is a real documentary discrepancy,
	// not proof that a scripted agent succeeded. Missing/damaged papers are not forgery.
	if(isnull(manifest_status))
		manifest_status = freight_manifest_status()
	return manifest_status == "substituted"

/datum/overmap_freight_contract/proc/confirm_freight_forgery()
	freight_invoice_penalty_applied = TRUE
	var/datum/antagonist/freight_agent/agent = freight_invoice_agent_ref?.resolve()
	if(freight_invoice_sabotaged && agent?.mission)
		agent.mission.completed = TRUE

/// Reattach a removed paper without opening the sealed cargo.
/datum/overmap_freight_contract/proc/reattach_freight_manifest(mob/living/user, obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest)
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(user) || QDELETED(payload) || QDELETED(manifest) || status != FREIGHT_CONTRACT_ACTIVE || settling || !user.Adjacent(payload) || !user.can_perform_action(payload) || attached_freight_manifest())
		return FALSE
	if(!istype(manifest) || !manifest.freight_header_valid() || manifest.freight_fields["Номер отправления"] != freight_waybill_number || manifest.freight_fields["Номер контракта"] != (freight_original_operation ? freight_original_operation : operation_id))
		to_chat(user, span_warning("Накладная не относится к данному отправлению или её официальная часть повреждена."))
		return FALSE
	if(!user.transferItemToLoc(manifest, payload))
		return FALSE
	// The native tear action clears the attachment reference before reattachment.
	if(!attach_freight_manifest(manifest))
		manifest.forceMove(get_turf(payload))
		return FALSE
	if(freight_invoice_sabotaged && freight_manifest_matches(manifest) && !manifest.freight_reissued)
		freight_invoice_corrected = TRUE
		mark_freight_forgery_detected()
	to_chat(user, span_notice("Накладная закреплена на грузе."))
	return TRUE

/obj/structure/closet/crate/freight_contract/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/paper/fluff/jobs/cargo/manifest/freight))
		return ..()
	if(freight_late_delivery)
		var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = tool
		if(!freight_late_intact() || !user.Adjacent(src) || !user.can_perform_action(src) || manifest?.resolve())
			return ITEM_INTERACT_BLOCKING
		if(!document.freight_header_valid() || document.freight_fields["Номер отправления"] != freight_late_delivery["waybill"] || document.freight_fields["Номер контракта"] != freight_late_delivery["number"])
			return ITEM_INTERACT_BLOCKING
		if(!user.transferItemToLoc(document, src))
			return ITEM_INTERACT_BLOCKING
		manifest = WEAKREF(document)
		update_appearance()
		return ITEM_INTERACT_SUCCESS
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	return contract?.reattach_freight_manifest(user, tool) ? ITEM_INTERACT_SUCCESS : ITEM_INTERACT_BLOCKING

/obj/structure/shipping_container/freight_contract/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/paper/fluff/jobs/cargo/manifest/freight))
		return ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	return contract?.reattach_freight_manifest(user, tool) ? ITEM_INTERACT_SUCCESS : ITEM_INTERACT_BLOCKING

/datum/overmap_freight_contract/proc/freight_manifest_operator_valid(mob/user, atom/movable/payload)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	return !QDELETED(user) && !QDELETED(payload) && user.client && isliving(user) && user.mind && ship && status == FREIGHT_CONTRACT_ACTIVE && !settling && payload_ref?.resolve() == payload && user.Adjacent(payload) && user.can_perform_action(payload) && (overmap_freight_crew_member(user.mind, ship.port) || ship.freight_has_permission(user.mind, "VIEW"))

/// Explicit report: the operator must identify a field AND transcribe the actual paper value.
/datum/overmap_freight_contract/proc/report_freight_discrepancy(mob/user, atom/movable/payload)
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = attached_freight_manifest()
	if(!istype(document) || !document.freight_header_valid())
		to_chat(user, span_warning("Для сверки требуется читаемая накладная. Отсутствие бумаги не подтверждает подмену."))
		return FALSE
	var/list/fields = list()
	for(var/field in freight_expected_fields)
		fields += field
	document.ui_interact(user)
	var/field = tgui_input_list(user, "Укажите реквизит, который отличается от официальной записи.", "Сообщить о несоответствии", fields, timeout = 25 SECONDS, force_tgui = TRUE)
	if(QDELETED(src) || !field || !freight_manifest_operator_valid(user, payload) || attached_freight_manifest() != document)
		return FALSE
	var/answer = tgui_input_text(user, "Введите фактическое значение поля «[field]» с бумаги.", "Сверка накладной", max_length = 120, timeout = 25 SECONDS, force_tgui = TRUE)
	if(QDELETED(src) || isnull(answer) || !freight_manifest_operator_valid(user, payload) || attached_freight_manifest() != document || !document.freight_header_valid())
		return FALSE
	if(!freight_field_answer_matches(answer, document.freight_fields[field]) || document.freight_fields[field] == freight_expected_fields[field])
		to_chat(user, span_warning("Несоответствие не подтверждено: проверьте выбранный реквизит и значение на бумаге."))
		return FALSE
	if(!freight_invoice_sabotaged)
		freight_reported_discrepancy_ref = WEAKREF(document)
	mark_freight_forgery_detected()
	to_chat(user, span_notice("Несоответствие подтверждено. Найдите корректную накладную или сохраните документ до приёмки."))
	return TRUE

/datum/overmap_freight_contract/proc/freight_field_answer_matches(answer, expected)
	return istext(answer) && !isnull(expected) && LOWER_TEXT(trim(answer)) == LOWER_TEXT(trim("[expected]"))

/// A missing paper can be reissued at the destination, but a duplicate is not evidence
/// that the original was genuine. A pending sabotage penalty survives loss of the paper.
/datum/overmap_freight_contract/proc/reissue_freight_manifest(mob/user, atom/movable/payload)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(!freight_manifest_operator_valid(user, payload) || !(freight_manifest_status() in list("missing", "damaged")) || !length(freight_expected_fields) || ship?.freight_current_outpost(TRUE) != destination_name)
		to_chat(user, span_warning("Дубликат доступен для отсутствующей или повреждённой накладной на узле назначения."))
		return FALSE
	if(!restore_freight_manifest())
		return FALSE
	to_chat(user, span_notice("Дубликат закреплён. Утрата оригинала не отменяет ранее возникшие расхождения."))
	return TRUE

/// Called only by the authorised reissue action or the final settlement.
/// Retain the invalid paper as evidence and never clear sabotage flags on replacement.
/datum/overmap_freight_contract/proc/restore_freight_manifest()
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload) || !length(freight_expected_fields))
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/old_document = attached_freight_manifest()
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = build_freight_manifest(freight_waybill_number, freight_seal_code, destination_name)
	document.freight_reissued = TRUE
	document.name += " (дубликат)"
	document.add_raw_text("<hr/><i>Дубликат выдан получателем; не удостоверяет состояние исходной накладной.</i>", advanced_html = TRUE)
	if(!QDELETED(old_document))
		// Keep the previous document available for rollback until attachment succeeds.
		old_document.moveToNullspace()
	if(!attach_freight_manifest(document))
		qdel(document)
		if(!QDELETED(old_document))
			attach_freight_manifest(old_document)
		return FALSE
	if(!QDELETED(old_document))
		old_document.forceMove(get_turf(payload))
	return TRUE

/datum/overmap_freight_contract/proc/inspect_freight_manifest(mob/user, atom/movable/payload)
	if(!freight_manifest_operator_valid(user, payload))
		return FALSE
	var/list/options = list("Официальные сведения", "Сообщить о несоответствии")
	var/datum/weakref/observed_tag = freight_tag_ref
	if(observed_tag?.resolve())
		options += "Снять серебристую полоску"
	if(freight_manifest_status() in list("missing", "damaged"))
		options += "Получить дубликат на узле назначения"
	var/task_option = "Дополнительное оформление: [freight_paperwork_label()]"
	if(freight_paperwork_task && !freight_paperwork_done)
		options += task_option
	var/choice = tgui_input_list(user, "Выберите действие с документами. Для чтения снимите накладную с груза и откройте её стандартным способом.", "Транспортная накладная", options, timeout = 20 SECONDS, force_tgui = TRUE)
	if(QDELETED(src) || !freight_manifest_operator_valid(user, payload))
		return TRUE
	switch(choice)
		if("Снять серебристую полоску")
			if(observed_tag && observed_tag == freight_tag_ref && !incident_deadline)
				freight_tag_ref = null
				payload.visible_message(span_notice("[user] снимает с упаковки постороннюю метку."))
				log_game("[key_name(user)] removed the freight tag on [operation_id].")
		if("Официальные сведения")
			var/list/records = list()
			for(var/field in freight_expected_fields)
				records += "[field]: [freight_expected_fields[field]]"
			tgui_alert(user, jointext(records, "\n"), "Официальная запись контракта", list("Закрыть"))
		if("Сообщить о несоответствии")
			report_freight_discrepancy(user, payload)
		if("Получить дубликат на узле назначения")
			reissue_freight_manifest(user, payload)
		else
			if(choice == task_option)
				run_freight_paperwork(user, payload)
	return TRUE

/// One optional task per selected shipment; the other shipments never receive a paperwork tax.
/datum/overmap_freight_contract/proc/freight_paperwork_label()
	return overmap_freight_paperwork_label(freight_paperwork_task)

/proc/overmap_freight_paperwork_label(task)
	switch(task)
		if("records")
			return "Сверка реквизитов"
		if("seal")
			return "Проверка пломбы"
		if("receipt")
			return "Оформление приёмки в пункте назначения"
	return "Не требуется"

/datum/overmap_freight_contract/proc/run_freight_paperwork(mob/user, atom/movable/payload)
	if(!freight_paperwork_task || freight_paperwork_done || freight_paperwork_busy || !freight_manifest_operator_valid(user, payload))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(freight_paperwork_task == "receipt" && ship.freight_current_outpost(TRUE) != destination_name)
		to_chat(user, span_notice("Оформление приёмки доступно после стыковки с узлом назначения."))
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = attached_freight_manifest()
	if(!istype(document) || !document.freight_header_valid())
		to_chat(user, span_warning("Для дополнительного оформления нужна читаемая прикреплённая накладная."))
		return FALSE
	var/list/fields
	switch(freight_paperwork_task)
		if("records")
			fields = list("Номер отправления", "Получатель")
		if("seal")
			fields = list("Контрольный код пломбы")
		if("receipt")
			fields = list("Получатель", "Контрольный код пломбы")
	if(!length(fields))
		return FALSE
	freight_paperwork_busy = TRUE
	var/datum/mind/operator = user.mind
	var/success = TRUE
	var/detect_forgery = FALSE
	document.ui_interact(user)
	for(var/field in fields)
		var/answer = tgui_input_text(user, "Введите значение поля «[field]» с физической накладной. Официальные данные доступны отдельно в меню груза.", freight_paperwork_label(), max_length = 120, timeout = 25 SECONDS, force_tgui = TRUE)
		if(QDELETED(src))
			return FALSE
		if(isnull(answer) || user.mind != operator || !freight_manifest_operator_valid(user, payload) || attached_freight_manifest() != document || !document.freight_header_valid())
			freight_paperwork_busy = FALSE
			return FALSE
		var/comparison = tgui_input_list(user, "Совпадает ли указанное значение с официальной записью (для пломбы — с кодом на грузе)?", "Результат сверки", list("Совпадает", "Не совпадает"), timeout = 25 SECONDS, force_tgui = TRUE)
		if(QDELETED(src))
			return FALSE
		if(isnull(comparison) || user.mind != operator || !freight_manifest_operator_valid(user, payload) || attached_freight_manifest() != document || !document.freight_header_valid())
			freight_paperwork_busy = FALSE
			return FALSE
		var/matches = document.freight_fields[field] == freight_expected_fields[field]
		if(!freight_field_answer_matches(answer, document.freight_fields[field]) || comparison != (matches ? "Совпадает" : "Не совпадает"))
			success = FALSE
		else if(!matches)
			detect_forgery = TRUE
	freight_paperwork_busy = FALSE
	if(freight_paperwork_done || !freight_manifest_operator_valid(user, payload) || !check_validity() || attached_freight_manifest() != document)
		return FALSE
	if(freight_paperwork_task == "receipt" && ship.freight_current_outpost(TRUE) != destination_name)
		return FALSE
	freight_paperwork_done = TRUE
	freight_paperwork_result = success ? 1 : -1
	if(detect_forgery)
		if(!freight_invoice_sabotaged)
			freight_reported_discrepancy_ref = WEAKREF(document)
		mark_freight_forgery_detected()
		to_chat(user, span_notice("Несоответствие подтверждено. Штраф за подмену отменён."))
	if(success)
		to_chat(user, span_notice("Документы оформлены правильно. Премия 5% будет начислена при доставке."))
	else
		to_chat(user, span_warning("Ошибка оформления. При доставке будет удержано 5% тарифа; контракт остаётся действительным."))
	return TRUE

/// Stamp the actual receipt and return the document action, not the pre-settlement audit status.
/datum/overmap_freight_contract/proc/stamp_freight_delivery_manifest(manifest_status)
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload))
		return "unavailable"
	var/reattached = FALSE
	var/duplicate_created = FALSE
	// A detached but still-valid waybill is the same document, not a reason to issue a duplicate.
	if(manifest_status == "missing" && reattach_latest_freight_manifest())
		var/obj/item/paper/fluff/jobs/cargo/manifest/freight/restored_document = attached_freight_manifest()
		if(!QDELETED(restored_document))
			reattached = TRUE
			manifest_status = restored_document.freight_reissued ? "duplicate" : freight_invoice_corrected ? "corrected" : "original"
	// Never authenticate invalid printed fields. Produce a marked official receipt
	// instead, preserving the original paper and the pre-replacement audit result.
	if(!(manifest_status in list("original", "corrected", "duplicate")))
		if(!restore_freight_manifest())
			return "unavailable"
		duplicate_created = TRUE
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = attached_freight_manifest()
	if(!freight_manifest_matches(document))
		return "unavailable"
	var/document_result
	switch(manifest_status)
		if("original")
			document_result = "оригинал сверён"
		if("corrected")
			document_result = "исправленная накладная сверена"
		if("duplicate")
			document_result = "официальный дубликат сверён"
		if("missing")
			document_result = "накладная отсутствовала; оформлен дубликат"
		if("damaged")
			document_result = "официальный блок повреждён; оформлен дубликат"
		else
			document_result = "реквизиты не совпали; оформлен дубликат"
	document.add_raw_text("<hr/><b>Отметка получателя:</b> доставка принята. [server_timestamp(ic_time = TRUE)] ([round_timestamp()]). Документы: [document_result]. Итоговый тариф: [reward] кр.", advanced_html = TRUE)
	document.update_appearance()
	if(duplicate_created)
		return "duplicate_created"
	if(document.freight_reissued)
		return "duplicate_existing"
	if(reattached)
		return "reattached_original"
	return manifest_status

/datum/outfit/freight_passenger
	name = "Civilian freight passenger"
	id = /obj/item/card/id/advanced/freight_passenger
	back = /obj/item/storage/backpack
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
