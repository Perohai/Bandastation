/obj/machinery/radio_station_desk/ui_data(mob/user)
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	var/list/profiles = list()
	for(var/id in voice_profiles)
		profiles += list(voice_profiles[id])
	return list(
		"stationName" = station_name,
		"deskReady" = is_operational && !panel_open,
		"transmitter" = !!find_antenna(),
		"intersectorEnabled" = intersector_enabled,
		"longRangeReady" = !!find_antenna(long_range_only = TRUE),
		"microphone" = mic_enabled,
		"media" = record?.name,
		"track" = record?.track_title,
		"playing" = !!stream,
		"cooldown" = CEILING(COOLDOWN_TIMELEFT(src, next_track) / (1 SECONDS), 1),
		"profiles" = profiles,
		"maxProfiles" = RADIO_STATION_MAX_PROFILES,
		"selected" = selected_profile,
		"voices" = assoc_to_keys(voice_options()),
		"phone" = phone ? list(
			"number" = phone.phone_id,
			"caller" = phone.current_call?.display_name,
			"incoming" = phone.status == PHONE_INCOMING,
			"connected" = phone.status == PHONE_CONNECTED,
			"live" = is_live_call(),
		) : null,
	)

/obj/machinery/radio_station_desk/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	var/mob/living/operator = ui.user
	if(. || !can_operate(operator))
		return
	if(action == "eject")
		if(!record)
			return FALSE
		var/obj/item/radio_station_record/medium = record
		medium.forceMove(drop_location())
		operator.put_in_hands(medium)
		return TRUE
	if(!is_operational || panel_open)
		return FALSE
	switch(action)
		if("mic")
			if(!mic_enabled && !find_antenna())
				return FALSE
			set_microphone(!mic_enabled, operator)
		if("intersector")
			if(!intersector_enabled && !find_antenna(long_range_only = TRUE))
				return FALSE
			intersector_enabled = !intersector_enabled
			operator.log_message("переключил межсекторное вещание радио [station_name]: [intersector_enabled ? "включено" : "выключено"]", LOG_GAME)
		if("play")
			return start_music(operator)
		if("stop")
			if(!stream)
				return FALSE
			stop_music()
		if("rename")
			var/label = clean_label(operator, params["name"])
			if(!label)
				return FALSE
			station_name = label
			operator.log_message("переименовал радиостанцию в «[station_name]»", LOG_GAME)
		if("save_profile")
			var/profile_id = params["id"]
			var/voice = params["voice"]
			var/list/voices = voice_options()
			if(!istext(voice) || !(voice in voices) || (!isnull(profile_id) && (!istext(profile_id) || !(profile_id in voice_profiles))))
				return FALSE
			if(isnull(profile_id) && length(voice_profiles) >= RADIO_STATION_MAX_PROFILES)
				return FALSE
			var/label = clean_label(operator, params["name"])
			if(!label)
				return FALSE
			if(isnull(profile_id))
				profile_id = "[next_profile_id++]"
			voice_profiles[profile_id] = list("id" = profile_id, "name" = label, "voice" = voice, "robotic" = params["robotic"] == TRUE)
		if("select_profile")
			var/profile_id = params["id"]
			if(!isnull(profile_id) && (!istext(profile_id) || !(profile_id in voice_profiles)))
				return FALSE
			selected_profile = profile_id
			if(mic_enabled)
				set_microphone(TRUE, operator)
		if("delete_profile")
			var/profile_id = params["id"]
			if(!istext(profile_id) || !(profile_id in voice_profiles))
				return FALSE
			voice_profiles -= profile_id
			if(selected_profile == profile_id)
				selected_profile = null
		if("answer", "reject", "patch")
			return handle_studio_call(action, operator)
		else
			return FALSE
	return TRUE

/// Call operations require physical access to the real studio line.
/obj/machinery/radio_station_desk/proc/handle_studio_call(action, mob/living/operator)
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	if(!phone || !phone.Adjacent(operator))
		return FALSE
	switch(action)
		if("answer")
			if(phone.status != PHONE_INCOMING)
				return FALSE
			phone.attack_hand(operator)
		if("reject")
			if(phone.status != PHONE_INCOMING)
				return FALSE
			phone.end_call()
		if("patch")
			if(phone.status != PHONE_CONNECTED)
				return FALSE
			if(phone.live_desk?.resolve() == src)
				phone.live_desk = null
			else
				if(!phone.can_use_handset(operator) || !find_antenna())
					return FALSE
				phone.live_desk = WEAKREF(src)
				START_PROCESSING(SSmachines, src)
			operator.log_message("переключил гостевую линию радио [station_name] [phone.live_desk ? "в эфир" : "на приватную линию"]", LOG_GAME)
			update_air_light()
	return TRUE
