/// A record, antenna and mixer must release playback on every physical teardown path.
/datum/unit_test/radio_station_equipment/Run()
	var/obj/machinery/radio_station_desk/desk = allocate(/obj/machinery/radio_station_desk)
	var/obj/machinery/radio_station_antenna/antenna = allocate(/obj/machinery/radio_station_antenna)
	var/mob/living/carbon/human/consistent/host = allocate(/mob/living/carbon/human/consistent, get_step(desk, EAST))
	var/obj/item/radio_station_record/approach/record = allocate(/obj/item/radio_station_record/approach)
	desk.set_is_operational(TRUE)
	antenna.set_is_operational(TRUE)
	TEST_ASSERT_EQUAL(desk.find_antenna(), antenna, "A powered studio must find its antenna on the same level.")
	TEST_ASSERT(host.put_in_active_hand(record), "The operator must be able to pick up the record.")
	TEST_ASSERT_EQUAL(desk.item_interaction(host, record, list()), ITEM_INTERACT_SUCCESS, "Using the medium must seat it in the deck.")
	TEST_ASSERT_EQUAL(record.loc, desk, "The accepted medium must physically move into the deck.")
	desk.set_microphone(TRUE, host)
	TEST_ASSERT(desk.start_music(host), "The supplied record must have a valid bundled sound and start playback.")
	TEST_ASSERT(!desk.start_music(host), "Two operators must not start overlapping playback on one deck.")
	var/channel = desk.stream.channel
	antenna.set_panel_open(TRUE)
	desk.process(1)
	TEST_ASSERT(!desk.mic_enabled, "Opening the antenna must close the live microphone.")
	TEST_ASSERT_NULL(desk.stream, "Losing the antenna must tear down the music stream.")
	TEST_ASSERT(!(num2text(channel) in SSsounds.using_channels), "The studio must free its reserved audio channel.")
	antenna.set_panel_open(FALSE)
	TEST_ASSERT_EQUAL(desk.find_antenna(), antenna, "Closing the antenna must restore the path.")
	TEST_ASSERT(!desk.start_music(host), "Restoring the path must preserve the music cooldown.")
	record.forceMove(get_turf(host))
	TEST_ASSERT_NULL(desk.record, "Moving the medium out must empty the deck.")
	desk.set_microphone(TRUE, host)
	desk.set_is_operational(FALSE)
	TEST_ASSERT(!desk.mic_enabled, "Losing desk power must fail closed.")

/// The radio host gets only the isolated studio access.
/datum/unit_test/radio_station_access/Run()
	var/obj/item/card/id/away/radio_host/card = allocate(/obj/item/card/id/away/radio_host)
	var/list/accesses = card.GetAccess()
	TEST_ASSERT_EQUAL(length(accesses), 1, "The host's card must have only one access.")
	TEST_ASSERT(ACCESS_AWAY_RADIO_STATION in accesses, "The host's card must open studio doors.")


/// The public packet honors the live microphone and exposes only the configured stage name.
/datum/unit_test/radio_station_speech
	/// The last native packet seen by the listening radio.
	var/list/received

/datum/unit_test/radio_station_speech/Run()
	var/obj/machinery/radio_station_desk/desk = allocate(/obj/machinery/radio_station_desk)
	var/obj/machinery/radio_station_antenna/antenna = allocate(/obj/machinery/radio_station_antenna)
	var/mob/living/carbon/human/consistent/host = allocate(/mob/living/carbon/human/consistent, get_step(desk, EAST))
	var/obj/item/radio/entertainment/listener = allocate(/obj/item/radio/entertainment)
	desk.set_is_operational(TRUE)
	antenna.set_is_operational(TRUE)
	listener.set_listening(TRUE)
	RegisterSignal(listener, COMSIG_RADIO_RECEIVE_MESSAGE, PROC_REF(on_broadcast))
	desk.Hear(host, /datum/language/common, "studio check", null, null, null, list(), list(), 7)
	TEST_ASSERT_NULL(received, "Room speech must stay local with the microphone closed.")
	desk.voice_profiles["1"] = list("name" = "On-air guest", "voice" = "Обычный")
	desk.selected_profile = "1"
	desk.set_microphone(TRUE, host)
	desk.Hear(host, /datum/language/common, "studio check", null, null, null, list(), list(MODE_RELAY = TRUE), 7)
	TEST_ASSERT_NULL(received, "Relayed speech must not feed back through the studio microphone.")
	desk.Hear(host, /datum/language/common, "studio check", null, null, null, list(), list(), 7)
	TEST_ASSERT_NOTNULL(received, "The native entertainment radio should receive the studio packet.")
	TEST_ASSERT_EQUAL(received["message"], "studio check", "The radio packet should carry the given line.")
	TEST_ASSERT_EQUAL(received["name"], "On-air guest", "The packet should expose only the selected alias.")
	TEST_ASSERT_NULL(received["job"], "A voice alias must not reveal the speaker's job.")

/// Capture the information actually emitted by the receiving radio.
/datum/unit_test/radio_station_speech/proc/on_broadcast(obj/item/radio/source, list/data)
	SIGNAL_HANDLER
	received = data.Copy()

/// A working long-range antenna opens ship downlinks across sector boundaries only when requested.
/datum/unit_test/radio_station_intersector
	var/list/original_overmap
	var/sector_id = "radio_intersector_test"

/datum/unit_test/radio_station_intersector/Destroy()
	if(original_overmap || SSstationtrauma_space_voyage.sectors[sector_id])
		SSmapping.current_map.space_overmap = original_overmap
		SSstationtrauma_space_voyage.sectors -= sector_id
	return ..()

/datum/unit_test/radio_station_intersector/Run()
	var/list/station_levels = SSmapping.levels_by_trait(ZTRAIT_STATION)
	TEST_ASSERT(length(station_levels), "The test needs a station level separate from the test room.")
	var/turf/origin = locate(run_loc_floor_bottom_left.x, run_loc_floor_bottom_left.y, station_levels[1])
	var/obj/machinery/radio_station_antenna/standard = allocate(/obj/machinery/radio_station_antenna, origin)
	var/obj/machinery/radio_station_antenna/long_range/long_range = allocate(/obj/machinery/radio_station_antenna/long_range, origin)
	var/obj/machinery/telecomms/allinone/ship/remote_node = allocate(/obj/machinery/telecomms/allinone/ship)
	long_range.set_is_operational(TRUE)
	remote_node.set_is_operational(TRUE)
	remote_node.on = TRUE

	original_overmap = SSmapping.current_map.space_overmap
	SSmapping.current_map.space_overmap = list("station_id" = "test")
	SSstationtrauma_space_voyage.sectors[sector_id] = allocate(/datum/stationtrauma_overmap_sector/space)
	var/datum/stationtrauma_lost_space/remote_level = allocate(/datum/stationtrauma_lost_space)
	remote_level.level = SSmapping.z_list[remote_node.z]
	remote_level.sector_id = sector_id
	GLOB.stationtrauma_lost_spaces += remote_level
	TEST_ASSERT(!stationtrauma_comms_in_range(long_range, remote_node), "The ship node must be outside the ordinary communications range.")

	var/datum/signal/subspace/signal = allocate(/datum/signal/subspace)
	signal.frequency = FREQ_ENTERTAINMENT
	TEST_ASSERT(!(remote_node.z in standard.downlink_levels(signal, TRUE)), "A standard antenna cannot open a cross-sector downlink.")
	TEST_ASSERT(!(remote_node.z in long_range.downlink_levels(signal)), "A long-range antenna defaults to local broadcast.")
	TEST_ASSERT(remote_node.z in long_range.downlink_levels(signal, TRUE), "Intersector broadcast must reach a working ship node.")
	remote_node.on = FALSE
	TEST_ASSERT(!(remote_node.z in long_range.downlink_levels(signal, TRUE)), "An inactive remote ship node must not receive the broadcast.")
	remote_node.on = TRUE
	long_range.set_panel_open(TRUE)
	TEST_ASSERT(!(remote_node.z in long_range.downlink_levels(signal, TRUE)), "A disabled long-range antenna must close the cross-sector downlink.")
