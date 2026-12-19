/datum/unit_test/security_vendor_claims/proc/find_record(obj/machinery/vending/equipment/vendor, typepath)
	for(var/datum/data/vending_product/record as anything in vendor.product_records)
		if(record.product_path == typepath)
			return record
	return null

/datum/unit_test/security_vendor_claims/proc/find_vended(typepath, mob/living/carbon/human/user, obj/machinery/vending/equipment/vendor)
	var/obj/item/vended = locate(typepath) in user.get_all_contents()
	if(vended)
		return vended
	return locate(typepath) in get_turf(vendor)

/// A physical voucher allows one claim per product group across every security vendor.
/datum/unit_test/security_vendor_claims/Run()
	var/turf/home = run_loc_floor_bottom_left
	var/turf/vendor_turf = get_step(home, NORTH)
	var/obj/machinery/vending/equipment/security/first = allocate(/obj/machinery/vending/equipment/security, vendor_turf)
	var/obj/machinery/vending/equipment/security/second = allocate(/obj/machinery/vending/equipment/security, get_step(home, EAST))
	first.set_machine_stat(NONE)
	second.set_machine_stat(NONE)
	var/mob/living/carbon/human/officer = allocate(/mob/living/carbon/human/consistent, home)
	officer.mind_initialize()
	officer.mind.set_assigned_role(SSjob.get_job(JOB_SECURITY_OFFICER))
	var/datum/tgui/ui = allocate(/datum/tgui, officer, first, "Vending")
	var/datum/tgui/other_ui = allocate(/datum/tgui, officer, second, "Vending")
	var/datum/data/vending_product/helmet_record = find_record(first, /obj/item/clothing/head/helmet/sec)
	var/datum/data/vending_product/vest_record = find_record(second, /obj/item/clothing/suit/armor/vest/alt/sec)
	var/datum/data/vending_product/gp9_record = find_record(first, /obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec)
	var/datum/data/vending_product/disabler_record = find_record(first, /obj/item/gun/energy/disabler)
	TEST_ASSERT_NOTNULL(helmet_record, "The security vendor has no helmet product")
	TEST_ASSERT_NOTNULL(vest_record, "The security vendor has no armor product")
	TEST_ASSERT_NOTNULL(gp9_record, "The security vendor has no GP-9 product")
	TEST_ASSERT_NOTNULL(disabler_record, "The security vendor has no disabler product")

	var/list/no_voucher_data = first.ui_data(officer)
	TEST_ASSERT(!no_voucher_data["voucher"]["has_voucher"], "An officer without a voucher was shown as holding one")
	TEST_ASSERT_EQUAL(no_voucher_data["voucher"]["remaining"], 0, "An officer without a voucher had claims remaining")
	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, first), "An officer without a voucher received equipment")
	TEST_ASSERT_EQUAL(helmet_record.amount, 3, "A rejected claim consumed stock")

	allocate(/obj/item/equipment_voucher/security, officer)
	var/list/voucher_data = first.ui_data(officer)
	TEST_ASSERT(voucher_data["voucher"]["has_voucher"], "The carried voucher was not detected")
	TEST_ASSERT_EQUAL(voucher_data["voucher"]["remaining"], 9, "A fresh voucher must allow one claim per product group")
	TEST_ASSERT_EQUAL(voucher_data["voucher"]["total"], 9, "The security vendor should expose nine claim groups")
	var/list/helmet_stock = voucher_data["stock"][first.get_product_ui_key(/obj/item/clothing/head/helmet/sec)]
	TEST_ASSERT(!helmet_stock["claimed"], "An unclaimed product was marked as issued")

	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	var/obj/item/helmet = find_vended(/obj/item/clothing/head/helmet/sec, officer, first)
	TEST_ASSERT_NOTNULL(helmet, "A valid voucher did not dispense the helmet")
	TEST_ASSERT_EQUAL(helmet_record.amount, 2, "Vending did not consume stock")
	qdel(helmet)

	first.ui_act("vend", list("ref" = REF(helmet_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, first), "The same voucher claimed a second helmet")
	TEST_ASSERT_EQUAL(helmet_record.amount, 2, "A duplicate claim consumed stock")
	var/list/claimed_data = first.ui_data(officer)
	TEST_ASSERT(claimed_data["stock"][first.get_product_ui_key(/obj/item/clothing/head/helmet/sec)]["claimed"], "The issued item was not marked as claimed")
	TEST_ASSERT_EQUAL(claimed_data["voucher"]["remaining"], 8, "Claiming a helmet did not reduce remaining claims")

	second.ui_act("vend", list("ref" = REF(find_record(second, /obj/item/clothing/head/helmet/sec))), other_ui, other_ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/clothing/head/helmet/sec, officer, second), "A second vendor duplicated a claimed item")
	second.ui_act("vend", list("ref" = REF(vest_record)), other_ui, other_ui.state)
	var/obj/item/vest = find_vended(/obj/item/clothing/suit/armor/vest/alt/sec, officer, second)
	TEST_ASSERT_NOTNULL(vest, "A second vendor did not accept the shared voucher")
	qdel(vest)

	first.ui_act("vend", list("ref" = REF(gp9_record)), ui, ui.state)
	var/obj/item/guncase = find_vended(/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec, officer, first)
	TEST_ASSERT_NOTNULL(guncase, "A valid voucher did not dispense the GP-9")
	TEST_ASSERT_NOTNULL(locate(/obj/item/gun/ballistic/automatic/pistol/gp9/sec) in guncase, "The GP-9 case did not contain the security pistol")
	qdel(guncase)

	first.ui_act("vend", list("ref" = REF(disabler_record)), ui, ui.state)
	TEST_ASSERT_NULL(find_vended(/obj/item/gun/energy/disabler, officer, first), "One voucher claimed both sidearm options")
	TEST_ASSERT_EQUAL(disabler_record.amount, 3, "The rejected sidearm claim consumed stock")
	var/list/sidearm_stock = first.ui_data(officer)["stock"]
	TEST_ASSERT(sidearm_stock[first.get_product_ui_key(/obj/item/storage/toolbox/guncase/ntcase/pistol/gp9/sec)]["claimed"], "The chosen sidearm was not marked as issued")
	TEST_ASSERT(sidearm_stock[first.get_product_ui_key(/obj/item/gun/energy/disabler)]["unavailable"], "The alternate sidearm was not marked as unavailable")
	TEST_ASSERT(!sidearm_stock[first.get_product_ui_key(/obj/item/gun/energy/disabler)]["claimed"], "The alternate sidearm was marked as issued")

	var/mob/living/carbon/human/colleague = allocate(/mob/living/carbon/human/consistent, home)
	colleague.mind_initialize()
	allocate(/obj/item/equipment_voucher/security, colleague)
	var/datum/tgui/colleague_ui = allocate(/datum/tgui, colleague, first, "Vending")
	first.ui_act("vend", list("ref" = REF(disabler_record)), colleague_ui, colleague_ui.state)
	var/obj/item/disabler = find_vended(/obj/item/gun/energy/disabler, colleague, first)
	TEST_ASSERT_NOTNULL(disabler, "A colleague could not claim the remaining sidearm option")
	qdel(disabler)

	var/obj/item/vending_refill/security_equipment/canister = allocate(/obj/item/vending_refill/security_equipment)
	var/restocked = first.restock(canister)
	TEST_ASSERT(restocked > 0, "The security equipment refill did not restore depleted stock")
	TEST_ASSERT_EQUAL(helmet_record.amount, helmet_record.max_amount, "The refill did not restore the helmet stock")
	TEST_ASSERT_EQUAL(gp9_record.amount, gp9_record.max_amount, "The refill did not restore the GP-9 stock")

	var/obj/machinery/vending/equipment/security/breakable = allocate(/obj/machinery/vending/equipment/security, get_step(home, WEST))
	breakable.set_machine_stat(NONE)
	for(var/datum/data/vending_product/record as anything in breakable.product_records)
		record.amount = 0
	var/datum/data/vending_product/dropped_record = find_record(breakable, /obj/item/clothing/suit/armor/vest/alt/sec)
	dropped_record.amount = 1
	TEST_ASSERT(breakable.atom_break(BRUTE), "Breaking a security equipment vendor did not succeed")
	TEST_ASSERT_NOTNULL(locate(/obj/item/clothing/suit/armor/vest/alt/sec) in range(1, breakable), "A broken security vendor did not drop its stock")

/// The standard locker contents stay available while officers no longer spawn with sidearm beacons.
/datum/unit_test/security_vendor_catalogue/Run()
	var/obj/structure/closet/secure_closet/security/sec/locker = allocate(/obj/structure/closet/secure_closet/security/sec)
	locker.PopulateContents()
	var/obj/machinery/vending/equipment/security/vendor = allocate(/obj/machinery/vending/equipment/security)
	for(var/obj/item/item as anything in locker)
		TEST_ASSERT(item.type in vendor.products, "The security equipment vendor is missing locker item [item.type]")

	var/list/static_data = vendor.ui_static_data(null)
	for(var/list/product as anything in static_data["product_records"])
		TEST_ASSERT(length(product["icon"]), "Product [product["name"]] did not expose its DMI file")
		TEST_ASSERT(length(product["icon_state"]), "Product [product["name"]] did not expose its DMI state")
		TEST_ASSERT(icon_exists(product["icon"], product["icon_state"]), "Product [product["name"]] has an invalid DMI icon state")

	var/mob/living/carbon/human/officer = allocate(/mob/living/carbon/human/consistent)
	officer.equipOutfit(/datum/outfit/job/security)
	TEST_ASSERT(locate(/obj/item/equipment_voucher/security) in officer.back, "A security officer did not spawn with a security equipment voucher")
	TEST_ASSERT_NULL(locate(/obj/item/choice_beacon/weapon) in officer.get_all_contents(), "A security officer still spawned with a weapon beacon")
	TEST_ASSERT_NULL(officer.s_store, "A security officer still spawned with a sidearm")

	var/mob/living/carbon/human/pilot = allocate(/mob/living/carbon/human/consistent)
	pilot.equipOutfit(/datum/outfit/job/security/spacepod_pilot)
	TEST_ASSERT(locate(/obj/item/equipment_voucher/security) in pilot.back, "A spacepod pilot did not spawn with a security equipment voucher")
	TEST_ASSERT_NULL(locate(/obj/item/choice_beacon/weapon) in pilot.get_all_contents(), "A spacepod pilot still spawned with a weapon beacon")
