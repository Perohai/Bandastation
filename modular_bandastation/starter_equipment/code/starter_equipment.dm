/datum/mind
	var/datum/starter_equipment_state/starter_equipment_state

/datum/starter_equipment_entry
	var/id
	var/kind
	var/path
	var/name
	var/cost = 0
	var/group_id
	var/category_title
	var/category_icon
	var/icon
	var/icon_state

/datum/starter_equipment_state
	var/profile_type
	var/points = 0
	var/list/claimed_mandatory = list()
	var/list/choice_usage = list()

/datum/starter_equipment_state/New(datum/starter_equipment_profile/profile)
	profile_type = profile.type
	points = profile.points

/datum/starter_equipment_profile
	abstract_type = /datum/starter_equipment_profile
	var/name = "Стартовое снаряжение"
	var/datum/job/job_type
	var/points = 30
	var/ad = "Комплект привязан к профессии. Дополнительные предметы тратят личные очки экипировки."
	var/list/mandatory = list()
	var/list/choices = list()
	var/list/extras = list()
	var/list/entries = list()
	var/list/entries_by_id = list()
	var/list/choice_limits = list()

/datum/starter_equipment_profile/New()
	..()
	build_entries()

/datum/starter_equipment_profile/proc/build_entries()
	var/list/seen_paths = list()

	var/mandatory_index = 0
	for(var/item_path in mandatory)
		if(!ispath(item_path, /obj/item) || (item_path in seen_paths))
			continue
		seen_paths += item_path
		mandatory_index++
		add_entry("mandatory", "mandatory:[mandatory_index]", item_path, 0, "Обязательное снаряжение", "box")

	var/choice_index = 0
	for(var/list/group as anything in choices)
		choice_index++
		var/group_id = group["id"] || "choice:[choice_index]"
		var/group_title = group["title"] || "Выбор снаряжения"
		var/group_limit = group["limit"] || 1
		var/group_icon = group["icon"] || "hand-fist"
		choice_limits[group_id] = group_limit
		var/category_title = "Выбор: [group_title] ([group_limit])"

		var/item_index = 0
		for(var/item_path in group["items"])
			if(!ispath(item_path, /obj/item) || (item_path in seen_paths))
				continue
			seen_paths += item_path
			item_index++
			var/datum/starter_equipment_entry/entry = add_entry("choice", "choice:[group_id]:[item_index]", item_path, 0, category_title, group_icon)
			entry.group_id = group_id

	var/extra_index = 0
	for(var/list/group as anything in extras)
		extra_index++
		var/group_title = group["title"] || "Дополнительно"
		var/group_icon = group["icon"] || "cart-plus"
		var/list/group_items = group["items"]
		var/category_title = "Дополнительно: [group_title]"

		var/item_index = 0
		for(var/item_path in group_items)
			var/cost = group_items[item_path]
			if(!ispath(item_path, /obj/item) || !isnum(cost) || cost <= 0 || (item_path in seen_paths))
				continue
			seen_paths += item_path
			item_index++
			add_entry("extra", "extra:[extra_index]:[item_index]", item_path, cost, category_title, group_icon)

/datum/starter_equipment_profile/proc/add_entry(kind, id, item_path, cost, category_title, category_icon)
	var/datum/starter_equipment_entry/entry = new
	entry.id = id
	entry.kind = kind
	entry.path = item_path
	entry.cost = cost
	entry.category_title = category_title
	entry.category_icon = category_icon

	var/obj/item/temp = item_path
	entry.name = capitalize(declent_ru_initial(temp::name, NOMINATIVE, temp::name))
	entry.icon = initial(temp.icon)
	var/preview_state = initial(temp.icon_state_preview)
	entry.icon_state = preview_state || initial(temp.icon_state)

	entries += entry
	entries_by_id[id] = entry
	return entry

/datum/starter_equipment_profile/proc/get_remaining(datum/starter_equipment_entry/entry, datum/starter_equipment_state/state)
	switch(entry.kind)
		if("mandatory")
			return state.claimed_mandatory[entry.id] ? 0 : 1
		if("choice")
			var/limit = choice_limits[entry.group_id] || 1
			var/used = state.choice_usage[entry.group_id] || 0
			return max(limit - used, 0)
		if("extra")
			return state.points >= entry.cost ? 1 : 0
	return 0

GLOBAL_LIST_INIT(starter_equipment_profiles, init_starter_equipment_profiles())
GLOBAL_LIST_INIT(starter_equipment_profiles_by_job, init_starter_equipment_profiles_by_job())

/proc/init_starter_equipment_profiles()
	var/list/profiles = list()
	for(var/profile_type in subtypesof(/datum/starter_equipment_profile))
		if(profile_type == /datum/starter_equipment_profile)
			continue
		var/datum/starter_equipment_profile/profile = new profile_type()
		if(isnull(profile.job_type) || !ispath(profile.job_type, /datum/job))
			qdel(profile)
			continue
		profiles[profile_type] = profile
	return profiles

/proc/init_starter_equipment_profiles_by_job()
	var/list/profiles_by_job = list()
	for(var/profile_type in GLOB.starter_equipment_profiles)
		var/datum/starter_equipment_profile/profile = GLOB.starter_equipment_profiles[profile_type]
		profiles_by_job[profile.job_type] = profile
	return profiles_by_job

/proc/get_starter_equipment_state(datum/mind/mind, datum/starter_equipment_profile/profile)
	if(isnull(mind) || isnull(profile))
		return null
	var/datum/starter_equipment_state/state = mind.starter_equipment_state
	if(!istype(state) || state.profile_type != profile.type)
		if(state)
			qdel(state)
		state = new(profile)
		mind.starter_equipment_state = state
	return state

/proc/starter_equipment_stock_key(typepath)
	return replacetext(replacetext("[typepath]", "/obj/item/", ""), "/", "-")

/obj/machinery/vending/starter_equipment
	name = "Автомат стартового снаряжения"
	desc = "Автоматизированная стойка выдачи личного стартового снаряжения. Общего запаса нет: выдача ограничена профессией и персональными правами сотрудника."
	icon = 'modular_bandastation/starter_equipment/icons/obj/machines/starter_vending.dmi'
	icon_state = "starter"
	panel_type = "panel"
	light_mask = null
	all_products_free = FALSE
	tiltable = FALSE
	allow_custom = FALSE
	refill_canister = null
	var/datum/starter_equipment_profile/profile_type = null

/obj/machinery/vending/starter_equipment/proc/get_profile_for_user(mob/user)
	if(!istype(user, /mob/living/carbon/human))
		return null
	var/mob/living/carbon/human/human = user
	if(!human.mind || !human.mind.assigned_role)
		return null

	if(profile_type)
		var/datum/starter_equipment_profile/chosen = GLOB.starter_equipment_profiles[profile_type]
		if(!chosen || chosen.job_type != human.mind.assigned_role.type)
			return null
		return chosen

	return GLOB.starter_equipment_profiles_by_job[human.mind.assigned_role.type]

/obj/machinery/vending/starter_equipment/proc/can_use_starter_equipment(mob/user, display = TRUE)
	if(!istype(user, /mob/living/carbon/human))
		return FALSE
	var/mob/living/carbon/human/human = user

	if(!is_operational)
		if(display)
			to_chat(human, span_warning("[src] не работает."))
		return FALSE

	if((length(req_access) || length(req_one_access)) && !allowed(human))
		if(display)
			to_chat(human, span_warning("Доступ запрещён."))
			if(icon_deny)
				flick(icon_deny, src)
		return FALSE

	if(!get_profile_for_user(human))
		if(display)
			to_chat(human, span_warning("[src] не предназначен для вашей профессии."))
			if(icon_deny)
				flick(icon_deny, src)
		return FALSE

	return TRUE

/obj/machinery/vending/starter_equipment/ui_interact(mob/user, datum/tgui/ui)
	if(!can_use_starter_equipment(user))
		return
	if(!user.can_perform_action(src, FORBID_TELEKINESIS_REACH))
		return
	return ..()

/obj/machinery/vending/starter_equipment/ui_status(mob/user, datum/ui_state/state)
	. = ..()
	if(. <= UI_DISABLED)
		return
	if(!can_use_starter_equipment(user, FALSE))
		return UI_CLOSE

/obj/machinery/vending/starter_equipment/ui_static_data(mob/user)
	var/datum/starter_equipment_profile/profile = get_profile_for_user(user)
	if(!profile)
		return list()

	var/list/records = list()
	var/list/categories = list()
	for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
		if(!categories[entry.category_title])
			categories[entry.category_title] = list("icon" = entry.category_icon)
		records += list(list(
			"path" = starter_equipment_stock_key(entry.path),
			"name" = entry.name,
			"price" = entry.cost,
			"ref" = entry.id,
			"colorable" = FALSE,
			"premium" = FALSE,
			"category" = entry.category_title,
			"icon" = entry.icon,
			"icon_state" = entry.icon_state,
		))

	return list(
		"ad" = profile.ad,
		"all_products_free" = FALSE,
		"department" = ACCOUNT_CIV,
		"jobDiscount" = 1,
		"displayed_currency_icon" = "toolbox",
		"displayed_currency_name" = " ОЭ",
		"product_records" = records,
		"coin_records" = list(),
		"hidden_records" = list(),
		"categories" = categories,
	)

/obj/machinery/vending/starter_equipment/ui_data(mob/user)
	. = list()
	if(!istype(user, /mob/living/carbon/human))
		return
	var/mob/living/carbon/human/human = user
	var/datum/starter_equipment_profile/profile = get_profile_for_user(human)
	if(!profile || !human.mind)
		return

	var/datum/starter_equipment_state/equipment_state = get_starter_equipment_state(human.mind, profile)
	if(!equipment_state)
		return

	var/list/stock = list()
	for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
		stock[starter_equipment_stock_key(entry.path)] = list(
			"amount" = profile.get_remaining(entry, equipment_state),
			"free" = FALSE,
		)

	var/datum/job/role = human.mind.assigned_role
	.["user"] = list(
		"name" = human.real_name,
		"cash" = equipment_state.points,
		"job" = role ? role.title : human.job,
		"department" = role ? role.paycheck_department : ACCOUNT_CIV,
		"is_captain_card" = FALSE,
	)
	.["stock"] = stock
	.["extended_inventory"] = FALSE

/obj/machinery/vending/starter_equipment/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	if(action != "vend")
		return ..()
	if(!ui || ui.status != UI_INTERACTIVE)
		return TRUE
	var/mob/living/carbon/human/user = ui.user
	if(!istype(user) || QDELETED(user))
		return TRUE
	add_fingerprint(user)
	update_last_used(user)
	if(!user.can_perform_action(src, FORBID_TELEKINESIS_REACH) || !can_use_starter_equipment(user, FALSE))
		return TRUE

	var/datum/starter_equipment_profile/profile = get_profile_for_user(user)
	var/entry_id = params["ref"]
	if(!profile || !istext(entry_id))
		return TRUE
	var/datum/starter_equipment_entry/entry = profile.entries_by_id[entry_id]
	if(!entry)
		return TRUE
	var/datum/starter_equipment_state/equipment_state = get_starter_equipment_state(user.mind, profile)
	if(!equipment_state)
		return TRUE

	switch(entry.kind)
		if("mandatory")
			if(equipment_state.claimed_mandatory[entry.id])
				deny_message(user, "Этот предмет уже был получен.")
				return TRUE
			if(!vend_entry(entry, user))
				return TRUE
			equipment_state.claimed_mandatory[entry.id] = TRUE
		if("choice")
			var/used = equipment_state.choice_usage[entry.group_id] || 0
			var/limit = profile.choice_limits[entry.group_id] || 1
			if(used >= limit)
				deny_message(user, "Лимит выбора в этой категории исчерпан.")
				return TRUE
			if(!vend_entry(entry, user))
				return TRUE
			equipment_state.choice_usage[entry.group_id] = used + 1
		if("extra")
			if(equipment_state.points < entry.cost)
				deny_message(user, "Недостаточно очков экипировки.")
				return TRUE
			if(!vend_entry(entry, user))
				return TRUE
			equipment_state.points -= entry.cost
		else
			return TRUE
	return TRUE

/obj/machinery/vending/starter_equipment/proc/vend_entry(datum/starter_equipment_entry/entry, mob/living/carbon/human/user)
	if(!ispath(entry.path, /obj/item))
		return FALSE
	var/turf/spawn_location = get_turf(src)
	if(!spawn_location)
		return FALSE
	var/obj/item/vended_item = new entry.path(spawn_location)
	if(QDELETED(vended_item))
		return FALSE
	playsound(src, 'sound/machines/machine_vend.ogg', 50, TRUE, extrarange = -3)
	if(!user.put_in_hands(vended_item))
		to_chat(user, span_warning("[entry.name] падает на пол!"))
	else
		to_chat(user, span_notice("Вы получаете [entry.name]."))
	use_energy(active_power_usage)
	return TRUE

/obj/machinery/vending/starter_equipment/proc/deny_message(mob/user, message)
	to_chat(user, span_warning(message))
	if(icon_deny)
		flick(icon_deny, src)

/obj/machinery/vending/starter_equipment/emag_act(mob/user, obj/item/card/emag/emag_card)
	if(istype(user, /mob))
		to_chat(user, span_warning("Взлом не действует: автомат проверяет профессию и личные права."))
	return FALSE
