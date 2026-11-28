/// Studio line uses the existing exchange, directory, handset and reciprocal call lifecycle.
/obj/structure/transmitter/radio_station
	flags_1 = parent_type::flags_1 | NO_NEW_GAGS_PREVIEW_1
	display_name = "Радиостанция — прямой эфир"
	phone_icon = "broadcast-tower"
	/// The exact desk that admitted the current caller to the broadcast.
	var/datum/weakref/live_desk

/obj/structure/transmitter/radio_station/call_in_range(obj/structure/transmitter/other)
	return stationtrauma_comms_in_range(src, other)

/obj/structure/transmitter/radio_station/end_call()
	live_desk = null
	return ..()

/obj/structure/transmitter/radio_station/receive_call_speech(mob/living/speaker, datum/language/language, message, list/spans, list/mods)
	var/obj/machinery/radio_station_desk/desk = live_desk?.resolve()
	if(!desk || !Adjacent(desk) || !exchange?.is_operational || !handset?.holder?.client || !can_use_handset(handset.holder))
		return
	desk.broadcast_speech(speaker, language, message, spans, mods)

/// Keep the phone close enough that a seated operator can take a handset and use the desk.
/obj/machinery/radio_station_desk/proc/find_studio_phone()
	for(var/obj/structure/transmitter/radio_station/phone in range(1, src))
		return phone
	return null

/// A live patch needs an active local handset and the previously selected desk.
/obj/machinery/radio_station_desk/proc/is_live_call()
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	return phone?.live_desk?.resolve() == src && phone.status == PHONE_CONNECTED && phone.handset?.holder?.client && phone.can_use_handset(phone.handset.holder)

/// Close the microphone and unpatch the handset on equipment failure.
/obj/machinery/radio_station_desk/proc/disconnect_studio_bus()
	var/obj/structure/transmitter/radio_station/phone = find_studio_phone()
	if(phone?.live_desk?.resolve() == src)
		phone.live_desk = null
	set_microphone(FALSE)
	stop_music()
