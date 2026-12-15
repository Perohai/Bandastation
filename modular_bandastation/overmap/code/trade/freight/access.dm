/datum/overmap/ship
	/// Shared crew/manifest snapshot. A short TTL is the fallback invalidation path for roster and manifest changes.
	var/list/freight_roster_cache
	var/freight_roster_until = 0
	var/list/freight_crew_snapshot_cache
	var/freight_crew_snapshot_until = 0

/datum/overmap/ship/proc/invalidate_freight_crew_cache()
	freight_roster_cache = null
	freight_roster_until = 0
	freight_crew_snapshot_cache = null
	freight_crew_snapshot_until = 0
	ship_ui_changed()

/// Away-mission freight membership comes from the registered crew roster. Cargo S is the
/// station-owned cargo vessel and separately serves its Cargo department, with the QM as captain.
/proc/overmap_freight_crew_member(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	if(!crew_mind || QDELETED(hull))
		return FALSE
	if(crew_mind.away_mission_ship)
		return crew_mind.away_mission_ship.resolve() == hull && (WEAKREF(crew_mind) in hull.away_crew)
	// Cargo S is the station's dedicated cargo vessel; its mapped freight console serves the Cargo department.
	return hull.shuttle_id == "overmap_cargo_s" && istype(crew_mind.assigned_role) && (/datum/job_department/cargo in crew_mind.assigned_role.departments_list)

/// Opt in per hull type. Ordinary trade, ship accounts and salvage do not require a carrier licence.
/obj/docking_port/mobile/overmap_ship
	var/freight_carrier = FALSE

/// Away vessels never need station records to establish membership.
/datum/overmap/ship/proc/freight_away_minds()
	var/list/minds = list()
	if(!QDELETED(port))
		for(var/datum/weakref/mind_ref as anything in port.away_crew)
			var/datum/mind/mind = mind_ref?.resolve()
			if(mind && overmap_freight_crew_member(mind, port))
				minds |= mind
	return minds

/// Build one linear snapshot: one pass over locked records and one over general records.
/datum/overmap/ship/proc/freight_manifest_snapshot(fresh = FALSE)
	if(!fresh && !isnull(freight_crew_snapshot_cache) && world.time < freight_crew_snapshot_until)
		return freight_crew_snapshot_cache
	var/list/locked_by_ref = list()
	var/list/manifest_index = list()
	var/list/minds = freight_away_minds()
	if(!QDELETED(port) && (port.shuttle_id == "overmap_cargo_s" || length(minds)))
		for(var/datum/record/locked/locked_record as anything in GLOB.manifest.locked)
			var/datum/mind/mind = locked_record.mind_ref?.resolve()
			if(mind && overmap_freight_crew_member(mind, port))
				minds |= mind
				locked_by_ref[REF(locked_record)] = locked_record
		for(var/datum/record/crew/crew_record as anything in GLOB.manifest.general)
			var/datum/record/locked/locked_record = locked_by_ref[crew_record.lock_ref]
			var/datum/mind/mind = locked_record?.mind_ref?.resolve()
			if(!mind)
				continue
			manifest_index[mind] = crew_record
	freight_crew_snapshot_cache = list("index" = manifest_index, "minds" = minds)
	freight_crew_snapshot_until = world.time + FREIGHT_CREW_CACHE_TTL
	return freight_crew_snapshot_cache

/// Resolve the crew roster from the cached snapshot.
/datum/overmap/ship/proc/freight_crew_minds(fresh = FALSE)
	if(port?.shuttle_id != "overmap_cargo_s")
		if(fresh || !freight_roster_cache || world.time >= freight_roster_until)
			freight_roster_cache = freight_away_minds()
			freight_roster_until = world.time + FREIGHT_CREW_CACHE_TTL
		return freight_roster_cache.Copy()
	var/list/snapshot = freight_manifest_snapshot(fresh)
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
	for(var/datum/mind/mind as anything in freight_crew_minds(TRUE))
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

/// Crew may spend from their own vessel's account by default, so purchases work when no captain is aboard to delegate them; captains can revoke per member.
/proc/overmap_freight_purchase_ship(mob/user)
	if(!isliving(user) || !user?.mind || QDELETED(user.mind))
		return null
	var/obj/docking_port/mobile/overmap_ship/hull = user.mind.away_mission_ship?.resolve()
	if(!hull)
		return null
	var/datum/overmap/ship/ship = hull.overmap_ship
	if(!hull.has_ship_bank() || !ship?.is_registered() || !ship.freight_has_permission(user.mind, "PURCHASE"))
		return null
	return ship

/// Management stays with the commander even when every other permission is granted.
/datum/overmap/ship/proc/freight_delegable_permissions()
	var/list/allowed = list("VIEW", "DELIVER")
	if(port?.has_ship_bank())
		allowed += list("FINANCE_VIEW", "PURCHASE")
	if(port?.freight_carrier)
		allowed += "ACCEPT"
	return allowed

/// Captains have all rights supported by their hull. Other assignments are stored against the mind, never against a PDA.
/datum/overmap/ship/proc/freight_permissions_for(datum/mind/mind)
	if(!mind || !overmap_freight_crew_member(mind, port))
		return list()
	if(freight_is_captain(mind))
		return freight_delegable_permissions() + "MANAGE_ACCESS"
	var/list/entry = freight_access[REF(mind)]
	if(!entry)
		// Full order access by default so a captainless crew can still book, deliver and buy; captains can revoke per member.
		return freight_delegable_permissions() - "FINANCE_VIEW"
	var/datum/weakref/mind_ref = entry["mind_ref"]
	if(!mind_ref || mind_ref.resolve() != mind)
		return list()
	var/list/permissions = entry["permissions"]
	return islist(permissions) ? (permissions & freight_delegable_permissions()) : list()

/datum/overmap/ship/proc/freight_has_permission(datum/mind/mind, permission)
	return permission in freight_permissions_for(mind)

/// The access page is visible only to the current ship commander.
/datum/overmap/ship/proc/freight_access_data(datum/mind/viewer, bank = FALSE)
	if(!freight_is_captain(viewer))
		return null
	freight_share_total()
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
		var/list/member_permissions = freight_permissions_for(mind)
		var/list/member = list(
			"id" = REF(mind),
			"name" = member_name,
			"role" = member_role,
			"status" = status,
			"isCaptain" = freight_is_captain(mind),
			"permissions" = bank ? (member_permissions & list("FINANCE_VIEW", "PURCHASE")) : (member_permissions - list("FINANCE_VIEW", "PURCHASE")),
		)
		if(bank)
			member["payable"] = ishuman(current) && current.stat != DEAD
			member["share"] = max(0, freight_shares[WEAKREF(mind)])
		members += list(member)
	if(bank)
		return list("members" = members, "budget" = freight_payroll_budget, "budgetPercent" = freight_payroll_percent)
	var/list/history = list()
	for(var/list/entry as anything in freight_access_history)
		var/list/change = entry.Copy()
		var/list/before = change["before"] - list("FINANCE_VIEW", "PURCHASE")
		var/list/after = change["after"] - list("FINANCE_VIEW", "PURCHASE")
		if(length(before) == length(after) && !length(before - after))
			continue
		change["before"] = before
		change["after"] = after
		history += list(change)
	return list(
		"members" = members,
		"history" = history,
		"profiles" = list(
			list("id" = "observer", "name" = "Наблюдатель", "permissions" = list("VIEW")),
			list("id" = "logistician", "name" = "Логист", "permissions" = port?.freight_carrier ? list("VIEW", "ACCEPT", "DELIVER") : list("VIEW", "DELIVER")),
		),
	)

/datum/overmap/ship/proc/set_freight_access(datum/mind/actor, member_id, list/requested_permissions)
	var/list/allowed = freight_delegable_permissions()
	if(!freight_is_captain(actor) || !islist(requested_permissions) || length(requested_permissions) > length(allowed))
		return FALSE
	var/datum/mind/target = freight_resolve_crew_mind(member_id)
	if(!target || target == actor || freight_is_captain(target))
		return FALSE
	var/list/permissions = list()
	for(var/permission in requested_permissions)
		if(!istext(permission) || !(permission in allowed))
			return FALSE
		if(!(permission in permissions))
			permissions += permission
	if((("ACCEPT" in permissions) || ("DELIVER" in permissions)) && !("VIEW" in permissions))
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
	ship_ui_changed()
	// The UI must also refresh when VIEW itself is revoked; notification permissions may now deny delivery.
	var/datum/computer_file/program/freight_manager/target_program = target.freight_manager_program_ref?.resolve()
	if(target_program?.ship_ref?.resolve() == src)
		target_program.queue_freight_refresh()
	notify_freight_crew("[event]: [notification_actor_name] изменил права доступа для [notification_target_name].", "MANAGE_ACCESS")
	if(("PURCHASE" in permissions) && !("PURCHASE" in old_permissions))
		notify_freight_member(target, "Капитан разрешил вам оплачивать товары на торговых узлах со счёта корабля. Выберите счёт корабля в терминале после стыковки.", "PURCHASE")
	else if(("PURCHASE" in old_permissions) && !("PURCHASE" in permissions))
		if(target.current)
			to_chat(target.current, span_notice("Капитан отозвал ваше право на закупки со счёта корабля."))
	else if(freight_has_permission(target, "VIEW"))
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
				program.queue_freight_refresh(TRUE)
	catch(var/exception/problem)
		stack_trace("Freight notification failed for [REF(recipient)]: [problem]")
		return FALSE
	return TRUE

/// Logistics staff receive dispatch alerts, never private financial or access notices.
/datum/overmap/ship/proc/notify_freight_crew(message, required_permission = "VIEW", datum/mind/excluded_recipient, dispatch = FALSE)
	ship_ui_changed("freight")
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

/// Passenger cabins share a physical guest key, independent of crew logistics permissions.
/obj/effect/mapping_helpers/airlock/access/any/away/freight_passenger
	name = "Пассажирская зона (любой доступ)"

/obj/effect/mapping_helpers/airlock/access/any/away/freight_passenger/get_access()
	return list(ACCESS_FREIGHT_PASSENGER)

/obj/effect/mapping_helpers/airlock/access/all/away/freight_passenger
	name = "Пассажирская зона (обязательный доступ)"

/obj/effect/mapping_helpers/airlock/access/all/away/freight_passenger/get_access()
	return list(ACCESS_FREIGHT_PASSENGER)

/obj/item/card/id/advanced/freight_passenger
	assignment = "Пассажир"
	access = list(ACCESS_FREIGHT_PASSENGER)

/datum/computer_file/program/freight_manager/proc/change_guest_pass(mob/living/user, datum/overmap/ship/ship, card_id, grant)
	var/obj/item/card/id/card = computer.alt_stored_id
	if(active_page != "access" || !ship.freight_is_captain(user.mind) || QDELETED(card) || card.loc != computer || REF(card) != card_id || !isnum(grant) || !(grant in list(TRUE, FALSE)))
		return FALSE
	// A cabin guest pass is dynamic and never edits the card's permanent permissions.
	if(!card.set_freight_guest_pass(grant))
		return FALSE
	var/event = grant ? "Гостевой доступ выдан" : "Гостевой доступ отозван"
	log_game("[key_name(user)] [event]: [card] ([REF(card)]) на [ship.port.name].")
	to_chat(user, span_notice("[event]. Карта: [card]."))
	return TRUE

/obj/item/card/id
	/// A full pass is valid only on its issuing hull. Permanent access stays on the ID.
	var/datum/weakref/freight_pass_hull
	/// Captain-issued cabin guest access, kept separate from permanent permissions.
	var/freight_guest_pass = FALSE

/// Resolve at use time so moving a wallet off the issuing hull cannot retain access.
/obj/item/card/id/proc/active_freight_access()
	var/list/grants = list()
	var/obj/docking_port/mobile/overmap_ship/hull = freight_pass_hull?.resolve()
	if(hull && freight_payload_on_hull(src, hull))
		var/list/pass_access = hull.freight_pass_access()
		if(pass_access)
			grants |= pass_access
	if(freight_guest_pass)
		grants |= ACCESS_FREIGHT_PASSENGER
	return length(grants) ? grants : null

/obj/item/card/id/proc/set_freight_guest_pass(grant)
	if(!isnum(grant) || !(grant in list(TRUE, FALSE)))
		return FALSE
	freight_guest_pass = grant ? TRUE : FALSE
	return TRUE

/// The patrol map uses a generic mobile port. All three maps specify a distinct area type.
/obj/docking_port/mobile/overmap_ship/proc/freight_pass_access()
	switch(area_type)
		if(/area/shuttle/overmap_ship/caravan)
			return list(ACCESS_FREIGHT_PASSENGER, "caravan", "caravan_armory", ACCESS_CARAVAN_ENGINEER)
		if(/area/shuttle/overmap_ship/mule)
			return list(ACCESS_FREIGHT_PASSENGER, ACCESS_SYNDICATE)
		if(/area/shuttle/overmap_ship/nt_patrol)
			return list(ACCESS_FREIGHT_PASSENGER, ACCESS_NT_PATROL, "nt_patrol_armory", ACCESS_CENT_SPECOPS)

/obj/item/card/id/proc/set_freight_pass(obj/docking_port/mobile/overmap_ship/hull, grant)
	if(QDELETED(hull))
		return FALSE
	var/obj/docking_port/mobile/overmap_ship/issuer = freight_pass_hull?.resolve()
	if(!grant)
		if(issuer != hull)
			return FALSE
		freight_pass_hull = null
		return TRUE
	if(issuer || !hull.freight_pass_access())
		return FALSE
	freight_pass_hull = WEAKREF(hull)
	return TRUE

/datum/computer_file/program/freight_manager/proc/change_ship_pass(mob/living/user, datum/overmap/ship/ship, card_id, grant)
	var/obj/item/card/id/card = computer.alt_stored_id
	if(active_page != "access" || !ship.freight_is_captain(user.mind) || QDELETED(card) || card.loc != computer || REF(card) != card_id || !isnum(grant) || !(grant in list(TRUE, FALSE)))
		return FALSE
	if(!card.set_freight_pass(ship.port, grant))
		return FALSE
	var/event = grant ? "Полный корабельный доступ выдан" : "Полный корабельный доступ отозван"
	log_game("[key_name(user)] [event]: [card] ([REF(card)]) на [ship.port.name].")
	to_chat(user, span_notice("[event]. Карта: [card]."))
	return TRUE
