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
	var/datum/weakref/freight_forged_manifest_ref
	var/datum/weakref/freight_invoice_agent_ref
	var/freight_invoice_sabotaged = FALSE
	var/freight_invoice_detected = FALSE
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

/datum/overmap_freight_contract/proc/freight_manifest_status()
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = attached_freight_manifest()
	if(!manifest)
		return "missing"
	return manifest == freight_original_manifest_ref?.resolve() ? "original" : "substituted"

/obj/structure/closet/crate/freight_contract/examine(mob/user)
	. = ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract?.freight_waybill_number)
		. += span_notice("Контрольный код пломбы: [contract.freight_seal_code]. Alt+ЛКМ — работа с накладной.")
		if(!contract.attached_freight_manifest())
			. += span_warning("Транспортная накладная отсутствует.")

/obj/structure/shipping_container/freight_contract/examine(mob/user)
	. = ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	if(contract?.freight_waybill_number)
		. += span_notice("Контрольный код пломбы: [contract.freight_seal_code]. Alt+ЛКМ — работа с накладной.")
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

/// Freight invoices retain native crate attachment and paper stamping, but are not Cargo orders.
/obj/item/paper/fluff/jobs/cargo/manifest/freight
	// Native manifest export predicates must never match these papers, even after stamping.
	can_become_message_in_bottle = FALSE

/obj/item/paper/fluff/jobs/cargo/manifest/freight/is_approved()
	return FALSE

/obj/item/paper/fluff/jobs/cargo/manifest/freight/is_denied()
	return FALSE

/// Render the genuine document or a copy with deliberately altered fields.
/datum/overmap_freight_contract/proc/build_freight_manifest(waybill_number, seal_code, declared_destination)
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest = new(null, waybill_number, 0, FALSE)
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
	manifest_text += "<b>Получатель:</b> [declared_destination]<br/>"
	manifest_text += "<b>Пункт отправления:</b> торговый узел [source_name]<br/>"
	manifest_text += "<b>Пункт назначения:</b> торговый узел [declared_destination]<br/>"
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
	return manifest

/datum/overmap_freight_contract/proc/attach_freight_manifest(obj/item/paper/fluff/jobs/cargo/manifest/manifest)
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(manifest) || QDELETED(payload) || attached_freight_manifest())
		return FALSE
	if(istype(payload, /obj/structure/closet/crate/freight_contract))
		var/obj/structure/closet/crate/freight_contract/crate = payload
		manifest.forceMove(crate)
		crate.manifest = WEAKREF(manifest)
		crate.update_appearance()
		return TRUE
	if(istype(payload, /obj/structure/shipping_container/freight_contract))
		var/obj/structure/shipping_container/freight_contract/container = payload
		manifest.forceMove(container)
		container.freight_manifest_ref = WEAKREF(manifest)
		container.update_appearance()
		return TRUE
	return FALSE

/// Issue exactly one genuine document per shipment.
/datum/overmap_freight_contract/proc/create_freight_manifest()
	if(kind == "passenger" || !shipment_name || freight_waybill_number)
		return FALSE
	var/static/waybill_serial = 0
	waybill_serial++
	var/waybill_number = "TN-[waybill_serial]"
	var/seal_code = "[rand(1000, 9999)]-[waybill_serial]"
	var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = build_freight_manifest(waybill_number, seal_code, destination_name)
	if(!attach_freight_manifest(manifest))
		qdel(manifest)
		return FALSE
	freight_waybill_number = waybill_number
	freight_seal_code = seal_code
	freight_original_manifest_ref = WEAKREF(manifest)
	if(prob(30))
		freight_paperwork_task = pick("records", "seal", "receipt")
		var/datum/overmap/ship/ship = ship_ref?.resolve()
		ship?.notify_freight_crew("Отправление [freight_waybill_number]: назначено дополнительное оформление — [freight_paperwork_label()]. Alt+ЛКМ по грузу. Успех +5% к тарифу, ошибка −5%; участие необязательно.")
	return TRUE

/datum/overmap_freight_contract/proc/can_forge_freight_manifest()
	return kind != "passenger" && !accepting && !settling && status == FREIGHT_CONTRACT_ACTIVE && freight_waybill_number && !freight_invoice_sabotaged && freight_manifest_status() == "original"

/datum/overmap_freight_contract/proc/forge_freight_manifest(mob/living/user, datum/antagonist/freight_agent/agent)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(user) || QDELETED(agent) || !ship || QDELETED(payload) || agent.owner != user.mind || agent.operation != "invoice" || agent.invoice_target_ref || !can_forge_freight_manifest() || !user.Adjacent(payload) || !user.can_perform_action(payload) || !freight_payload_on_hull(payload, ship.port) || !freight_payload_on_hull(user, ship.port) || !ship.navigation?.manual_helm_available())
		return FALSE
	var/datum/overmap_freight_contract/trip
	for(var/datum/overmap_freight_contract/candidate as anything in ship.freight_contracts)
		if(candidate.kind == "passenger" && candidate.status == FREIGHT_CONTRACT_ACTIVE && candidate.payload_ref?.resolve() == user && candidate.passenger_agent?.resolve() == agent)
			trip = candidate
			break
	if(!trip || !trip.check_validity())
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/original = attached_freight_manifest()
	var/declared_destination = destination_name
	var/declared_seal = freight_seal_code
	if(prob(50))
		var/list/other_destinations = overmap_freight_corporations()
		other_destinations = other_destinations.Copy()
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

/datum/overmap_freight_contract/proc/freight_invoice_penalty_due()
	return freight_invoice_sabotaged && !freight_invoice_detected && !freight_invoice_penalty_applied && attached_freight_manifest() && attached_freight_manifest() == freight_forged_manifest_ref?.resolve()

/datum/overmap_freight_contract/proc/confirm_freight_forgery()
	freight_invoice_penalty_applied = TRUE
	var/datum/antagonist/freight_agent/agent = freight_invoice_agent_ref?.resolve()
	if(agent?.mission)
		agent.mission.completed = TRUE

/// Reattach a removed paper without opening the sealed cargo.
/datum/overmap_freight_contract/proc/reattach_freight_manifest(mob/living/user, obj/item/paper/fluff/jobs/cargo/manifest/manifest)
	var/atom/movable/payload = payload_ref?.resolve()
	if(QDELETED(user) || QDELETED(payload) || QDELETED(manifest) || status != FREIGHT_CONTRACT_ACTIVE || settling || !user.Adjacent(payload) || !user.can_perform_action(payload) || attached_freight_manifest())
		return FALSE
	if(manifest != freight_original_manifest_ref?.resolve() && manifest != freight_forged_manifest_ref?.resolve())
		to_chat(user, span_warning("Эта накладная не относится к данному отправлению."))
		return FALSE
	if(!user.transferItemToLoc(manifest, payload))
		return FALSE
	// The native tear action clears the attachment reference before reattachment.
	if(!attach_freight_manifest(manifest))
		manifest.forceMove(get_turf(payload))
		return FALSE
	if(manifest == freight_original_manifest_ref?.resolve())
		mark_freight_forgery_detected()
	to_chat(user, span_notice("Накладная закреплена на грузе."))
	return TRUE

/obj/structure/closet/crate/freight_contract/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/paper/fluff/jobs/cargo/manifest))
		return ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	return contract?.reattach_freight_manifest(user, tool) ? ITEM_INTERACT_SUCCESS : ITEM_INTERACT_BLOCKING

/obj/structure/shipping_container/freight_contract/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	if(!istype(tool, /obj/item/paper/fluff/jobs/cargo/manifest))
		return ..()
	var/datum/overmap_freight_contract/contract = freight_contract_ref?.resolve()
	return contract?.reattach_freight_manifest(user, tool) ? ITEM_INTERACT_SUCCESS : ITEM_INTERACT_BLOCKING

/datum/overmap_freight_contract/proc/freight_manifest_operator_valid(mob/user, atom/movable/payload)
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	return !QDELETED(user) && !QDELETED(payload) && user.client && isliving(user) && user.mind && ship && status == FREIGHT_CONTRACT_ACTIVE && !settling && payload_ref?.resolve() == payload && user.Adjacent(payload) && user.can_perform_action(payload) && (overmap_freight_crew_member(user.mind, ship.port) || ship.freight_has_permission(user.mind, "VIEW"))

/datum/overmap_freight_contract/proc/inspect_freight_manifest(mob/user, atom/movable/payload)
	if(!freight_manifest_operator_valid(user, payload))
		return FALSE
	var/list/options = list("Прочитать накладную", "Сообщить о несоответствии")
	var/task_option = "Дополнительное оформление: [freight_paperwork_label()]"
	if(freight_paperwork_task && !freight_paperwork_done)
		options += task_option
	var/choice = tgui_input_list(user, "Отправление [freight_waybill_number]. Официальный получатель: [destination_name]. Код пломбы: [freight_seal_code].", "Транспортная накладная", options, timeout = 20 SECONDS)
	if(QDELETED(src) || !freight_manifest_operator_valid(user, payload))
		return TRUE
	if(choice == "Прочитать накладную")
		var/obj/item/paper/fluff/jobs/cargo/manifest/manifest = attached_freight_manifest()
		if(manifest)
			manifest.ui_interact(user)
		else
			to_chat(user, span_warning("На грузе нет накладной."))
	else if(choice == task_option && freight_paperwork_task && !freight_paperwork_done)
		run_freight_paperwork(user, payload)
	else if(choice == "Сообщить о несоответствии")
		if(freight_manifest_status() == "original")
			to_chat(user, span_notice("Документ соответствует данным отправления."))
		else
			mark_freight_forgery_detected()
			to_chat(user, span_warning("Несоответствие зарегистрировано. Обнаруженная подмена не уменьшит тариф."))
	return TRUE

/// One optional task per selected shipment; the other shipments never receive a paperwork tax.
/datum/overmap_freight_contract/proc/freight_paperwork_label()
	switch(freight_paperwork_task)
		if("records")
			return "Сверка реквизитов"
		if("seal")
			return "Проверка пломбы"
		if("receipt")
			return "Оформление приёмки"
	return "Не требуется"

/datum/overmap_freight_contract/proc/run_freight_paperwork(mob/user, atom/movable/payload)
	if(!freight_paperwork_task || freight_paperwork_done || freight_paperwork_busy || !freight_manifest_operator_valid(user, payload))
		return FALSE
	var/datum/overmap/ship/ship = ship_ref?.resolve()
	if(freight_paperwork_task == "receipt" && ship.freight_current_outpost(TRUE) != destination_name)
		to_chat(user, span_notice("Оформление приёмки доступно после стыковки с узлом назначения."))
		return FALSE
	var/obj/item/paper/fluff/jobs/cargo/manifest/document = attached_freight_manifest()
	var/document_status = freight_manifest_status()
	if(!document && freight_paperwork_task != "receipt")
		to_chat(user, span_warning("Сначала найдите и прикрепите накладную либо сообщите о её отсутствии."))
		return FALSE
	freight_paperwork_busy = TRUE
	var/answer
	var/expected
	var/detect_forgery = FALSE
	var/datum/mind/operator = user.mind
	switch(freight_paperwork_task)
		if("records")
			var/correct = "[freight_waybill_number] · [destination_name] · [shipment_name]"
			var/list/choices = list(correct)
			var/list/other_destinations = overmap_freight_corporations()
			other_destinations = other_destinations.Copy()
			other_destinations -= destination_name
			choices += "[freight_waybill_number] · [pick_n_take(other_destinations)] · [shipment_name]"
			choices += "[freight_waybill_number]-A · [destination_name] · [shipment_name]"
			choices += "[freight_waybill_number] · [destination_name] · Неидентифицированный груз"
			shuffle_inplace(choices)
			expected = correct
			detect_forgery = document_status == "substituted" && freight_forged_destination != destination_name
			answer = tgui_input_list(user, "Выберите строку, совпадающую с официальной записью контракта. Сравните её с бумажной накладной.", "Сверка реквизитов", choices, timeout = 25 SECONDS)
		if("seal")
			expected = freight_seal_code
			detect_forgery = document_status == "substituted" && freight_forged_seal != freight_seal_code
			answer = tgui_input_text(user, "Введите код с физической пломбы груза (виден при осмотре), а не с бумажной накладной.", "Проверка пломбы", max_length = 30, timeout = 25 SECONDS)
			if(istext(answer))
				answer = trim(answer)
		if("receipt")
			expected = "Принят без замечаний"
			if(document_status == "missing")
				expected = "Накладная отсутствует"
			else if(document_status == "substituted")
				expected = "Обнаружено несоответствие реквизитов"
				detect_forgery = TRUE
			var/list/statuses = list("Принят без замечаний", "Накладная отсутствует", "Обнаружено несоответствие реквизитов", "Груз возвращён отправителю")
			shuffle_inplace(statuses)
			answer = tgui_input_list(user, "Сверьте документ, пломбу и условия контракта, затем укажите итоговый статус приёмки.", "Оформление приёмки", statuses, timeout = 25 SECONDS)
	if(QDELETED(src))
		return FALSE
	freight_paperwork_busy = FALSE
	if(isnull(answer) || freight_paperwork_done || QDELETED(user) || user.mind != operator || !freight_manifest_operator_valid(user, payload) || !check_validity() || attached_freight_manifest() != document || freight_manifest_status() != document_status)
		return FALSE
	if(freight_paperwork_task == "receipt" && ship.freight_current_outpost(TRUE) != destination_name)
		return FALSE
	freight_paperwork_done = TRUE
	freight_paperwork_result = answer == expected ? 1 : -1
	if(freight_paperwork_result > 0)
		if(detect_forgery)
			mark_freight_forgery_detected()
			to_chat(user, span_warning("При сверке обнаружена подделка. Штраф за подложную накладную отменён."))
		to_chat(user, span_notice("Документы оформлены правильно. Премия 5% будет начислена при доставке."))
	else
		to_chat(user, span_warning("Ошибка оформления. При доставке будет удержано 5% тарифа; контракт остаётся действительным."))
	return TRUE

/// Keep a physical receipt at the place of handoff after the cargo itself is removed.
/datum/overmap_freight_contract/proc/stamp_freight_delivery_manifest()
	var/obj/item/paper/fluff/jobs/cargo/manifest/document = attached_freight_manifest()
	var/atom/movable/payload = payload_ref?.resolve()
	if(!document || QDELETED(payload))
		return
	document.add_raw_text("<hr/><b>Отметка получателя:</b> доставка принята. [server_timestamp(ic_time = TRUE)] ([round_timestamp()]). Итоговый тариф: [reward] кр.", advanced_html = TRUE)
	document.update_appearance()
	document.forceMove(get_turf(payload))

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
