/// Compartments painted manually in SDMM.
/area/shuttle/overmap_ship/mule
	name = "Мул: корпус"
	icon = 'modular_bandastation/overmap/icons/mule_areas.dmi'
	icon_state = "hull"
	requires_power = TRUE

/area/shuttle/overmap_ship/mule/bridge
	name = "Мул: мостик"
	icon_state = "bridge"

/area/shuttle/overmap_ship/mule/mess
	name = "Мул: кают-компания"
	icon_state = "mess"

/area/shuttle/overmap_ship/mule/armory
	name = "Мул: оружейная"
	icon_state = "armory"

/area/shuttle/overmap_ship/mule/storage
	name = "Мул: склад"
	icon_state = "storage"

/area/shuttle/overmap_ship/mule/cargo
	name = "Мул: грузовой отсек"
	icon_state = "storage"

/area/shuttle/overmap_ship/mule/barracks
	name = "Мул: спальня"
	icon_state = "barracks"

/area/shuttle/overmap_ship/mule/passage
	name = "Мул: коридор"
	icon_state = "passage"

/area/shuttle/overmap_ship/mule/eva
	name = "Мул: шлюз"
	icon_state = "eva"

/area/shuttle/overmap_ship/mule/medbay
	name = "Мул: медотсек"
	icon_state = "medbay"

/area/shuttle/overmap_ship/mule/holding
	name = "Мул: камера содержания"
	icon_state = "holding"

/area/shuttle/overmap_ship/mule/engineering
	name = "Мул: машинное отделение"
	icon_state = "engineering"

/area/shuttle/overmap_ship/mule/reactor
	name = "Мул: реакторная"
	icon_state = "reactor"

/area/shuttle/overmap_ship/mule/exterior
	name = "Мул: наружная обшивка"
	icon_state = "exterior"
	requires_power = FALSE
	monitored_compartment = FALSE
	vacuum_by_design = TRUE

/// The Mule's lasers are recessed behind a one-tile shuttered deck.
/obj/machinery/overmap_autocannon/laser/mule/firing_muzzle()
	var/turf/shutter_tile = get_step(src, dir)
	if(!istype(shutter_tile, /turf/open/floor/engine/airless) || get_area(shutter_tile) != get_area(src))
		return ..()
	if(shutter_tile.is_blocked_turf())
		return null
	return clear_muzzle_ahead(shutter_tile)

/// The loader derives hull bounds from the mapped Mule areas around this port.
/obj/docking_port/mobile/overmap_ship/mule
	name = "Мул"
	shuttle_id = "merchant_mule"
	spawn_sector_x = -1800
	spawn_sector_y = 1100
	ship_class = OVERMAP_SHIP_MEDIUM
	area_type = /area/shuttle/overmap_ship/mule

/datum/roundstart_away_mission/mule
	name = "Пираты «Мула»"
	map_path = "_maps/map_files/overmap_ships/pirate_Mule.dmm"
	commander_job = /datum/job/away_mission/mule/captain
	ship_names = list("Мул")
	allow_latejoin_launch = FALSE
	crew_jobs = list(
		/datum/job/away_mission/mule/captain,
		/datum/job/away_mission/mule/pilot,
		/datum/job/away_mission/mule/engineer,
		/datum/job/away_mission/mule/gunner,
		/datum/job/away_mission/mule/crew,
	)
	/// Keep retries of the roundstart job draw on the same roll.
	var/roundstart_roll
	/// A ghost poll is shared between both Dynamic pirate pools.
	var/midround_launch_pending = FALSE

/datum/roundstart_away_mission/mule/roll_roundstart()
	if(isnull(roundstart_roll))
		roundstart_roll = prob(20)
	return roundstart_roll

/datum/roundstart_away_mission/mule/can_board()
	return !midround_launch_pending

/// Check the live round and seat policy before polling or publishing the ship.
/datum/roundstart_away_mission/mule/proc/can_launch_midround()
	return SSticker.IsRoundInProgress() && (GLOB.ghost_role_flags & GHOSTROLE_MIDROUND_EVENT) \
		&& SSovermap.are_sectors_ready() && get_instance_limit() && !length(get_loaded_ships())

/// Give ghosts first pick before opening the ship's remaining seats to the lobby.
/datum/roundstart_away_mission/mule/proc/launch_midround()
	set waitfor = FALSE
	if(midround_launch_pending || !can_launch_midround())
		return
	midround_launch_pending = TRUE
	try
		var/list/mob/dead/observer/volunteers = SSpolling.poll_ghost_candidates(
			"Хотите войти в пиратский экипаж «Мула»? Участие исключает возвращение в прежнее тело.",
			check_jobban = list(ROLE_TRAITOR, ROLE_SPACE_PIRATE),
			alert_pic = /obj/item/claymore/cutlass,
			role_name_text = name,
		)
		if(can_launch_midround())
			var/datum/callback/validate_hull = CALLBACK(src, PROC_REF(validate_midround_hull))
			var/obj/docking_port/mobile/overmap_ship/vessel = SSovermap.load_ship_template(map_path, validate_hull, new_instance = TRUE)
			if(!QDELETED(vessel))
				if(length(volunteers))
					shuffle_inplace(volunteers)
					fill_midround_crew(vessel, volunteers)
				notify_ghosts("Пиратский корабль «Мул» вошёл в сектор.", source = vessel, header = name)
	catch(var/exception/failure)
		log_mapping("Midround away mission [name] failed: [failure]")
	midround_launch_pending = FALSE

/// The ship remains provisional until it can accept latejoin crew.
/datum/roundstart_away_mission/mule/proc/validate_midround_hull(obj/docking_port/mobile/overmap_ship/vessel)
	return can_launch_midround() && find_latejoin_spawn(vessel)

/// Assign available ghosts to the mapped positions in crew order, starting with the captain.
/datum/roundstart_away_mission/mule/proc/fill_midround_crew(obj/docking_port/mobile/overmap_ship/vessel, list/volunteers)
	var/list/spawns = find_crew_spawns(vessel)
	for(var/job_type in crew_jobs)
		if(!length(volunteers))
			break
		var/datum/job/away_mission/mule/job = SSjob.get_job_type(job_type)
		if(!job)
			continue
		for(var/turf/tile as anything in spawns[job_type])
			if(!vessel.has_away_vacancy(job))
				break
			for(var/mob/dead/observer/volunteer in volunteers)
				if(spawn_midround_pirate(vessel, job, tile, volunteer))
					volunteers -= volunteer
					break

/// Recheck the selected ghost and vacancy after the role ban lookup.
/datum/roundstart_away_mission/mule/proc/spawn_midround_pirate(obj/docking_port/mobile/overmap_ship/vessel, datum/job/away_mission/mule/job, turf/tile, mob/dead/observer/volunteer)
	var/client/requester = volunteer.client
	if(!requester || !volunteer.key || job.is_role_banned(volunteer.ckey))
		return FALSE
	if(QDELETED(volunteer) || requester.mob != volunteer || volunteer.client != requester || !volunteer.key \
		|| !SSticker.IsRoundInProgress() || !(GLOB.ghost_role_flags & GHOSTROLE_MIDROUND_EVENT) \
		|| !get_instance_limit() || QDELETED(vessel) || !vessel.overmap_ship?.is_registered() \
		|| job.current_positions >= job.total_positions || !vessel.has_away_vacancy(job) \
		|| !is_crew_destination(tile, vessel) || tile.is_blocked_turf(exclude_mobs = TRUE))
		return FALSE

	var/obj/effect/mob_spawn/ghost_role/human/mule/spawner = new(tile, job)
	var/mob/living/carbon/human/pirate = spawner.create_from_ghost(volunteer)
	if(!pirate)
		qdel(spawner)
		return FALSE
	vessel.record_away_crew(pirate.mind)
	job.current_positions++
	SSjob.equip_rank(pirate, job, pirate.client)
	SEND_SIGNAL(pirate, COMSIG_HUMAN_CHARACTER_SETUP_FINISHED)
	return TRUE

/// A temporary spawner for the successful ghost at a crew landmark.
/obj/effect/mob_spawn/ghost_role/human/mule
	abstract_type = /obj/effect/mob_spawn/ghost_role/human/mule
	name = "место экипажа «Мула»"
	prompt_name = "pirate of the Mule"
	density = FALSE
	show_flavor = FALSE

/obj/effect/mob_spawn/ghost_role/human/mule/Initialize(mapload, datum/job/away_mission/mule/job)
	if(!job)
		return INITIALIZE_HINT_QDEL
	spawner_job_path = job.type
	return ..()

/datum/job/away_mission/mule
	abstract_type = /datum/job/away_mission/mule
	supervisors = "капитаном судна"
	outfit = /datum/outfit/job/mule
	policy_override = ROLE_SPACE_PIRATE

/datum/job/away_mission/mule/is_role_banned(player_key)
	return is_banned_from(player_key, list(title, ROLE_SPACE_PIRATE, ROLE_TRAITOR, ROLE_SYNDICATE))

/datum/job/away_mission/mule/after_spawn(mob/living/spawned, client/player_client)
	. = ..()
	spawned.add_faction(FACTION_PIRATE)

/datum/outfit/job/mule
	name = "Mule crew"
	uniform = /obj/item/clothing/under/costume/pirate
	shoes = /obj/item/clothing/shoes/pirate/armored
	head = /obj/item/clothing/head/costume/pirate/bandana/armored
	id = /obj/item/card/id/advanced
	id_trim = /datum/id_trim/pirate
	ear_right = /obj/item/radio/headset/mule
	back = /obj/item/storage/backpack

/datum/job/away_mission/mule/captain
	outfit = /datum/outfit/job/mule/captain
	title = "Капитан «Мула»"
	away_display_title = "Капитан пиратов «Мула»"
	description = "Командует пиратским экипажем и выбирает цели для налётов."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_captain
	name = "Мул: капитан"
	job_type = /datum/job/away_mission/mule/captain

/datum/job/away_mission/mule/engineer
	outfit = /datum/outfit/job/mule/engineer
	title = "Бортинженер «Мула»"
	away_display_title = "Пиратский бортинженер «Мула»"
	description = "Обслуживает энергосеть, двигатели и атмосферу."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_engineer
	name = "Мул: бортинженер"
	job_type = /datum/job/away_mission/mule/engineer

/datum/job/away_mission/mule/gunner
	outfit = /datum/outfit/job/mule/gunner
	title = "Оператор вооружения «Мула»"
	away_display_title = "Пиратский артиллерист «Мула»"
	description = "Управляет корабельным вооружением."
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_gunner
	name = "Мул: оператор вооружения"
	job_type = /datum/job/away_mission/mule/gunner

/datum/job/away_mission/mule/crew
	outfit = /datum/outfit/job/mule/crew
	title = "Член экипажа «Мула»"
	away_display_title = "Пират-абордажник «Мула»"
	description = "Выполняет поручения капитана и участвует в абордаже."
	spawn_positions = 4
	total_positions = 4

/obj/effect/landmark/away_mission/mule_crew
	name = "Мул: член экипажа"
	job_type = /datum/job/away_mission/mule/crew

/// Neutral identity stored on the Mule's replaceable transponder board.
/obj/item/circuitboard/computer/overmap_transponder/mule
	callsign = "Мул"
	registration_faction = "Независимые торговцы"
	build_path = /obj/machinery/computer/overmap_transponder/mule

/obj/machinery/computer/overmap_transponder/mule
	circuit = /obj/item/circuitboard/computer/overmap_transponder/mule

/datum/job/away_mission/mule/pilot
	title = "Пилот «Мула»"
	away_display_title = "Пиратский пилот «Мула»"
	description = "Пилотирует судно и выполняет стыковку."
	outfit = /datum/outfit/job/mule/pilot
	spawn_positions = 1
	total_positions = 1

/obj/effect/landmark/away_mission/mule_pilot
	name = "Мул: пилот"
	job_type = /datum/job/away_mission/mule/pilot

/datum/outfit/job/mule/captain
	name = "Mule captain"
	uniform = /obj/item/clothing/under/costume/pirate
	head = /obj/item/clothing/head/costume/pirate/armored
	gloves = /obj/item/clothing/gloves/combat
	suit = /obj/item/clothing/suit/costume/pirate/captain/armored
	back = /obj/item/mod/control/pre_equipped/traitor
	box = null
	glasses = /obj/item/clothing/glasses/sunglasses

/datum/outfit/job/mule/engineer
	name = "Mule engineer"
	belt = /obj/item/storage/belt/utility/full
	l_pocket = /obj/item/modular_computer/pda/crew
	pda_slot = ITEM_SLOT_LPOCKET
	gloves = /obj/item/clothing/gloves/color/yellow
	glasses = /obj/item/clothing/glasses/welding/up
	skillchips = list(/obj/item/skillchip/job/engineer)

/datum/outfit/job/mule/pilot
	name = "Mule pilot"
	suit = /obj/item/clothing/suit/toggle/jacket/trenchcoat
	glasses = /obj/item/clothing/glasses/sunglasses
	gloves = /obj/item/clothing/gloves/fingerless

/datum/outfit/job/mule/gunner
	name = "Mule gunner"
	suit = /obj/item/clothing/suit/armor/vest
	gloves = /obj/item/clothing/gloves/fingerless

/datum/outfit/job/mule/crew
	name = "Mule boarding crew"
	suit = /obj/item/clothing/suit/armor/vest
	gloves = /obj/item/clothing/gloves/fingerless

/// Crew communications use the same tunable frequency as the ship's intercoms.
/obj/item/radio/headset/mule
	name = "гарнитура экипажа «Мула»"
	freerange = TRUE

/obj/item/radio/headset/mule/Initialize(mapload)
	. = ..()
	set_frequency(1231)

/obj/item/radio/intercom/mule
	name = "интерком «Мула»"
	freerange = TRUE

/obj/item/radio/intercom/mule/Initialize(mapload)
	. = ..()
	set_frequency(1231)

/// Mortimer's internal radio cannot receive or transmit.
/mob/living/basic/bot/medbot/nukie/mule
	radio_key = null
	radio_channel = null

/mob/living/basic/bot/medbot/nukie/mule/Initialize(mapload, new_skin)
	. = ..()
	internal_radio.set_listening(FALSE)
	internal_radio.wires.cut(WIRE_TX)
