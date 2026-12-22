/// Passenger shuttle with the saloon between the bridge and engineering.
/area/shuttle/overmap_ship/comet
	name = "Такси «Комета»"
	requires_power = TRUE

/area/shuttle/overmap_ship/comet/bridge
	name = "Комета: кабина водителя"

/area/shuttle/overmap_ship/comet/saloon
	name = "Комета: пассажирский салон"

/area/shuttle/overmap_ship/comet/engineering
	name = "Комета: машинное отделение"

/area/shuttle/overmap_ship/comet/exterior
	name = "Комета: наружная обшивка"
	monitored_compartment = FALSE
	requires_power = FALSE
	vacuum_by_design = TRUE

/// Keep the civilian callsign on the board through console repairs.
/obj/item/circuitboard/computer/overmap_transponder/comet
	registration_faction = "Независимые"
	callsign = "Такси «Комета»"
	build_path = /obj/machinery/computer/overmap_transponder/comet

/obj/machinery/computer/overmap_transponder/comet
	circuit = /obj/item/circuitboard/computer/overmap_transponder/comet

/// Directional, single-tile panels remain attached during native shuttle rotation.
/obj/effect/turf_decal/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_livery.dmi'
	icon_state = "runner"

/obj/effect/turf_decal/comet/hull
	icon_state = "checks"
	layer = ABOVE_NORMAL_TURF_LAYER

/// The panorama uses the same grille and RCD memory as a standard shuttle window.
/obj/effect/spawner/structure/window/reinforced/shuttle/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_livery.dmi'
	icon_state = "panorama_mid"
	spawn_list = list(/obj/structure/grille)

/obj/effect/spawner/structure/window/reinforced/shuttle/comet/Initialize(mapload)
	. = ..()
	new /obj/structure/window/reinforced/shuttle/comet(loc, dir, icon_state)

/// Each pane carries its own frame so a damaged or removed window exposes the grille.
/obj/structure/window/reinforced/shuttle/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_livery.dmi'
	icon_state = "panorama_mid"
	base_icon_state = null
	smoothing_flags = NONE
	canSmoothWith = null

/obj/structure/window/reinforced/shuttle/comet/Initialize(mapload, direct, panel_state)
	. = ..()
	// Full-tile windows clear their direction during initialization.
	setDir(direct || initial(dir))
	icon_state = panel_state || initial(icon_state)

/// Shared visuals only. Each door keeps its own access, atmosphere and docking rules.
/obj/machinery/door/airlock/command/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	overlays_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	note_overlay_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	generate_map_preview = FALSE

/obj/machinery/door/airlock/external/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	overlays_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	note_overlay_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	generate_map_preview = FALSE

/obj/machinery/door/airlock/overmap_docking/ship/comet
	icon = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	overlays_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	note_overlay_file = 'modular_bandastation/overmap_ships/icons/comet_airlocks.dmi'
	generate_map_preview = FALSE

/// Two serviceable twin-nozzle drives retain the output of the four original mounts.
/obj/machinery/power/shuttle_engine/propulsion/argos/comet
	name = "спаренный блюспейс-двигатель «Кометы»"
	desc = "Маршевый двигатель пассажирского шаттла. Оба сопла питаются от одного блюспейс-привода."
	icon = 'modular_bandastation/overmap_ships/icons/comet_drive.dmi'
	icon_state = "drive"
	exhaust_icon = 'modular_bandastation/overmap_ships/icons/comet_drive.dmi'
	circuit = /obj/item/circuitboard/machine/engine/propulsion/comet

/obj/item/circuitboard/machine/engine/propulsion/comet
	name = /obj/machinery/power/shuttle_engine/propulsion/argos/comet::name
	build_path = /obj/machinery/power/shuttle_engine/propulsion/argos/comet
