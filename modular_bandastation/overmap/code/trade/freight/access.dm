/// Away-mission freight membership comes from the registered crew roster. Cargo S is the
/// station-owned cargo vessel and separately serves its Cargo department, with the QM as captain.
/proc/overmap_freight_crew_member(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	if(!crew_mind || QDELETED(hull))
		return FALSE
	if(crew_mind.away_mission_ship)
		return crew_mind.away_mission_ship.resolve() == hull && (WEAKREF(crew_mind) in hull.away_crew)
	// Cargo S is the station's dedicated cargo vessel; its mapped freight console serves the Cargo department.
	return hull.shuttle_id == "overmap_cargo_s" && istype(crew_mind.assigned_role) && (/datum/job_department/cargo in crew_mind.assigned_role.departments_list)

/// The station Quartermaster captains Cargo S but must not receive overmap freight offers.
/// This restriction does not affect ordinary trade-hub purchases or cargo-department sales.
/proc/overmap_freight_is_station_quartermaster(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	return crew_mind && hull && hull.shuttle_id == "overmap_cargo_s" && crew_mind.assigned_role?.type == /datum/job/quartermaster

/// Resolve the crew roster from the ship's away seats and the authoritative station manifest.
/datum/overmap/ship/proc/freight_crew_minds()
	var/list/minds = list()
	if(QDELETED(port))
		return minds
	for(var/datum/weakref/mind_ref as anything in port.away_crew)
		var/datum/mind/mind = mind_ref?.resolve()
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	for(var/datum/record/crew/record as anything in GLOB.manifest.general)
		var/datum/mind/mind = GLOB.command_tablets?.record_mind(record)
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	for(var/datum/record/locked/record as anything in GLOB.manifest.locked)
		var/datum/mind/mind = record.mind_ref?.resolve()
		if(mind && overmap_freight_crew_member(mind, port))
			minds |= mind
	return minds

/datum/overmap/ship/proc/freight_resolve_crew_mind(member_id)
	if(!istext(member_id))
		return null
	for(var/datum/mind/mind as anything in freight_crew_minds())
		if(REF(mind) == member_id)
			return mind
	return null

/// The mission's declared commander job is authoritative for away crews; ordinary captains use the native job helper.
/datum/overmap/ship/proc/freight_is_captain(datum/mind/mind)
	if(!mind || !overmap_freight_crew_member(mind, port))
		return FALSE
	var/datum/job/job = mind.assigned_role
	if(is_captain_job(job))
		return TRUE
	// The Cargo S has no away-mission commander; its department head is the Quartermaster.
	if(port?.shuttle_id == "overmap_cargo_s" && job?.type == /datum/job/quartermaster)
		return TRUE
	if(istype(job, /datum/job/away_mission))
		var/datum/job/away_mission/away_job = job
		var/datum/roundstart_away_mission/mission = away_job.get_away_mission()
		return mission?.commander_job == away_job.type
	return FALSE

/// Captains always have all rights. Other assignments are stored against the mind, never against a PDA.
/datum/overmap/ship/proc/freight_permissions_for(datum/mind/mind)
	if(!mind || !overmap_freight_crew_member(mind, port))
		return list()
	if(freight_is_captain(mind))
		if(overmap_freight_is_station_quartermaster(mind, port))
			return list("VIEW", "DELIVER", "FINANCE_VIEW", "MANAGE_ACCESS")
		return list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW", "MANAGE_ACCESS")
	var/list/entry = freight_access[REF(mind)]
	if(!entry)
		return list("VIEW")
	var/datum/weakref/mind_ref = entry["mind_ref"]
	if(!mind_ref || mind_ref.resolve() != mind)
		return list()
	var/list/permissions = entry["permissions"]
	return islist(permissions) ? permissions.Copy() : list()

/datum/overmap/ship/proc/freight_has_permission(datum/mind/mind, permission)
	if(!(permission in list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW", "MANAGE_ACCESS")))
		return FALSE
	return permission in freight_permissions_for(mind)

/// The access page is visible only to the current ship commander.
/datum/overmap/ship/proc/freight_access_data(datum/mind/viewer)
	if(!freight_is_captain(viewer))
		return null
	var/list/members = list()
	for(var/datum/mind/mind as anything in freight_crew_minds())
		var/datum/record/crew/record = GLOB.command_tablets?.find_member(mind)
		var/mob/current = mind.current
		var/turf/current_turf = get_turf(current)
		var/onboard = current_turf && port.contains_deck(current_turf.z) && port.shuttle_areas[get_area(current_turf)]
		var/status = !current ? "Нет тела" : current.stat == DEAD ? "Мёртв" : onboard ? "На борту" : "Вне борта"
		var/member_name = record?.name
		if(!member_name)
			member_name = current?.real_name
		if(!member_name)
			member_name = "Неизвестный член экипажа"
		var/member_role = mind.assigned_role?.title
		if(!member_role)
			member_role = "Без должности"
		members += list(list(
			"id" = REF(mind),
			"name" = member_name,
			"role" = member_role,
			"status" = status,
			"isCaptain" = freight_is_captain(mind),
			"permissions" = freight_permissions_for(mind),
		))
	var/list/history = list()
	for(var/list/entry as anything in freight_access_history)
		history += list(entry.Copy())
	return list(
		"members" = members,
		"history" = history,
		"profiles" = list(
			list("id" = "observer", "name" = "Наблюдатель", "permissions" = list("VIEW")),
			list("id" = "logistician", "name" = "Логист", "permissions" = list("VIEW", "ACCEPT", "DELIVER")),
			list("id" = "financial", "name" = "Финансовый наблюдатель", "permissions" = list("VIEW", "FINANCE_VIEW")),
		),
	)

/datum/overmap/ship/proc/set_freight_access(datum/mind/actor, member_id, list/requested_permissions)
	if(!freight_is_captain(actor) || !islist(requested_permissions) || length(requested_permissions) > 4)
		return FALSE
	var/datum/mind/target = freight_resolve_crew_mind(member_id)
	if(!target || target == actor || freight_is_captain(target))
		return FALSE
	var/list/allowed = list("VIEW", "ACCEPT", "DELIVER", "FINANCE_VIEW")
	var/list/permissions = list()
	for(var/permission in requested_permissions)
		if(!istext(permission) || !(permission in allowed))
			return FALSE
		if(!(permission in permissions))
			permissions += permission
	if(length(permissions) && !("VIEW" in permissions))
		return FALSE
	var/list/previous = freight_permissions_for(target)
	var/unchanged = length(previous) == length(permissions)
	if(unchanged)
		for(var/permission in previous)
			if(!(permission in permissions))
				unchanged = FALSE
				break
	if(unchanged)
		return TRUE
	var/list/old_permissions = previous.Copy()
	freight_access[REF(target)] = list(
		"mind_ref" = WEAKREF(target),
		"permissions" = permissions.Copy(),
	)
	var/event = !length(old_permissions) && length(permissions) ? "Выдан доступ" : length(old_permissions) && !length(permissions) ? "Доступ отозван" : "Права изменены"
	var/datum/record/crew/actor_record = GLOB.command_tablets?.find_member(actor)
	var/datum/record/crew/target_record = GLOB.command_tablets?.find_member(target)
	var/actor_name = actor_record?.name
	if(!actor_name)
		actor_name = actor.current?.real_name
	var/target_name = target_record?.name
	if(!target_name)
		target_name = target.current?.real_name
	var/history_actor_name = actor_name ? actor_name : "Неизвестный капитан"
	var/history_target_name = target_name ? target_name : "Неизвестный член экипажа"
	var/notification_actor_name = actor_name ? actor_name : "Капитан"
	var/notification_target_name = target_name ? target_name : "члена экипажа"
	freight_access_history += list(list(
		"time" = round_timestamp("hh:mm"),
		"event" = event,
		"actor" = history_actor_name,
		"target" = history_target_name,
		"before" = old_permissions,
		"after" = permissions.Copy(),
	))
	if(length(freight_access_history) > 100)
		freight_access_history.Cut(1, 2)
	notify_freight_crew("[event]: [notification_actor_name] изменил права доступа для [notification_target_name].", "MANAGE_ACCESS")
	if(freight_has_permission(target, "VIEW"))
		notify_freight_member(target, "Капитан изменил ваши разрешения корабельной логистики.", "VIEW")
	return TRUE

/// Notify one authorized crew member and set the Freight Manager's native PDA alert flag.
/datum/overmap/ship/proc/notify_freight_member(datum/mind/recipient, message, required_permission = "VIEW")
	if(!recipient?.current?.client || !freight_has_permission(recipient, required_permission))
		return FALSE
	try
		to_chat(recipient.current, span_notice(message))
		for(var/obj/item/modular_computer/computer in recipient.current.get_all_contents_type(/obj/item/modular_computer))
			var/datum/computer_file/program/program = computer.find_file_by_name("freight_manager")
			if(!istype(program, /datum/computer_file/program/freight_manager))
				continue
			program.alert_pending = TRUE
			if(computer.enabled)
				computer.alert_call(program, "Новое событие корабельной логистики.")
			break
	catch(var/exception/problem)
		stack_trace("Freight notification failed for [REF(recipient)]: [problem]")
		return FALSE
	return TRUE

/// Broadcast only to crew with the relevant ship permission. Alert silencing remains user-controlled.
/datum/overmap/ship/proc/notify_freight_crew(message, required_permission = "VIEW")
	var/notified = 0
	for(var/datum/mind/crew_mind as anything in freight_crew_minds())
		if(notify_freight_member(crew_mind, message, required_permission))
			notified++
	return notified
