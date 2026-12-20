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
	if((boarding_attempt || other.boarding_attempt) && (boarding_attempt?.attacker != src || boarding_attempt.defender != other || other.boarding_attempt != boarding_attempt))
		return "один из кораблей занят другим абордажем"
	if(!emitter.hardware_ready(vessel))
		return "излучатель отключён или повреждён"
	if((motion.sector_x - other.motion.sector_x) ** 2 + (motion.sector_y - other.motion.sector_y) ** 2 > emitter.sector_range ** 2)
		return "цель вышла за дальность силовой связи"
	return null

/** Own the powered field and its physical dependencies; boarding remains an independent operation. */
/datum/overmap/harpoon_link
	/// Hull that fired the anchor; the sector visits each link only through this endpoint.
	var/datum/overmap/navigation/space/attacker
	/// Captured hull, still under its own pilot's control.
	var/datum/overmap/navigation/space/defender
	/// Physical source of power and field control.
	var/obj/machinery/overmap_autocannon/harpoon/emitter
	/// Destroying or removing the exterior anchor releases the field.
	var/obj/structure/overmap_harpoon_anchor/anchor
	/// Rest length, bounded by hull clearance and the emitter's range.
	var/length
	var/min_length
	var/max_length
	/// Requested winch command; unfunded reeling stalls while paid basic holding survives.
	var/mode = OVERMAP_HARPOON_HOLD
	/// Load as a fraction of rated force, before the overload check.
	var/load = 0
	/// Independent of the winch command; off preserves radial-only capture.
	var/stabilization_enabled = FALSE
	/// Last transverse request and elapsed powered engagement; slack or a new command restarts the ramp.
	var/stabilization_force = 0
	var/stabilization_ramp = 0
	/// Requested components and actual use of the shared force rating, before/after limiting respectively.
	var/radial_load = 0
	var/tangential_load = 0
	var/saturation = 0
	/// Last interval's paid watts, and instantaneous reserve over the fixed sector movement step.
	var/power_draw = 0
	var/winch_power = 0
	var/stabilization_power = 0
	var/requested_stabilization_power = 0
	var/available_power = 0
	/// An actual taut interval is required before transverse force can act.
	var/taut = FALSE
	/// The equipment measures force and relative motion, without exposing unseen navigation coordinates.
	var/limit_reason
	var/last_tangential_speed = 0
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
	emitter.icon_state = OVERMAP_HARPOON_HOLD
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
	for(var/datum/overmap/navigation/space/ship as anything in list(attacker, defender))
		if(!QDELETED(ship) && ship.harpoon_link == src)
			ship.harpoon_link = null
			ship.navigation_notice("Силовая связь разомкнута.")
	attacker = defender = null
	if(!QDELETED(emitter))
		emitter.icon_state = initial(emitter.icon_state)
		flick("reset", emitter)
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
		&& anchor.anchored && anchor.loc == anchor.attachment && defender.vessel.is_in_shuttle_bounds(anchor) && defender.vessel.shuttle_areas[get_area(anchor)]

/** Charge only for actual travel. A stalled winch leaves the stabilizer budget intact. */
/datum/overmap/harpoon_link/proc/advance_winch(seconds, distance, radial_dot, reduced_mass, hold_reserve)
	var/reeling_in = mode == OVERMAP_HARPOON_IN
	var/goal = reeling_in ? min_length : max_length
	if(length == goal)
		mode = OVERMAP_HARPOON_HOLD
		return
	var/reel_speed = emitter.reel_speed
	if(reeling_in)
		var/radial_speed = distance ? radial_dot / distance : 0
		var/held_tension = max(0, reduced_mass * (OVERMAP_HARPOON_STIFFNESS * max(0, distance - length) + OVERMAP_HARPOON_DAMPING * radial_speed))
		var/spare_force = OVERMAP_HARPOON_WINCH_LOAD * emitter.rated_force - held_tension
		if(spare_force <= 0)
			limit_reason = "winch"
			return
		reel_speed = min(reel_speed, spare_force / (reduced_mass * OVERMAP_HARPOON_DAMPING))
	var/run_seconds = min(seconds, abs(goal - length) / reel_speed)
	var/energy = OVERMAP_HARPOON_REEL_POWER * run_seconds
	if(emitter.field_energy_available(attacker.vessel) - hold_reserve < energy || !emitter.power_field(attacker.vessel, energy))
		limit_reason = "power"
		return
	winch_power = energy / seconds
	power_draw += winch_power
	length = clamp(length + (reeling_in ? -1 : 1) * reel_speed * seconds, min_length, max_length)
	if(length == goal)
		mode = OVERMAP_HARPOON_HOLD

/** Sample one pair before either hull moves, then let the normal swept motion integrate its equal forces. */
/datum/overmap/harpoon_link/proc/prepare_step(start, timestamp)
	if(!valid() || (release_at && timestamp >= release_at))
		qdel(src)
		return
	var/seconds = (timestamp - start) / (1 SECONDS)
	if(seconds <= 0)
		return
	load = radial_load = tangential_load = saturation = 0
	power_draw = winch_power = stabilization_power = requested_stabilization_power = 0
	taut = FALSE
	limit_reason = null
	available_power = emitter.field_energy_available(attacker.vessel) / (OVERMAP_MOTION_STEP / (1 SECONDS))
	// Preserve basic holding first, then the winch; stabilization takes only their remaining reserve.
	if(!emitter.power_field(attacker.vessel, OVERMAP_HARPOON_HOLD_POWER * seconds))
		qdel(src)
		return
	power_draw = OVERMAP_HARPOON_HOLD_POWER
	// A native rendezvous owns hull movement during its preflight; resume normally if it fails.
	if(attacker.preparing || defender.preparing)
		stabilization_force = stabilization_ramp = 0
		emitter.icon_state = OVERMAP_HARPOON_HOLD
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
	var/hold_reserve = OVERMAP_HARPOON_HOLD_POWER * (OVERMAP_HARPOON_HOLD_RESERVE / (1 SECONDS))
	if(mode != OVERMAP_HARPOON_HOLD)
		advance_winch(seconds, sqrt(dx ** 2 + dy ** 2), dvx * dx + dvy * dy, reduced_mass, hold_reserve)
	// Only turn the drum while the winch actually moves, including stalls and end stops.
	var/drum_state = winch_power ? mode : OVERMAP_HARPOON_HOLD
	if(emitter.icon_state != drum_state)
		emitter.icon_state = drum_state
	var/length_rate = (length - old_length) / seconds
	var/taut_after = 0
	if(dx ** 2 + dy ** 2 < old_length ** 2)
		if((dx + dvx * seconds) ** 2 + (dy + dvy * seconds) ** 2 <= length ** 2)
			warned = FALSE
			stabilization_force = stabilization_ramp = 0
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
		stabilization_force = stabilization_ramp = 0
		return
	var/direction_x = dx / distance
	var/direction_y = dy / distance
	var/extension = distance - (old_length + length_rate * sample_seconds)
	if(extension < 0)
		warned = FALSE
		stabilization_force = stabilization_ramp = 0
		return
	taut = TRUE
	// omega = 0.5/s, critical damping: a soft field stable at the sector's bounded movement step.
	var/tension = max(0, reduced_mass * (OVERMAP_HARPOON_STIFFNESS * extension + OVERMAP_HARPOON_DAMPING * (dvx * direction_x + dvy * direction_y - length_rate)))
	// Solve the spring and damping at the accelerated midpoint, including both hulls' response.
	// Explicit damping makes the result depend on how often an instrument closes the common interval.
	tension /= 1 + OVERMAP_HARPOON_STIFFNESS * active_seconds ** 2 / 8 + OVERMAP_HARPOON_DAMPING * active_seconds / 2
	var/tangent_speed = -dvx * direction_y + dvy * direction_x
	var/transverse_request = 0
	if(stabilization_enabled && active_seconds > 0)
		// This is an energy field's transverse coupling, not a mechanical rope. Hull torque is not modeled.
		var/target_force = reduced_mass * OVERMAP_HARPOON_STABILIZATION_GAIN * tangent_speed / (1 + OVERMAP_HARPOON_STABILIZATION_GAIN * active_seconds / 2)
		// An expanding engagement envelope limits the initial demand, not the mature field's overload.
		// Sample it at the midpoint, matching the damping solve rather than the publication endpoint.
		var/engagement_limit = emitter.rated_force * (stabilization_ramp + active_seconds / 2) / (OVERMAP_HARPOON_STABILIZATION_RAMP / (1 SECONDS))
		transverse_request = clamp(target_force, -engagement_limit, engagement_limit)
		stabilization_force = transverse_request
		stabilization_ramp += active_seconds
	else
		stabilization_force = stabilization_ramp = 0
	radial_load = tension / emitter.rated_force
	tangential_load = abs(transverse_request) / emitter.rated_force
	var/requested_force = sqrt(tension ** 2 + transverse_request ** 2)
	load = requested_force / emitter.rated_force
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
	var/force_scale = requested_force ? min(1, emitter.rated_force / requested_force) : 1
	var/transverse = transverse_request
	if(load > 1 && !limit_reason)
		limit_reason = abs(tangent_speed) > OVERMAP_BOARDING_SPEED && abs(tangent_speed) >= last_tangential_speed - 0.01 ? "resistance" : "force"
	last_tangential_speed = abs(tangent_speed)
	if(transverse && active_seconds > 0)
		var/watts_per_force = OVERMAP_HARPOON_STABILIZATION_POWER / emitter.rated_force * (1 + min(abs(tangent_speed), OVERMAP_HARPOON_STABILIZATION_SPEED) / OVERMAP_HARPOON_STABILIZATION_SPEED)
		requested_stabilization_power = OVERMAP_HARPOON_STABILIZATION_IDLE + watts_per_force * abs(transverse * force_scale)
		var/optional_watts = max(0, emitter.field_energy_available(attacker.vessel) - hold_reserve) / active_seconds
		if(optional_watts < requested_stabilization_power)
			transverse = sign(transverse) * min(abs(transverse), max(0, optional_watts - OVERMAP_HARPOON_STABILIZATION_IDLE) / watts_per_force)
			stabilization_force = transverse
			stabilization_ramp = 0
			limit_reason = "power"
			var/funded_force = sqrt(tension ** 2 + transverse ** 2)
			force_scale = funded_force ? min(1, emitter.rated_force / funded_force) : 1
		// Bound the paid transverse impulse so it cannot reverse its own relative velocity.
		transverse = sign(transverse) * min(abs(transverse), reduced_mass * abs(tangent_speed) / active_seconds)
		stabilization_power = transverse ? OVERMAP_HARPOON_STABILIZATION_IDLE + watts_per_force * abs(transverse * force_scale) : 0
		if(stabilization_power && !emitter.power_field(attacker.vessel, stabilization_power * active_seconds))
			transverse = stabilization_force = stabilization_power = 0
			stabilization_ramp = 0
			force_scale = tension ? min(1, emitter.rated_force / tension) : 1
			limit_reason = "power"
		stabilization_power *= active_seconds / seconds
		power_draw += stabilization_power
	var/force_x = (tension * direction_x - transverse * direction_y) * force_scale
	var/force_y = (tension * direction_y + transverse * direction_x) * force_scale
	saturation = sqrt(force_x ** 2 + force_y ** 2) / emitter.rated_force
	first.external_acceleration_x = force_x / first_mass
	first.external_acceleration_y = force_y / first_mass
	second.external_acceleration_x = -force_x / second_mass
	second.external_acceleration_y = -force_y / second_mass
	first.external_from = second.external_from = start + taut_after * (1 SECONDS)

/** Serialize only already-visible sensor coordinates; attachment never becomes a tracking radar. */
/datum/overmap/harpoon_link/proc/display_data(datum/overmap/navigation/space/observer)
	var/datum/overmap/navigation/space/other = observer == attacker ? defender : attacker
	var/list/contact = observer.observer.ship_sensor_observation(other.vessel.shuttle_id)
	var/area/anchor_room = get_area(anchor)
	var/boarding_problem
	if(observer == attacker && !attacker.boarding_attempt)
		boarding_problem = contact ? attacker.boarding_problem(defender) : "Нет отметки цели. Обновите сканирование."
	var/relative_speed = sqrt((attacker.motion.velocity_x - defender.motion.velocity_x) ** 2 + (attacker.motion.velocity_y - defender.motion.velocity_y) ** 2)
	var/stabilization_status = "off"
	if(stabilization_enabled)
		if(!taut)
			stabilization_status = "slack"
		else if(limit_reason == "power")
			stabilization_status = "power"
		else if(load > 1)
			stabilization_status = "overload"
		else
			stabilization_status = relative_speed <= OVERMAP_BOARDING_SPEED ? "stable" : "sync"
	return list(
		"id" = REF(src), "incoming" = observer == defender,
		"at_min" = length <= min_length, "at_max" = length >= max_length,
		"taut" = taut, "model" = emitter.model_name,
		"rated_force" = emitter.rated_force, "reel_speed" = emitter.reel_speed,
		"contact" = contact?["id"], "x" = contact?["x"], "y" = contact?["y"],
		"length" = round(length, 0.1), "load" = round(load * 100), "integrity" = round(integrity),
		"mode" = mode, "anchor_area" = observer == defender ? anchor_room?.name : null,
		"stabilization_enabled" = stabilization_enabled, "stabilization_status" = stabilization_status,
		"radial_load" = round(radial_load * 100), "tangential_load" = round(tangential_load * 100),
		"saturation" = round(saturation * 100), "limit_reason" = limit_reason,
		"power_draw" = round(power_draw), "winch_power" = round(winch_power),
		"stabilization_power" = round(stabilization_power), "requested_stabilization_power" = round(requested_stabilization_power),
		"available_power" = round(available_power),
		"release_eta" = release_at ? max(0, release_at - world.time) / (1 SECONDS) : null,
		"relative_speed" = relative_speed,
		"boarding_problem" = boarding_problem,
	)
