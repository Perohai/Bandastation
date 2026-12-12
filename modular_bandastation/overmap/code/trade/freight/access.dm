/datum/overmap/ship
	/// Shared crew/manifest snapshot. A short TTL is the fallback invalidation path for roster and manifest changes.
	var/list/freight_crew_snapshot_cache
	var/freight_crew_snapshot_until = 0

/datum/overmap/ship/proc/invalidate_freight_crew_cache()
	freight_crew_snapshot_cache = null
	freight_crew_snapshot_until = 0

/// Away-mission freight membership comes from the registered crew roster. Cargo S is the
/// station-owned cargo vessel and separately serves its Cargo department, with the QM as captain.
/proc/overmap_freight_crew_member(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	if(!crew_mind || QDELETED(hull))
		return FALSE
	if(crew_mind.away_mission_ship)
		return crew_mind.away_mission_ship.resolve() == hull && (WEAKREF(crew_mind) in hull.away_crew)
	// Cargo S is the station's dedicated cargo vessel; its mapped freight console serves the Cargo department.
	return hull.shuttle_id == "overmap_cargo_s" && istype(crew_mind.assigned_role) && (/datum/job_department/cargo in crew_mind.assigned_role.departments_list)

/// The station Quartermaster captains Cargo S but must not receive cargo transport offers.
/// This restriction does not affect ordinary trade-hub purchases or cargo-department sales.
/proc/overmap_freight_is_station_quartermaster(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	return crew_mind && hull && hull.shuttle_id == "overmap_cargo_s" && crew_mind.assigned_role?.type == /datum/job/quartermaster

/// Build one linear snapshot: one pass over locked records and one over general records.
/datum/overmap/ship/proc/freight_manifest_snapshot(fresh = FALSE)
	if(!fresh && !isnull(freight_crew_snapshot_cache) && world.time < freight_crew_snapshot_until)
		return freight_crew_snapshot_cache
	var/list/locked_by_ref = list()
	var/list/manifest_index = list()
	var/list/minds = list()
	if(!QDELETED(port))
		for(var/datum/weakref/mind_ref as anything in port.away_crew)
			var/datum/mind/mind = mind_ref?.resolve()
			if(mind && overmap_freight_crew_member(mind, port))
				minds |= mind
		for(var/datum/record/locked/locked_record as anything in GLOB.manifest.locked)
			locked_by_ref[REF(locked_record)] = locked_record
			var/datum/mind/mind = locked_record.mind_ref?.resolve()
			if(mind && overmap_freight_crew_member(mind, port))
				minds |= mind
		for(var/datum/record/crew/crew_record as anything in GLOB.manifest.general)
			var/datum/record/locked/locked_record = locked_by_ref[crew_record.lock_ref]
			var/datum/mind/mind = locked_record?.mind_ref?.resolve()
			if(!mind)
				continue
			manifest_index[mind] = crew_record
			if(overmap_freight_crew_member(mind, port))
				minds |= mind
	freight_crew_snapshot_cache = list("index" = manifest_index, "minds" = minds)
	freight_crew_snapshot_until = world.time + FREIGHT_CREW_CACHE_TTL
	return freight_crew_snapshot_cache

/// Resolve the crew roster from the cached snapshot.
/datum/overmap/ship/proc/freight_crew_minds()
	var/list/snapshot = freight_manifest_snapshot()
	var/list/minds = snapshot["minds"]
	return minds.Copy()

/// Mind -> general crew record. Locked records are joined by lock_ref during the snapshot build.
/datum/overmap/ship/proc/freight_manifest_index()
	var/list/snapshot = freight_manifest_snapshot()
	return snapshot["index"]

/datum/overmap/ship/proc/freight_resolve_crew_mind(member_id)
	if(!istext(member_id))
		return null
	// This resolver is used for access mutations and financial transfers, not display.
	var/list/snapshot = freight_manifest_snapshot(TRUE)
	for(var/datum/mind/mind as anything in snapshot["minds"])
		if(REF(mind) == member_id && overmap_freight_crew_member(mind, port))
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
	var/list/snapshot = freight_manifest_snapshot()
	var/list/manifest_index = snapshot["index"]
	for(var/datum/mind/mind as anything in snapshot["minds"])
		var/datum/record/crew/record = manifest_index[mind]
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
	var/list/manifest_index = freight_manifest_index()
	var/datum/record/crew/actor_record = manifest_index[actor]
	var/datum/record/crew/target_record = manifest_index[target]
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

/// Notify one authorized crew member and update the active Freight Manager through its mind weakref.
/datum/overmap/ship/proc/notify_freight_member(datum/mind/recipient, message, required_permission = "VIEW")
	if(!recipient?.current?.client || !freight_has_permission(recipient, required_permission))
		return FALSE
	try
		to_chat(recipient.current, span_notice(message))
		var/datum/computer_file/program/freight_manager/program = recipient.freight_manager_program_ref?.resolve()
		if(istype(program) && !QDELETED(program) && program.computer)
			program.alert_pending = TRUE
			if(program.computer.enabled && program.computer.active_program == program)
				program.computer.alert_call(program, "Новое событие корабельной логистики.")
	catch(var/exception/problem)
		stack_trace("Freight notification failed for [REF(recipient)]: [problem]")
		return FALSE
	return TRUE

/// Logistics staff receive dispatch alerts, never private financial or access notices.
/datum/overmap/ship/proc/notify_freight_crew(message, required_permission = "VIEW", datum/mind/excluded_recipient, dispatch = FALSE)
	var/notified = 0
	for(var/datum/mind/crew_mind as anything in freight_crew_minds())
		if(crew_mind == excluded_recipient)
			continue
		var/is_quartermaster = crew_mind.assigned_role?.type == /datum/job/quartermaster
		if(!freight_is_captain(crew_mind) && !is_quartermaster)
			if(!dispatch || !(freight_has_permission(crew_mind, "ACCEPT") || freight_has_permission(crew_mind, "DELIVER")))
				continue
		if(notify_freight_member(crew_mind, message, required_permission))
			notified++
	return notified
