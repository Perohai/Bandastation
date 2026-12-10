/** A charged anchor round creates a powered tether after an actual exterior hull impact. */
/obj/machinery/overmap_autocannon/harpoon
	name = "энергетический гарпун «Корсар»"
	desc = "Закрепляет силовой якорь на внешнем корпусе. Поле связывает инерцию двух судов; двигатели и управление остаются доступны обоим экипажам."
	icon = 'modular_bandastation/space_combat/icons/ship_energy_weapons.dmi'
	icon_state = "laser"
	color = LIGHT_COLOR_CYAN
	ammo_type = null
	shells = 0
	feed_capacity = 0
	burst_size = 1
	reload_time = 15 SECONDS
	sector_range = OVERMAP_HARPOON_RANGE
	requires_powered_grid = TRUE
	energy_per_shot = 5 KILO JOULES
	capacitor_capacity = 30 KILO JOULES
	projectile_type = /obj/projectile/bullet/overmap_kinetic/energy/harpoon
	shot_type = /datum/overmap/kinetic_shot/harpoon
	firing_sound = 'sound/items/weapons/lasercannonfire.ogg'
	muzzle_flash_type = /obj/effect/projectile/muzzle/laser
	muzzle_flash_color = LIGHT_COLOR_CYAN
	circuit = /obj/item/circuitboard/machine/overmap_harpoon
	/// Unmanaged hulls sustain the field through the console that fired it.
	var/datum/weakref/power_console_ref

/obj/machinery/overmap_autocannon/harpoon/readiness(datum/overmap/navigation/space/map)
	if(map.harpoon_link)
		return "tethered"
	return ..()

/obj/machinery/overmap_autocannon/harpoon/fire_round(obj/machinery/computer/overmap_weapon_console/console, mob/user, datum/overmap/navigation/space/map, aim_x, aim_y)
	if(map.harpoon_link)
		return FALSE
	. = ..()
	if(.)
		power_console_ref = WEAKREF(console)

/obj/machinery/overmap_autocannon/harpoon/Destroy()
	power_console_ref = null
	return ..()

/** Debit the weapons capacitor or the firing console's real grid before applying any tether force. */
/obj/machinery/overmap_autocannon/harpoon/proc/power_field(obj/docking_port/mobile/overmap_ship/ship, joules)
	if(!hardware_ready(ship))
		return FALSE
	if(ship.combat_power_managed)
		if(capacitor_charge < joules)
			return FALSE
		capacitor_charge -= joules
		return TRUE
	var/obj/machinery/computer/overmap_weapon_console/console = power_console_ref?.resolve()
	var/area/room = get_area(console)
	return room?.requires_power && console?.current_vessel() == ship && console.is_operational && console.available_energy() >= joules && console.use_energy(joules, force = FALSE) >= joules

/** Constructible anchor emitter, using the existing energy mount art and firing infrastructure. */
/obj/item/circuitboard/machine/overmap_harpoon
	name = "Corsair energy harpoon"
	greyscale_colors = CIRCUIT_COLOR_ENGINEERING
	build_path = /obj/machinery/overmap_autocannon/harpoon
	req_components = list(/datum/stock_part/capacitor = 2, /datum/stock_part/micro_laser = 2)

/** Research fabrication for replacement and retrofitted emitters. */
/datum/design/board/overmap_harpoon
	parent_type = /datum/design/board/stationtrauma_engine
	name = /obj/machinery/overmap_autocannon/harpoon::name
	desc = /obj/machinery/overmap_autocannon/harpoon::desc
	build_path = /obj/item/circuitboard/machine/overmap_harpoon

/** Special shield interception retains chronological contact resolution, including grazing hits. */
/datum/overmap/kinetic_shot/harpoon

/datum/overmap/kinetic_shot/harpoon/pass_shield(datum/overmap/sector/space/sector, datum/overmap/navigation/space/target, offset_x, offset_y)
	var/intercepted = target.vessel.combat_shield_active()
	. = ..()
	// Even a field exhausted by this hit stops the complete anchor; absorb is called only by the parent.
	if(intercepted)
		return 0

/datum/overmap/kinetic_shot/harpoon/fire_incoming(obj/projectile/bullet/overmap_kinetic/energy/harpoon/round, flight_angle, strength, distance)
	round.source_navigation_ref = source_ref
	round.emitter_ref = weapon_ref
	return ..()

/** Finite-speed anchor charge; the parent still selects and validates the physical hull contact. */
/obj/projectile/bullet/overmap_kinetic/energy/harpoon
	name = "заряд силового якоря"
	damage = 1
	impact_strength = 0
	plot_color = LIGHT_COLOR_CYAN
	/// Survive sector-to-deck projection without retaining the firing hull or emitter.
	var/datum/weakref/source_navigation_ref
	var/datum/weakref/emitter_ref

/obj/projectile/bullet/overmap_kinetic/energy/harpoon/Destroy()
	source_navigation_ref = emitter_ref = null
	return ..()

/obj/projectile/bullet/overmap_kinetic/energy/harpoon/damage_wall(turf/closed/wall/wall)
	return

/obj/projectile/bullet/overmap_kinetic/energy/harpoon/on_hit(atom/target, blocked = 0, pierce_hit)
	. = ..()
	if(. != BULLET_ACT_HIT || blocked >= 100)
		return
	var/obj/docking_port/mobile/overmap_ship/hull = target_hull_ref?.resolve()
	var/datum/overmap/navigation/space/defender = hull?.get_navigation()
	var/datum/overmap/navigation/space/attacker = source_navigation_ref?.resolve()
	var/obj/machinery/overmap_autocannon/harpoon/emitter = emitter_ref?.resolve()
	var/turf/impact = get_turf(target)
	if(!istype(emitter) || QDELETED(attacker))
		return
	if(QDELETED(defender))
		if(target_site_ref?.resolve())
			attacker.navigation_notice("Гарпун попал в неподвижный объект. Силовой якорь захватывает свободно летящие корабли; для объекта используйте обычный абордаж.")
		return
	if(!impact || !hull.shuttle_areas[get_area(impact)])
		return
	// The incoming projectile already traversed exterior space. A mapped exterior deck or window
	// must not invalidate its first real hull contact just because adjacent space belongs to the ship.
	if(!iswallturf(target) && !istype(target, /obj/machinery/door/airlock) && !istype(target, /obj/structure/window))
		attacker.navigation_notice("Гарпун попал в [target.name], но не закрепился: нужна стена, окно или шлюз корпуса.")
		return
	if(isobj(target))
		var/obj/mount = target
		if(QDELETED(mount) || !mount.anchored)
			attacker.navigation_notice("Гарпун не закрепился: опора разрушена или не закреплена.")
			return
	var/problem = attacker.harpoon_problem(defender, emitter)
	if(problem)
		attacker.navigation_notice("Гарпун попал в корпус, но не закрепился: [problem].")
		return
	var/obj/structure/overmap_harpoon_anchor/anchor = new(impact, target)
	new /datum/overmap/harpoon_link(attacker, defender, emitter, anchor)

/** The exposed physical countermeasure: damage it or pry it free during an EVA. */
/obj/structure/overmap_harpoon_anchor
	name = "силовой якорь"
	desc = "Светящаяся головка энергетического гарпуна. Её можно уничтожить или снять ломом; это разорвёт силовую связь кораблей."
	icon = 'icons/obj/weapons/guns/ammo.dmi'
	icon_state = "magspear"
	color = LIGHT_COLOR_CYAN
	anchored = TRUE
	density = FALSE
	max_integrity = 150
	/// The supporting hull tile; replacing it collapses the attachment.
	var/turf/attachment
	/// A door mount also fails when the door is destroyed without replacing its floor.
	var/obj/support

/obj/structure/overmap_harpoon_anchor/Initialize(mapload, atom/support)
	. = ..()
	attachment = get_turf(src)
	RegisterSignal(attachment, COMSIG_TURF_CHANGE, PROC_REF(on_support_changed))
	if(isobj(support))
		src.support = support
		RegisterSignal(support, COMSIG_QDELETING, PROC_REF(on_support_changed))
	set_light(2, 1, LIGHT_COLOR_CYAN)

/obj/structure/overmap_harpoon_anchor/Destroy()
	if(attachment)
		UnregisterSignal(attachment, COMSIG_TURF_CHANGE)
	if(support)
		UnregisterSignal(support, COMSIG_QDELETING)
	attachment = null
	support = null
	return ..()

/obj/structure/overmap_harpoon_anchor/proc/on_support_changed()
	SIGNAL_HANDLER
	qdel(src)

/obj/structure/overmap_harpoon_anchor/crowbar_act(mob/living/user, obj/item/tool)
	if(!tool.use_tool(src, user, 10 SECONDS, volume = 50))
		return TRUE
	if(!QDELETED(src) && anchored && user.Adjacent(src))
		qdel(src)
	return TRUE
