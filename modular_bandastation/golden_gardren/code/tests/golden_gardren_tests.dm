/datum/unit_test/golden_gardren_assemble

/datum/unit_test/golden_gardren_assemble/Run()
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(main_pilot, silent = TRUE)
	var/obj/item/stock_parts/power_store/gardren_cell = gardren.cell
	var/obj/item/stock_parts/scanning_module/gardren_scanner = gardren.scanmod
	var/expected_max_integrity = golden.max_integrity + gardren.max_integrity

	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, main_pilot), "Assembly failed with both pilots in place")
	assert_golden_gardren_loadout(combined)

	TEST_ASSERT_EQUAL(gunner.loc, combined, "The Golden pilot was not moved into the frame")
	TEST_ASSERT_EQUAL(main_pilot.loc, combined, "The Gardren pilot was not moved into the frame")
	TEST_ASSERT(!golden.is_occupant(gunner), "The Golden pilot is still listed as an occupant of the docked Golden")
	TEST_ASSERT(!gardren.is_occupant(main_pilot), "The Gardren pilot is still listed as an occupant of the docked Gardren")
	TEST_ASSERT(combined.is_driver(main_pilot), "The Gardren pilot did not get the main seat")
	TEST_ASSERT(!combined.is_driver(gunner), "The Golden pilot got control over movement")
	TEST_ASSERT(combined.occupants[gunner] & VEHICLE_CONTROL_EQUIPMENT, "The Golden pilot did not get the weapons seat")

	TEST_ASSERT_EQUAL(golden.loc, combined, "The Golden was not docked into the frame")
	TEST_ASSERT_EQUAL(gardren.loc, combined, "The Gardren was not docked into the frame")
	TEST_ASSERT(istype(combined.cell, /obj/item/stock_parts/power_store/cell/infinite/abductor), "The assembled frame has no void core")
	TEST_ASSERT_EQUAL(gardren_cell.loc, gardren, "The Gardren's cell did not stay with its chassis")
	TEST_ASSERT_EQUAL(combined.scanmod, gardren_scanner, "The Gardren's scanner was not transferred to the frame")
	TEST_ASSERT_EQUAL(combined.max_integrity, expected_max_integrity, "The frame's integrity is not the sum of both halves")

	qdel(combined)
	TEST_ASSERT(QDELETED(golden), "Destroying the frame left a free Golden behind")
	TEST_ASSERT(QDELETED(gardren), "Destroying the frame left a free Gardren behind")
	TEST_ASSERT(!QDELETED(main_pilot) && isturf(main_pilot.loc), "The Gardren pilot was not ejected when the frame was destroyed")
	TEST_ASSERT(!QDELETED(gunner) && isturf(gunner.loc), "The Golden pilot was not ejected when the frame was destroyed")

/datum/unit_test/proc/assert_golden_gardren_loadout(obj/vehicle/sealed/mecha/golden_gardren_base/mech)
	var/combined = istype(mech, /obj/vehicle/sealed/mecha/golden_gardren)
	var/golden = istype(mech, /obj/vehicle/sealed/mecha/golden)
	TEST_ASSERT_EQUAL(mech.max_integrity, combined ? 1000 : 500, "Wrong maximum integrity for [mech]")
	TEST_ASSERT_EQUAL(mech.movedelay, combined ? 3 : (golden ? 2.35 : 2.7), "Wrong movement delay for [mech]")
	var/datum/component/golden_gardren_shield/shield = mech.GetComponent(/datum/component/golden_gardren_shield)
	var/expected_capacity = combined ? 600 : (golden ? 400 : null)
	TEST_ASSERT_EQUAL(shield?.max_charge, expected_capacity, "Wrong shield capacity for [mech]")
	TEST_ASSERT_EQUAL(shield?.charge, expected_capacity, "Wrong initial shield charge for [mech]")
	TEST_ASSERT(istype(mech.cell, /obj/item/stock_parts/power_store/cell/infinite/abductor) && !mech.removable_cell, "[mech] has no fixed void core")
	TEST_ASSERT(mech.use_energy(100) && mech.cell.charge == mech.cell.maxcharge, "[mech] drained its void core")
	var/datum/armor/marauder = get_armor_by_type(/datum/armor/mecha_marauder)
	for(var/rating in ARMOR_LIST_ALL)
		var/expected = combined ? 80 : marauder.get_rating(rating) + 10
		if(golden && (rating == MELEE || rating == BULLET || rating == LASER))
			expected -= 10
		switch(rating)
			if(BIO, WOUND)
				expected = 10
			if(FIRE, ACID)
				expected = 95
			if(BOMB)
				expected = combined ? 80 : 60
			if(MELEE)
				if(combined)
					expected = 90
			if(BULLET, LASER)
				expected += 15
		TEST_ASSERT_EQUAL(mech.get_armor_rating(rating), expected, "Wrong equipped [rating] armor for [mech]")
	var/expected_laser = combined ? /obj/item/mecha_parts/mecha_equipment/weapon/energy/laser/heavy/golden_gardren : /obj/item/mecha_parts/mecha_equipment/weapon/energy/laser
	var/obj/item/mecha_parts/mecha_equipment/weapon/laser = mech.equip_by_category[MECHA_L_ARM]
	TEST_ASSERT_EQUAL(laser?.type, expected_laser, "[mech] has the wrong laser")
	TEST_ASSERT_NOTNULL(mech.get_machine_gun(), "[mech] has no right-arm Ultra AC 2")
	TEST_ASSERT(istype(mech.active_thrusters, /obj/item/mecha_parts/mecha_equipment/thrusters/ion), "[mech] does not have ion thrusters enabled")
	TEST_ASSERT_NOTNULL(locate(/obj/item/mecha_parts/mecha_equipment/repair_droid) in mech.equip_by_category[MECHA_UTILITY], "[mech] has no repair droid")
	TEST_ASSERT_NOTNULL(locate(/obj/item/mecha_parts/mecha_equipment/armor/antiproj_armor_booster) in mech.equip_by_category[MECHA_ARMOR], "[mech] has no projectile shielding")
	TEST_ASSERT_EQUAL(length(mech.flat_equipment), 5, "[mech] has an unexpected factory module")

/datum/unit_test/golden_gardren_loadout

/datum/unit_test/golden_gardren_loadout/Run()
	for(var/mech_type in list(/obj/vehicle/sealed/mecha/golden, /obj/vehicle/sealed/mecha/gardren, /obj/vehicle/sealed/mecha/golden_gardren))
		var/obj/vehicle/sealed/mecha/golden_gardren_base/mech = allocate(mech_type)
		assert_golden_gardren_loadout(mech)

/datum/unit_test/golden_gardren_appearance

/datum/unit_test/golden_gardren_appearance/Run()
	for(var/mech_type in list(/obj/vehicle/sealed/mecha/golden, /obj/vehicle/sealed/mecha/gardren, /obj/vehicle/sealed/mecha/golden_gardren))
		var/obj/vehicle/sealed/mecha/golden_gardren_base/mech = allocate(mech_type)
		var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
		var/list/states = icon_states(mech.icon)
		var/list/animations = istype(mech, /obj/vehicle/sealed/mecha/golden_gardren) ? list("-deploy", "-retract") : list("-dock", "-undock")
		for(var/suffix in list("", "-open", "-glow", "-broken") + animations)
			TEST_ASSERT("[mech.base_icon_state][suffix]" in states, "Missing [mech.base_icon_state][suffix] in [mech.icon]")
		check_cabin(mech, FALSE)
		mech.set_summon_jets(TRUE)
		var/list/jet_states = list(mech.base_icon_state, "[mech.base_icon_state]-light")
		for(var/mutable_appearance/jet as anything in mech.overlays)
			if(jet.icon != 'modular_bandastation/golden_gardren/icons/summon_jets.dmi')
				continue
			TEST_ASSERT(jet.icon_state in icon_states(jet.icon), "Missing jet frame for [mech]")
			TEST_ASSERT_EQUAL(jet.pixel_x + mech.base_pixel_x, -24, "Off-centre jet overlay for [mech]")
			jet_states -= jet.icon_state
		TEST_ASSERT(!length(jet_states), "Missing thrust or emissive overlay on [mech]")
		mech.set_summon_jets(FALSE)
		mech.mob_enter(pilot, silent = TRUE)
		check_cabin(mech, TRUE)
		mech.play_transformation("[mech.base_icon_state][animations[1]]", 2 DECISECONDS)
		check_cabin(mech, TRUE, FALSE)
		sleep(5 DECISECONDS)
		check_cabin(mech, TRUE)
		mech.mob_exit(pilot, silent = TRUE)
		check_cabin(mech, FALSE)

/datum/unit_test/golden_gardren_appearance/proc/check_cabin(obj/vehicle/sealed/mecha/golden_gardren_base/mech, occupied, glowing = occupied)
	var/expected_state = occupied ? mech.base_icon_state : "[mech.base_icon_state]-open"
	TEST_ASSERT_EQUAL(mech.icon_state, expected_state, "Wrong cockpit state on [mech]")
	var/glows = 0
	for(var/mutable_appearance/overlay as anything in mech.overlays)
		if(overlay.icon_state == "[mech.base_icon_state]-glow")
			glows++
	TEST_ASSERT_EQUAL(glows, glowing ? 1 : 0, "Wrong number of emissive overlays on [mech]")

/// Docking must not expose the pilots or restore gas that was consumed in the combined frame.
/datum/unit_test/golden_gardren_cabin/Run()
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren, get_step(golden, EAST))
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(driver, silent = TRUE)
	golden.cabin_sealed = TRUE
	TEST_ASSERT_NOTNULL(golden_gardren_combine_blocker(golden, gardren), "An open cabin could vent a sealed one")
	gardren.cabin_sealed = TRUE
	golden.cabin_air.set_gas(/datum/gas/oxygen, 4)
	gardren.cabin_air.set_gas(/datum/gas/nitrogen, 12)
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, get_turf(gardren), TRUE)
	TEST_ASSERT(frame.assemble(golden, gardren, gunner, driver), "Two sealed cabins could not dock")
	TEST_ASSERT_EQUAL(frame.return_air(), frame.cabin_air, "Docking exposed the crew to the outside atmosphere")
	TEST_ASSERT_EQUAL(frame.cabin_air.return_volume(), golden.cabin_volume + gardren.cabin_volume, "Docking changed the pressurized volume")
	TEST_ASSERT_EQUAL(frame.cabin_air.total_moles(), 16, "Docking lost cabin air")
	TEST_ASSERT_EQUAL(golden.cabin_air.total_moles() + gardren.cabin_air.total_moles(), 0, "Air was duplicated in docked halves")
	frame.cabin_air.set_gas(/datum/gas/oxygen, 2)
	TEST_ASSERT(frame.disassemble(), "The pressurized frame could not separate")
	for(var/obj/vehicle/sealed/mecha/half as anything in list(golden, gardren))
		TEST_ASSERT_EQUAL(half.return_air(), half.cabin_air, "Separation opened a cabin")
		TEST_ASSERT_EQUAL(half.cabin_air.moles[/datum/gas/oxygen], 1, "The remaining oxygen was not shared")
		TEST_ASSERT_EQUAL(half.cabin_air.moles[/datum/gas/nitrogen], 6, "The remaining nitrogen was not shared")

/datum/unit_test/golden_gardren_ammo_roundtrip

/datum/unit_test/golden_gardren_ammo_roundtrip/Run()
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(driver, silent = TRUE)
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/golden_gun = golden.get_machine_gun()
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/gardren_gun = gardren.get_machine_gun()
	golden_gun.projectiles = 120
	golden_gun.projectiles_cache = 130
	gardren_gun.projectiles = 100
	gardren_gun.projectiles_cache = 152

	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, driver), "Assembly failed with a partially expended stock")
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/combined_gun = combined.get_machine_gun()
	TEST_ASSERT_EQUAL(combined_gun.projectiles, 300, "Assembly did not fill the combined magazine from the pooled ammo")
	TEST_ASSERT_EQUAL(combined_gun.projectiles_cache, 202, "Assembly did not preserve the pooled reserve")
	TEST_ASSERT_EQUAL(golden_gun.projectiles + golden_gun.projectiles_cache + gardren_gun.projectiles + gardren_gun.projectiles_cache, 0, "The docked halves kept a duplicate stock")
	TEST_ASSERT(!combined_gun.detachable, "A gun manufactured during assembly can be removed for free")

	combined_gun.firing_burst = TRUE
	TEST_ASSERT_NOTNULL(combined.separate_blocker(), "Separation was allowed during a burst")
	combined_gun.firing_burst = FALSE
	TEST_ASSERT(combined_gun.action(gunner, get_step(combined, EAST), list()), "The combined gun could not fire")
	TEST_ASSERT(combined_gun.rearm(), "The combined gun could not reload its partially expended stock")
	TEST_ASSERT(combined.disassemble(), "Separation failed after firing")
	TEST_ASSERT_EQUAL(golden_gun.projectiles, 250, "Golden did not receive its share of the remaining ammo")
	TEST_ASSERT_EQUAL(gardren_gun.projectiles, 249, "Gardren did not receive its share of the remaining ammo")
	TEST_ASSERT_EQUAL(golden_gun.projectiles_cache + gardren_gun.projectiles_cache, 0, "Separation manufactured extra reserve ammo")

	combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, driver), "Reassembly failed")
	combined_gun = combined.get_machine_gun()
	TEST_ASSERT_EQUAL(combined_gun.projectiles + combined_gun.projectiles_cache, 499, "Repeated assembly replenished spent ammunition")
	combined_gun.projectiles = 2
	TEST_ASSERT(combined_gun.action(gunner, get_step(combined, EAST), list()), "The gun could not fire a partial burst")
	TEST_ASSERT_EQUAL(combined_gun.projectiles, 0, "A partial burst fired more rounds than were loaded")

/datum/unit_test/golden_gardren_frame_state

/datum/unit_test/golden_gardren_frame_state/Run()
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(driver, silent = TRUE)
	var/obj/item/mecha_parts/mecha_equipment/repair_droid/droid = locate() in gardren.flat_equipment
	droid.set_active(TRUE)
	droid.handle_ui_act("toggle")
	TEST_ASSERT(droid.datum_flags & DF_ISPROCESSING, "The repair droid did not start")
	var/obj/item/mecha_parts/mecha_equipment/air_tank/tank = allocate(/obj/item/mecha_parts/mecha_equipment/air_tank)
	tank.attach(golden)

	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(frame.assemble(golden, gardren, gunner, driver), "Assembly failed")
	TEST_ASSERT(!(gardren in GLOB.mechas_list) && !(golden in GLOB.mechas_list), "Docked halves are still visible to consoles")
	TEST_ASSERT(!droid.active && !(droid.datum_flags & DF_ISPROCESSING), "The docked droid is still running")
	TEST_ASSERT(!(tank.datum_flags & DF_ISPROCESSING), "The docked tank is still pumping air")
	var/mob/living/carbon/human/consistent/technician = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/mecha_parts/mecha_tracking/tracker = allocate(/obj/item/mecha_parts/mecha_tracking)
	technician.put_in_active_hand(tracker)
	tracker.try_attach_part(technician, frame)
	TEST_ASSERT_EQUAL(tracker.chassis, frame, "The tracker did not attach")
	var/obj/item/mecha_parts/mecha_equipment/radio/radio = allocate(/obj/item/mecha_parts/mecha_equipment/radio)
	radio.attach(frame)
	var/turf/drop_turf = get_turf(frame)
	var/datum/component/golden_gardren_shield/shield = frame.GetComponent(/datum/component/golden_gardren_shield)
	TEST_ASSERT(shield.toggle(gunner), "The shield could not be raised")
	shield.absorb(shield.max_charge, BRUTE)
	S_TIMER_COOLDOWN_START(frame, COOLDOWN_MECHA_MISSILE_STRIKE, 40 SECONDS)
	TEST_ASSERT(frame.disassemble(), "Separation failed")
	TEST_ASSERT((gardren in GLOB.mechas_list) && (golden in GLOB.mechas_list), "The separated halves were not registered again")
	TEST_ASSERT(!QDELETED(radio) && radio.loc == drop_turf && !radio.chassis, "Separation lost the crew's radio")
	TEST_ASSERT(!QDELETED(tracker) && tracker.loc == drop_turf && !tracker.chassis, "Separation lost the tracking beacon")
	TEST_ASSERT(tank.datum_flags & DF_ISPROCESSING, "The undocked tank did not resume processing")

	frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(frame.assemble(golden, gardren, gunner, driver), "Reassembly failed")
	shield = frame.GetComponent(/datum/component/golden_gardren_shield)
	TEST_ASSERT_EQUAL(shield.charge, 0, "Reassembly recharged the collapsed shield")
	TEST_ASSERT(!COOLDOWN_FINISHED(shield, toggle_cooldown), "Reassembly cleared the shield lockout")
	TEST_ASSERT(TIMER_COOLDOWN_RUNNING(frame, COOLDOWN_MECHA_MISSILE_STRIKE), "Reassembly cleared the strike cooldown")

/datum/unit_test/golden_gardren_ai_transfer

/datum/unit_test/golden_gardren_ai_transfer/Run()
	var/mob/dead/observer/observer = allocate(/mob/dead/observer)
	var/mob/living/silicon/ai/pilot = allocate(/mob/living/silicon/ai, run_loc_floor_top_right, observer)
	var/obj/structure/ai_core/core = allocate(/obj/structure/ai_core, run_loc_floor_top_right, CORE_STATE_FINISHED)
	pilot.create_core_link(core)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	gardren.mob_enter(pilot, silent = TRUE)
	gardren.mecha_flags |= SILICON_PILOT
	gardren.bind_ai_controls(pilot)
	TEST_ASSERT(gardren.transfer_pilot(frame, pilot), "The AI could not transfer to the combined frame")
	TEST_ASSERT_EQUAL(pilot.remote_control, frame, "The AI still relays movement to the docked half")
	TEST_ASSERT_EQUAL(pilot.controlled_equipment, frame, "The AI still controls the docked half")
	TEST_ASSERT((frame.mecha_flags & SILICON_PILOT) && !(gardren.mecha_flags & SILICON_PILOT), "The AI pilot flag did not move with the pilot")
	TEST_ASSERT(frame.transfer_pilot(gardren, pilot), "The AI could not return to Gardren")
	TEST_ASSERT_EQUAL(pilot.remote_control, gardren, "The AI still relays movement to the old frame")
	gardren.mob_exit(pilot, silent = TRUE)
	TEST_ASSERT_EQUAL(pilot.loc, run_loc_floor_top_right, "The AI did not return to its core")

/datum/unit_test/golden_gardren_ammo_capacity

/datum/unit_test/golden_gardren_ammo_capacity/Run()
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(driver, silent = TRUE)
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/golden_gun = golden.get_machine_gun()
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/gardren_gun = gardren.get_machine_gun()
	golden_gun.projectiles_cache = golden_gun.projectiles_cache_max
	gardren_gun.projectiles_cache = gardren_gun.projectiles_cache_max
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, driver), "Assembly failed with two full reserves")
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/combined_gun = combined.get_machine_gun()
	TEST_ASSERT_EQUAL(combined_gun.projectiles_cache, combined_gun.projectiles_cache_max, "The pooled reserve overfilled the combined gun")
	TEST_ASSERT_EQUAL(golden_gun.projectiles_cache + gardren_gun.projectiles_cache, 900, "Assembly lost ammo beyond the combined capacity")
	TEST_ASSERT(combined.disassemble(), "Separation failed with two full reserves")
	TEST_ASSERT_EQUAL(golden_gun.projectiles + golden_gun.projectiles_cache, 1500, "Golden lost part of its ammo on separation")
	TEST_ASSERT_EQUAL(gardren_gun.projectiles + gardren_gun.projectiles_cache, 1500, "Gardren lost part of its ammo on separation")

	combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, driver), "Reassembly with full reserves failed")
	combined_gun = combined.get_machine_gun()
	combined_gun.projectiles = 0
	combined_gun.projectiles_cache = 0
	TEST_ASSERT(combined.disassemble(), "Separation failed after depleting the combined gun")
	TEST_ASSERT_EQUAL(golden_gun.projectiles + golden_gun.projectiles_cache, 450, "Golden did not get half the unused reserve")
	TEST_ASSERT_EQUAL(gardren_gun.projectiles + gardren_gun.projectiles_cache, 450, "Gardren kept more than half the unused reserve")
	for(var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/gun as anything in list(golden_gun, gardren_gun))
		TEST_ASSERT_EQUAL(gun.projectiles, 300, "The remaining ammunition did not fill both magazines")
		TEST_ASSERT_EQUAL(gun.projectiles_cache, 150, "The unused reserve was not distributed evenly")

	qdel(gardren_gun)
	combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, driver), "Assembly failed with one compatible gun")
	combined_gun = combined.get_machine_gun()
	combined_gun.projectiles_cache = combined_gun.projectiles_cache_max
	var/turf/frame_turf = get_turf(combined)
	TEST_ASSERT(combined.disassemble(), "Separation failed with one compatible gun")
	var/obj/item/mecha_ammo/lmg/ammo_box = locate() in frame_turf
	allocated += ammo_box
	TEST_ASSERT_NOTNULL(ammo_box, "Extra ammo was lost after separation")
	TEST_ASSERT_EQUAL(ammo_box.rounds, 600, "The extra ammo box has the wrong number of rounds")

/datum/unit_test/golden_gardren_combine_requires_crew

/datum/unit_test/golden_gardren_combine_requires_crew/Run()
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren, get_step(golden, EAST))
	golden.mob_enter(gunner, silent = TRUE)

	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT_NOTNULL(golden_gardren_combine_blocker(golden, gardren), "A lone pilot was offered the combination")
	TEST_ASSERT(!combined.assemble(golden, gardren, gunner, null), "Assembly succeeded with only one pilot")
	gardren.mob_enter(driver, silent = TRUE)
	TEST_ASSERT_NULL(golden_gardren_combine_blocker(golden, gardren), "The pair with two ready pilots cannot request a combination")
	golden_gardren_try_combine(golden, gunner)
	TEST_ASSERT_EQUAL(gunner.loc, golden, "The halves combined without a confirmation")
	TEST_ASSERT(!(golden in GLOB.golden_gardren_busy) && !(gardren in GLOB.golden_gardren_busy), "The cancelled request left the pair busy")

/datum/unit_test/golden_gardren_melee_seat

/datum/unit_test/golden_gardren_melee_seat/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, locate(run_loc_floor_bottom_left.x + 1, run_loc_floor_bottom_left.y, run_loc_floor_bottom_left.z))
	combined.mob_enter(main_pilot, silent = TRUE)
	TEST_ASSERT(combined.mob_try_enter(gunner), "The second pilot could not board the mech")
	TEST_ASSERT(combined.is_driver(main_pilot), "The first pilot in did not take the main seat")
	var/strike_type = /datum/action/vehicle/sealed/mecha/ivanov_strike/golden_gardren
	TEST_ASSERT_NULL(LAZYACCESSASSOC(combined.occupant_actions, main_pilot, strike_type), "The main seat received the missile strike")
	var/datum/action/vehicle/sealed/mecha/ivanov_strike/strike = LAZYACCESSASSOC(combined.occupant_actions, gunner, strike_type)
	TEST_ASSERT_NOTNULL(strike, "The second pilot did not receive the missile strike")
	combined.setDir(EAST)
	main_pilot.set_combat_mode(TRUE)
	gunner.set_combat_mode(TRUE)
	strike.Trigger(gunner)
	TEST_ASSERT(strike.aiming_missile, "The gunner could not start targeting")

	click_wrapper(gunner, target)
	TEST_ASSERT_EQUAL(target.get_brute_loss(), 0, "The weapons seat punched with the mech's fists")

	click_wrapper(main_pilot, target)
	TEST_ASSERT(target.get_brute_loss() > 0, "The main seat could not punch with the mech's fists")
	TEST_ASSERT_EQUAL(strike.rockets_left, 3, "The main pilot's click spent a missile strike")

	var/turf/strike_target = get_step(target, EAST)
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/gun = combined.equip_by_category[MECHA_R_ARM]
	TEST_ASSERT(istype(gun), "The gunner has no right-arm machine gun")
	var/loaded_before = gun.projectiles
	click_wrapper(gunner, strike_target, list(RIGHT_CLICK = 1, BUTTON = RIGHT_CLICK))
	var/obj/effect/pod_landingzone/zone = locate() in strike_target
	if(zone?.pod)
		allocated += zone.pod
	TEST_ASSERT(istype(zone?.pod, /obj/structure/closet/supplypod/podspawn/golden_gardren_missile), "The gunner did not target a Golden-Gardren missile")
	TEST_ASSERT_EQUAL(strike.rockets_left, 2, "The gunner's click did not spend a missile strike")
	TEST_ASSERT_EQUAL(gun.projectiles, loaded_before, "The machine gun fired simultaneously with the strike")
	var/atom/movable/screen/movable/action_button/strike_button = allocate(/atom/movable/screen/movable/action_button)
	strike.apply_button_icon(strike_button)
	TEST_ASSERT_EQUAL(strike_button.icon_state, "mech_ivanov_cooldown_0", "The strike indicator did not start empty")
	combined.mob_exit(gunner, silent = TRUE, forced = TRUE)
	TEST_ASSERT(QDELETED(strike), "The absent gunner's targeting action was not cleaned up")
	combined.mob_enter(gunner, silent = TRUE)
	strike = LAZYACCESSASSOC(combined.occupant_actions, gunner, strike_type)
	TEST_ASSERT_NOTNULL(strike, "The returning gunner lost the strike button")
	strike.apply_button_icon(strike_button, TRUE)
	TEST_ASSERT_EQUAL(strike_button.icon_state, "mech_ivanov_cooldown_0", "Changing gunners bypassed the cooldown display")
	S_TIMER_COOLDOWN_RESET(combined, COOLDOWN_MECHA_MISSILE_STRIKE)
	strike.apply_button_icon(strike_button)
	TEST_ASSERT_EQUAL(strike_button.icon_state, "mech_ivanov", "The strike button did not return to ready")

/datum/unit_test/golden_gardren_shield

/datum/unit_test/golden_gardren_shield/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/operator = allocate(/mob/living/carbon/human/consistent)
	var/datum/component/golden_gardren_shield/shield = combined.GetComponent(/datum/component/golden_gardren_shield)
	var/start_integrity = combined.get_integrity()

	TEST_ASSERT(shield.toggle(operator), "The shield could not be raised on a charged mech")
	combined.take_damage(100, BRUTE)
	TEST_ASSERT_EQUAL(combined.get_integrity(), start_integrity, "Damage within the shield charge reached the hull")
	TEST_ASSERT_EQUAL(shield.charge, shield.max_charge - 100, "The shield did not spend its charge on the absorbed damage")

	combined.take_damage(shield.charge + 50, BRUTE)
	TEST_ASSERT(!shield.active, "The shield stayed up after its charge ran out")
	TEST_ASSERT_EQUAL(combined.get_integrity(), start_integrity - 50, "Damage beyond the shield charge did not reach the hull")
	TEST_ASSERT(!shield.toggle(operator), "The shield was raised again right after collapsing")

/// A projectile must spend the shield before reaching the crew or damaging mounted equipment.
/datum/unit_test/golden_gardren_shield_projectile

/datum/unit_test/golden_gardren_shield_projectile/Run()
	var/mob/living/carbon/human/consistent/operator = allocate(/mob/living/carbon/human/consistent)
	for(var/mech_type in list(/obj/vehicle/sealed/mecha/golden, /obj/vehicle/sealed/mecha/golden_gardren))
		var/obj/vehicle/sealed/mecha/golden_gardren_base/mech = allocate(mech_type)
		var/datum/component/golden_gardren_shield/shield = mech.GetComponent(/datum/component/golden_gardren_shield)
		var/obj/item/mecha_parts/mecha_equipment/gun = mech.get_machine_gun()
		var/start_health = gun.get_integrity()
		var/obj/projectile/bullet/lmg/shot = allocate(/obj/projectile/bullet/lmg)
		shot.damage = 60
		shot.armour_penetration = 100
		shot.setDir(NORTH)
		TEST_ASSERT(shield.toggle(operator), "Shield activation failed")
		mech.bullet_act(shot, BODY_ZONE_R_ARM)
		TEST_ASSERT_EQUAL(gun.get_integrity(), start_health, "A fully absorbed hit damaged the gun")
		TEST_ASSERT_EQUAL(mech.get_integrity(), mech.max_integrity, "A fully absorbed hit damaged the hull")
		TEST_ASSERT(shield.charge < shield.max_charge, "The shield absorbed nothing")
		shield.charge = shot.damage * shot.get_demolition_modifier(mech) - 1
		mech.bullet_act(shot, BODY_ZONE_R_ARM)
		TEST_ASSERT(!shield.active && mech.get_integrity() < mech.max_integrity, "The remaining damage did not reach the hull")
		TEST_ASSERT_EQUAL(gun.get_integrity(), start_health, "The gun took the full hit through a partially depleted shield")
		mech.bullet_act(shot, BODY_ZONE_R_ARM)
		TEST_ASSERT(gun.get_integrity() < start_health, "An unshielded hit failed to damage the gun")

/datum/unit_test/golden_gardren_shield_hits/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	frame.mob_enter(pilot, silent = TRUE)
	var/datum/component/golden_gardren_shield/shield = frame.GetComponent(/datum/component/golden_gardren_shield)
	var/obj/item/mecha_parts/mecha_equipment/gun = frame.get_machine_gun()
	var/start_integrity = gun.get_integrity()
	TEST_ASSERT(shield.toggle(pilot), "Cannot raise shield")
	var/obj/projectile/bullet/p50/shot = allocate(/obj/projectile/bullet/p50)
	frame.projectile_hit(shot, BODY_ZONE_R_ARM)
	TEST_ASSERT(shield.charge < shield.max_charge && shield.active, "The shield did not absorb the incoming round")
	TEST_ASSERT_EQUAL(gun.get_integrity(), start_integrity, "A fully absorbed round damaged the gun")
	TEST_ASSERT_EQUAL(frame.get_integrity(), frame.max_integrity, "A fully absorbed round damaged the hull")

	var/obj/projectile/bullet/piercing = allocate(/obj/projectile/bullet)
	piercing.pass_flags |= PASSVEHICLE
	piercing.damage = 40
	var/charge_before = shield.charge
	frame.projectile_hit(piercing, BODY_ZONE_CHEST)
	TEST_ASSERT_EQUAL(shield.charge, charge_before - 40, "A penetrating round bypassed the shield")
	TEST_ASSERT_EQUAL(pilot.get_brute_loss(), 0, "A shielded pilot was hit")

	var/obj/projectile/bullet/last_shot = allocate(/obj/projectile/bullet)
	last_shot.armour_penetration = 100
	last_shot.damage = 60
	last_shot.setDir(EAST)
	frame.setDir(NORTH)
	shield.charge = 40
	frame.projectile_hit(last_shot, BODY_ZONE_R_ARM)
	TEST_ASSERT_EQUAL(frame.get_integrity(), frame.max_integrity - 20, "Incorrect damage through a depleted shield")
	TEST_ASSERT_EQUAL(gun.get_integrity(), start_integrity - 20, "The gun took more than the remaining damage")

/datum/unit_test/golden_gardren_shield_operators

/datum/unit_test/golden_gardren_shield_operators/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	combined.mob_enter(gunner, silent = TRUE)
	TEST_ASSERT_NULL(LAZYACCESSASSOC(combined.occupant_actions, main_pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_shield), "The main seat got the shield button")

	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/mob/living/carbon/human/consistent/golden_pilot = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(golden_pilot, silent = TRUE)

	for(var/obj/vehicle/sealed/mecha/mech as anything in list(combined, golden))
		var/mob/living/operator = mech == combined ? gunner : golden_pilot
		var/datum/component/golden_gardren_shield/shield = mech.GetComponent(/datum/component/golden_gardren_shield)
		var/datum/action/shield_button = LAZYACCESSASSOC(mech.occupant_actions, operator, /datum/action/vehicle/sealed/mecha/golden_gardren_shield)
		TEST_ASSERT_NOTNULL(shield_button, "[mech] gave its operator no shield button")
		shield_button.Trigger()
		TEST_ASSERT(shield.active, "The operator of [mech] could not raise the shield from the button")
		mech.mob_exit(operator, silent = TRUE)
		TEST_ASSERT(!shield.active, "The shield of [mech] stayed up after its operator left")

/datum/unit_test/golden_gardren_seat_swap_drops_shield

/datum/unit_test/golden_gardren_seat_swap_drops_shield/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(pilot, silent = TRUE)
	var/datum/component/golden_gardren_shield/shield = combined.GetComponent(/datum/component/golden_gardren_shield)

	combined.assign_seat(pilot, main_seat = FALSE)
	TEST_ASSERT(shield.toggle(pilot), "The gunner could not raise the shield")
	combined.assign_seat(pilot, main_seat = TRUE)
	TEST_ASSERT(!shield.active, "The shield stayed up after its only operator moved to the main seat")

/datum/unit_test/golden_gardren_separate

/datum/unit_test/golden_gardren_separate/Run()
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(main_pilot, silent = TRUE)
	var/obj/item/stock_parts/power_store/gardren_cell = gardren.cell
	TEST_ASSERT(gardren.use_energy(gardren_cell.maxcharge / 4), "The Gardren could not draw power before docking")
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	TEST_ASSERT(combined.assemble(golden, gardren, gunner, main_pilot), "Assembly failed with both pilots in place")
	var/obj/item/stock_parts/power_store/core = combined.cell

	combined.take_damage(combined.max_integrity / 2, BRUTE)
	TEST_ASSERT(combined.use_energy(gardren_cell.maxcharge / 4), "The assembled frame could not draw power")
	combined.mob_exit(gunner, silent = TRUE, forced = TRUE)
	TEST_ASSERT_NOTNULL(combined.separate_blocker(), "A single occupant was offered a separation")
	TEST_ASSERT(!combined.disassemble(), "The frame separated with only one pilot")
	combined.mob_enter(gunner, silent = TRUE)
	golden_gardren_try_separate(combined, gunner)
	TEST_ASSERT(!QDELETED(combined), "The frame separated without a confirmation")
	TEST_ASSERT(!(combined in GLOB.golden_gardren_busy), "The cancelled request left the frame busy")
	TEST_ASSERT_NULL(combined.separate_blocker(), "A combined frame with room around it refused to separate")
	TEST_ASSERT(combined.disassemble(), "Separation failed with room around the frame")

	TEST_ASSERT(QDELETED(combined), "The frame was left behind after separation")
	TEST_ASSERT(!QDELETED(golden) && isturf(golden.loc), "The Golden did not come back onto the map")
	TEST_ASSERT(!QDELETED(gardren) && isturf(gardren.loc), "The Gardren did not come back onto the map")
	TEST_ASSERT(golden.loc != gardren.loc, "Both halves landed on the same turf")
	TEST_ASSERT_EQUAL(main_pilot.loc, gardren, "The main seat pilot did not go back into the Gardren")
	TEST_ASSERT_EQUAL(gunner.loc, golden, "The weapons seat pilot did not go back into the Golden")
	TEST_ASSERT_EQUAL(gardren.cell, gardren_cell, "The Gardren did not get its cell back")
	TEST_ASSERT_EQUAL(gardren_cell.percent(), 100, "Separation drained the Gardren's void core")
	assert_golden_gardren_loadout(golden)
	assert_golden_gardren_loadout(gardren)
	TEST_ASSERT(QDELETED(core), "Separation released a reusable void core")
	TEST_ASSERT(!golden.completely_disabled && !gardren.completely_disabled, "A half stayed switched off after separation")
	TEST_ASSERT_EQUAL(gardren.get_integrity(), round(gardren.max_integrity / 2), "The Gardren did not take its share of the damage")
	TEST_ASSERT_EQUAL(golden.get_integrity(), round(golden.max_integrity / 2), "The Golden did not take its share of the damage")

/datum/unit_test/golden_gardren_separate_spawned_frame

/datum/unit_test/golden_gardren_separate_spawned_frame/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	TEST_ASSERT(istype(combined.cell, /obj/item/stock_parts/power_store/cell/infinite/abductor), "The admin-spawned frame has no void core")
	var/obj/item/mecha_parts/mecha_equipment/weapon/energy/laser/heavy/golden_gardren/laser = combined.equip_by_category[MECHA_L_ARM]
	TEST_ASSERT(istype(laser), "The combined frame has no heavy laser in the left arm")
	TEST_ASSERT_EQUAL(laser.equip_cooldown, 1 SECONDS, "The heavy laser does not use the one-second cooldown")
	var/charge_before = combined.get_charge()
	TEST_ASSERT(combined.use_energy(laser.energy_drain), "The core could not power the laser")
	TEST_ASSERT_EQUAL(combined.get_charge(), charge_before, "Firing depleted the void core")
	TEST_ASSERT_NOTNULL(combined.separate_blocker(), "An admin-spawned frame offered to separate into free halves")
	TEST_ASSERT(!combined.disassemble(), "An admin-spawned frame separated into free halves")
	TEST_ASSERT(!QDELETED(combined), "A failed separation deleted the frame")

/datum/unit_test/proc/golden_gardren_wait_for_blow_up(obj/vehicle/sealed/mecha/mech)
	for(var/waited in 1 to 80)
		if(QDELETED(mech))
			return
		sleep(1)

/datum/unit_test/proc/golden_gardren_capsule_target(mob/living/pilot, atom/mech_turf)
	if(!istype(pilot.loc, /obj/structure/closet/supplypod))
		return null
	for(var/obj/effect/pod_landingzone/zone in range(6, mech_turf))
		if(zone.pod == pilot.loc)
			return get_turf(zone)
	return null

/datum/unit_test/golden_gardren_emergency_eject

/datum/unit_test/golden_gardren_emergency_eject/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	combined.mob_enter(gunner, silent = TRUE)
	var/datum/component/golden_gardren_ejection/ejection = combined.GetComponent(/datum/component/golden_gardren_ejection)

	var/datum/action/vehicle/sealed/mecha/golden_gardren_emergency_eject/eject_button = LAZYACCESSASSOC(combined.occupant_actions, main_pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_emergency_eject)
	TEST_ASSERT_NOTNULL(eject_button, "The main pilot has no emergency ejection button")
	eject_button.Trigger(main_pilot)
	TEST_ASSERT(golden_gardren_is_ejecting(combined), "The ejection button did not start the countdown")
	TEST_ASSERT_NULL(locate(/obj/effect/abstract/shared_particle_holder) in combined.vis_contents, "Pressing the ejection button made the intact frame smoke")
	var/launch_delay = timeleft(ejection.timer)
	ejection.eject()
	TEST_ASSERT_NULL(locate(/obj/effect/temp_visual/golden_gardren_smoke) in get_turf(combined), "Launching the capsules made the intact frame leave a smoke cloud")
	var/list/landings = list()
	for(var/mob/living/carbon/human/pilot as anything in list(main_pilot, gunner))
		TEST_ASSERT(!combined.is_occupant(pilot), "A pilot stayed inside after the emergency ejection")
		var/obj/structure/closet/supplypod/capsule = pilot.loc
		TEST_ASSERT(istype(capsule), "A pilot was not put into a rescue capsule")
		var/opening_delay = launch_delay + capsule.delays[POD_TRANSIT] + capsule.delays[POD_FALLING] + capsule.delays[POD_OPENING]
		TEST_ASSERT(opening_delay >= (6.8 SECONDS) && opening_delay <= (7 SECONDS), "The capsule should open about 6.9 seconds after starting the countdown")
		var/turf/landing = golden_gardren_capsule_target(pilot, combined.loc)
		TEST_ASSERT_NOTNULL(landing, "A pilot was not put into a rescue capsule")
		TEST_ASSERT(landing != combined.loc, "A capsule was sent onto the mech itself despite free turfs around it")
		TEST_ASSERT(get_dist(landing, combined) <= 1, "A capsule without a chosen spot was sent further than the neighbouring turfs")
		TEST_ASSERT(pilot.IsKnockdown(), "A pilot was not knocked down by the emergency ejection")
		landings += landing
	TEST_ASSERT(landings[1] != landings[2], "Both capsules were sent onto the same turf")

/datum/unit_test/golden_gardren_eject_landing_choice

/datum/unit_test/golden_gardren_eject_landing_choice/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	var/turf/frame_turf = combined.loc
	var/turf/picked = locate(min(frame_turf.x + 2, run_loc_floor_top_right.x), frame_turf.y, frame_turf.z)
	var/turf/far_away = locate(frame_turf.x + 10, frame_turf.y, frame_turf.z)
	var/datum/component/golden_gardren_ejection/ejection = combined.GetComponent(/datum/component/golden_gardren_ejection)

	TEST_ASSERT(!ejection.choose_landing(main_pilot, picked), "A landing spot was accepted before the ejection countdown started")
	TEST_ASSERT(ejection.start(main_pilot), "The ejection countdown did not start")
	TEST_ASSERT(!ejection.choose_landing(main_pilot, frame_turf), "The mech's own turf was accepted as a landing spot")
	TEST_ASSERT(!ejection.choose_landing(main_pilot, far_away), "A landing spot out of range was accepted")
	if(!is_safe_turf(picked, extended_safety_checks = TRUE))
		TEST_ASSERT(!ejection.choose_landing(main_pilot, picked), "An unsafe landing spot was accepted")
		ejection.eject()
		TEST_ASSERT(golden_gardren_capsule_target(main_pilot, frame_turf) != picked, "A capsule was sent to an unsafe spot")
		return
	TEST_ASSERT_NULL(ejection.landing_blocker(picked), "A free safe floor two tiles away is refused as a landing spot")
	TEST_ASSERT(ejection.choose_landing(main_pilot, picked), "A free landing spot in range was refused")

	ejection.eject()
	TEST_ASSERT_EQUAL(golden_gardren_capsule_target(main_pilot, frame_turf), picked, "The capsule was not sent to the chosen spot")
	TEST_ASSERT(!LAZYLEN(ejection.landings), "The landing choice outlived the ejection")

/datum/unit_test/golden_gardren_destruction_ejects
	priority = TEST_LONGER

/datum/unit_test/golden_gardren_destruction_ejects/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/obj/item/stock_parts/power_store/core = combined.cell
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	combined.mob_enter(gunner, silent = TRUE)
	var/turf/frame_turf = combined.loc

	combined.take_damage(combined.get_integrity() + 10, BRUTE)
	TEST_ASSERT(!QDELETED(combined), "The manned frame blew up at once, leaving the pilots no time to aim their capsules")
	TEST_ASSERT(golden_gardren_is_ejecting(combined), "A lethal blow did not start the ejection countdown")
	TEST_ASSERT(combined.is_occupant(main_pilot) && combined.is_occupant(gunner), "The pilots were thrown out before the countdown ran out")
	var/obj/effect/abstract/shared_particle_holder/emitter = locate() in combined.vis_contents
	TEST_ASSERT(istype(emitter?.particles, /particles/smoke/burning/golden_gardren), "The failing frame did not emit heavy smoke")
	golden_gardren_wait_for_blow_up(combined)
	TEST_ASSERT(QDELETED(combined), "The burning frame did not blow up when the countdown ran out")
	TEST_ASSERT(locate(/obj/effect/temp_visual/golden_gardren_smoke) in frame_turf, "The wreck site had no smoke cloud")
	for(var/mob/living/carbon/human/pilot as anything in list(main_pilot, gunner))
		TEST_ASSERT(!QDELETED(pilot), "A pilot was deleted together with the frame")
		var/turf/landing = golden_gardren_capsule_target(pilot, frame_turf)
		TEST_ASSERT_NOTNULL(landing, "A pilot was not fired clear of the destroyed frame in a capsule")
		TEST_ASSERT(landing != frame_turf, "A pilot was sent under the wreck despite free turfs around it")
	var/obj/structure/mecha_wreckage/golden_gardren/wreck = locate() in frame_turf
	TEST_ASSERT_NOTNULL(wreck, "The destroyed frame left no wreck")
	TEST_ASSERT(QDELETED(core), "The wreck left behind a recoverable void core")
	qdel(wreck)

/datum/unit_test/golden_gardren_single_capsule
	normal_floor_required = TRUE

/datum/unit_test/golden_gardren_single_capsule/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/turf/origin = get_turf(frame)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/former = allocate(/mob/living/carbon/human/consistent, get_step(origin, NORTH))
	var/turf/outside = former.loc
	frame.mob_enter(pilot, silent = TRUE)
	var/obj/item/pai_card/card = allocate(/obj/item/pai_card, frame)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, card)
	card.set_personality(pai)
	var/datum/golden_gardren_pai/link = allocate(/datum/golden_gardren_pai, frame, card)
	link.online = TRUE
	link.refresh()
	var/list/existing = list()
	for(var/obj/effect/pod_landingzone/zone in range(6, origin))
		existing += zone
	frame.take_damage(frame.get_integrity() + 1, BRUTE)
	var/datum/component/golden_gardren_ejection/ejection = frame.GetComponent(/datum/component/golden_gardren_ejection)
	TEST_ASSERT(ejection.dying, "The single pilot got no ejection countdown")
	frame.add_occupant(former, VEHICLE_CONTROL_EQUIPMENT)
	ejection.finish_countdown()
	var/capsules = 0
	for(var/obj/effect/pod_landingzone/zone in range(6, origin))
		if(zone in existing)
			continue
		capsules++
		TEST_ASSERT_EQUAL(zone.pod, pilot.loc, "A second pod was sent for someone outside the cockpit")
	TEST_ASSERT_EQUAL(capsules, 1, "The one-pilot frame must launch exactly one capsule")
	TEST_ASSERT_EQUAL(former.loc, outside, "A stale seat pulled a former passenger back into the frame")
	TEST_ASSERT_EQUAL(card.loc, origin, "The pAI card was put in a capsule")
	TEST_ASSERT_EQUAL(pai.loc, card, "The pAI was separated from its card")
	for(var/obj/structure/mecha_wreckage/golden_gardren/wreck in origin)
		qdel(wreck)

/datum/unit_test/golden_gardren_halves_eject
	priority = TEST_LONGER

/datum/unit_test/golden_gardren_halves_eject/Run()
	for(var/half_type in list(/obj/vehicle/sealed/mecha/golden, /obj/vehicle/sealed/mecha/gardren))
		var/obj/vehicle/sealed/mecha/half = allocate(half_type)
		var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
		half.mob_enter(pilot, silent = TRUE)
		var/turf/half_turf = half.loc
		var/obj/item/stock_parts/power_store/core = half.cell
		var/expected_utility_slots = half_type == /obj/vehicle/sealed/mecha/gardren ? 2 : 3
		TEST_ASSERT_EQUAL(half.max_equip_by_category[MECHA_UTILITY], expected_utility_slots, "[half] lost its chassis-specific slot limit")
		var/obj/item/mecha_parts/mecha_equipment/weapon/laser = half.equip_by_category[MECHA_L_ARM]
		var/obj/item/mecha_parts/mecha_equipment/weapon/gun = half.equip_by_category[MECHA_R_ARM]
		TEST_ASSERT_EQUAL(laser?.type, /obj/item/mecha_parts/mecha_equipment/weapon/energy/laser, "[half] does not have a standard laser in its left arm")
		TEST_ASSERT_EQUAL(gun?.type, /obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg, "[half] does not have a standard machine gun in its right arm")
		TEST_ASSERT_NOTNULL(LAZYACCESSASSOC(half.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_emergency_eject), "The pilot of [half] got no ejection button")

		half.take_damage(half.get_integrity() + 10, BRUTE)
		TEST_ASSERT(!QDELETED(half) && golden_gardren_is_ejecting(half), "[half_type] blew up at once instead of burning through the ejection countdown")
		golden_gardren_wait_for_blow_up(half)
		TEST_ASSERT(QDELETED(half), "[half_type] did not blow up when the countdown ran out")
		TEST_ASSERT(QDELETED(core), "[half_type] left a reusable void core in the wreck")
		TEST_ASSERT(!QDELETED(pilot), "The pilot of [half_type] was deleted together with it")
		var/turf/landing = golden_gardren_capsule_target(pilot, half_turf)
		TEST_ASSERT_NOTNULL(landing, "The pilot of [half_type] was not fired clear in a capsule")
		TEST_ASSERT(landing != half_turf, "The pilot of [half_type] was sent under the wreck despite free turfs around it")
		for(var/obj/structure/mecha_wreckage/wreck in half_turf)
			qdel(wreck)

/datum/unit_test/golden_gardren_cockpit_permissions

/datum/unit_test/golden_gardren_cockpit_permissions/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	combined.mob_enter(gunner, silent = TRUE)
	var/stats_type = /datum/action/vehicle/sealed/mecha/mech_view_stats
	for(var/mob/operator in list(main_pilot, gunner))
		var/datum/action/stats = LAZYACCESSASSOC(combined.occupant_actions, operator, stats_type)
		TEST_ASSERT_NOTNULL(stats, "An operator lost View Stats")
		TEST_ASSERT_EQUAL(stats.button_icon, 'icons/mob/actions/actions_mecha.dmi', "View Stats lost its standard icon")
		var/list/data = combined.ui_data(operator)
		TEST_ASSERT_EQUAL(data["integrity"], combined.get_integrity(), "View Stats omitted chassis integrity")
		TEST_ASSERT_EQUAL(data["power_level"], combined.cell.charge, "View Stats omitted the power supply")

	var/datum/tgui/main_ui = allocate(/datum/tgui, main_pilot, combined, "Mecha")
	var/datum/tgui/gunner_ui = allocate(/datum/tgui, gunner, combined, "Mecha")
	var/lights_before = combined.mecha_flags & LIGHTS_ON
	combined.ui_act("toggle_lights", list(), gunner_ui, gunner_ui.state)
	TEST_ASSERT_EQUAL(combined.mecha_flags & LIGHTS_ON, lights_before, "The gunner changed driver settings")
	combined.ui_act("toggle_lights", list(), main_ui, main_ui.state)
	TEST_ASSERT(combined.light_on && (combined.mecha_flags & LIGHTS_ON), "The driver could not turn on the lights with a gunner aboard")

	combined.ui_act("toggle_cabin_seal", list(), gunner_ui, gunner_ui.state)
	TEST_ASSERT(!combined.cabin_sealed, "The gunner sealed the cabin")
	combined.ui_act("toggle_cabin_seal", list(), main_ui, main_ui.state)
	TEST_ASSERT(combined.cabin_sealed, "The driver could not seal the cabin with a gunner aboard")
	var/datum/action/seal_button = LAZYACCESSASSOC(combined.occupant_actions, main_pilot, /datum/action/vehicle/sealed/mecha/mech_toggle_cabin_seal)
	TEST_ASSERT_EQUAL(seal_button?.button_icon_state, "mech_cabin_closed", "The driver's seal indicator did not update")

	var/obj/item/mecha_parts/mecha_equipment/air_tank/tank = allocate(/obj/item/mecha_parts/mecha_equipment/air_tank)
	tank.attach(combined)
	var/list/tank_params = list("ref" = REF(tank), "gear_action" = "toggle")
	combined.ui_act("equip_act", tank_params, gunner_ui, gunner_ui.state)
	TEST_ASSERT(!tank.active, "The gunner could not turn off the air tank")
	combined.ui_act("equip_act", tank_params, gunner_ui, gunner_ui.state)
	TEST_ASSERT(tank.active, "The gunner could not restart cabin pressurization")
	TEST_ASSERT_EQUAL(seal_button.button_icon_state, "mech_cabin_pressurized", "The gunner's tank controls did not update the driver's seal indicator")

	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/golden_gardren/gun = combined.equip_by_category[MECHA_R_ARM]
	TEST_ASSERT(istype(gun), "The weapons seat has no machine gun with an extended reserve")
	gun.projectiles -= gun.projectiles_per_shot
	var/list/reload_params = list("ref" = REF(gun), "gear_action" = "reload")
	TEST_ASSERT(!combined.ui_act("equip_act", reload_params, main_ui, main_ui.state), "The main seat reloaded the machine gun")
	TEST_ASSERT(combined.ui_act("equip_act", reload_params, gunner_ui, gunner_ui.state), "The weapons seat could not reload the machine gun")
	TEST_ASSERT_EQUAL(gun.projectiles, initial(gun.projectiles), "Reloading did not refill the magazine")
	TEST_ASSERT_EQUAL(gun.projectiles_cache, 900 - gun.projectiles_per_shot, "Reloading used the wrong amount of reserve ammunition")

/datum/unit_test/golden_gardren_summon_link

/datum/unit_test/golden_gardren_summon_link/Run()
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/item/implant/golden_gardren_summon/implant = allocate(/obj/item/implant/golden_gardren_summon)
	TEST_ASSERT(implant.implant(pilot, null, silent = TRUE, force = TRUE), "The summon implant could not be implanted")

	gardren.mob_enter(pilot, silent = TRUE)
	implant.activate("action_button")
	TEST_ASSERT_EQUAL(implant.get_linked_mech(), gardren, "Activating the implant inside the Gardren did not bind it")

	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, null, TRUE)
	gardren.forceMove(frame)
	TEST_ASSERT_EQUAL(implant.get_linked_mech(), frame, "A docked half did not answer the summon through its frame")

/datum/unit_test/golden_gardren_summon_cancel
	normal_floor_required = TRUE

/datum/unit_test/golden_gardren_summon_cancel/Run()
	var/mob/living/carbon/human/consistent/summoner = allocate(/mob/living/carbon/human/consistent)
	var/turf/origin = run_loc_floor_top_right
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden, origin)
	var/obj/item/implant/golden_gardren_summon/implant = allocate(/obj/item/implant/golden_gardren_summon)
	TEST_ASSERT(implant.implant(summoner, null, silent = TRUE, force = TRUE), "The summon implant could not be implanted")
	golden.mob_enter(summoner, silent = TRUE)
	implant.activate("action_button")
	golden.mob_exit(summoner, silent = TRUE)
	summoner.forceMove(run_loc_floor_bottom_left)
	implant.activate("action_button")
	TEST_ASSERT(golden in GLOB.golden_gardren_busy, "The summon did not start takeoff")
	TEST_ASSERT(golden.summon_jets_active, "Takeoff did not ignite hand jets")
	TEST_ASSERT(locate(/obj/effect/temp_visual/golden_gardren_smoke) in origin, "Takeoff did not leave a smoke cloud at the launch site")

	qdel(implant)
	TEST_ASSERT(!(golden in GLOB.golden_gardren_busy), "Removing the implant left the summoned mech reserved")
	TEST_ASSERT(!golden.summon_jets_active, "Cancelled takeoff left the hand jets running")
	TEST_ASSERT_EQUAL(golden.loc, origin, "The cancelled summon moved the mech away")
	TEST_ASSERT_EQUAL(golden.pixel_z, golden.base_pixel_z, "The cancelled summon left the mech above the floor")
	TEST_ASSERT_EQUAL(golden.alpha, initial(golden.alpha), "The cancelled summon left the mech invisible")

/// Prone occupants do not make a turf dense, but a landing there would still crush them.
/datum/unit_test/golden_gardren_summon_prone/Run()
	var/mob/living/carbon/human/consistent/summoner = allocate(/mob/living/carbon/human/consistent)
	var/obj/item/implant/golden_gardren_summon/implant = allocate(/obj/item/implant/golden_gardren_summon)
	for(var/turf/open/neighbor in orange(1, summoner))
		var/mob/living/carbon/human/consistent/patient = allocate(/mob/living/carbon/human/consistent, neighbor)
		patient.Knockdown(5 SECONDS)
	var/turf/landing = implant.find_landing(summoner)
	TEST_ASSERT_NOTNULL(landing, "The summon did not look beyond the occupied first ring")
	TEST_ASSERT_EQUAL(get_dist(summoner, landing), 2, "The landing zone included a prone occupant")
	for(var/turf/open/tile in orange(2, summoner))
		if(get_dist(summoner, tile) == 2)
			allocate(/obj/structure/barricade/wooden, tile)
	TEST_ASSERT_NULL(implant.find_landing(summoner), "A blocked outer ring forced a landing on a prone occupant")

/datum/unit_test/golden_gardren_summon_drop
	priority = TEST_LONGER
	normal_floor_required = TRUE

/datum/unit_test/golden_gardren_summon_drop/Run()
	var/mob/living/carbon/human/consistent/summoner = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/stowaway = allocate(/mob/living/carbon/human/consistent)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden, run_loc_floor_top_right)
	var/obj/item/implant/golden_gardren_summon/implant = allocate(/obj/item/implant/golden_gardren_summon)
	TEST_ASSERT(implant.implant(summoner, null, silent = TRUE, force = TRUE), "The summon implant could not be implanted")

	var/turf/open/floor/landing = implant.find_landing(summoner)
	TEST_ASSERT_NOTNULL(landing, "No landing spot was found around the summoner in the test room")
	TEST_ASSERT(landing != get_turf(summoner), "The mech was going to land on the summoner")
	TEST_ASSERT(get_dist(landing, summoner) <= 2, "The landing spot is too far from the summoner")

	golden.mob_enter(stowaway, silent = TRUE)
	TEST_ASSERT_NOTNULL(implant.summon_blocker(golden, summoner, landing, check_cooldown = TRUE), "An occupied mech was allowed to be summoned")
	golden.mob_exit(stowaway, silent = TRUE)
	TEST_ASSERT_NULL(implant.summon_blocker(golden, summoner, landing, check_cooldown = TRUE), "An empty mech with a free landing spot was refused")

	landing.assemble_baseturfs(initial(landing.baseturfs))
	implant.drop_mech(golden, landing)
	TEST_ASSERT(istype(golden.loc, /obj/structure/closet/supplypod), "The summoned mech was not put into the drop pod")
	var/obj/effect/pod_landingzone/zone = locate() in landing
	TEST_ASSERT_NOTNULL(zone, "The drop pod was not sent to the landing spot")
	TEST_ASSERT_EQUAL(zone.pod, golden.loc, "The landing spot belongs to a different pod")
	TEST_ASSERT_EQUAL(zone.pod.fallingSoundLength, zone.pod.delays[POD_FALLING], "The retro thrusters did not start with the descent")
	zone.pod.update_appearance(UPDATE_OVERLAYS)
	var/jets_visible = FALSE
	for(var/mutable_appearance/hull as anything in zone.pod.overlays)
		for(var/mutable_appearance/jet as anything in hull.overlays)
			if(jet.icon == 'modular_bandastation/golden_gardren/icons/summon_jets.dmi' && jet.icon_state == golden.base_icon_state)
				jets_visible = TRUE
	TEST_ASSERT(jets_visible, "The transparent drop pod omitted the hand jets")
	stowaway.forceMove(landing)
	var/mob/living/basic/pet/dog/corgi/animal = allocate(/mob/living/basic/pet/dog/corgi, landing)
	animal.Immobilize(5 SECONDS)
	var/summoner_health = summoner.get_brute_loss()
	for(var/waited in 1 to 45)
		if(golden.loc == landing)
			break
		sleep(1)
	TEST_ASSERT_EQUAL(golden.loc, landing, "The mech did not land on the marked tile")
	TEST_ASSERT(!golden.summon_jets_active, "The hand jets stayed on after touchdown")
	TEST_ASSERT(isplatingturf(landing) && landing.broken, "The impact did not strip the tile down to damaged plating")
	TEST_ASSERT(QDELETED(stowaway), "The impact did not crush the human on the marked tile")
	TEST_ASSERT(QDELETED(animal), "The impact did not crush the animal on the marked tile")
	TEST_ASSERT_NULL(locate(/obj/item/bodypart) in range(3, landing), "The impact scattered limbs that can injure bystanders")
	TEST_ASSERT(!QDELETED(summoner), "The impact crushed the neighbouring summoner")
	TEST_ASSERT_EQUAL(summoner.get_brute_loss(), summoner_health, "The impact harmed someone on a neighbouring tile")

/datum/unit_test/golden_gardren_summon_hull
	priority = TEST_LONGER
	normal_floor_required = TRUE

/datum/unit_test/golden_gardren_summon_hull/Run()
	var/obj/item/implant/golden_gardren_summon/implant = allocate(/obj/item/implant/golden_gardren_summon)
	var/turf/open/floor/plating/plate = run_loc_floor_bottom_left.ChangeTurf(/turf/open/floor/plating)
	plate.assemble_baseturfs(initial(plate.baseturfs))
	var/turf/open/floor/engine/reinforced = run_loc_floor_top_right.ChangeTurf(/turf/open/floor/engine)
	reinforced.assemble_baseturfs(initial(reinforced.baseturfs))
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	implant.drop_mech(gardren, plate)
	implant.drop_mech(combined, reinforced)
	for(var/waited in 1 to 45)
		if(gardren.loc == plate && combined.loc == reinforced)
			break
		sleep(1)
	TEST_ASSERT_EQUAL(gardren.loc, plate, "Gardren missed the exposed plating")
	TEST_ASSERT(isplatingturf(plate) && plate.broken, "Gardren should damage exposed plating without breaching it")
	TEST_ASSERT_EQUAL(combined.loc, reinforced, "Golden-Gardren missed the reinforced floor")
	TEST_ASSERT(istype(reinforced) && !reinforced.broken, "Golden-Gardren bypassed reinforced floor protection")

/datum/unit_test/golden_gardren_phasing

/datum/unit_test/golden_gardren_phasing/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/combined = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	qdel(combined.cell)
	allocate(/obj/item/stock_parts/power_store/cell/high, combined)
	combined.locate_parts()
	var/mob/living/carbon/human/consistent/main_pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	combined.mob_enter(main_pilot, silent = TRUE)
	combined.mob_enter(gunner, silent = TRUE)
	TEST_ASSERT_NULL(LAZYACCESSASSOC(combined.occupant_actions, gunner, /datum/action/vehicle/sealed/mecha/golden_gardren_phasing), "The weapons seat got the phase shift button")

	var/turf/start = combined.loc
	var/turf/blocked = get_step(start, EAST)
	var/turf/beyond = get_step(blocked, EAST)
	allocate(/obj/structure/girder, blocked)
	TEST_ASSERT(!combined.Move(blocked, EAST), "The mech walked into an obstacle without the phase shift")

	var/datum/action/phasing_button = LAZYACCESSASSOC(combined.occupant_actions, main_pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_phasing)
	TEST_ASSERT_NOTNULL(phasing_button, "The main seat got no phase shift button")
	phasing_button.Trigger()
	var/datum/component/golden_gardren_phasing/phasing = combined.GetComponent(/datum/component/golden_gardren_phasing)
	TEST_ASSERT(phasing.active, "The phase shift did not turn on from the pilot's button")
	TEST_ASSERT_NOTNULL(combined.get_filter("golden_gardren_phasing"), "The phasing mech is not blurred")

	var/charge_before = combined.get_charge()
	TEST_ASSERT(combined.Move(blocked, EAST), "The phasing mech could not pass through an obstacle")
	TEST_ASSERT(combined.get_charge() < charge_before, "Phasing through an obstacle cost no energy")

	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, beyond)
	main_pilot.set_combat_mode(TRUE)
	click_wrapper(main_pilot, target)
	TEST_ASSERT_EQUAL(target.get_brute_loss(), 0, "The mech punched while phasing")

	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/gardren_pilot = allocate(/mob/living/carbon/human/consistent)
	gardren.mob_enter(gardren_pilot, silent = TRUE)
	TEST_ASSERT_NOTNULL(LAZYACCESSASSOC(gardren.occupant_actions, gardren_pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_phasing), "The Gardren pilot got no phase shift button")

/datum/unit_test/golden_gardren_fist
	priority = TEST_LONGER

/datum/unit_test/golden_gardren_fist/Run()
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	var/turf/target_turf = get_step(gardren.loc, EAST)
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, target_turf)
	for(var/mob/living/carbon/human/consistent/actor as anything in list(pilot, target))
		actor.add_or_update_variable_actionspeed_modifier(/datum/actionspeed_modifier/base, multiplicative_slowdown = 1)
	gardren.mob_enter(pilot, silent = TRUE)
	gardren.setDir(EAST)
	pilot.set_combat_mode(TRUE)
	var/datum/component/golden_gardren_fist/fist = gardren.GetComponent(/datum/component/golden_gardren_fist)

	var/datum/action/fist_button = LAZYACCESSASSOC(gardren.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_fist)
	var/datum/action/squeeze_button = LAZYACCESSASSOC(gardren.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_fist_squeeze)
	TEST_ASSERT_NOTNULL(fist_button, "The pilot got no fist button")
	TEST_ASSERT_NOTNULL(squeeze_button, "The pilot got no squeeze button")
	fist_button.Trigger()
	TEST_ASSERT(fist.grab_mode, "The fist button did not switch the hand to grabbing")

	click_wrapper(pilot, target)
	TEST_ASSERT_EQUAL(target.get_brute_loss(), 0, "The pilot punched the target in grab mode")
	TEST_ASSERT_NULL(fist.held, "The fist closed without its wind-up")
	sleep(1.5 SECONDS)
	TEST_ASSERT_EQUAL(fist.held, target, "The fist did not seize the adjacent target")
	TEST_ASSERT_EQUAL(target.buckled, gardren, "The seized target is not held by the mech")
	TEST_ASSERT(HAS_TRAIT(target, TRAIT_HANDS_BLOCKED), "The seized target can still use its hands")

	var/datum/action/phasing_button = LAZYACCESSASSOC(gardren.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_phasing)
	phasing_button.Trigger()
	var/datum/component/golden_gardren_phasing/phasing = gardren.GetComponent(/datum/component/golden_gardren_phasing)
	TEST_ASSERT(!phasing.active, "The phase shift turned on with a target in the fist")

	TEST_ASSERT_EQUAL(target.loc, gardren.loc, "The seized target was not lifted onto the mech")
	TEST_ASSERT(gardren.Move(target_turf, EAST), "The mech could not step forward with a target in the fist")
	TEST_ASSERT_EQUAL(target.loc, gardren.loc, "The seized target did not ride along with the mech")

	target.resist_buckle()
	TEST_ASSERT_EQUAL(target.buckled, gardren, "A plain resist got the target out of the fist at once")

	squeeze_button.Trigger()
	TEST_ASSERT(fist.squeezing, "The squeeze button did not start squeezing the held target")
	TEST_ASSERT(HAS_TRAIT(target, TRAIT_MUTE), "The squeezed target can still speak")
	fist.process(1)
	TEST_ASSERT(target.get_oxy_loss() > 0, "The squeeze did not choke the target")
	TEST_ASSERT_EQUAL(target.get_brute_loss(), 0, "The squeeze crushed the target before it had been held long enough")
	for(var/second in 1 to 9)
		fist.process(1)
	TEST_ASSERT(target.get_brute_loss() > 0, "A long squeeze did not crush the target")
	var/obj/item/bodypart/chest = target.get_bodypart(BODY_ZONE_CHEST)
	TEST_ASSERT_NOTNULL(locate(/datum/wound/blunt/bone) in chest.wounds, "A long squeeze did not break any bones")

	var/turf/aim = locate(min(gardren.x + 3, run_loc_floor_top_right.x), gardren.y, gardren.z)
	var/brute_before = target.get_brute_loss()
	click_wrapper(pilot, aim)
	TEST_ASSERT_NULL(fist.held, "A click with a target in the fist did not throw it")
	TEST_ASSERT_NULL(target.buckled, "The thrown target is still held by the mech")
	TEST_ASSERT(!fist.squeezing, "The squeeze went on after the target was thrown")
	TEST_ASSERT(!HAS_TRAIT(target, TRAIT_MUTE) && !HAS_TRAIT(target, TRAIT_HANDS_BLOCKED), "The thrown target kept the fist's restraints")
	TEST_ASSERT(target.get_brute_loss() > brute_before, "The throw did no damage")

/// The initial impact can delete a weak target before the throw starts.
/datum/unit_test/golden_gardren_lethal_throw/Run()
	var/obj/vehicle/sealed/mecha/gardren/mech = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	mech.mob_enter(pilot, silent = TRUE)
	var/datum/component/golden_gardren_fist/fist = mech.GetComponent(/datum/component/golden_gardren_fist)
	var/mob/living/basic/cockroach/bug = allocate(/mob/living/basic/cockroach, get_step(mech, EAST))
	TEST_ASSERT(fist.grab(bug, pilot), "The cockroach could not be grabbed")
	TEST_ASSERT(fist.throw_held(pilot, get_step(mech, EAST)), "The lethal throw was rejected")
	TEST_ASSERT(QDELETED(bug) && !fist.held, "A dead target remained in the fist")

/datum/unit_test/golden_gardren_fist_release
	priority = TEST_LONGER

/datum/unit_test/golden_gardren_fist_release/Run()
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	var/turf/target_turf = get_step(gardren.loc, EAST)
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, target_turf)
	gardren.mob_enter(pilot, silent = TRUE)
	gardren.setDir(EAST)
	var/datum/component/golden_gardren_fist/fist = gardren.GetComponent(/datum/component/golden_gardren_fist)
	var/datum/action/fist_button = LAZYACCESSASSOC(gardren.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_fist)
	fist_button.Trigger()
	click_wrapper(pilot, target)
	TEST_ASSERT_EQUAL(fist.held, target, "The fist did not seize the adjacent target")
	var/datum/action/squeeze_button = LAZYACCESSASSOC(gardren.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_fist_squeeze)
	squeeze_button.Trigger()

	gardren.mob_exit(pilot, silent = TRUE)
	TEST_ASSERT_NULL(target.buckled, "The fist kept the target after its pilot left")
	TEST_ASSERT_NULL(fist.held, "The fist still references the target it let go of")
	TEST_ASSERT(!fist.squeezing, "The fist kept squeezing after its pilot left")
	TEST_ASSERT(!HAS_TRAIT(target, TRAIT_HANDS_BLOCKED) && !HAS_TRAIT(target, TRAIT_MUTE), "The released target kept the fist's restraints")
	TEST_ASSERT_EQUAL(target.loc, target_turf, "The released target was not put down in front of the mech")

/datum/unit_test/golden_gardren_fist_objects

/datum/unit_test/golden_gardren_fist_objects/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/mech = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	pilot.add_or_update_variable_actionspeed_modifier(/datum/actionspeed_modifier/base, multiplicative_slowdown = 1)
	var/turf/front_turf = get_step(mech.loc, EAST)
	mech.mob_enter(pilot, silent = TRUE)
	mech.setDir(EAST)
	pilot.set_combat_mode(TRUE)
	var/datum/component/golden_gardren_fist/fist = mech.GetComponent(/datum/component/golden_gardren_fist)
	var/datum/action/fist_button = LAZYACCESSASSOC(mech.occupant_actions, pilot, /datum/action/vehicle/sealed/mecha/golden_gardren_fist)
	fist_button.Trigger()

	var/obj/item/wrench/wrench = allocate(/obj/item/wrench, front_turf)
	click_wrapper(pilot, wrench)
	TEST_ASSERT_NULL(fist.held, "The fist took an ordinary item")
	var/obj/structure/girder/girder = allocate(/obj/structure/girder, front_turf)
	click_wrapper(pilot, girder)
	TEST_ASSERT_NULL(fist.held, "The fist took a building part")
	qdel(girder)

	var/obj/structure/table/table = allocate(/obj/structure/table, front_turf)
	var/table_pixel_w = table.pixel_w
	click_wrapper(pilot, table)
	TEST_ASSERT_EQUAL(fist.held, table, "The fist did not take the table immediately on click")
	TEST_ASSERT(!table.anchored, "The table stayed bolted down in the fist")
	TEST_ASSERT_EQUAL(table.loc, mech.loc, "The held table was not lifted onto the mech")
	TEST_ASSERT(table.pixel_w > table_pixel_w, "The held table is not drawn in front of a mech facing east")

	var/turf/next = get_step(mech.loc, NORTH)
	TEST_ASSERT(mech.Move(next, NORTH), "The mech could not step with a table in the fist")
	TEST_ASSERT_EQUAL(table.loc, mech.loc, "The held table did not ride along with the mech")
	TEST_ASSERT_EQUAL(table.pixel_w, table_pixel_w, "The held table was not moved in front of the mech when it turned")

	var/turf/aim = locate(mech.x, min(mech.y + 3, run_loc_floor_top_right.y), mech.z)
	click_wrapper(pilot, aim)
	TEST_ASSERT_NULL(fist.held, "A click with a table in the fist did not throw it")
	TEST_ASSERT(table.throwing || table.loc != mech.loc, "The table was not thrown")
	TEST_ASSERT_EQUAL(table.pixel_w, table_pixel_w, "The thrown table kept the fist's offset")

/datum/unit_test/golden_gardren_pai_reinstall

/datum/unit_test/golden_gardren_pai_reinstall/Run()
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden, get_step(gardren, EAST))
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	gardren.mob_enter(driver, silent = TRUE)
	var/obj/item/pai_card/card = allocate(/obj/item/pai_card, golden)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, card)
	card.set_personality(pai)
	var/datum/golden_gardren_pai/link = allocate(/datum/golden_gardren_pai, golden, card)
	link.online = TRUE
	link.refresh()
	var/revision = link.revision
	TEST_ASSERT_NULL(golden_gardren_combine_recheck(golden, gardren, pai, driver, revision), "The original pAI operator could not confirm assembly")

	var/datum/component/golden_gardren_shield/shield = golden.GetComponent(/datum/component/golden_gardren_shield)
	var/datum/action/vehicle/sealed/mecha/golden_gardren_shield/shield_button = locate() in link.control_actions
	TEST_ASSERT_NOTNULL(shield_button, "The pAI did not receive the shield button")
	shield_button.Trigger()
	TEST_ASSERT(shield.active, "The pAI could not raise Golden's shield")
	link.eject_card()
	TEST_ASSERT(!shield.active, "Golden kept its shield up after its only operator was removed")

	card.forceMove(golden)
	link = allocate(/datum/golden_gardren_pai, golden, card)
	link.online = TRUE
	link.refresh()
	TEST_ASSERT_NOTNULL(golden_gardren_combine_recheck(golden, gardren, pai, driver, revision), "Reinstalling the same card reused the previous confirmation")
	TEST_ASSERT_NULL(golden_gardren_combine_recheck(golden, gardren, pai, driver, link.revision), "The reinstalled pAI could not give a new confirmation")

/// The cockpit may substitute for free hands, but must respect locks and other restraints.
/datum/unit_test/golden_gardren_pai_port/Run()
	var/obj/vehicle/sealed/mecha/gardren/host = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/vehicle/sealed/mecha/golden/neighbor = allocate(/obj/vehicle/sealed/mecha/golden, get_step(host, EAST))
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	host.mob_enter(pilot, silent = TRUE)
	var/obj/item/pai_card/card = allocate(/obj/item/pai_card, host)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, card)
	card.set_personality(pai)
	var/datum/golden_gardren_pai/link = allocate(/datum/golden_gardren_pai, host, card)
	neighbor.dna_lock = "other pilot"
	SEND_SIGNAL(host, COMSIG_MOUSEDROPPED_ONTO, neighbor, pilot, null)
	TEST_ASSERT_NULL(neighbor.pai_link, "Pairing bypassed the neighbor's DNA lock")
	neighbor.dna_lock = null
	ADD_TRAIT(pilot, TRAIT_HANDS_BLOCKED, TRAIT_SOURCE_UNIT_TESTS)
	pilot.AltClickSecondaryOn(host)
	REMOVE_TRAIT(pilot, TRAIT_HANDS_BLOCKED, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(card.loc, host, "A restrained pilot could eject the card")
	SEND_SIGNAL(host, COMSIG_MOUSEDROPPED_ONTO, neighbor, pilot, null)
	TEST_ASSERT_EQUAL(neighbor.pai_link, link, "The pilot could not pair a free neighbor from the cockpit")
	pilot.AltClickSecondaryOn(host)
	TEST_ASSERT_EQUAL(card.loc, get_turf(host), "The pilot could not eject the card from the cockpit")
	TEST_ASSERT_NULL(neighbor.pai_link, "Ejecting the card retained the neighboring link")

/datum/unit_test/golden_gardren_pai_burst
	/// Targets recorded before each projectile left the gun.
	var/list/targets = list()

/datum/unit_test/golden_gardren_pai_burst/proc/record_shot(datum/source, obj/projectile/shot, atom/target)
	SIGNAL_HANDLER
	targets += target
	if(length(targets) == 1)
		var/obj/item/item = target
		item.moveToNullspace()

/datum/unit_test/golden_gardren_pai_burst/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, allocate(/obj/item/pai_card, frame))
	var/obj/item/mecha_parts/mecha_equipment/weapon/ballistic/lmg/gun = frame.get_machine_gun()
	var/turf/aim = get_step(frame, NORTH)
	var/obj/item/target = allocate(/obj/item/crowbar, aim)
	RegisterSignal(gun, COMSIG_PROJECTILE_BEFORE_FIRE, PROC_REF(record_shot))
	TEST_ASSERT(gun.action(pai, target, list(ICON_X = "16", ICON_Y = "16")), "The pAI failed to fire a burst")
	UnregisterSignal(gun, COMSIG_PROJECTILE_BEFORE_FIRE)
	TEST_ASSERT_EQUAL(length(targets), gun.projectiles_per_shot, "Losing the target interrupted the burst")
	TEST_ASSERT_EQUAL(targets[1], target, "The initial shot lost its target")
	TEST_ASSERT_EQUAL(targets[2], aim, "The second shot lost the original target tile")

/datum/unit_test/golden_gardren_pai_handover
	/// Angle measured on the actual projectile before it leaves the gun.
	var/shot_angle

/datum/unit_test/golden_gardren_pai_handover/proc/record_shot(obj/item/source, obj/projectile/shot)
	SIGNAL_HANDLER
	shot_angle = shot.angle
	TEST_ASSERT_EQUAL(shot.starting, get_turf(source), "The pAI shot did not originate on the controlled tile")

/datum/unit_test/golden_gardren_pai_handover/Run()
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	frame.mob_enter(driver, silent = TRUE)
	frame.mob_enter(gunner, silent = TRUE)
	var/obj/item/pai_card/card = allocate(/obj/item/pai_card, frame)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, card)
	card.set_personality(pai)
	var/datum/golden_gardren_pai/link = allocate(/datum/golden_gardren_pai, frame, card)
	link.online = TRUE
	link.refresh()
	TEST_ASSERT_EQUAL(frame.occupant_amount(), 2, "The pAI took a physical seat")
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), NONE, "The pAI got controls with a full, conscious crew")
	TEST_ASSERT(!(SEND_SIGNAL(pai, COMSIG_MOB_CLICKON, frame, list(SHIFT_CLICK = TRUE)) & COMSIG_MOB_CANCEL_CLICKON), "A standby pAI cannot examine the frame")

	driver.SetUnconscious(10 SECONDS, ignore_canstun = TRUE)
	TEST_ASSERT_EQUAL(frame.seat_operator(VEHICLE_CONTROL_DRIVE), pai, "The pAI did not take over from the unconscious driver")
	TEST_ASSERT(locate(/datum/action/vehicle/sealed/mecha/mech_view_stats) in link.control_actions, "The backup driver lost View Stats")
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), (VEHICLE_CONTROL_DRIVE | VEHICLE_CONTROL_MELEE | VEHICLE_CONTROL_SETTINGS), "The pAI simultaneously gained the gunner's controls")
	TEST_ASSERT_EQUAL(frame.find_seat_occupant(VEHICLE_CONTROL_DRIVE), driver, "The backup operator displaced the physical driver")
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(driver), NONE, "Two actors could drive at the same time")
	TEST_ASSERT_EQUAL(pai.remote_control, frame, "Movement was not relayed to the frame")
	frame.setDir(NORTH)
	frame.relaymove(pai, EAST)
	TEST_ASSERT_EQUAL(frame.dir, EAST, "The pAI could not turn the frame using the driving controls")
	var/mob/living/carbon/human/consistent/target = allocate(/mob/living/carbon/human/consistent, get_step(frame, EAST))
	pai.set_combat_mode(FALSE)
	click_wrapper(pai, target)
	TEST_ASSERT(target.get_brute_loss() > 0, "A pAI driver only pushed an adjacent target")
	TEST_ASSERT(TIMER_COOLDOWN_RUNNING(frame, COOLDOWN_MECHA_MELEE_ATTACK), "The pAI punch bypassed the normal melee cooldown")
	TEST_ASSERT(!pai.combat_mode, "The pAI stayed in combat mode after a mech punch")

	driver.SetUnconscious(0, ignore_canstun = TRUE)
	TEST_ASSERT_EQUAL(frame.seat_operator(VEHICLE_CONTROL_DRIVE), driver, "The waking driver did not reclaim the controls")
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), NONE, "The pAI kept access after the driver woke up")
	TEST_ASSERT_NULL(pai.remote_control, "The pAI retained its movement relay when the crew was back in control")
	frame.mob_exit(gunner, silent = TRUE)
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), VEHICLE_CONTROL_EQUIPMENT, "The pAI did not take the vacant gunner role")
	TEST_ASSERT(!frame.is_driver(pai), "The pAI could drive as gunner")
	var/obj/item/mecha_parts/mecha_equipment/weapon/laser = frame.equip_by_category[MECHA_L_ARM]
	var/turf/aim = get_step(get_step(frame, NORTH), NORTH)
	frame.setDir(NORTH)
	TEST_ASSERT(!(SEND_SIGNAL(pai, COMSIG_MOB_CLICKON, aim, list(SHIFT_CLICK = TRUE)) & COMSIG_MOB_CANCEL_CLICKON), "The gunner cannot examine targets")
	RegisterSignal(laser, COMSIG_PROJECTILE_BEFORE_FIRE, PROC_REF(record_shot))
	click_wrapper(pai, aim)
	UnregisterSignal(laser, COMSIG_PROJECTILE_BEFORE_FIRE)
	TEST_ASSERT(TIMER_COOLDOWN_RUNNING(frame, COOLDOWN_MECHA_EQUIPMENT(laser.type)), "A pAI gunner could not fire by clicking")
	TEST_ASSERT_EQUAL(shot_angle, 0, "A pAI aiming due north fired off-axis")
	frame.mob_exit(driver, silent = TRUE)
	TEST_ASSERT(frame.is_driver(pai), "The pAI could not take its preferred role in the empty frame")
	link.preferred_seat = VEHICLE_CONTROL_EQUIPMENT
	link.refresh()
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), VEHICLE_CONTROL_EQUIPMENT, "The pAI could not choose a single role in an empty frame")
	frame.mob_enter(driver, silent = TRUE)
	frame.mob_enter(gunner, silent = TRUE)
	TEST_ASSERT_EQUAL(frame.seat_operator(VEHICLE_CONTROL_DRIVE), driver, "A pAI affected the physical driver's seat assignment")
	TEST_ASSERT_EQUAL(frame.seat_operator(VEHICLE_CONTROL_EQUIPMENT), gunner, "A pAI prevented a human gunner from reclaiming their seat")
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), NONE, "The pAI retained control when both crew members returned")
	frame.mob_exit(gunner, silent = TRUE)
	SEND_SIGNAL(pai, COMSIG_MOB_LOGOUT)
	TEST_ASSERT_EQUAL(frame.mecha_control_flags(pai), NONE, "The disconnected pAI kept its controls")
	TEST_ASSERT_NULL(pai.remote_control, "The disconnected pAI kept its movement relay")
	qdel(frame)
	TEST_ASSERT(!QDELETED(card) && isturf(card.loc), "Deleting the frame deleted or stranded the same pAI card")
	TEST_ASSERT_EQUAL(pai.loc, card, "The pAI personality was lost when ejecting its card")

/datum/unit_test/golden_gardren_pai_pair

/datum/unit_test/golden_gardren_pai_pair/Run()
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/obj/vehicle/sealed/mecha/golden/golden = allocate(/obj/vehicle/sealed/mecha/golden, get_step(gardren, EAST))
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	golden.mob_enter(gunner, silent = TRUE)
	gardren.mob_enter(driver, silent = TRUE)
	var/obj/item/pai_card/card = allocate(/obj/item/pai_card, gardren)
	var/mob/living/silicon/pai/pai = allocate(/mob/living/silicon/pai, card)
	card.set_personality(pai)
	var/datum/golden_gardren_pai/link = allocate(/datum/golden_gardren_pai, gardren, card)
	link.online = TRUE
	TEST_ASSERT(link.connect_pair(golden, gardren), "The pAI did not link the pair")
	TEST_ASSERT_NULL(link.controlled, "The pAI took control from an awake operator")
	driver.SetUnconscious(10 SECONDS, ignore_canstun = TRUE)
	TEST_ASSERT_EQUAL(gardren.seat_operator(VEHICLE_CONTROL_DRIVE), pai, "The pAI could not act as Gardren's operator")
	TEST_ASSERT_NULL(golden_gardren_combine_blocker(golden, gardren), "A physical operator and pAI could not attempt to assemble")
	var/revision = link.revision
	driver.SetUnconscious(0, ignore_canstun = TRUE)
	driver.SetUnconscious(10 SECONDS, ignore_canstun = TRUE)
	TEST_ASSERT_NOTNULL(golden_gardren_combine_recheck(golden, gardren, gunner, pai, revision), "A stale pAI confirmation survived a handover")

	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, get_turf(gardren), TRUE)
	TEST_ASSERT(frame.assemble(golden, gardren, gunner, pai), "The physical operator and pAI could not assemble")
	TEST_ASSERT_EQUAL(driver.loc, frame, "The unconscious driver was left in the docked half")
	TEST_ASSERT_EQUAL(card.loc, frame, "The original pAI card was not transferred into the assembled frame")
	TEST_ASSERT_EQUAL(frame.seat_operator(VEHICLE_CONTROL_DRIVE), pai, "The pAI did not retain the driver role after assembly")
	revision = link.revision
	frame.play_transformation("golden_gardren-retract", 0.8 SECONDS)
	TEST_ASSERT_NOTNULL(frame.separate_blocker(), "Another separation was allowed during retraction")
	driver.SetUnconscious(0, ignore_canstun = TRUE)
	driver.SetUnconscious(10 SECONDS, ignore_canstun = TRUE)
	sleep(0.8 SECONDS)
	TEST_ASSERT_NOTNULL(golden_gardren_separate_recheck(frame, pai, gunner, revision), "A stale pAI confirmation survived a handover during retraction")
	TEST_ASSERT_NULL(golden_gardren_separate_recheck(frame, pai, gunner, link.revision), "The current operators could not separate after retraction")
	TEST_ASSERT(frame.disassemble(), "The physical operator and pAI could not disassemble")
	TEST_ASSERT_NOTNULL(golden_gardren_combine_blocker(golden, gardren), "Reassembly was allowed during undocking")
	sleep(1.4 SECONDS)
	TEST_ASSERT_NULL(golden_gardren_combine_blocker(golden, gardren), "Reassembly was blocked after undocking")
	TEST_ASSERT_EQUAL(card.loc, gardren, "The original card did not return to its carrier after separation")
	TEST_ASSERT_EQUAL(driver.loc, gardren, "The unconscious driver did not return to Gardren")
	TEST_ASSERT_EQUAL(link.controlled, gardren, "The pAI no longer controlled the unconscious driver's half")

	golden.mob_exit(gunner, silent = TRUE)
	link.selected = golden
	link.refresh()
	TEST_ASSERT_EQUAL(link.controlled, golden, "The pAI could not switch to the other linked mech")
	TEST_ASSERT_EQUAL(gardren.mecha_control_flags(pai), NONE, "The pAI could still operate its old mech")
	TEST_ASSERT_NOTNULL(golden_gardren_combine_blocker(golden, gardren), "One pAI was accepted as two operators")
	qdel(golden)
	TEST_ASSERT_EQUAL(card.loc, gardren, "Losing the remote chassis moved the card")
	TEST_ASSERT_EQUAL(link.controlled, gardren, "Losing the remote chassis did not return control to the carrier")

/datum/unit_test/golden_gardren_eject_reserved_landing
	normal_floor_required = TRUE

/datum/unit_test/golden_gardren_eject_reserved_landing/Run()
	restore_atmos()
	var/turf/origin = get_step(run_loc_floor_bottom_left, NORTHEAST)
	var/turf/reserved = get_step(origin, EAST)
	for(var/turf/tile in orange(1, origin))
		if(tile != reserved)
			allocate(/obj/structure/barricade/wooden, tile)
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = allocate(/obj/vehicle/sealed/mecha/golden_gardren, origin)
	var/mob/living/carbon/human/consistent/driver = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/gunner = allocate(/mob/living/carbon/human/consistent)
	frame.mob_enter(driver, silent = TRUE)
	frame.mob_enter(gunner, silent = TRUE)
	var/datum/component/golden_gardren_ejection/ejection = frame.GetComponent(/datum/component/golden_gardren_ejection)
	TEST_ASSERT(ejection.start(driver), "The ejection countdown did not start")
	TEST_ASSERT(ejection.choose_landing(gunner, reserved), "The second pilot could not reserve the only free landing")
	ejection.eject()
	TEST_ASSERT_EQUAL(golden_gardren_capsule_target(gunner, origin), reserved, "The first pilot's fallback took the second pilot's landing")
	TEST_ASSERT_EQUAL(driver.loc, origin, "The unassigned pilot did not exit at the frame when no free landing remained")

/datum/unit_test/golden_gardren_fist_replaced_target
	priority = TEST_LONGER

/datum/unit_test/golden_gardren_fist_replaced_target/Run()
	var/obj/vehicle/sealed/mecha/gardren/gardren = allocate(/obj/vehicle/sealed/mecha/gardren)
	var/mob/living/carbon/human/consistent/pilot = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/consistent/first = allocate(/mob/living/carbon/human/consistent, get_step(gardren, EAST))
	var/mob/living/carbon/human/consistent/second = allocate(/mob/living/carbon/human/consistent, get_step(gardren, NORTHEAST))
	var/mob/living/carbon/human/consistent/slow/rescuer = allocate(/mob/living/carbon/human/consistent/slow, get_step(gardren, NORTH))
	gardren.mob_enter(pilot, silent = TRUE)
	var/datum/component/golden_gardren_fist/fist = gardren.GetComponent(/datum/component/golden_gardren_fist)
	TEST_ASSERT(fist.grab(first, pilot), "The first target was not grabbed")
	gardren.user_unbuckle_mob(first, rescuer)
	TEST_ASSERT(DOING_INTERACTION_WITH_TARGET(rescuer, gardren), "The rescuer did not start a timed rescue")
	fist.release()
	var/rescue_still_pending = fist.escaping
	TEST_ASSERT(fist.grab(second, pilot), "The second target was not grabbed")
	var/deadline = world.time + 5 SECONDS
	UNTIL(!DOING_INTERACTION_WITH_TARGET(rescuer, gardren) || world.time >= deadline)
	TEST_ASSERT(!DOING_INTERACTION_WITH_TARGET(rescuer, gardren), "The rescue of the first target never ended")
	TEST_ASSERT_EQUAL(second.buckled, gardren, "The first rescue released a different target")
	TEST_ASSERT(!rescue_still_pending, "The old rescue blocked escape after the first target was released")
