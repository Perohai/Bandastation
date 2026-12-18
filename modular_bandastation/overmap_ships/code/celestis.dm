/* Celestis lowpop ship, adapted from Shiptest's nanotrasen_celestis.dmm, Shiptest contributors, CC BY-SA 3.0. */

/** Pressurised compartments of the Celestis research vessel. */
/area/shuttle/overmap_ship/celestis
	name = "Целестис"
	requires_power = TRUE
	area_flags_mapping = UNIQUE_AREA

/** Celestis command bridge. */
/area/shuttle/overmap_ship/celestis/bridge
	name = "Целестис: мостик"

/** Celestis cargo bay and mining equipment. */
/area/shuttle/overmap_ship/celestis/cargo
	name = "Целестис: грузовой отсек"

/** Celestis galley. */
/area/shuttle/overmap_ship/celestis/crew/canteen/kitchen
	name = "Целестис: камбуз"

/** Celestis cryo and dormitory compartment. */
/area/shuttle/overmap_ship/celestis/crew/cryo
	name = "Целестис: криокапсулы"

/** Celestis legal office. */
/area/shuttle/overmap_ship/celestis/crew/law_office
	name = "Целестис: юридический кабинет"

/** Celestis restroom. */
/area/shuttle/overmap_ship/celestis/crew/toilet
	name = "Целестис: уборная"

/** Celestis supermatter engine room. */
/area/shuttle/overmap_ship/celestis/engineering/engine
	name = "Целестис: машинный зал"

/** Celestis port engine compartment. */
/area/shuttle/overmap_ship/celestis/engineering/engines/port
	name = "Целестис: левый двигательный отсек"

/** Celestis starboard engine compartment. */
/area/shuttle/overmap_ship/celestis/engineering/engines/starboard
	name = "Целестис: правый двигательный отсек"

/** Celestis command crew quarters. */
/area/shuttle/overmap_ship/celestis/general/command_crew
	name = "Целестис: командный состав"

/** Celestis first officer's cabin. */
/area/shuttle/overmap_ship/celestis/general/command_crew/hop
	name = "Целестис: каюта старшего помощника"

/** Celestis research compartment. */
/area/shuttle/overmap_ship/celestis/general/science
	name = "Целестис: научный отсек"

/** Celestis central passage. */
/area/shuttle/overmap_ship/celestis/hallway/central
	name = "Целестис: центральный коридор"

/** Celestis port passage. */
/area/shuttle/overmap_ship/celestis/hallway/port
	name = "Целестис: левый коридор"

/** Celestis starboard passage. */
/area/shuttle/overmap_ship/celestis/hallway/starboard
	name = "Целестис: правый коридор"

/** Celestis medical compartment. */
/area/shuttle/overmap_ship/celestis/medical
	name = "Целестис: медотсек"

/** Celestis AI chamber. */
/area/shuttle/overmap_ship/celestis/science/ai_chamber
	name = "Целестис: зал ИИ"

/** Celestis security compartment. */
/area/shuttle/overmap_ship/celestis/security
	name = "Целестис: служба безопасности"

/** Exterior hull trim of the Celestis; not a sealed compartment. */
/area/shuttle/overmap_ship/celestis/external
	name = "Целестис: наружная обшивка"
	requires_power = FALSE
	monitored_compartment = FALSE
	vacuum_by_design = TRUE
	area_flags_mapping = NONE

/** Dark exterior hull trim of the Celestis. */
/area/shuttle/overmap_ship/celestis/external/dark
	name = "Целестис: тёмная наружная обшивка"

/** Celestis's mapped ion drive, supplied by the ship's own grid. */
/obj/machinery/power/shuttle_engine/propulsion/celestis
	name = "маршевый двигатель «Целестис»"
	desc = "Ионный двигатель исследовательского судна, работающий от судовой энергосети."
	engine_power = 3
	requires_combustion = FALSE
	circuit = /obj/item/circuitboard/machine/engine/propulsion/celestis

/** Rebuilds the Celestis drive when its board is installed in a new frame. */
/obj/item/circuitboard/machine/engine/propulsion/celestis
	name = /obj/machinery/power/shuttle_engine/propulsion/celestis::name
	build_path = /obj/machinery/power/shuttle_engine/propulsion/celestis

/** Celestis registration remains on its removable transponder board. */
/obj/item/circuitboard/computer/overmap_transponder/nt/celestis
	build_path = /obj/machinery/computer/overmap_transponder/celestis
	callsign = "Целестис"

/** Celestis transponder preset inherits the NT faction from its parent board. */
/obj/machinery/computer/overmap_transponder/celestis
	circuit = /obj/item/circuitboard/computer/overmap_transponder/nt/celestis

/**
 * Celestis airlock pumps work with paired external airlocks placed side by side.
 * The port-side room layout does not match the base pump's straight-line scan.
 */
/obj/machinery/atmospherics/components/unary/airlock_pump/celestis/set_links()
	internal_airlocks = list()
	external_airlocks = list()
	for(var/obj/machinery/door/airlock/candidate as anything in range(3, src))
		if(!istype(candidate, /obj/machinery/door/airlock/external) && !istype(candidate, /obj/machinery/door/airlock/overmap_docking))
			continue
		if(!is_valid_airlock(candidate))
			continue
		var/external = FALSE
		for(var/direction in GLOB.cardinals)
			var/turf/neighbor = get_step(candidate, direction)
			if(!neighbor)
				continue
			var/area/neighbor_area = neighbor.loc
			if(isspaceturf(neighbor) || istype(neighbor_area, /area/shuttle/overmap_ship/celestis/external) || !istype(neighbor_area, /area/shuttle/overmap_ship/celestis))
				external = TRUE
				break
		if(external)
			external_airlocks += candidate
		else
			internal_airlocks += candidate
	if(!length(external_airlocks) || !length(internal_airlocks))
		if(!can_unwrench)
			CRASH("[type] couldn't find airlocks to cycle with!")
		internal_airlocks.Cut()
		external_airlocks.Cut()
		say("Настройка цикла не удалась. Противоположные шлюзы не найдены.")
		return
	for(var/obj/machinery/door/airlock/airlock as anything in (internal_airlocks + external_airlocks))
		airlock.set_cycle_pump(src)
		RegisterSignal(airlock, COMSIG_QDELETING, PROC_REF(unlink_airlock))
		if(airlock in external_airlocks)
			INVOKE_ASYNC(airlock, TYPE_PROC_REF(/obj/machinery/door/airlock, secure_close))
		else if(open_airlock_on_cycle)
			INVOKE_ASYNC(airlock, TYPE_PROC_REF(/obj/machinery/door/airlock, secure_open))
	cycling_set_up = TRUE
	if(can_unwrench)
		say("Настройка цикла завершена.")

/** Layer-one injector used by the Celestis gas storage network. */
/obj/machinery/atmospherics/components/unary/outlet_injector/monitored/layer1
	piping_layer = 1

/** Layer-one nitrogen tank injector. */
/obj/machinery/atmospherics/components/unary/outlet_injector/monitored/nitrogen_input/layer1
	piping_layer = 1

/** Layer-one oxygen tank injector. */
/obj/machinery/atmospherics/components/unary/outlet_injector/monitored/oxygen_input/layer1
	piping_layer = 1

/** Layer-one plasma tank injector. */
/obj/machinery/atmospherics/components/unary/outlet_injector/monitored/plasma_input/layer1
	piping_layer = 1

/** Layer-one passive vent. */
/obj/machinery/atmospherics/components/unary/passive_vent/layer1
	piping_layer = 1

/** Layer-one nitrogen filter. */
/obj/machinery/atmospherics/components/trinary/filter/atmos/n2/layer1
	piping_layer = 1

/** Layer-one oxygen filter. */
/obj/machinery/atmospherics/components/trinary/filter/atmos/o2/layer1
	piping_layer = 1

/** Layer-one plasma filter. */
/obj/machinery/atmospherics/components/trinary/filter/atmos/plasma/layer1
	piping_layer = 1

/** Layer-one volume pump. */
/obj/machinery/atmospherics/components/binary/volume_pump/layer1
	piping_layer = 1

/** Layer-one powered volume pump. */
/obj/machinery/atmospherics/components/binary/volume_pump/on/layer1
	piping_layer = 1

/** Layer-four supermatter gas filter. */
/obj/machinery/atmospherics/components/trinary/filter/critical/layer4
	piping_layer = 4
	on = TRUE

/** Layer-four freezer for the supermatter coolant loop. */
/obj/machinery/atmospherics/components/unary/thermomachine/freezer/on/layer4
	piping_layer = 4

/** Layer-five supermatter gas filter. */
/obj/machinery/atmospherics/components/trinary/filter/critical/layer5
	piping_layer = 5
	on = TRUE

/** Layer-five freezer for the supermatter coolant loop. */
/obj/machinery/atmospherics/components/unary/thermomachine/freezer/on/layer5
	piping_layer = 5

/** Layer-five vent used by the Celestis supermatter chamber. */
/obj/machinery/atmospherics/components/unary/vent_pump/on/layer5
	piping_layer = 5
	external_pressure_bound = 5 * ONE_ATMOSPHERE

/** Layer-five scrubber used by the Celestis supermatter chamber. */
/obj/machinery/atmospherics/components/unary/vent_scrubber/on/layer5
	piping_layer = 5
	scrubbing = ATMOS_DIRECTION_SIPHONING
	widenet = TRUE

/** Layer-five pump used by the Celestis engine gas loop. */
/obj/machinery/atmospherics/components/binary/pump/layer5
	piping_layer = 5

/** Layer-five canister connector used by the Celestis engine gas loop. */
/obj/machinery/atmospherics/components/unary/portables_connector/layer5
	piping_layer = 5

/** Supermatter operating note left at the Celestis engine controls. */
/obj/item/paper/fluff/ship/celestis/sm
	name = "supermatter note"
	default_raw_text = "Supermatter cooling loop: set the nitrogen filter to return nitrogen to the chamber, keep the freezers online, and start the emitters only after coolant circulation is stable."
