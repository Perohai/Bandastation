/// Roundstart population at which the studio gets a second volunteer position.
/datum/config_entry/number/radio_station_second_host_pop
	config_entry_value = 35
	min_val = 1
	integer = TRUE

/// Roundstart population at which the studio gets a third volunteer position.
/datum/config_entry/number/radio_station_third_host_pop
	config_entry_value = 65
	min_val = 1
	integer = TRUE

/datum/job/ghost_role/radio_host
	title = "Radio Host"
	description = "Ведите передачи, ставьте музыку и принимайте гостей на космической радиостанции."

/obj/effect/mob_spawn/ghost_role/human/radio_host
	name = "radio host quarters"
	desc = "Рабочее место ведущего независимой радиостанции."
	prompt_name = "a radio host"
	icon = 'icons/obj/machines/sleeper.dmi'
	icon_state = "sleeper"
	mob_species = /datum/species/human
	uses = 1
	spawner_job_path = /datum/job/ghost_role/radio_host
	outfit = /datum/outfit/radio_host
	you_are_text = "Вы — ведущий независимой радиостанции."
	flavour_text = "Выходите в эфир, приглашайте гостей, ставьте музыку и публикуйте новости. Студия вещает на частоте 141,5 МГц."
	allow_custom_character = GHOSTROLE_TAKE_PREFS_APPEARANCE

/obj/effect/mob_spawn/ghost_role/human/radio_host/Initialize(mapload)
	. = ..()
	SSticker.OnRoundstart(CALLBACK(src, PROC_REF(update_population_slots)))

/// Count players when the lobby closes, after everyone has had a chance to connect.
/obj/effect/mob_spawn/ghost_role/human/radio_host/proc/update_population_slots()
	var/population = length(GLOB.clients)
	uses = 1
	if(population >= CONFIG_GET(number/radio_station_second_host_pop))
		uses++
		if(population >= CONFIG_GET(number/radio_station_third_host_pop))
			uses++

/datum/outfit/radio_host
	name = "Radio Host"
	uniform = /obj/item/clothing/under/rank/civilian/curator
	shoes = /obj/item/clothing/shoes/sneakers/black
	ear_right = /obj/item/radio/headset/radio_host
	id = /obj/item/card/id/away/radio_host
	l_pocket = /obj/item/flashlight/pen

/obj/item/card/id/away/radio_host
	name = "radio host ID"
	trim = /datum/id_trim/away/radio_host

/datum/id_trim/away/radio_host
	assignment = "Radio Host"
	access = list(ACCESS_AWAY_RADIO_STATION)

/obj/item/radio/headset/radio_host
	name = "radio host headset"
	keyslot = /obj/item/encryptionkey/radio_host

/obj/item/encryptionkey/radio_host
	flags_1 = parent_type::flags_1 | NO_NEW_GAGS_PREVIEW_1
	name = "public broadcast key"
	channels = list(RADIO_CHANNEL_ENTERTAINMENT = 1)
