#define SECURITY_VENDOR_POINTS 3

/datum/mind
	/// Issued standard items follow the officer across bodies, ID cards and machines.
	var/list/security_kit_claimed
	/// Personal allowance for optional equipment, shared by all vendors for this round.
	var/security_kit_points = SECURITY_VENDOR_POINTS

/obj/machinery/security_vendor
	name = "вендомат снаряжения СБ"
	desc = "Выдаёт офицерам СБ стартовое снаряжение по одному предмету. Остаток очков и выданные предметы учитываются на всех автоматах станции."
	icon = 'modular_bandastation/security_vendor/icons/security_vendor.dmi'
	icon_state = "vendor"
	density = TRUE
	processing_flags = START_PROCESSING_MANUALLY
	/// Free items mirror the standard security/sec locker. Paid items can be taken while points last.
	var/static/list/products = list(
		"vest" = list("type" = /obj/item/clothing/suit/armor/vest/alt/sec, "name" = "Бронежилет"),
		"helmet" = list("type" = /obj/item/clothing/head/helmet/sec, "name" = "Шлем"),
		"glasses" = list("type" = /obj/item/clothing/glasses/hud/security/sunglasses, "name" = "Очки с ИЛС СБ"),
		"gloves" = list("type" = /obj/item/clothing/gloves/tackler, "name" = "Перчатки захвата"),
		"headset" = list("type" = /obj/item/radio/headset/headset_sec, "name" = "Гарнитура СБ"),
		"bowman" = list("type" = /obj/item/radio/headset/headset_sec/alt, "name" = "Защитная гарнитура"),
		"light" = list("type" = /obj/item/flashlight/seclite, "name" = "Фонарь СБ"),
		"belt" = list("type" = /obj/item/storage/belt/security/full, "name" = "Полный пояс СБ"),
		"cuffs" = list("type" = /obj/item/restraints/handcuffs, "name" = "Наручники", "cost" = 1),
		"evidence" = list("type" = /obj/item/storage/box/evidence, "name" = "Пакеты для улик", "cost" = 1),
		"flash" = list("type" = /obj/item/assembly/flash/handheld, "name" = "Вспышка", "cost" = 2),
		"pepper" = list("type" = /obj/item/reagent_containers/spray/pepper, "name" = "Перцовый баллончик", "cost" = 2),
	)

/obj/machinery/security_vendor/update_icon_state()
	if(machine_stat & BROKEN)
		icon_state = "vendor-broken"
	else
		icon_state = is_operational ? "vendor" : "vendor-off"
	return ..()

/obj/machinery/security_vendor/ui_state(mob/user)
	return GLOB.physical_state

/obj/machinery/security_vendor/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "SecurityVendor", "Снабжение СБ")
		ui.open()

/obj/machinery/security_vendor/ui_static_data(mob/user)
	var/static/list/catalog
	if(!catalog)
		catalog = list()
		for(var/id in products)
			var/list/product = products[id]
			var/obj/item/item_type = product["type"]
			catalog += list(list(
				"id" = id,
				"name" = product["name"],
				"cost" = product["cost"] || 0,
				"image" = icon2base64(icon(initial(item_type.icon), initial(item_type.icon_state), frame = 1)),
			))
	return list("products" = catalog, "maxPoints" = SECURITY_VENDOR_POINTS)

/obj/machinery/security_vendor/ui_data(mob/user)
	if(!is_operational)
		return list("status" = "offline")
	if(!is_officer(user))
		return list("status" = "denied")
	return list(
		"status" = "ready",
		"claimed" = user.mind.security_kit_claimed || list(),
		"points" = user.mind.security_kit_points,
	)

/// The assigned job includes departmental officers and cannot be borrowed with an ID.
/obj/machinery/security_vendor/proc/is_officer(mob/user)
	return ishuman(user) && istype(user.mind?.assigned_role, /datum/job/security_officer)

/obj/machinery/security_vendor/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(. || action != "vend")
		return
	var/mob/living/user = ui.user
	if(ui.src_object != src || QDELETED(user) || !is_operational || !is_officer(user) || !can_interact(user) || !user.can_perform_action(src))
		return
	var/id = params["id"]
	if(!istext(id) || !(id in products))
		return

	// Reserve before creating the item, including when two vendors have open UIs.
	var/list/product = products[id]
	var/cost = product["cost"]
	if(cost)
		if(cost > user.mind.security_kit_points)
			return
		user.mind.security_kit_points -= cost
	else
		if(id in user.mind.security_kit_claimed)
			return
		LAZYADD(user.mind.security_kit_claimed, id)

	var/item_type = product["type"]
	var/obj/item/dispensed = new item_type(drop_location())
	user.put_in_hands(dispensed)
	flick("vendor-vend", src)
	playsound(src, 'sound/machines/machine_vend.ogg', 50, TRUE, extrarange = -3)
	return TRUE

#undef SECURITY_VENDOR_POINTS
