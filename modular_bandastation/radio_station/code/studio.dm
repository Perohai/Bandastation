/// One powered desk hosts the microphone, physical music deck and broadcast controls.
/obj/machinery/radio_station_desk
	name = "broadcast mixing desk"
	desc = "Пульт эфира с микрофоном и проигрывателем для пластинок и кассет."
	icon = 'icons/obj/machines/telecomms.dmi'
	icon_state = "comm_server"
	density = TRUE
	use_power = IDLE_POWER_USE
	idle_power_usage = BASE_MACHINE_IDLE_CONSUMPTION
	interaction_flags_machine = NONE
	light_range = 2
	light_power = 1
	light_color = COLOR_RED
	light_on = FALSE
	circuit = /obj/item/circuitboard/machine/radio_station_desk
	/// Public station label.
	var/station_name = "Радио Примеры"
	/// Operator has opened the studio microphone.
	var/mic_enabled = FALSE
	/// Operator has requested cross-sector broadcast to ship receivers.
	var/intersector_enabled = FALSE
	/// The host holding the live microphone controls.
	var/datum/weakref/mic_operator
	/// Bounded list of reusable stage names and voices.
	var/list/voice_profiles = list()
	/// Selected profile index, or zero for the speaker's ordinary voice.
	var/selected_profile
	/// Next stable profile key. Deleted keys are never reused by stale TGUI windows.
	var/next_profile_id = 1
	/// Inserted music medium owned by the desk.
	var/obj/item/radio_station_record/record
	/// Active music stream owned by the desk.
	var/datum/radio_station_stream/stream
	/// Registered callback to release audio at round end.
	var/datum/callback/round_end_cleanup
	COOLDOWN_DECLARE(next_speech)
	COOLDOWN_DECLARE(next_track)

/obj/machinery/radio_station_desk/Initialize(mapload)
	. = ..()
	become_hearing_sensitive(ROUNDSTART_TRAIT)
	round_end_cleanup = CALLBACK(src, PROC_REF(disconnect_studio_bus))
	SSticker.OnRoundend(round_end_cleanup)

/obj/machinery/radio_station_desk/Destroy()
	LAZYREMOVE(SSticker.round_end_events, round_end_cleanup)
	round_end_cleanup = null
	disconnect_studio_bus()
	return ..()

/obj/machinery/radio_station_desk/on_set_is_operational(old_value)
	. = ..()
	if(!is_operational)
		disconnect_studio_bus()

/obj/machinery/radio_station_desk/on_set_panel_open(old_value)
	. = ..()
	if(panel_open)
		disconnect_studio_bus()

/obj/machinery/radio_station_desk/screwdriver_act(mob/living/user, obj/item/tool)
	return default_deconstruction_screwdriver(user, tool)

/obj/machinery/radio_station_desk/crowbar_act(mob/living/user, obj/item/tool)
	if(record && panel_open)
		balloon_alert(user, "сначала извлеките носитель")
		return ITEM_INTERACT_BLOCKING
	return default_deconstruction_crowbar(user, tool)

/obj/machinery/radio_station_desk/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "RadioStation", name)
		ui.open()

/obj/machinery/radio_station_desk/ui_state(mob/user)
	return GLOB.physical_state

/// Studio access is physical, so taking over the room also grants control of its equipment.
/obj/machinery/radio_station_desk/proc/can_operate(mob/living/operator)
	return istype(operator) && !operator.incapacitated && Adjacent(operator)

/obj/machinery/radio_station_desk/item_interaction(mob/living/user, obj/item/tool, list/modifiers)
	var/obj/item/radio_station_record/medium = tool
	if(!istype(medium))
		return ..()
	if(!can_operate(user) || panel_open || record)
		balloon_alert(user, "слот недоступен")
		return ITEM_INTERACT_BLOCKING
	if(!user.transferItemToLoc(medium, src))
		return ITEM_INTERACT_BLOCKING
	record = medium
	SStgui.update_uis(src)
	return ITEM_INTERACT_SUCCESS

/obj/machinery/radio_station_desk/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == record)
		record = null
		stop_music()
		SStgui.update_uis(src)

/// Find the working transmitter on the studio's level.
/obj/machinery/radio_station_desk/proc/find_antenna(long_range_only = FALSE)
	if(!is_operational || panel_open)
		return null
	if(long_range_only || intersector_enabled)
		for(var/obj/machinery/radio_station_antenna/long_range/antenna as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/radio_station_antenna/long_range))
			if(antenna.z == z && antenna.can_transmit())
				return antenna
		if(long_range_only)
			return null
	for(var/obj/machinery/radio_station_antenna/antenna as anything in SSmachines.get_machines_by_type_and_subtypes(/obj/machinery/radio_station_antenna))
		if(antenna.z == z && antenna.can_transmit())
			return antenna
	return null

/// Atom speech has passed language, saymode and chat filters by the time it reaches Hear().
/obj/machinery/radio_station_desk/Hear(atom/movable/speaker, datum/language/message_language, raw_message, radio_freq, radio_freq_name, radio_freq_color, list/spans, list/message_mods = list(), message_range)
	. = ..()
	if(!mic_enabled || radio_freq || message_mods[MODE_RELAY] || !isliving(speaker) || get_dist(src, speaker) > RADIO_STATION_MIC_RANGE)
		return
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	if(phone?.status == PHONE_CONNECTED && phone.handset?.raised && phone.handset.holder == speaker && !phone.live_desk)
		return
	broadcast_speech(speaker, message_language, raw_message, spans, message_mods, use_profile = speaker == mic_operator?.resolve())

/// End the hot mic on logout without scanning listeners or relying on a UI closing.
/obj/machinery/radio_station_desk/proc/operator_left(mob/source)
	SIGNAL_HANDLER
	set_microphone(FALSE)

/// Transfer operating responsibility and update the studio's on-air light.
/obj/machinery/radio_station_desk/proc/set_microphone(enabled, mob/living/operator)
	var/mob/living/old_operator = mic_operator?.resolve()
	if(old_operator)
		UnregisterSignal(old_operator, list(COMSIG_MOB_LOGOUT, COMSIG_QDELETING))
	mic_operator = null
	mic_enabled = enabled
	if(enabled)
		mic_operator = WEAKREF(operator)
		RegisterSignals(operator, list(COMSIG_MOB_LOGOUT, COMSIG_QDELETING), PROC_REF(operator_left))
		START_PROCESSING(SSmachines, src)
	update_air_light()

/// Studio lamp lights while an available transmitter carries speech or music.
/obj/machinery/radio_station_desk/proc/update_air_light()
	set_light_on((mic_enabled || stream || is_live_call()) && !!find_antenna())

/// Only names accepted through the normal chat filter reach presentation fields.
/obj/machinery/radio_station_desk/proc/clean_label(mob/living/operator, value)
	if(!istext(value))
		return null
	value = trim(copytext_char(strip_html(value), 1, MAX_NAME_LEN + 1))
	if(!length(value) || (!CAN_BYPASS_FILTER(operator) && is_soft_ic_filtered(value)) || !operator.try_speak(value))
		balloon_alert(operator, "недопустимое название")
		return null
	return value

/// Profiles use fixed TTS220 voices and leave the speaker's normal speech settings intact.
/obj/machinery/radio_station_desk/proc/voice_options()
	var/static/list/options = list(
		"Обычный" = null,
		"Диктор" = /datum/tts_seed/silero/narrator,
		"Дикторша" = /datum/tts_seed/silero/xenia,
		"Грубый акцент" = /datum/tts_seed/silero/heavy,
	)
	return options

/// Emit one native vocal packet with its real source and explicit public downlinks.
/obj/machinery/radio_station_desk/proc/broadcast_speech(mob/living/speaker, datum/language/language, message, list/spans, list/mods, use_profile = FALSE)
	if(!message || !language || (speaker.client?.prefs.muted & MUTE_IC) || HAS_TRAIT(speaker, TRAIT_SIGN_LANG) || mods[MODE_CUSTOM_SAY_ERASE_INPUT])
		return
	if(!COOLDOWN_FINISHED(src, next_speech) || !speaker.try_speak(message, ignore_spam = TRUE, filterproof = TRUE))
		return
	var/obj/machinery/radio_station_antenna/antenna = find_antenna()
	if(!antenna)
		return
	var/atom/movable/virtualspeaker/voice = new(null, speaker)
	var/list/broadcast_mods = list()
	if(mods[LANGUAGE_MESSAGE_SEGMENTS])
		broadcast_mods[LANGUAGE_MESSAGE_SEGMENTS] = mods[LANGUAGE_MESSAGE_SEGMENTS]
	if(mods[MODE_SING])
		broadcast_mods[MODE_SING] = TRUE
	if(mods[WHISPER_MODE])
		message = stars(message)
		broadcast_mods -= LANGUAGE_MESSAGE_SEGMENTS
	var/list/profile = use_profile && selected_profile ? voice_profiles[selected_profile] : null
	if(profile)
		var/profile_name = profile["name"]
		var/list/options = voice_options()
		var/voice_type = options[profile["voice"]]
		voice.name = profile_name
		voice.job = null
		voice.radio_voice_label = "[html_encode(profile_name)] · [profile["voice"]]"
		if(voice_type)
			broadcast_mods[MODE_TTS_SEED_OVERRIDE] = voice_type
		if(profile["robotic"])
			broadcast_mods[MODE_TTS_FILTERS] = list(/datum/singleton/sound_effect/robot)
	var/datum/signal/subspace/vocal/radio_station/signal = new(antenna, FREQ_ENTERTAINMENT, voice, language, message, spans?.Copy() || list(), broadcast_mods)
	signal.levels = antenna.downlink_levels(signal, intersector_enabled)
	signal.data["compression"] = 0
	signal.data["frequency_name"] = html_encode(station_name)
	signal.data["frequency_color"] = RADIO_COLOR_ENTERTAIMENT
	COOLDOWN_START(src, next_speech, RADIO_STATION_SPEECH_COOLDOWN)
	speaker.log_message("Радио [station_name][profile ? " ([profile["name"]])" : ""]: [message]", LOG_SAY)
	signal.broadcast()

/// Studio broadcasts opt in to TTS220 while legacy entertainment transmitters keep their existing behavior.
/datum/signal/subspace/vocal/radio_station/should_queue_radio()
	var/atom/movable/speaker = virt?.GetSource()
	return SStts220.is_enabled && !isnull(speaker?.get_tts_seed())

/obj/item/circuitboard/machine/radio_station_desk
	name = "Broadcast Mixing Desk"
	build_path = /obj/machinery/radio_station_desk
	req_components = list(/datum/stock_part/capacitor = 1, /datum/stock_part/scanning_module = 1, /datum/stock_part/micro_laser = 1)
