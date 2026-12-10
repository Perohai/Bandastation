/** At most one powered capture link may involve a hull, regardless of which side fired it. */
/datum/overmap/navigation/space
	/// Shared capture field; its teardown clears both endpoints.
	var/datum/overmap/harpoon_link/harpoon_link

/** Check both live hulls at physical impact; chart-circle contact alone cannot attach an anchor. */
/datum/overmap/navigation/space/proc/can_harpoon(datum/overmap/navigation/space/other, obj/machinery/overmap_autocannon/harpoon/emitter)
	return !harpoon_problem(other, emitter)

/** Give the gunner the actual failed impact check instead of silently discarding a confirmed hull hit. */
/datum/overmap/navigation/space/proc/harpoon_problem(datum/overmap/navigation/space/other, obj/machinery/overmap_autocannon/harpoon/emitter)
	if(QDELETED(other) || QDELETED(emitter) || other == src || sector != other.sector)
		return "цель или излучатель недоступны"
	if(harpoon_link || other.harpoon_link)
		return "один из кораблей уже удерживается силовым якорем"
	if(cruise_phase || other.cruise_phase || jump || other.jump)
		return "один из кораблей занят прыжком или крейсерским ходом"
	if(!kinetic_flight_ready() || !other.kinetic_flight_ready() || berth_operation || other.berth_operation)
		return "оба корабля должны находиться в свободном полёте"
	if(boarding_attempt || other.boarding_attempt)
		return "уже идёт подготовка абордажа"
	if(!emitter.hardware_ready(vessel))
		return "излучатель отключён или повреждён"
	if((motion.sector_x - other.motion.sector_x) ** 2 + (motion.sector_y - other.motion.sector_y) ** 2 > emitter.sector_range ** 2)
		return "цель вышла за дальность силовой связи"
	return null

/** One lifecycle owner for the emitter, physical anchor, field integrity and optional boarding attempt. */
/datum/overmap/harpoon_link
	/// Hull that fired the anchor; the sector visits each link only through this endpoint.
	var/datum/overmap/navigation/space/attacker
	/// Captured hull, still under its own pilot's control.
	var/datum/overmap/navigation/space/defender
	/// Physical source of power and field control.
	var/obj/machinery/overmap_autocannon/harpoon/emitter
	/// Destroying or removing the exterior anchor releases the field.
	var/obj/structure/overmap_harpoon_anchor/anchor
	/// Only a boarding attempt explicitly started through this field is cancelled on its loss.
	var/datum/weakref/boarding_ref
	/// Rest length, bounded by hull clearance and the emitter's range.
	var/length
	var/min_length
	var/max_length
	/// Requested winch command; loss of power always collapses an energy field.
	var/mode = OVERMAP_HARPOON_HOLD
	/// Load as a fraction of rated force, before the overload check.
	var/load = 0
	/// Accumulated field damage; unloading never repairs it.
	var/integrity = OVERMAP_HARPOON_INTEGRITY
	/// Consecutive notification state prevents bridge spam at high simulation frequency.
	var/warned = FALSE
	/// Server-timed emergency field release, never a second lock on a completed gangway.
	var/release_at

/datum/overmap/harpoon_link/New(datum/overmap/navigation/space/attacker, datum/overmap/navigation/space/defender, obj/machinery/overmap_autocannon/harpoon/emitter, obj/structure/overmap_harpoon_anchor/anchor)
	src.attacker = attacker
	src.defender = defender
	src.emitter = emitter
	src.anchor = anchor
	attacker.harpoon_link = defender.harpoon_link = src
	min_length = attacker.radius + defender.radius + 2
	max_length = max(min_length, emitter.sector_range)
	length = clamp(sqrt((attacker.motion.sector_x - defender.motion.sector_x) ** 2 + (attacker.motion.sector_y - defender.motion.sector_y) ** 2), min_length, max_length)
	for(var/datum/dependency as anything in list(attacker, defender, emitter, anchor))
		RegisterSignal(dependency, COMSIG_QDELETING, PROC_REF(on_dependency_deleted))
	attacker.navigation_notice("Силовой якорь закреплён. Управляйте полем с оружейной консоли.", 'sound/machines/terminal/terminal_alert.ogg')
	var/area/anchor_room = get_area(anchor)
	defender.navigation_notice("ВНИМАНИЕ. На корпусе закреплён силовой якорь: [anchor_room.name]. Снимите его ломом, уничтожьте или перегрузите поле манёвром.", 'sound/effects/siren.ogg')
	return ..()

/datum/overmap/harpoon_link/Destroy()
	for(var/datum/dependency as anything in list(attacker, defender, emitter, anchor))
		if(dependency)
			UnregisterSignal(dependency, COMSIG_QDELETING)
	var/datum/overmap/boarding_attempt/attempt = boarding_ref?.resolve()
	if(attempt)
		attempt.end_notice = "Абордаж сорван: силовая связь утрачена."
		qdel(attempt)
	boarding_ref = null
	for(var/datum/overmap/navigation/space/ship as anything in list(attacker, defender))
		if(!QDELETED(ship) && ship.harpoon_link == src)
			ship.harpoon_link = null
			ship.navigation_notice("Силовая связь разомкнута.")
	attacker = defender = null
	emitter = null
	if(!QDELETED(anchor))
		qdel(anchor)
	anchor = null
	return ..()

/datum/overmap/harpoon_link/proc/on_dependency_deleted()
	SIGNAL_HANDLER
	qdel(src)

/** Reject invalidated ownership, modes of travel and an anchor moved off its captured hull. */
/datum/overmap/harpoon_link/proc/valid()
	return !QDELETED(attacker) && !QDELETED(defender) && !QDELETED(emitter) && !QDELETED(anchor) \
		&& attacker.harpoon_link == src && defender.harpoon_link == src && attacker.sector == defender.sector \
		&& attacker.kinetic_exposed() && defender.kinetic_exposed() && emitter.hardware_ready(attacker.vessel) \
		&& !attacker.jump && !defender.jump && !attacker.cruise_phase && !defender.cruise_phase \
		&& !attacker.ship_docking?.flush && !defender.ship_docking?.flush \
		&& defender.vessel.is_in_shuttle_bounds(anchor) && defender.vessel.shuttle_areas[get_area(anchor)]

/** Sample one pair before either hull moves, then let the normal swept motion integrate its equal forces. */
/datum/overmap/harpoon_link/proc/prepare_step(start, timestamp)
	if(!valid() || (release_at && timestamp >= release_at))
		qdel(src)
		return
	var/seconds = (timestamp - start) / (1 SECONDS)
	var/reeling = mode != OVERMAP_HARPOON_HOLD
	var/energy = (OVERMAP_HARPOON_HOLD_POWER + (reeling ? OVERMAP_HARPOON_REEL_POWER : 0)) * seconds
	if(!emitter.power_field(attacker.vessel, energy))
		qdel(src)
		return
	// A native rendezvous owns hull movement during its preflight; resume normally if it fails.
	if(attacker.preparing || defender.preparing)
		return
	var/datum/overmap/motion/first = attacker.motion
	var/datum/overmap/motion/second = defender.motion
	var/dx = second.sector_x - first.sector_x
	var/dy = second.sector_y - first.sector_y
	if(attacker.sector.trace_terrain(first.sector_x, first.sector_y, dx, dy, 0))
		qdel(src)
		return
	var/old_length = length
	var/dvx = second.velocity_x - first.velocity_x
	var/dvy = second.velocity_y - first.velocity_y
	var/first_mass = max(1, attacker.vessel.hull_mass)
	var/second_mass = max(1, defender.vessel.hull_mass)
	var/reduced_mass = first_mass * second_mass / (first_mass + second_mass)
	var/reel_speed = OVERMAP_HARPOON_REEL_SPEED
	if(mode == OVERMAP_HARPOON_IN)
		var/current_distance = sqrt(dx ** 2 + dy ** 2)
		var/radial_speed = current_distance ? (dvx * dx + dvy * dy) / current_distance : 0
		var/held_tension = max(0, reduced_mass * (OVERMAP_HARPOON_STIFFNESS * max(0, current_distance - old_length) + OVERMAP_HARPOON_DAMPING * radial_speed))
		// Stall the winch under load instead of letting a command itself cause an overload shock.
		reel_speed = min(reel_speed, max(0, OVERMAP_HARPOON_WINCH_LOAD * OVERMAP_HARPOON_FORCE - held_tension) / (reduced_mass * OVERMAP_HARPOON_DAMPING))
	length = clamp(length + (mode == OVERMAP_HARPOON_IN ? -1 : (mode == OVERMAP_HARPOON_OUT ? 1 : 0)) * reel_speed * seconds, min_length, max_length)
	var/length_rate = (length - old_length) / seconds
	var/taut_after = 0
	load = 0
	if(dx ** 2 + dy ** 2 < old_length ** 2)
		if((dx + dvx * seconds) ** 2 + (dy + dvy * seconds) ** 2 <= length ** 2)
			warned = FALSE
			return
		// Locate slack take-up inside this interval. No force is applied during the slack portion.
		var/slack_until = 0
		var/taut_at = seconds
		for(var/index in 1 to 12)
			var/midpoint = (slack_until + taut_at) / 2
			if((dx + dvx * midpoint) ** 2 + (dy + dvy * midpoint) ** 2 < (old_length + length_rate * midpoint) ** 2)
				slack_until = midpoint
			else
				taut_at = midpoint
			taut_after = taut_at
	var/active_seconds = seconds - taut_after
	var/sample_seconds = (seconds + taut_after) / 2
	dx += dvx * sample_seconds
	dy += dvy * sample_seconds
	var/distance = sqrt(dx ** 2 + dy ** 2)
	if(distance < 0.00001)
		return
	var/direction_x = dx / distance
	var/direction_y = dy / distance
	var/extension = distance - (old_length + length_rate * sample_seconds)
	if(extension < 0)
		warned = FALSE
		return
	// omega = 0.5/s, critical damping: a soft field stable at the sector's bounded movement step.
	var/tension = max(0, reduced_mass * (OVERMAP_HARPOON_STIFFNESS * extension + OVERMAP_HARPOON_DAMPING * (dvx * direction_x + dvy * direction_y - length_rate)))
	// Solve the spring and damping at the accelerated midpoint, including both hulls' response.
	// Explicit damping makes the result depend on how often an instrument closes the common interval.
	tension /= 1 + OVERMAP_HARPOON_STIFFNESS * active_seconds ** 2 / 8 + OVERMAP_HARPOON_DAMPING * active_seconds / 2
	load = tension / OVERMAP_HARPOON_FORCE
	if(load >= OVERMAP_HARPOON_BREAK_LOAD)
		qdel(src)
		return
	integrity -= max(0, load - 1) * OVERMAP_HARPOON_WEAR * active_seconds
	if(integrity <= 0)
		qdel(src)
		return
	if(load >= OVERMAP_HARPOON_WARNING_LOAD && !warned)
		attacker.navigation_notice("Силовой якорь: высокая нагрузка [round(load * 100)]%.")
		defender.navigation_notice("Силовая связь под высокой нагрузкой: [round(load * 100)]%.")
	warned = load >= OVERMAP_HARPOON_WARNING_LOAD
	first.external_acceleration_x = tension * direction_x / first_mass
	first.external_acceleration_y = tension * direction_y / first_mass
	second.external_acceleration_x = -tension * direction_x / second_mass
	second.external_acceleration_y = -tension * direction_y / second_mass
	first.external_from = second.external_from = start + taut_after * (1 SECONDS)

/** Serialize only already-visible sensor coordinates; attachment never becomes a tracking radar. */
/datum/overmap/harpoon_link/proc/display_data(datum/overmap/navigation/space/observer)
	var/datum/overmap/navigation/space/other = observer == attacker ? defender : attacker
	var/list/contact = observer.observer.ship_sensor_observation(other.vessel.shuttle_id)
	var/area/anchor_room = get_area(anchor)
	return list(
		"incoming" = observer == defender,
		"contact" = contact?["id"], "x" = contact?["x"], "y" = contact?["y"],
		"length" = round(length, 0.1), "load" = round(load * 100), "integrity" = round(integrity),
		"mode" = mode, "anchor_area" = observer == defender ? anchor_room.name : null,
		"release_eta" = release_at ? max(0, release_at - world.time) / (1 SECONDS) : null,
		"boarding_eta" = attacker.boarding_attempt ? max(0, attacker.boarding_attempt.end_time - world.time) / (1 SECONDS) : null,
		"relative_speed" = sqrt((attacker.motion.velocity_x - defender.motion.velocity_x) ** 2 + (attacker.motion.velocity_y - defender.motion.velocity_y) ** 2),
		"boarding_problem" = attacker.boarding_problem(defender, attacker.boarding_attempt),
	)
