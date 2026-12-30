GLOBAL_DATUM_INIT(delivery_board, /datum/delivery_board, new)

/// Personal notices for this shift. Prices are promises, never bank transactions.
/datum/delivery_board
	var/list/orders = list()
	var/list/archive = list()
	var/serial = 0
	var/version = 0
	/// Only display maintenance is coalesced; mutations still prune against live state.
	var/last_display_prune_at

/datum/delivery_board/Destroy()
	QDEL_LIST_ASSOC_VAL(orders)
	QDEL_LIST(archive)
	return ..()

/obj/docking_port/mobile/overmap_ship
	COOLDOWN_DECLARE(delivery_claim)

/datum/mind
	COOLDOWN_DECLARE(delivery_post)

/datum/delivery_order
	var/id
	var/revision = 1
	var/datum/weakref/author
	var/datum/weakref/carrier
	var/datum/weakref/contact
	var/customer
	var/crew
	var/details
	var/meeting
	var/price
	var/posted
	var/expires_at
	var/status = "Свободен"

/// Resolve the assigned carrier and discard weakrefs to destroyed or withdrawn hulls.
/datum/delivery_order/proc/carrier_hull()
	var/obj/docking_port/mobile/overmap_ship/hull = carrier?.resolve()
	if(QDELETED(hull) || QDELETED(hull.overmap_ship) || !hull.overmap_ship.is_registered())
		return null
	return hull

/datum/delivery_order/proc/clear_carrier()
	carrier = null
	contact = null
	crew = null
	expires_at = world.time + DELIVERY_ORDER_LIFETIME
	status = "Свободен"

/// Shared by the interface and the write path. A claim belongs to the whole ship.
/datum/delivery_order/proc/options(datum/mind/viewer, obj/docking_port/mobile/overmap_ship/hull)
	if(author == WEAKREF(viewer))
		if(carrier_hull())
			return list("complete", "reopen", "cancel")
		return list("extend", "cancel")
	if(!hull)
		return list()
	var/obj/docking_port/mobile/overmap_ship/assigned = carrier_hull()
	if(!assigned)
		return list("take")
	if(assigned != hull)
		return list()
	if(status == "В пути")
		return list("ready", "release")
	return list("release")

/datum/delivery_order/proc/row(datum/mind/viewer, obj/docking_port/mobile/overmap_ship/hull, archived)
	var/obj/docking_port/mobile/overmap_ship/assigned = carrier_hull()
	return list(
		"id" = id,
		"revision" = revision,
		"customer" = customer,
		"crew" = assigned ? crew : null,
		"details" = details,
		"meeting" = meeting,
		"price" = price,
		"posted" = posted,
		"expiresIn" = !archived && !assigned && expires_at ? max(0, ceil((expires_at - world.time) / (1 SECONDS))) : null,
		"status" = archived ? status : (assigned ? status : "Свободен"),
		"mine" = author == WEAKREF(viewer) || (hull && assigned == hull),
		"archived" = archived,
		"actions" = archived ? list() : options(viewer, hull),
	)

/datum/delivery_board/proc/count_active(datum/owner)
	var/count = 0
	var/datum/weakref/key = WEAKREF(owner)
	for(var/id in orders)
		var/datum/delivery_order/order = orders[id]
		if(order.author == key || order.carrier == key)
			count++
	return count

/// Release claims held by destroyed hulls, expire orders whose author mind is gone,
/// and keep the archive bounded before any board size or visibility decision.
/datum/delivery_board/proc/prune_orders()
	var/changed = FALSE
	for(var/id in orders.Copy())
		var/datum/delivery_order/order = orders[id]
		if(!order.author || !order.author.resolve())
			order.status = "Истёк"
			orders -= id
			archive.Insert(1, order)
			changed = TRUE
			continue
		if(order.carrier && !order.carrier_hull())
			order.clear_carrier()
			order.revision++
			changed = TRUE
		if(!order.carrier && order.expires_at && world.time >= order.expires_at)
			order.status = "Истёк"
			orders -= id
			archive.Insert(1, order)
			changed = TRUE
			continue
	if(trim_archive())
		changed = TRUE
	if(changed)
		version++
	return changed

/// Multiple windows reading during the same world tick share one maintenance pass.
/datum/delivery_board/proc/prune_orders_for_display()
	if(!isnull(last_display_prune_at) && last_display_prune_at == world.time)
		return
	prune_orders()
	last_display_prune_at = world.time

/datum/delivery_board/proc/trim_archive()
	var/trimmed = FALSE
	while(length(archive) > 15)
		var/datum/delivery_order/old = archive[length(archive)]
		archive.Cut(length(archive))
		qdel(old)
		trimmed = TRUE
	return trimmed

/datum/delivery_board/proc/post(mob/living/carbon/human/user, datum/record/crew/member, list/params)
	if(!COOLDOWN_FINISHED(user.mind, delivery_post))
		return "Публиковать можно раз в минуту."
	prune_orders()
	if(count_active(user.mind) >= 3)
		return "У вас уже три активных заказа. Закройте один из них."
	if(length(orders) >= 60)
		return "Биржа заполнена. Попробуйте позже."
	var/price = params["price"]
	if(!isnum(price) || !IS_FINITE(price) || price < 0 || price > 1000000 || price != round(price))
		return "Укажите целую сумму от 0 до 1 000 000."
	var/details = command_tablet_text(params["details"], 321)
	var/meeting = command_tablet_text(params["meeting"], 101)
	if(!length(details) || !length(meeting))
		return "Опишите заказ и укажите, где с вами встретиться."
	var/datum/delivery_order/order = new
	version++
	serial++
	order.id = "[serial]"
	order.author = WEAKREF(user.mind)
	order.customer = member.name
	order.details = html_decode(details)
	order.meeting = html_decode(meeting)
	order.price = price
	order.posted = round_timestamp("hh:mm")
	order.expires_at = world.time + DELIVERY_ORDER_LIFETIME
	orders[order.id] = order
	COOLDOWN_START(user.mind, delivery_post, 1 MINUTES)
	log_game("[key_name(user)] posted delivery #[order.id] for [price]: [details] / [meeting]")
	return null

/datum/delivery_board/proc/notify(datum/weakref/recipient, message)
	var/datum/mind/target = recipient?.resolve()
	var/mob/living/person = target?.current
	if(!person || person.stat == DEAD)
		return
	for(var/obj/item/modular_computer/pda/device in person.get_all_contents_type(/obj/item/modular_computer/pda))
		var/datum/computer_file/program/delivery_board/app = device.find_file_by_name("delivery_board")
		if(device.enabled && istype(app))
			device.alert_call(app, message)
			return

/datum/delivery_board/proc/change(mob/living/carbon/human/user, obj/docking_port/mobile/overmap_ship/hull, action, list/params)
	var/id = params["id"]
	if(!istext(id))
		return "Выберите заказ."
	prune_orders()
	var/datum/delivery_order/order = orders[id]
	if(!order || order.revision != params["revision"] || !(action in order.options(user.mind, hull)))
		return "Заказ изменился или недоступен. Проверьте список."
	var/datum/weakref/recipient = order.author == WEAKREF(user.mind) ? order.contact : order.author
	var/message
	switch(action)
		if("take")
			if(count_active(hull) >= 3)
				return "На корабле уже три заказа. Завершите один из них."
			if(!COOLDOWN_FINISHED(hull, delivery_claim))
				return "Между заявками корабля должно пройти 15 секунд."
			COOLDOWN_START(hull, delivery_claim, 15 SECONDS)
			order.carrier = WEAKREF(hull)
			order.contact = WEAKREF(user.mind)
			order.crew = "[hull.name] — [user.real_name]"
			order.status = "В пути"
			message = "Заказ принял экипаж [html_encode(order.crew)]."
		if("ready")
			order.status = "На месте"
			order.contact = WEAKREF(user.mind)
			order.crew = "[hull.name] — [user.real_name]"
			message = "Перевозчик ждёт в месте встречи."
		if("extend")
			order.expires_at = world.time + DELIVERY_ORDER_EXTENSION
			message = "Срок заявки продлён."
		if("release", "reopen")
			order.clear_carrier()
			message = "Заказ снова на бирже."
		if("complete", "cancel")
			order.status = action == "complete" ? "Получен" : "Отменён"
			message = "Заказ закрыт. Статус — [order.status]."
			orders -= id
			archive.Insert(1, order)
	trim_archive()
	version++
	order.revision++
	log_game("[key_name(user)] delivery #[id] [action] [hull?.name]")
	notify(recipient, "Доставка №[id]. [message]")
	return null

/datum/computer_file/program/delivery_board
	filename = "delivery_board"
	filedesc = "Грузовая биржа"
	extended_desc = "Личные заказы станции и рейсы независимых кораблей."
	program_flags = NONE
	program_icon = "box-open"
	tgui_id = "NtosDeliveryBoard"
	can_run_on_flags = PROGRAM_PDA
	alert_able = TRUE
	size = 0
	var/datum/weakref/last_user
	var/error
	var/posts = 0
	var/action_serial = 0
	var/last_action
	var/datum/weakref/member_ref
	var/datum/weakref/viewer_ref
	var/datum/weakref/account_ref
	var/list/rows
	var/seen_version

/datum/computer_file/program/delivery_board/kill_program(mob/user)
	rows = null
	error = null
	return ..()

/datum/computer_file/program/delivery_board/proc/identity(mob/living/carbon/human/user)
	if(!istype(user) || !user.client || !user.mind || user.stat != STABLE || !computer?.enabled || computer.active_program != src || !user.contains(computer))
		return null
	if(!user.mind.away_mission_ship)
		var/datum/record/crew/member = member_ref?.resolve()
		if(member && GLOB.command_tablets.identity_card(user, member))
			return member
		member = GLOB.command_tablets.authenticated_member(user)
		member_ref = member ? WEAKREF(member) : null
		return member
	var/obj/docking_port/mobile/overmap_ship/hull = user.mind.away_mission_ship.resolve()
	if(istype(hull) && hull.freight_carrier && hull.overmap_ship?.is_registered() && overmap_freight_crew_member(user.mind, hull))
		return hull
	return null

/datum/computer_file/program/delivery_board/ui_data(mob/user)
	var/datum/account = identity(user)
	if(!account)
		return list("denied" = TRUE)
	var/obj/docking_port/mobile/overmap_ship/hull = istype(account, /obj/docking_port/mobile/overmap_ship) ? account : null
	var/datum/delivery_board/board = GLOB.delivery_board
	board.prune_orders_for_display()
	// Reuse display data only. Every action still checks live credentials and order state.
	if(!rows || seen_version != board.version || viewer_ref?.resolve() != user.mind || account_ref?.resolve() != account)
		viewer_ref = WEAKREF(user.mind)
		account_ref = WEAKREF(account)
		seen_version = board.version
		rows = list()
		for(var/id in board.orders)
			var/datum/delivery_order/order = board.orders[id]
			var/obj/docking_port/mobile/overmap_ship/assigned = order.carrier_hull()
			if(!assigned || order.author == viewer_ref || (hull && assigned == hull))
				rows += list(order.row(user.mind, hull, FALSE))
		for(var/datum/delivery_order/order as anything in board.archive)
			rows += list(order.row(user.mind, hull, TRUE))
	for(var/list/row as anything in rows)
		if(row["archived"])
			continue
		var/datum/delivery_order/order = board.orders[row["id"]]
		if(order)
			row["expiresIn"] = !order.carrier_hull() && order.expires_at ? max(0, ceil((order.expires_at - world.time) / (1 SECONDS))) : null
	return list(
		"rows" = rows,
		"ship" = hull?.name,
		"error" = last_user?.resolve() == user ? error : null,
		"posts" = posts,
		"actionSerial" = action_serial,
		"lastAction" = last_user?.resolve() == user ? last_action : null,
	)

/datum/computer_file/program/delivery_board/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/datum/account = identity(ui.user)
	if(!account)
		return FALSE
	last_user = WEAKREF(ui.user)
	last_action = null
	if(action == "post")
		if(!istype(account, /datum/record/crew))
			return FALSE
		error = GLOB.delivery_board.post(ui.user, account, params)
		if(!error)
			posts++
	else
		var/obj/docking_port/mobile/overmap_ship/hull = istype(account, /obj/docking_port/mobile/overmap_ship) ? account : null
		error = GLOB.delivery_board.change(ui.user, hull, action, params)
		if(!error)
			last_action = action
			action_serial++
	return TRUE
