/// Unit test that forces various slips on a mob and checks return values and mob state to see if the slip has likely been successful.
/datum/unit_test/slips

/datum/unit_test/slips/Run()
	// Test just forced slipping, which calls turf slip code as well.
	var/mob/living/carbon/human/mso = allocate(/mob/living/carbon/human/consistent)

	TEST_ASSERT(mso.slip(100) == TRUE, "/mob/living/carbon/human/slip() returned FALSE when TRUE was expected")
	TEST_ASSERT(!!(mso.IsKnockdown()), "/mob/living/carbon/human/slip() failed to knockdown target when knockdown was expected")

	// Test the slipping component, which calls mob slip code. Just for good measure.
	var/mob/living/carbon/human/msos_friend_mso = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	var/obj/item/grown/bananapeel/specialpeel/mso_bane = allocate(/obj/item/grown/bananapeel/specialpeel, get_step(run_loc_floor_bottom_left, EAST))

	msos_friend_mso.Move(get_turf(mso_bane), EAST)
	TEST_ASSERT(!!(msos_friend_mso.IsKnockdown()), "Banana peel which should have slipping component failed to knockdown target when knockdown was expected")

/// Drying to zero removes only expired layers and clears slipperiness after the final layer.
/datum/unit_test/wet_floor_drying/Run()
	var/turf/open/floor = run_loc_floor_bottom_left
	floor.MakeSlippery(TURF_WET_WATER, 10 SECONDS)
	floor.MakeSlippery(TURF_WET_LUBE, 5 SECONDS)
	allocated += floor.GetComponent(/datum/component/wet_floor)
	TEST_ASSERT_EQUAL(SEND_SIGNAL(floor, COMSIG_TURF_IS_WET), TURF_WET_WATER|TURF_WET_LUBE, "Both wet layers should be active.")

	floor.MakeDry(TURF_WET_LUBE, TRUE, 5 SECONDS)
	TEST_ASSERT_EQUAL(SEND_SIGNAL(floor, COMSIG_TURF_IS_WET), TURF_WET_WATER, "Only the shorter lube timer should expire.")
	TEST_ASSERT_NOTNULL(floor.GetComponent(/datum/component/slippery), "Water should still be slippery.")

	floor.MakeDry(TURF_WET_WATER, TRUE, 5 SECONDS)
	TEST_ASSERT_NULL(floor.GetComponent(/datum/component/wet_floor), "The last wet layer expired.")
	TEST_ASSERT_NULL(floor.GetComponent(/datum/component/slippery), "A dry floor should not be slippery.")
