/// Generated passenger ghost roles must never become free ransom or export income.
/mob/living
	/// True while a freight-event stowaway remains aboard its originating ship or its incident contract is active.
	var/freight_contract_passenger = FALSE
	var/datum/weakref/freight_passenger_ship_ref
	var/datum/weakref/freight_passenger_contract_ref

/// Keep a stowaway protected until its incident contract has ended and it has left the originating hull.
/mob/living/proc/track_freight_passenger_status()
	if(!freight_contract_passenger)
		freight_passenger_ship_ref = null
		freight_passenger_contract_ref = null
		return
	var/obj/docking_port/mobile/overmap_ship/hull = freight_passenger_ship_ref?.resolve()
	var/datum/overmap_freight_contract/owner = freight_passenger_contract_ref?.resolve()
	var/still_aboard = !QDELETED(hull) && freight_payload_on_hull(src, hull)
	// Keep export protection while the owning contract is active or the stowaway remains aboard.
	if(!still_aboard && (!owner || owner.status != FREIGHT_CONTRACT_ACTIVE))
		freight_contract_passenger = FALSE
		freight_passenger_ship_ref = null
		freight_passenger_contract_ref = null
		return
	addtimer(CALLBACK(src, PROC_REF(track_freight_passenger_status)), 5 SECONDS)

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
	var/datum/weakref/freight_manifest_ref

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
	var/freight_waybill_number
	var/freight_seal_code
	var/datum/weakref/freight_original_manifest_ref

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

/datum/overmap_freight_contract/proc/freight_manifest_status()
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = attached_freight_manifest()
	if(!manifest)
		return "missing"
	return manifest == freight_original_manifest_ref?.resolve() ? "original" : "substituted"

/obj/structure/closet/crate/freight_contract/examine(mob/user)
	. = ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract?.freight_waybill_number)
		. += span_notice("Контрольный код пломбы: [contract.freight_seal_code].")
		if(!contract.attached_freight_manifest())
			. += span_warning("Транспортная накладная отсутствует.")

/obj/structure/shipping_container/freight_contract/examine(mob/user)
	. = ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract?.freight_waybill_number)
		. += span_notice("Контрольный код пломбы: [contract.freight_seal_code].")
		if(!contract.attached_freight_manifest())
			. += span_warning("Транспортная накладная отсутствует.")

/// Corporate handling instructions depend on both the shipper and the cargo class.
/datum/overmap_freight_contract/proc/freight_manifest_instructions()
	var/list/instructions
	switch(source_name)
		if("Концерн Sable")
			instructions = list("Промышленная партия", "Не допускать ударных нагрузок и попадания смазочных материалов.")
		if("Зелёная Экспансия")
			instructions = list("Инфраструктурное снабжение", "Беречь от загрязнения. Оборудование предназначено для гражданских колоний.")
		if("Ol Corp")
			instructions = list("Аграрное снабжение", "Не подвергать перегреву. Хранить отдельно от промышленных реагентов.")
		if("Верфи Зувийена")
			instructions = list("Судовые комплектующие", "Защитить от ударов и контакта с агрессивными веществами.")
		if("WitherVit")
			instructions = list("Экспедиционная партия", "Не разглашать сведения о грузе третьим лицам. Партия подлежит учёту по пломбе.")
		if("Donk Co.")
			instructions = list("Продовольственное снабжение", "Не размещать рядом с источниками тепла. Сохранять заводскую упаковку.")
		if("Interdyne Pharmaceutics")
			instructions = list("Медицинское снабжение", "Не вскрывать вне уполномоченной лаборатории. Соблюдать маркировку обращения с образцами.")
		if("Nanotrasen")
			instructions = list("Корпоративное оборудование и документы", "Доступ к содержимому разрешён только представителю получателя.")
		else
			instructions = list("Коммерческое снабжение", "Сохранять целостность отправления.")
	return instructions

/// Attach a tamper-evident, readable transport invoice to the shipment.
/datum/overmap_freight_contract/proc/create_freight_manifest()
	if(kind == "passenger" || !shipment_name || freight_waybill_number)
		return FALSE
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(payload) || (!istype(payload, /obj/structure/closet/crate/freight_contract) && !istype(payload, /obj/structure/shipping_container/freight_contract)))
		return FALSE
	var/static/waybill_serial = 0
	waybill_serial++
	var/waybill_number = "TN-[waybill_serial]"
	var/seal_code = "[rand(1000, 9999)]-[waybill_serial]"
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = new(null, waybill_number, reward, FALSE)
	manifest.name = "транспортная накладная — [waybill_number]"
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/ship_name = ship?.port?.name
	if(!ship_name)
		ship_name = "неизвестное судно"
	var/express_label = express ? "Срочная перевозка" : "Стандартная перевозка"
	var/duration_minutes = overmap_freight_contract_duration(kind, express) / (1 MINUTES)
	var/list/instructions = freight_manifest_instructions()
	var/manifest_text = "<h2>Межкорпоративная транспортная накладная</h2>"
	manifest_text += "<hr/>"
	manifest_text += "<b>Номер отправления:</b> [waybill_number]<br/>"
	manifest_text += "<b>Номер контракта:</b> [operation_id]<br/>"
	manifest_text += "<b>Контрольный код пломбы:</b> [seal_code]<br/>"
	manifest_text += "<b>Отправитель:</b> [source_name]<br/>"
	manifest_text += "<b>Получатель:</b> [destination_name]<br/>"
	manifest_text += "<b>Пункт отправления:</b> торговый узел [source_name]<br/>"
	manifest_text += "<b>Пункт назначения:</b> торговый узел [destination_name]<br/>"
	manifest_text += "<b>Груз:</b> [shipment_name]<br/>"
	manifest_text += "<b>Тип:</b> [kind == "heavy" ? "Крупногабаритный контейнер" : "Опломбированный ящик"]<br/>"
	manifest_text += "<b>Категория:</b> [instructions[1]]<br/>"
	manifest_text += "<b>Перевозчик:</b> [html_encode(ship_name)]<br/>"
	manifest_text += "<b>Тариф:</b> [reward] кредитов<br/>"
	manifest_text += "<b>Режим:</b> [express_label]<br/>"
	manifest_text += "<b>Срок доставки:</b> [duration_minutes] мин.<br/>"
	manifest_text += "<b>Оформлено:</b> [server_timestamp(ic_time = TRUE)] ([round_timestamp()])<br/>"
	manifest_text += "<hr/>"
	manifest_text += "<i>Настоящий документ подтверждает приём отправления перевозчиком и принятие ответственности за сохранность груза до передачи уполномоченному представителю получателя. Пломба должна оставаться неповреждённой. Вскрытие, подмена содержимого или утрата отправления влечёт аннулирование договора и пересмотр репутации перевозчика.</i>"
	manifest_text += "<hr/><b>Особые условия:</b> [instructions[2]]<br/>"
	manifest_text += kind == "heavy" ? "<b>Обращение:</b> крупногабаритный груз, не нарушать крепления.<br/>" : "<b>Обращение:</b> опломбированная тара, не вскрывать.<br/>"
	manifest_text += express ? "<b>Пометка логиста:</b> приоритетное отправление; не задерживать приёмку.<br/>" : "<b>Пометка логиста:</b> стандартная очередь приёмки.<br/>"
	manifest_text += "<b>Отметка о принятии:</b> оформлено при выдаче перевозчику.<br/>"
	manifest_text += "<b>Отметка о доставке:</b> ____________________<br/>"
	manifest.add_raw_text(manifest_text, advanced_html = TRUE)
	manifest.update_appearance()
	manifest.forceMove(payload)
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		crate.manifest = WEAKREF(manifest)
		crate.update_appearance()
	else if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		container.freight_manifest_ref = WEAKREF(manifest)
		container.update_appearance()
	else
		qdel(manifest)
		return FALSE
	freight_waybill_number = waybill_number
	freight_seal_code = seal_code
	freight_original_manifest_ref = WEAKREF(manifest)
	return TRUE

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
