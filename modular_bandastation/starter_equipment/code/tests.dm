/datum/unit_test/starter_equipment_profiles

/datum/unit_test/starter_equipment_profiles/proc/profile_has(datum/starter_equipment_profile/profile, item_path)
	for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
		if(entry.path == item_path)
			return TRUE
	return FALSE

/datum/unit_test/starter_equipment_profiles/Run()
	TEST_ASSERT(length(GLOB.starter_equipment_profiles) > 0, "No starter equipment profiles were registered.")

	var/list/profiles_with_vendors = list()
	for(var/vendor_type in typesof(/obj/machinery/vending/starter_equipment))
		var/obj/machinery/vending/starter_equipment/vendor = vendor_type
		var/icon_file = initial(vendor.icon)
		var/icon_state = initial(vendor.icon_state)
		TEST_ASSERT(icon_file && icon_state, "[vendor_type] has no starter vendor sprite.")
		TEST_ASSERT(icon_exists(icon_file, icon_state), "[vendor_type] missing icon state [icon_state].")
		TEST_ASSERT(icon_exists(icon_file, "[icon_state]-off"), "[vendor_type] missing icon state [icon_state]-off.")
		TEST_ASSERT(icon_exists(icon_file, "[icon_state]-broken"), "[vendor_type] missing icon state [icon_state]-broken.")
		TEST_ASSERT(icon_exists(icon_file, initial(vendor.panel_type)), "[vendor_type] missing panel overlay state.")
		var/profile_type = initial(vendor.profile_type)
		if(profile_type)
			profiles_with_vendors[profile_type] = TRUE

	for(var/profile_type in GLOB.starter_equipment_profiles)
		var/datum/starter_equipment_profile/profile = GLOB.starter_equipment_profiles[profile_type]
		TEST_ASSERT_NOTNULL(profile.job_type, "[profile_type] has no job type.")
		TEST_ASSERT(profile.points > 0, "[profile_type] has no starting equipment points.")
		TEST_ASSERT(length(profile.entries) > 0, "[profile_type] has no equipment entries.")
		TEST_ASSERT(profiles_with_vendors[profile_type], "[profile_type] has no vending machine subtype.")
		TEST_ASSERT_EQUAL(length(profile.entries), length(profile.entries_by_id), "[profile_type] has duplicate entry identifiers.")

		var/list/stock_keys = list()
		var/mandatory_count = 0
		var/extra_count = 0
		for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
			TEST_ASSERT(ispath(entry.path, /obj/item), "[profile_type] contains invalid item path [entry.path].")
			TEST_ASSERT(profile.entries_by_id[entry.id] == entry, "[profile_type] did not index [entry.id].")
			var/stock_key = starter_equipment_stock_key(entry.path)
			TEST_ASSERT(isnull(stock_keys[stock_key]), "[profile_type] contains duplicate stock key [stock_key].")
			stock_keys[stock_key] = TRUE
			switch(entry.kind)
				if("mandatory")
					mandatory_count++
					TEST_ASSERT_EQUAL(entry.cost, 0, "[profile_type] made mandatory item [entry.path] paid.")
				if("choice")
					TEST_ASSERT_EQUAL(entry.cost, 0, "[profile_type] made choice [entry.path] paid.")
					TEST_ASSERT_NOTNULL(profile.choice_limits[entry.group_id], "[profile_type] choice [entry.path] has no group limit.")
				if("extra")
					extra_count++
					TEST_ASSERT(entry.cost > 0, "[profile_type] made extra item [entry.path] free.")
				else
					TEST_FAIL("[profile_type] entry [entry.path] has invalid kind [entry.kind].")
		TEST_ASSERT(mandatory_count > 0, "[profile_type] has no mandatory equipment.")
		TEST_ASSERT(extra_count > 0, "[profile_type] has no extra equipment.")

	var/datum/starter_equipment_profile/security = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/security_officer]
	TEST_ASSERT(profile_has(security, /obj/item/clothing/glasses/hud/security/sunglasses), "Security profile lost its HUD glasses.")
	TEST_ASSERT(profile_has(security, /obj/item/flashlight/seclite), "Security profile lost its seclite.")
	TEST_ASSERT(profile_has(security, /obj/item/storage/belt/security/full), "Security profile lost its security belt.")
	TEST_ASSERT(!profile_has(security, /obj/item/clothing/suit/armor/vest/alt/sec), "Security profile duplicated spawned armor.")
	TEST_ASSERT(!profile_has(security, /obj/item/clothing/head/helmet/sec), "Security profile duplicated the spawned helmet.")
	TEST_ASSERT(!profile_has(security, /obj/item/choice_beacon/weapon/security_pistol), "Security profile duplicated the spawned sidearm beacon.")

	var/datum/starter_equipment_profile/engineer = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/station_engineer]
	TEST_ASSERT(profile_has(engineer, /obj/item/clothing/glasses/meson/engine), "Engineer profile lost meson goggles.")
	TEST_ASSERT(profile_has(engineer, /obj/item/clothing/suit/armor/vest), "Engineer profile lost its armor vest.")
	TEST_ASSERT(profile_has(engineer, /obj/item/storage/toolbox/mechanical), "Engineer profile lost its toolbox.")
	TEST_ASSERT(profile_has(engineer, /obj/item/holosign_creator/engineering), "Engineer profile lost its holosign creator.")
	TEST_ASSERT(!profile_has(engineer, /obj/item/storage/belt/utility/full/engi), "Engineer profile duplicated the spawned toolbelt.")

	var/datum/starter_equipment_profile/atmos = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/atmospheric_technician]
	TEST_ASSERT(profile_has(atmos, /obj/item/pipe_dispenser), "Atmos profile lost its pipe dispenser.")
	TEST_ASSERT(profile_has(atmos, /obj/item/clothing/suit/utility/fire/atmos), "Atmos profile lost its fire suit.")
	TEST_ASSERT(profile_has(atmos, /obj/item/clothing/glasses/meson/engine), "Atmos profile lost meson goggles.")
	TEST_ASSERT(profile_has(atmos, /obj/item/clothing/gloves/atmos), "Atmos profile lost atmos gloves.")
	TEST_ASSERT(!profile_has(atmos, /obj/item/storage/belt/utility/atmostech), "Atmos profile duplicated the spawned toolbelt.")

	var/datum/starter_equipment_profile/doctor = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/medical_doctor]
	TEST_ASSERT(profile_has(doctor, /obj/item/defibrillator/loaded), "Medical doctor profile lost the defibrillator.")
	TEST_ASSERT(profile_has(doctor, /obj/item/clothing/glasses/hud/health), "Medical doctor profile lost the health HUD.")
	TEST_ASSERT(profile_has(doctor, /obj/item/storage/belt/medical), "Medical doctor profile lost the medical belt choice.")
	TEST_ASSERT(profile_has(doctor, /obj/item/clothing/gloves/latex/nitrile), "Medical doctor profile lost nitrile gloves.")
	TEST_ASSERT(!profile_has(doctor, /obj/item/clothing/under/rank/medical/doctor), "Medical doctor profile duplicated the spawned uniform.")

	var/datum/starter_equipment_profile/paramedic = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/paramedic]
	TEST_ASSERT(profile_has(paramedic, /obj/item/storage/medkit/emergency), "Paramedic profile lost the emergency medkit.")
	TEST_ASSERT(profile_has(paramedic, /obj/item/pinpointer/crew), "Paramedic profile lost the crew pinpointer.")
	TEST_ASSERT(!profile_has(paramedic, /obj/item/storage/belt/medical/paramedic), "Paramedic profile duplicated the spawned belt.")

/datum/unit_test/starter_equipment_grants

/datum/unit_test/starter_equipment_grants/proc/make_crew(datum/job/job, list/access)
	var/mob/living/carbon/human/crew = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	crew.mind_initialize()
	crew.mind.set_assigned_role(job)

	var/obj/item/clothing/under/color/grey/uniform = allocate(/obj/item/clothing/under/color/grey)
	TEST_ASSERT(crew.equip_to_slot_if_possible(uniform, ITEM_SLOT_ICLOTHING), "Could not equip a test uniform.")
	var/obj/item/card/id/advanced/card = allocate(/obj/item/card/id/advanced)
	card.registered_name = crew.real_name
	card.access = access.Copy()
	TEST_ASSERT(crew.equip_to_slot_if_possible(card, ITEM_SLOT_ID), "Could not equip a test ID card.")
	return crew

/datum/unit_test/starter_equipment_grants/proc/count_item_type(mob/living/carbon/human/user, item_path)
	var/count = 0
	var/turf/user_turf = get_turf(user)
	var/list/nearby = user.get_all_contents()
	nearby += user_turf.contents
	for(var/atom/movable/thing in nearby)
		if(isnull(thing) || QDELETED(thing))
			continue
		if(istype(thing, item_path))
			count++
	return count

/datum/unit_test/starter_equipment_grants/proc/count_nearby(mob/living/carbon/human/user, turf/floor)
	var/list/seen = list()
	var/turf/user_turf = get_turf(user)
	var/list/nearby = user.get_all_contents()
	nearby += user_turf.contents
	nearby += floor.contents
	for(var/atom/movable/thing in nearby)
		if(isnull(thing) || QDELETED(thing))
			continue
		seen[thing] = TRUE
	return length(seen)

/datum/unit_test/starter_equipment_grants/proc/find_entry(datum/starter_equipment_profile/profile, kind, group_id = null)
	for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
		if(entry.kind != kind)
			continue
		if(!isnull(group_id) && entry.group_id != group_id)
			continue
		return entry
	return null

/datum/unit_test/starter_equipment_grants/Run()
	var/datum/job/officer_job = SSjob.get_job_type(/datum/job/security_officer)
	var/datum/job/engineer_job = SSjob.get_job_type(/datum/job/station_engineer)
	TEST_ASSERT_NOTNULL(officer_job, "Security officer job is unavailable.")
	TEST_ASSERT_NOTNULL(engineer_job, "Station engineer job is unavailable.")

	var/mob/living/carbon/human/first = make_crew(officer_job, list(ACCESS_SECURITY, ACCESS_BRIG))
	var/mob/living/carbon/human/second = make_crew(officer_job, list(ACCESS_SECURITY, ACCESS_BRIG))
	var/turf/vendor_turf = get_step(run_loc_floor_bottom_left, EAST)
	TEST_ASSERT_NOTNULL(vendor_turf, "Test map has no free turf for the vendor.")

	var/obj/machinery/vending/starter_equipment/security_officer/vendor = allocate(/obj/machinery/vending/starter_equipment/security_officer, vendor_turf)
	vendor.use_power = NO_POWER_USE
	vendor.set_machine_stat(NONE)
	vendor.set_is_operational(TRUE)
	TEST_ASSERT(vendor.is_operational, "Starter vendor failed to become operational.")
	TEST_ASSERT_EQUAL(length(vendor.product_records), 0, "Starter vendor created a shared stock inventory.")
	TEST_ASSERT(!vendor.tiltable, "Starter vendor can be tilted for freebies.")
	TEST_ASSERT_NULL(vendor.refill_canister, "Starter vendor can be restocked from a shared canister.")
	TEST_ASSERT(!vendor.all_products_free, "Starter vendor was marked as an all-products-free machine.")

	var/datum/starter_equipment_profile/profile = GLOB.starter_equipment_profiles[/datum/starter_equipment_profile/security_officer]
	TEST_ASSERT_NOTNULL(profile, "Security profile is missing.")
	var/datum/starter_equipment_state/first_state = get_starter_equipment_state(first.mind, profile)
	TEST_ASSERT_NOTNULL(first_state, "First crew member has no equipment entitlement.")
	TEST_ASSERT_EQUAL(first_state.points, profile.points, "First crew member has wrong starting points.")

	var/list/static_data = vendor.ui_static_data(first)
	TEST_ASSERT_EQUAL(length(static_data["product_records"]), length(profile.entries), "Vendor UI did not expose the full profile.")
	TEST_ASSERT_EQUAL(static_data["all_products_free"], FALSE, "Starter vendor UI did not enable personal cost display.")
	var/list/initial_data = vendor.ui_data(first)
	TEST_ASSERT_EQUAL(initial_data["user"]["cash"], profile.points, "Vendor UI did not show personal points.")

	var/datum/tgui/first_ui = allocate(/datum/tgui, first, vendor, "Vending")
	var/datum/tgui/second_ui = allocate(/datum/tgui, second, vendor, "Vending")

	var/datum/starter_equipment_entry/mandatory = find_entry(profile, "mandatory")
	TEST_ASSERT_NOTNULL(mandatory, "Security profile has no mandatory entry.")
	var/before = count_item_type(first, mandatory.path)
	TEST_ASSERT(vendor.ui_act("vend", list("ref" = mandatory.id), first_ui, first_ui.state), "Valid mandatory vend was not handled.")
	var/after = count_item_type(first, mandatory.path)
	TEST_ASSERT_EQUAL(after, before + 1, "Mandatory item was not dispensed.")
	TEST_ASSERT(first_state.claimed_mandatory[mandatory.id], "Mandatory claim was not recorded.")

	TEST_ASSERT(vendor.ui_act("vend", list("ref" = mandatory.id), first_ui, first_ui.state), "Repeated mandatory vend was not handled.")
	TEST_ASSERT_EQUAL(count_item_type(first, mandatory.path), after, "Mandatory item was dispensed twice to the same character.")

	var/datum/starter_equipment_state/second_state = get_starter_equipment_state(second.mind, profile)
	TEST_ASSERT_NOTNULL(second_state, "Second crew member has no equipment entitlement.")
	TEST_ASSERT_NOTEQUAL(second_state, first_state, "Two crew members share one equipment entitlement.")
	var/changed_second_before = count_item_type(second, mandatory.path)
	TEST_ASSERT(vendor.ui_act("vend", list("ref" = mandatory.id), second_ui, second_ui.state), "Second character could not claim the same mandatory item.")
	TEST_ASSERT_EQUAL(count_item_type(second, mandatory.path), changed_second_before + 1, "Second character received no fresh mandatory item.")
	TEST_ASSERT(second_state.claimed_mandatory[mandatory.id], "Second character did not receive an independent mandatory claim.")

	var/mob/living/carbon/human/wrong_job = make_crew(engineer_job, list(ACCESS_SECURITY, ACCESS_BRIG))
	var/wrong_before = count_item_type(wrong_job, mandatory.path)
	TEST_ASSERT(!vendor.can_use_starter_equipment(wrong_job, FALSE), "Wrong job passed the machine's profession check.")
	var/datum/tgui/wrong_ui = allocate(/datum/tgui, wrong_job, vendor, "Vending")
	vendor.ui_act("vend", list("ref" = mandatory.id), wrong_ui, wrong_ui.state)
	TEST_ASSERT_EQUAL(count_item_type(wrong_job, mandatory.path), wrong_before, "Wrong job received an item through ui_act.")

	var/datum/starter_equipment_entry/choice_a = find_entry(profile, "choice")
	TEST_ASSERT_NOTNULL(choice_a, "Security profile has no choice entries.")
	var/datum/starter_equipment_entry/choice_b = null
	for(var/datum/starter_equipment_entry/entry as anything in profile.entries)
		if(entry.kind == "choice" && entry.group_id == choice_a.group_id && entry.id != choice_a.id)
			choice_b = entry
			break
	TEST_ASSERT_NOTNULL(choice_b, "Security choice group has only one option.")

	var/choice_before = count_item_type(first, choice_a.path)
	vendor.ui_act("vend", list("ref" = choice_a.id), first_ui, first_ui.state)
	TEST_ASSERT_EQUAL(count_item_type(first, choice_a.path), choice_before + 1, "Free choice was not dispensed.")
	vendor.ui_act("vend", list("ref" = choice_b.id), first_ui, first_ui.state)
	TEST_ASSERT_EQUAL(count_item_type(first, choice_a.path), choice_before + 1, "Choice limit allowed two alternatives from one group.")
	TEST_ASSERT_EQUAL(count_item_type(first, choice_b.path), 0, "A second alternative from one choice group was dispensed.")
	TEST_ASSERT_EQUAL(first_state.points, profile.points, "Free choice consumed equipment points.")

	var/datum/starter_equipment_entry/extra = find_entry(profile, "extra")
	TEST_ASSERT_NOTNULL(extra, "Security profile has no extra entry.")
	var/points_before_extra = first_state.points
	var/extra_before = count_item_type(first, extra.path)
	vendor.ui_act("vend", list("ref" = extra.id), first_ui, first_ui.state)
	TEST_ASSERT_EQUAL(first_state.points, points_before_extra - extra.cost, "Extra item did not deduct its cost.")
	TEST_ASSERT(count_item_type(first, extra.path) > extra_before, "Extra item was not dispensed.")

	var/guard = 0
	while(first_state.points >= extra.cost && guard++ < 20)
		vendor.ui_act("vend", list("ref" = extra.id), first_ui, first_ui.state)
	TEST_ASSERT(first_state.points < extra.cost, "Extra purchases did not stop at the point balance.")
	TEST_ASSERT(first_state.points >= 0, "Equipment points became negative.")
	var/unaffordable_before = count_item_type(first, extra.path)
	vendor.ui_act("vend", list("ref" = extra.id), first_ui, first_ui.state)
	TEST_ASSERT_EQUAL(count_item_type(first, extra.path), unaffordable_before, "An unaffordable extra was dispensed.")

	vendor.scan_id = FALSE
	TEST_ASSERT(!vendor.emag_act(first, null), "Starter vendor accepted an emag.")
	TEST_ASSERT(!(vendor.obj_flags & EMAGGED), "Starter vendor retained the emag flag.")
	vendor.obj_flags |= EMAGGED
	var/wrong_after = count_item_type(wrong_job, mandatory.path)
	wrong_ui = allocate(/datum/tgui, wrong_job, vendor, "Vending")
	vendor.ui_act("vend", list("ref" = mandatory.id), wrong_ui, wrong_ui.state)
	TEST_ASSERT_EQUAL(count_item_type(wrong_job, mandatory.path), wrong_after, "Wire or emag state bypassed the job check.")

	var/tamper_before = count_nearby(first, vendor_turf)
	TEST_ASSERT(!vendor.throw_item(), "Starter vendor threw an item from a shared inventory.")
	vendor.atom_break(MELEE)
	TEST_ASSERT_EQUAL(length(vendor.product_records), 0, "Breaking the vendor created a physical inventory.")
	TEST_ASSERT_EQUAL(count_nearby(first, vendor_turf), tamper_before, "Breaking the vendor dispensed equipment.")
	TEST_ASSERT_EQUAL(vendor.ui_data(first)["user"]["cash"], first_state.points, "Personal points changed during tampering.")
