/datum/unit_test/equipment_voucher_claims/proc/find_record(obj/machinery/vending/equipment/vendor, typepath)
	for(var/datum/data/vending_product/record as anything in vendor.product_records)
		if(record.product_path == typepath)
			return record
	return null

/datum/unit_test/equipment_voucher_claims/proc/find_vended(typepath, mob/living/carbon/human/user, obj/machinery/vending/equipment/vendor)
	var/obj/item/vended = locate(typepath) in user.get_all_contents()
	if(vended)
		return vended
	return locate(typepath) in get_turf(vendor)

/datum/unit_test/equipment_voucher_claims/proc/find_choice_group(list/choice_groups, id)
	for(var/list/group as anything in choice_groups)
		if(group["id"] == id)
			return group
	return null

/// A physical voucher grants one claim per product group across every security vendor, including after transfer.
/datum/unit_test/equipment_voucher_claims/Run()
	var/turf/home = run_loc_floor_bottom_left
	var/obj/machinery/vending/equipment/security/first = allocate(/obj/machinery/vending/equipment/security, get_step(home, NORTH))
	var/obj/machinery/vending/equipment/security/second = allocate(/obj/machinery/vending/equipment/security, get_step(home, EAST))
	first.set_machine_stat(NONE)
	second.set_machine_stat(NONE)
	TEST_ASSERT_EQUAL(first.ui_template, "EquipmentVendor", "The equipment vendor did not select its dedicated TGUI interface.")
	var/mob/living/carbon/human/officer = allocate(/mob/living/carbon/human/consistent, home)
	var/datum/tgui/ui = allocate(/datum/tgui, officer, first, first.ui_template)
	var/datum/tgui/other_ui = allocate(/datum/tgui, officer, second, second.ui_template)
	var/datum/data/vending_product/helmet_record = find_record(first, /obj/item/clothing/head/helmet/sec)
	var/datum/data/vending_product/vest_record = find_record(second, /obj/item/clothing/suit/armor/vest/alt/sec)
	var/datum/data/vending_product/gp9_record = find_record(first, /obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec)
	var/datum/data/vending_product/disabler_record = find_record(first, /obj/item/gun/energy/disabler)
	var/datum/data/vending_product/flashlight_record = find_record(first, /obj/item/flashlight/seclite)
	var/datum/data/vending_product/belt_record = find_record(first, /obj/item/storage/belt/security/full)
	var/datum/data/vending_product/holster_record = find_record(first, /obj/item/storage/belt/security/holster/full)
	TEST_ASSERT_NOTNULL(helmet_record, "The security vendor has no helmet product.")
	TEST_ASSERT_NOTNULL(vest_record, "The security vendor has no armor product.")
	TEST_ASSERT_NOTNULL(gp9_record, "The security vendor has no GP-9 product.")
	TEST_ASSERT_NOTNULL(disabler_record, "The security vendor has no disabler product.")
	TEST_ASSERT_NOTNULL(flashlight_record, "The security vendor has no seclite product.")
	TEST_ASSERT_NOTNULL(belt_record, "The security vendor has no standard belt product.")
	TEST_ASSERT_NOTNULL(holster_record, "The security vendor has no holster belt product.")

	var/list/static_data = first.ui_static_data(officer)
	var/list/choice_groups = static_data["choice_groups"]
	TEST_ASSERT_EQUAL(length(choice_groups), 2, "The security vendor should expose two explicit choice groups.")
	var/list/sidearm_choice = find_choice_group(choice_groups, "sidearm")
	var/list/belt_choice = find_choice_group(choice_groups, "belt")
	TEST_ASSERT_NOTNULL(sidearm_choice, "The sidearm choice group was not exposed to the UI.")
	TEST_ASSERT_NOTNULL(belt_choice, "The belt choice group was not exposed to the UI.")
	TEST_ASSERT(first.get_product_ui_key(/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec) in sidearm_choice["products"], "The GP-9 case is missing from the sidearm choice.")
	TEST_ASSERT(first.get_product_ui_key(/obj/item/gun/energy/disabler) in sidearm_choice["products"], "The disabler is missing from the sidearm choice.")
	TEST_ASSERT(first.get_product_ui_key(/obj/item/storage/belt/security/full) in belt_choice["products"], "The standard belt is missing from the belt choice.")
	TEST_ASSERT(first.get_product_ui_key(/obj/item/storage/belt/security/holster/full) in belt_choice["products"], "The holster belt is missing from the belt choice.")
	var/list/static_products = list()
	for(var/list/product as anything in static_data["product_records"])
		static_products[product["path"]] = product
	TEST_ASSERT(findtext(static_products[first.get_product_ui_key(/obj/item/storage/belt/security/holster/full)]["note"] || "", "станбатон"), "The holster option did not explain its starting baton.")

	var/list/no_voucher_data = first.ui_data(officer)
	TEST_ASSERT(!no_voucher_data["voucher"]["has_voucher"], "An officer without a voucher was shown as holding one.")
	TEST_ASSERT_EQUAL(no_voucher_data["voucher"]["remaining"], 0, "An officer without a voucher had claims remaining.")
	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, first), "An officer without a voucher received equipment.")
	TEST_ASSERT_EQUAL(helmet_record.amount, 3, "A rejected claim consumed stock.")

	var/obj/item/equipment_voucher/security/voucher = allocate(/obj/item/equipment_voucher/security, officer)
	var/list/voucher_data = first.ui_data(officer)
	TEST_ASSERT(voucher_data["voucher"]["has_voucher"], "The carried voucher was not detected.")
	TEST_ASSERT_EQUAL(voucher_data["voucher"]["remaining"], 9, "A fresh voucher must allow one claim per product group.")
	TEST_ASSERT_EQUAL(voucher_data["voucher"]["total"], 9, "The security vendor should expose nine claim groups.")

	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	var/obj/item/helmet = find_vended(/obj/item/clothing/head/helmet/sec, officer, first)
	TEST_ASSERT_NOTNULL(helmet, "A valid voucher did not dispense the helmet.")
	TEST_ASSERT_EQUAL(helmet_record.amount, 2, "Vending did not consume stock.")
	var/helmet_group = first.get_claim_group(/obj/item/clothing/head/helmet/sec)
	TEST_ASSERT_EQUAL(voucher.claimed_groups[helmet_group], /obj/item/clothing/head/helmet/sec, "The voucher did not record the chosen helmet.")
	qdel(helmet)

	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, first), "The same voucher claimed a second helmet.")
	TEST_ASSERT_EQUAL(helmet_record.amount, 2, "A duplicate claim consumed stock.")
	var/list/claimed_data = first.ui_data(officer)
	TEST_ASSERT(claimed_data["stock"][first.get_product_ui_key(/obj/item/clothing/head/helmet/sec)]["claimed"], "The issued item was not marked as claimed.")
	TEST_ASSERT_EQUAL(claimed_data["voucher"]["remaining"], 8, "Claiming a helmet did not reduce remaining claims.")

	var/datum/data/vending_product/second_helmet = find_record(second, /obj/item/clothing/head/helmet/sec)
	second.ui_act("vend", list("ref" = REF(second_helmet)), other_ui, other_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, second), "A second vendor duplicated a claimed item.")
	second.ui_act("vend", list("ref" = REF(vest_record)), other_ui, other_ui.state)
	var/obj/item/vest = find_vended(/obj/item/clothing/suit/armor/vest/alt/sec, officer, second)
	TEST_ASSERT_NOTNULL(vest, "A second vendor did not accept the shared voucher.")
	qdel(vest)

	first.ui_act("vend", list("ref" = REF(gp9_record)), ui, ui.state)
	var/obj/item/guncase = find_vended(/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec, officer, first)
	TEST_ASSERT_NOTNULL(guncase, "A valid voucher did not dispense the GP-9 case.")
	qdel(guncase)

	first.ui_act("vend", list("ref" = REF(disabler_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/gun/energy/disabler, officer, first), "One voucher claimed both sidearm options.")
	TEST_ASSERT_EQUAL(disabler_record.amount, 3, "The rejected sidearm claim consumed stock.")
	var/datum/data/vending_product/second_disabler = find_record(second, /obj/item/gun/energy/disabler)
	second.ui_act("vend", list("ref" = REF(second_disabler)), other_ui, other_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/gun/energy/disabler, officer, second), "The second vendor allowed the alternate sidearm.")
	var/list/sidearm_stock = first.ui_data(officer)["stock"]
	TEST_ASSERT(sidearm_stock[first.get_product_ui_key(/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec)]["claimed"], "The chosen sidearm was not marked as issued.")
	TEST_ASSERT(sidearm_stock[first.get_product_ui_key(/obj/item/gun/energy/disabler)]["unavailable"], "The alternate sidearm was not marked as unavailable.")
	TEST_ASSERT_EQUAL(first.ui_data(officer)["voucher"]["remaining"], 6, "Claiming the sidearm did not reduce remaining claims.")

	first.ui_act("vend", list("ref" = REF(holster_record)), ui, ui.state)
	var/obj/item/storage/belt/security/holster/full/holster_belt = find_vended(/obj/item/storage/belt/security/holster/full, officer, first)
	TEST_ASSERT_NOTNULL(holster_belt, "A valid voucher did not dispense the holster belt.")
	TEST_ASSERT_EQUAL(length(holster_belt.contents), 1, "The issued holster belt should start with only one item.")
	TEST_ASSERT(istype(holster_belt.contents[1], /obj/item/melee/baton/security/loaded), "The holster belt did not start with a loaded stun baton.")
	qdel(holster_belt)

	first.ui_act("vend", list("ref" = REF(belt_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/storage/belt/security/full, officer, first), "One voucher claimed both belt options.")
	TEST_ASSERT_EQUAL(belt_record.amount, 3, "The rejected belt claim consumed stock.")
	var/datum/data/vending_product/second_belt = find_record(second, /obj/item/storage/belt/security/full)
	second.ui_act("vend", list("ref" = REF(second_belt)), other_ui, other_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/storage/belt/security/full, officer, second), "A second vendor allowed the alternate belt.")
	var/list/belt_stock = first.ui_data(officer)["stock"]
	TEST_ASSERT(belt_stock[first.get_product_ui_key(/obj/item/storage/belt/security/holster/full)]["claimed"], "The chosen belt was not marked as issued.")
	TEST_ASSERT(belt_stock[first.get_product_ui_key(/obj/item/storage/belt/security/full)]["unavailable"], "The alternate belt was not marked as unavailable.")
	TEST_ASSERT_EQUAL(first.ui_data(officer)["voucher"]["remaining"], 5, "Claiming the belt did not reduce remaining claims.")

	var/mob/living/carbon/human/colleague = allocate(/mob/living/carbon/human/consistent, home)
	var/datum/tgui/colleague_ui = allocate(/datum/tgui, colleague, first, first.ui_template)
	voucher.forceMove(colleague)
	TEST_ASSERT_EQUAL(voucher.loc, colleague, "The voucher was not transferred.")
	first.ui_act("vend", list("ref" = REF(helmet_record)), colleague_ui, colleague_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, colleague, first), "Transferred voucher lost a previous claim.")
	first.ui_act("vend", list("ref" = REF(disabler_record)), colleague_ui, colleague_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/gun/energy/disabler, colleague, first), "Transferred voucher lost its sidearm choice.")
	first.ui_act("vend", list("ref" = REF(flashlight_record)), colleague_ui, colleague_ui.state)
	var/obj/item/flashlight = find_vended(/obj/item/flashlight/seclite, colleague, first)
	TEST_ASSERT_NOTNULL(flashlight, "The recipient could not claim a remaining voucher item.")
	TEST_ASSERT_EQUAL(voucher.claimed_groups[first.get_claim_group(/obj/item/flashlight/seclite)], /obj/item/flashlight/seclite, "The voucher did not record the new claim after transfer.")
	qdel(flashlight)

/datum/unit_test/equipment_voucher_dispense_order
	var/obj/item/equipment_voucher/security/voucher
	var/group
	var/claimed_during_dispense = FALSE

/datum/unit_test/equipment_voucher_dispense_order/proc/on_vending_dispensed(datum/source, obj/item/vended_item)
	claimed_during_dispense = voucher.has_claimed(group)

/// A voucher is validated before dispensing and only marked after the item was issued.
/datum/unit_test/equipment_voucher_dispense_order/Run()
	var/turf/home = run_loc_floor_bottom_left
	var/obj/machinery/vending/equipment/security/vendor = allocate(/obj/machinery/vending/equipment/security, get_step(home, NORTH))
	vendor.set_machine_stat(NONE)
	var/mob/living/carbon/human/officer = allocate(/mob/living/carbon/human/consistent, home)
	voucher = allocate(/obj/item/equipment_voucher/security, officer)
	var/datum/data/vending_product/helmet_record
	for(var/datum/data/vending_product/record as anything in vendor.product_records)
		if(record.product_path == /obj/item/clothing/head/helmet/sec)
			helmet_record = record
			break
	TEST_ASSERT_NOTNULL(helmet_record, "The security vendor has no helmet product.")
	group = vendor.get_claim_group(helmet_record.product_path)
	var/datum/tgui/ui = allocate(/datum/tgui, officer, vendor, "Vending")
	RegisterSignal(vendor, COMSIG_VENDING_DISPENSED, PROC_REF(on_vending_dispensed))
	vendor.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	UnregisterSignal(vendor, COMSIG_VENDING_DISPENSED)
	TEST_ASSERT(!claimed_during_dispense, "The voucher was marked before the item finished dispensing.")
	TEST_ASSERT(voucher.has_claimed(group), "The voucher was not marked after dispensing.")
