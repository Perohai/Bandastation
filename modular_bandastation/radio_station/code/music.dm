/// Physical records and cassettes declare a trusted round resource at compile time.
/obj/item/radio_station_record
	name = "blank vinyl record"
	desc = "Пластинка без записи. Подходит для студийного проигрывателя."
	icon = 'modular_bandastation/radio_station/icons/studio.dmi'
	icon_state = "record"
	w_class = WEIGHT_CLASS_SMALL
	/// Title announced to listeners.
	var/track_title
	/// Bundled sound, set only on a trusted subtype.
	var/track_sound

/obj/item/radio_station_record/examine(mob/user)
	. = ..()
	. += track_title ? span_notice("Запись: [track_title].") : span_notice("Носитель пуст.")

/obj/item/radio_station_record/approach
	name = "Approach Lights vinyl record"
	track_title = "Огни сближения"
	track_sound = 'modular_bandastation/radio_station/sound/approach_lights.ogg'

/obj/item/radio_station_record/cassette
	name = "blank audiocassette"
	desc = "Компактная аудиокассета для студийного проигрывателя."
	icon_state = "cassette"

/obj/item/radio_station_record/cassette/night
	name = "Night Watch audiocassette"
	track_title = "Ночная вахта"
	track_sound = 'modular_bandastation/radio_station/sound/night_watch.ogg'

/// Refresh only the desk that has an open microphone or a playing deck.
/obj/machinery/radio_station_desk/process(seconds_per_tick)
	if(!find_antenna())
		disconnect_studio_bus()
		return PROCESS_KILL
	if(mic_enabled && !can_operate(mic_operator?.resolve()))
		set_microphone(FALSE)
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	if(phone?.live_desk?.resolve() == src && !is_live_call())
		phone.live_desk = null
	if(stream)
		stream.refresh()
	update_air_light()
	if(!mic_enabled && !stream && !is_live_call())
		return PROCESS_KILL

/// Start the physical medium if the desk and antenna are available.
/obj/machinery/radio_station_desk/proc/start_music(mob/living/operator)
	var/obj/machinery/radio_station_antenna/antenna = find_antenna()
	if(!antenna || stream || !record?.track_sound || !COOLDOWN_FINISHED(src, next_track))
		return FALSE
	var/duration = SSsounds.get_sound_length(record.track_sound)
	if(!duration)
		balloon_alert(operator, "запись повреждена")
		return FALSE
	if(length(SSsounds.using_channels) >= SSsounds.available_channels_left())
		balloon_alert(operator, "нет свободного звукового канала")
		return FALSE
	stream = new(src, record.track_sound, record.track_title, duration)
	stream.refresh()
	START_PROCESSING(SSmachines, src)
	update_air_light()
	operator.log_message("запустил запись «[record.track_title]» на радио [station_name]", LOG_GAME)
	return TRUE

/// Stop and free the stream before ejecting, deconstructing or losing power.
/obj/machinery/radio_station_desk/proc/stop_music()
	if(!stream)
		return
	QDEL_NULL(stream)
	COOLDOWN_START(src, next_track, RADIO_STATION_MUSIC_COOLDOWN)
	update_air_light()
	SStgui.update_uis(src)

/// One track owns one sound channel and a set of distinct listeners.
/datum/radio_station_stream
	/// Desk that owns this stream.
	var/obj/machinery/radio_station_desk/desk
	/// Reusable sound object for starts and volume changes.
	var/sound/audio
	/// Title shown when a listener first tunes in.
	var/title
	/// Round time the record started.
	var/started_at
	/// Round time the record ends.
	var/ends_at
	/// Mixer channel reserved until the record stops.
	var/channel
	/// Current listeners keyed by mob, with their last applied playback gain.
	var/list/listeners = list()
	COOLDOWN_DECLARE(next_refresh)

/datum/radio_station_stream/New(obj/machinery/radio_station_desk/desk, track_file, track_title, duration)
	src.desk = desk
	channel = SSsounds.reserve_sound_channel_for_datum(src)
	title = track_title
	started_at = world.time
	ends_at = started_at + duration
	audio = sound(track_file, repeat = FALSE, wait = FALSE, channel = channel)
	return ..()

/datum/radio_station_stream/Destroy()
	for(var/mob/listener as anything in listeners)
		remove_listener(listener)
	desk = null
	audio = null
	return ..()

/// Recompute coverage only during playback using radios registered to the public frequency.
/datum/radio_station_stream/proc/refresh()
	var/obj/machinery/radio_station_antenna/antenna = desk.find_antenna()
	if(!antenna || world.time >= ends_at)
		desk.stop_music()
		return
	if(!COOLDOWN_FINISHED(src, next_refresh))
		return
	COOLDOWN_START(src, next_refresh, RADIO_STATION_MUSIC_REFRESH)
	var/datum/signal/subspace/signal = new
	signal.frequency = FREQ_ENTERTAINMENT
	var/list/levels = antenna.downlink_levels(signal, desk.intersector_enabled)
	qdel(signal)
	var/list/radios = list()
	for(var/obj/item/radio/radio as anything in GLOB.all_radios["[FREQ_ENTERTAINMENT]"])
		if(radio.is_on() && radio.get_listening() && radio.can_receive(FREQ_ENTERTAINMENT, levels))
			radios += radio
	var/list/audience = mob_only_listeners(get_hearers_in_radio_ranges(radios))
	for(var/mob/listener as anything in listeners)
		if(!(listener in audience))
			remove_listener(listener)
	for(var/mob/listener as anything in audience)
		update_listener(listener)

/// Resume a station's record from its current position when a listener tunes in.
/datum/radio_station_stream/proc/update_listener(mob/listener)
	var/volume = listener.client?.prefs.read_preference(/datum/preference/numeric/volume/sound_jukebox)
	if(!volume || HAS_TRAIT(listener, TRAIT_DEAF))
		remove_listener(listener)
		return
	volume = RADIO_STATION_MUSIC_VOLUME * volume / 100
	var/previous_volume = listeners[listener]
	if(previous_volume == volume)
		return
	audio.volume = volume
	if(isnull(previous_volume))
		RegisterSignals(listener, list(COMSIG_MOB_LOGOUT, COMSIG_QDELETING), PROC_REF(listener_left))
		RegisterSignal(listener, COMSIG_MOB_JUKEBOX_PREFERENCE_APPLIED, PROC_REF(volume_changed))
		audio.status = 0
		audio.offset = max(0, world.time - started_at)
		to_chat(listener, span_enteradio("\[[html_encode(desk.station_name)]\] В эфире: [html_encode(title)]"))
	else
		audio.offset = null
		audio.status = SOUND_UPDATE
	listeners[listener] = volume
	SEND_SOUND(listener, audio)

/// Forget disconnected or deleted listeners immediately.
/datum/radio_station_stream/proc/listener_left(mob/source)
	SIGNAL_HANDLER
	remove_listener(source)

/// Muting from preferences takes effect immediately even between refresh ticks.
/datum/radio_station_stream/proc/volume_changed(mob/source)
	SIGNAL_HANDLER
	update_listener(source)

/// Remove a listener and stop this stream's sound channel for them.
/datum/radio_station_stream/proc/remove_listener(mob/listener)
	if(!(listener in listeners))
		return
	listeners -= listener
	UnregisterSignal(listener, list(COMSIG_MOB_LOGOUT, COMSIG_QDELETING, COMSIG_MOB_JUKEBOX_PREFERENCE_APPLIED))
	SEND_SOUND(listener, sound(null, channel = channel))
