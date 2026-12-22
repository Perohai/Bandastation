/// Both icon renderers must apply alpha exactly once, including on nested layers.
/datum/unit_test/flat_icon_alpha

/datum/unit_test/flat_icon_alpha/Run()
	var/image/sample = image(icon = 'icons/hud/screen_gen.dmi', icon_state = "flash", dir = SOUTH)
	sample.alpha = 128
	check_pixel(sample, "#ffffff80", "plain alpha")

	// Mixing channels keeps BYOND from reducing the matrix to a simple RGBA tint.
	var/list/channel_mix = COLOR_MATRIX_BRG
	channel_mix[16] = 0.5
	sample.color = channel_mix
	check_pixel(sample, "#ffffff80", "half alpha from a matrix")

	var/image/parent = image(icon = 'icons/blanks/32x32.dmi', icon_state = "nothing", dir = SOUTH)
	parent.overlays += sample
	check_pixel(parent, "#ffffff80", "half-transparent overlay")

	parent.color = channel_mix
	check_pixel(parent, "#ffffff40", "composed parent and overlay matrices")
	sample.color = null
	sample.alpha = 255
	parent.overlays = list(sample)
	check_pixel(parent, "#ffffff80", "inherited matrix")
	sample.appearance_flags |= RESET_ALPHA
	parent.overlays = list(sample)
	check_pixel(parent, "#ffffff", "reset inherited alpha")
	sample.appearance_flags = RESET_COLOR
	parent.overlays = list(sample)
	check_pixel(parent, "#ffffff", "reset inherited matrix")
	parent.color = null
	parent.alpha = 255
	sample.appearance_flags = NONE

	// The output can still be opaque when the alpha-to-alpha coefficient is zero.
	channel_mix[16] = 0
	channel_mix[4] = 1
	sample.color = channel_mix
	check_pixel(sample, "#ffffff", "red converted to alpha")
	parent.overlays = list(sample)
	check_pixel(parent, "#ffffff", "overlay with red converted to alpha")

	channel_mix[4] = 0
	channel_mix[20] = 0.5
	sample.color = channel_mix
	var/image/blank = image(icon = 'icons/blanks/32x32.dmi', icon_state = "nothing")
	blank.appearance_flags = RESET_COLOR
	sample.overlays = list(blank)
	check_pixel(sample, "#ffffff80", "constant alpha on a layered base")

/datum/unit_test/flat_icon_alpha/proc/check_pixel(image/sample, expected, scenario)
	var/icon/flat = getFlatIcon(sample, no_anim = TRUE)
	var/datum/universal_icon/universal = get_flat_uni_icon(sample, defdir = SOUTH)
	var/icon/batched = universal.to_icon()
	TEST_ASSERT_EQUAL(flat.GetPixel(1, 1), expected, "getFlatIcon failed for [scenario].")
	TEST_ASSERT_EQUAL(batched.GetPixel(1, 1), expected, "get_flat_uni_icon failed for [scenario].")
