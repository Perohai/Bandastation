/// Ensures we have no invalid plane/layer combos post init
/datum/unit_test/plane_layer_sanity
	priority = TEST_LONGER

/datum/unit_test/plane_layer_sanity/Run()
	// This fucker's gonna be slow, I'm sorry
	for(var/mutable_appearance/appearance)
		check_topdown_validity(appearance)
	for(var/atom/thing)
		check_topdown_validity(thing)

/// Each hologram must keep its own scanline mask and an independently movable glow.
/datum/unit_test/hologram_overlays/Run()
	var/obj/effect/overlay/holo_pad_hologram/first = allocate(/obj/effect/overlay/holo_pad_hologram)
	var/obj/effect/overlay/holo_pad_hologram/second = allocate(/obj/effect/overlay/holo_pad_hologram)
	first.render_target = "existing hologram [REF(first)]"
	var/original_target = first.render_target
	first.add_filter("existing outline", 3, outline_filter(size = 1, color = COLOR_RED))
	var/mutable_appearance/glow = first.makeHologram()
	second.makeHologram()

	TEST_ASSERT_EQUAL(first.render_target, original_target, "The existing render target was lost.")
	TEST_ASSERT_NOTEQUAL(first.render_target, second.render_target, "Two holograms share a render target.")
	TEST_ASSERT_EQUAL(glow.render_source, first.render_target, "The glow lost its source.")
	TEST_ASSERT_EQUAL(glow.plane, MUTATE_PLANE(EMISSIVE_PLANE, first), "The glow is on the wrong Z plane.")
	TEST_ASSERT(glow in first.update_overlays_on_z, "The glow would not follow the hologram across Z levels.")
	var/first_mask = first.filters["HOLO: Scanline"]:render_source
	var/second_mask = second.filters["HOLO: Scanline"]:render_source
	TEST_ASSERT_NOTEQUAL(first_mask, second_mask, "Two holograms share a scanline mask.")
	var/found_mask = FALSE
	var/found_glow = FALSE
	for(var/mutable_appearance/overlay as anything in first.overlays)
		if(overlay.icon_state == "scanline" && overlay.render_target == first_mask)
			found_mask = TRUE
		if(overlay.plane == glow.plane && overlay.render_source == first.render_target)
			found_glow = TRUE
	TEST_ASSERT(found_mask && found_glow, "Creating a second hologram broke the first hologram's overlays.")

	first.add_filter("HOLO: Color and Transparent", 1, color_matrix_filter(COLOR_BLUE))
	first.update_filters(2)
	TEST_ASSERT_EQUAL(length(first.filters), 3, "Replacing a named filter changed the filter count.")
	TEST_ASSERT_EQUAL(first.filters[1]:name, "HOLO: Color and Transparent", "The color must precede the mask.")
	TEST_ASSERT_EQUAL(first.filters[2]:name, "HOLO: Scanline", "The mask moved after the outline.")
	TEST_ASSERT_EQUAL(first.filters[3]:name, "existing outline", "The original outline lost its priority.")
