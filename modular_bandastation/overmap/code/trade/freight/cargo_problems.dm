/datum/overmap_freight_contract
	/// Start of the current uninterrupted settling or ventilation period.
	var/stable_since
	var/label_code
	var/datum/weakref/first_operator

/// Movement signals reset fragile cargo even if it returns to the same tile between audits.
/datum/overmap_freight_contract/proc/check_cargo_placement(atom/movable/payload, datum/overmap/ship/ship)
	if(!freight_payload_on_hull(payload, ship.port) || (incident == "vents" && length(cargo_exits(payload, ship)) < 2))
		stable_since = null
		return
	if(isnull(stable_since))
		stable_since = world.time
	var/required_time = incident == "vents" ? (10 SECONDS) : (16 SECONDS)
	if(world.time - stable_since >= required_time)
		resolve_incident(TRUE)

/// Only affect loose tools on the same hull. Move at most three per pulse.
/datum/overmap_freight_contract/proc/cargo_problem_pulse(atom/movable/payload, datum/overmap/ship/ship)
	switch(incident)
		if("motor", "gyro")
			payload.Shake(duration = 0.7 SECONDS)
		if("magnet")
			var/moved = 0
			for(var/obj/item/tool in view(3, payload))
				if(!isturf(tool.loc) || tool.anchored || !tool.tool_behaviour || !freight_payload_on_hull(tool, ship.port) || get_dist(tool, payload) <= 1)
					continue
				var/turf/next_tile = get_step_towards(tool, payload)
				if(next_tile && ship.port.shuttle_areas[get_area(next_tile)] && tool.Move(next_tile, get_dir(tool, next_tile)))
					moved++
					if(moved >= 3)
						break

/datum/overmap_freight_contract/proc/expire_cargo_problem(event_kind, atom/movable/payload, datum/overmap/ship/ship)
	var/list/event = freight_incident_definition(event_kind)
	var/penalty = event?["penalty"]
	if(isnull(penalty))
		return
	incident_report = event["failure"]
	reward = round(reward * (100 - penalty) / 100)
	incident_report += " Потеряно [penalty]% оплаты."
	if(!freight_payload_on_hull(payload, ship.port))
		return
	if(event_kind == "smoke")
		do_smoke(1, payload, get_turf(payload))
		return
	if(!(event_kind in list("butterflies", "flour", "roaches")))
		return
	var/list/exits = cargo_exits(payload, ship)
	var/count = min(length(exits), event_kind == "roaches" ? 2 : 3)
	for(var/index in 1 to count)
		var/turf/open/tile = pick_n_take(exits)
		switch(event_kind)
			if("butterflies")
				new /mob/living/basic/butterfly(tile)
			if("flour")
				new /obj/effect/decal/cleanable/food/flour(tile)
			if("roaches")
				new /mob/living/basic/cockroach(tile)
