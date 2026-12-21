/// Test storage datums
/datum/unit_test/storage

/datum/unit_test/storage/Run()
	var/obj/item/big_thing = allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)
	big_thing.w_class = WEIGHT_CLASS_BULKY
	var/obj/item/small_thing =  allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)
	small_thing.w_class = WEIGHT_CLASS_SMALL

	var/obj/item/storage/backpack/storage_item =  allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)

	storage_item.atom_storage.attempt_insert(big_thing)
	TEST_ASSERT_NOTEQUAL(big_thing.loc, storage_item, "A bulky item should have failed to insert into a backpack")

	storage_item.atom_storage.attempt_insert(small_thing)
	TEST_ASSERT_EQUAL(small_thing.loc, storage_item, "A small item should have successfully inserted into a backpack")

	small_thing.update_weight_class(WEIGHT_CLASS_NORMAL)
	TEST_ASSERT_EQUAL(small_thing.loc, storage_item, "A small item changed into normal size should not have ejected from the backpack")

	small_thing.update_weight_class(WEIGHT_CLASS_BULKY)
	TEST_ASSERT_NOTEQUAL(small_thing.loc, storage_item, "A small item changed back into bulky size should have ejected from the backpack")

/datum/unit_test/common_item_inserting

/datum/unit_test/common_item_inserting/Run()
	var/obj/item/storage/backpack/bag = allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)
	var/mob/living/carbon/human/consistent/dummy = allocate(__IMPLIED_TYPE__, run_loc_floor_bottom_left)
	bag.atom_storage.max_slots = INFINITY
	bag.atom_storage.max_total_storage = INFINITY

	var/list/common_noncombat_insertion_items = list(
		/obj/item/rag,
		/obj/item/soap,
		/obj/item/card/emag,
		/obj/item/detective_scanner,
	)

	dummy.set_combat_mode(TRUE)
	for(var/item_type in common_noncombat_insertion_items)
		var/obj/item/item = allocate(item_type, run_loc_floor_bottom_left)
		item.melee_attack_chain(dummy, bag)
		TEST_ASSERT_EQUAL(item.loc, bag, "[item_type] was unable to be inserted into a backpack on click while off combat mode")

/// Drawing and replacing the sidearm must preserve the independent pouch and update the wearer.
/datum/unit_test/security_holster/Run()
	var/mob/living/carbon/human/consistent/officer = allocate(__IMPLIED_TYPE__)
	var/obj/item/storage/belt/security/holster/belt = allocate(__IMPLIED_TYPE__)
	var/obj/item/gun/ballistic/automatic/pistol/gp9/sec/pistol = allocate(__IMPLIED_TYPE__)
	var/obj/item/gun/energy/disabler/disabler = allocate(__IMPLIED_TYPE__)
	var/obj/item/restraints/handcuffs/cuffs = allocate(__IMPLIED_TYPE__)
	var/obj/item/ammo_box/magazine/c9x25mm_pistol/rubber/spare = allocate(__IMPLIED_TYPE__)
	var/datum/storage/storage = belt.atom_storage
	TEST_ASSERT(officer.equip_to_slot_if_possible(allocate(/obj/item/clothing/under/rank/security/officer), ITEM_SLOT_ICLOTHING), "Could not equip the uniform.")
	TEST_ASSERT(officer.equip_to_slot_if_possible(belt, ITEM_SLOT_BELT), "Could not equip the holster belt.")
	TEST_ASSERT(storage.attempt_insert(cuffs), "Could not store handcuffs.")
	TEST_ASSERT(!storage.attempt_insert(allocate(/obj/item/grenade/flashbang)), "Two ordinary items shared one pouch.")
	TEST_ASSERT(storage.attempt_insert(disabler), "The disabler did not fit with handcuffs.")
	TEST_ASSERT(!storage.attempt_insert(pistol), "The holster accepted a second gun.")
	TEST_ASSERT(!storage.attempt_insert(spare), "A disabler accepted a pistol magazine.")
	var/mutable_appearance/worn = officer.overlays_standing[BELT_LAYER]
	TEST_ASSERT_EQUAL(worn.icon_state, "security_holster_disabler", "The worn holster did not show the disabler.")
	TEST_ASSERT_EQUAL(belt.icon_state, worn.icon_state, "The inventory icon did not show the disabler.")
	TEST_ASSERT(storage.attempt_remove(disabler, run_loc_floor_bottom_left), "Could not draw the disabler.")
	TEST_ASSERT_EQUAL(belt.icon_state, "security_holster", "The holster still showed a weapon after drawing.")
	TEST_ASSERT(storage.attempt_insert(pistol), "The GP-9 did not fit with handcuffs.")
	TEST_ASSERT(storage.attempt_insert(spare), "A compatible magazine did not fit with handcuffs and the GP-9.")
	TEST_ASSERT(!storage.attempt_insert(allocate(/obj/item/ammo_box/magazine/m10mm)), "The GP-9 accepted an incompatible magazine.")
	TEST_ASSERT(storage.attempt_insert(allocate(/obj/item/ammo_box/magazine/c9x25mm_pistol/stendo)), "The extended magazine did not fit.")
	TEST_ASSERT(storage.attempt_insert(allocate(/obj/item/ammo_box/magazine/c9x25mm_pistol)), "Could not store a third compatible magazine.")
	TEST_ASSERT_EQUAL(belt.get_pouch_state(), "cuffs", "The ordinary pouch item did not take priority on the mixed holster icon.")
	TEST_ASSERT(storage.attempt_remove(cuffs, run_loc_floor_bottom_left), "Could not empty the ordinary pouch item.")
	worn = officer.overlays_standing[BELT_LAYER]
	TEST_ASSERT_EQUAL(worn.icon_state, "security_holster_pistol", "The worn holster did not show the pistol.")
	TEST_ASSERT_EQUAL(belt.icon_state, worn.icon_state, "The inventory icon did not show the pistol.")
	var/list/visible_states = list()
	for(var/mutable_appearance/overlay as anything in belt.overlays)
		visible_states += overlay.icon_state
	TEST_ASSERT("magazines_3" in visible_states, "The full magazine pouch was not visible.")
	var/list/worn_states = list()
	for(var/mutable_appearance/overlay as anything in worn.overlays)
		worn_states += overlay.icon_state
	TEST_ASSERT("magazines_3" in worn_states, "The worn belt did not show its full magazine pouch.")
	TEST_ASSERT(!("cuffs" in worn_states), "The handcuffs remained visible after removal.")
	TEST_ASSERT(!storage.attempt_insert(allocate(/obj/item/ammo_box/magazine/c9x25mm_pistol)), "A fourth magazine fit while the GP-9 was holstered.")
	TEST_ASSERT(officer.dropItemToGround(belt) && officer.put_in_hand(belt, 1), "Could not hold the belt.")
	TEST_ASSERT(storage.attempt_remove(pistol, run_loc_floor_bottom_left), "Could not draw from a held belt.")
	var/mutable_appearance/held = officer.overlays_standing[HANDS_LAYER][1]
	TEST_ASSERT_EQUAL(held.icon_state, "security_holster", "Drawing the pistol left it visible in hand.")
	TEST_ASSERT(!storage.attempt_insert(allocate(/obj/item/ammo_box/magazine/c9x25mm_pistol)), "A fourth magazine used the empty holster.")
	TEST_ASSERT(!storage.attempt_insert(disabler), "A disabler was paired with three pistol magazines.")
	TEST_ASSERT(storage.attempt_insert(cuffs), "Handcuffs did not fit alongside three magazines.")
	TEST_ASSERT(!storage.attempt_insert(allocate(/obj/item/grenade/flashbang)), "Two ordinary items shared the pouch with magazines.")
	TEST_ASSERT(storage.attempt_insert(pistol), "Could not reholster the GP-9 alongside handcuffs and three magazines.")
	TEST_ASSERT_EQUAL(belt.icon_state, "security_holster_pistol", "The holster did not update after reholstering the GP-9.")
	for(var/sheet in list(belt.icon, belt.worn_icon, belt.lefthand_file, belt.righthand_file, belt.worn_icon_species[SPECIES_RESOMI]))
		for(var/state in list("security_holster", "security_holster_pistol", "security_holster_disabler"))
			TEST_ASSERT(icon_exists(sheet, state), "Missing [state] on [sheet].")
	for(var/sheet in list(belt.icon, belt.worn_icon, belt.worn_icon_species[SPECIES_RESOMI]))
		for(var/state in list("baton", "baton_active", "cuffs", "flashbang", "flash", "pepper", "seclite", "pouch", "magazines_1", "magazines_2", "magazines_3"))
			TEST_ASSERT(icon_exists(sheet, state), "Missing pouch state [state] on [sheet].")
