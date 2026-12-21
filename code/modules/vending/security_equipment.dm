/obj/machinery/vending/equipment/security
	name = "\improper Security Equipment Vendor"
	desc = "A vending machine stocked with standard security officer equipment. It accepts personal security vouchers for a full set of gear, one belt, and one sidearm of choice."
	icon = 'icons/obj/machines/security_vendor.dmi'
	icon_state = "vendor"
	icon_vend = "vendor-vend"
	icon_deny = "vendor-deny"
	panel_type = "vendor-panel"
	light_mask = "vendor-light-mask"
	product_ads = "Снаряжение офицера — залог порядка!;Проверьте свой ваучер перед сменой!;Всё необходимое для службы уже здесь."
	vend_reply = "Благодарим за использование автомата снаряжения СБ!"
	circuit = /obj/item/circuitboard/machine/vendor/security_equipment
	voucher_type = /obj/item/equipment_voucher/security
	products = list(
		/obj/item/clothing/suit/armor/vest/alt/sec = 3,
		/obj/item/clothing/head/helmet/sec = 3,
		/obj/item/clothing/glasses/hud/security/sunglasses = 3,
		/obj/item/clothing/gloves/tackler = 3,
		/obj/item/radio/headset/headset_sec = 3,
		/obj/item/radio/headset/headset_sec/alt = 3,
		/obj/item/flashlight/seclite = 3,
		/obj/item/storage/belt/security/full = 3,
		/obj/item/storage/belt/security/holster/full = 3,
		/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec = 3,
		/obj/item/gun/energy/disabler = 3,
	)
	claim_groups = list(
		/obj/item/storage/belt/security/full = "belt",
		/obj/item/storage/belt/security/holster/full = "belt",
		/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec = "sidearm",
		/obj/item/gun/energy/disabler = "sidearm",
	)
	claim_group_ui = list(
		"sidearm" = list(
			"title" = "Оружие",
			"hint" = "Пистолет GP-9 или дизейблер — только один вариант на ваучер.",
			"icon" = "gun",
		),
		"belt" = list(
			"title" = "Пояс",
			"hint" = "Обычный пояс или пояс с кобурой — только один вариант на ваучер.",
			"icon" = "shield",
		),
	)
	product_ui_notes = list(
		/obj/item/storage/belt/security/full = "Полный комплект: перцовый баллон, наручники, светошумовая граната, вспышка и станбатон.",
		/obj/item/storage/belt/security/holster/full = "В базовом комплекте только заряженный станбатон. Оружие выбирается отдельно.",
		/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec = "Пистолет GP-9 и два магазина с резиновыми патронами.",
		/obj/item/gun/energy/disabler = "Энергетический дизейблер для нейтрализации цели.",
	)
	refill_canister = /obj/item/vending_refill/security_equipment
	payment_department = ACCOUNT_SEC

/obj/item/circuitboard/machine/vendor/security_equipment
	name = "Security Equipment Vendor"
	build_path = /obj/machinery/vending/equipment/security
	req_components = list(/obj/item/vending_refill/security_equipment = 1)
	all_products_free = TRUE

/obj/item/vending_refill/security_equipment
	machine_name = "Security Equipment Vendor"
	icon_state = "refill_sec"
