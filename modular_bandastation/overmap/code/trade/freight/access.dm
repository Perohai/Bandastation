/datum/overmap/ship
	/// Shared crew roster cache. A short TTL is the fallback invalidation path for roster changes.
	var/list/freight_roster_cache
	var/freight_roster_until = 0

/datum/overmap/ship/proc/invalidate_freight_crew_cache()
	freight_roster_cache = null
	freight_roster_until = 0
	ship_ui_changed()

/// Away-mission freight membership comes from the registered crew roster.
/proc/overmap_freight_crew_member(datum/mind/crew_mind, obj/docking_port/mobile/overmap_ship/hull)
	if(!crew_mind || QDELETED(hull))
		return FALSE
	if(!crew_mind.away_mission_ship)
		return FALSE
	return crew_mind.away_mission_ship.resolve() == hull && (WEAKREF(crew_mind) in hull.away_crew)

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

/// Resolve the crew roster from the cached snapshot.
/datum/overmap/ship/proc/freight_crew_minds(fresh = FALSE)
	if(fresh || !freight_roster_cache || world.time >= freight_roster_until)
		freight_roster_cache = freight_away_minds()
		freight_roster_until = world.time + FREIGHT_CREW_CACHE_TTL
	return freight_roster_cache.Copy()

/// At the counter crew can be ashore loading crates. Once underway only count hands on this hull.
/datum/overmap/ship/proc/freight_active_crew_count(aboard_only = TRUE)
	var/active = 0
	for(var/datum/mind/member as anything in freight_crew_minds(TRUE))
		var/mob/living/crew = member.current
		if(!istype(crew) || !crew.client || crew.stat != STABLE)
			continue
		if(aboard_only && !freight_payload_on_hull(crew, port))
			continue
		active++
	return active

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
		allowed += FREIGHT_BANK_PERMISSIONS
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
		return freight_delegable_permissions()
	var/datum/weakref/mind_ref = entry["mind_ref"]
	if(!mind_ref || mind_ref.resolve() != mind)
		return list()
	var/list/permissions = entry["permissions"]
	return islist(permissions) ? (permissions & freight_delegable_permissions()) : list()

/datum/overmap/ship/proc/freight_has_permission(datum/mind/mind, permission)
	return permission in freight_permissions_for(mind)

/// Payroll operators need the roster, but only the commander may see or change grants.
/datum/overmap/ship/proc/freight_access_data(datum/mind/viewer, bank = FALSE)
	var/commander = freight_is_captain(viewer)
	if(!commander && !(bank && freight_has_permission(viewer, "PAYROLL")))
		return null
	freight_share_total()
	var/list/members = list()
	for(var/datum/mind/mind as anything in freight_crew_minds())
		var/mob/current = mind.current
		var/turf/current_turf = get_turf(current)
		var/onboard = current_turf && port.contains_deck(current_turf.z) && port.shuttle_areas[get_area(current_turf)]
		var/status = !current ? "Нет тела" : current.stat == DEAD ? "Мёртв" : onboard ? "На борту" : "Вне борта"
		var/member_name = current?.real_name
		if(!member_name)
			member_name = "Неизвестный член экипажа"
		var/member_role = mind.assigned_role?.title
		if(!member_role)
			member_role = "Без должности"
		var/list/member = list(
			"id" = REF(mind),
			"name" = member_name,
			"role" = member_role,
			"status" = status,
			"isCaptain" = freight_is_captain(mind),
		)
		if(commander)
			var/list/member_permissions = freight_permissions_for(mind)
			member["permissions"] = bank ? (member_permissions & FREIGHT_BANK_PERMISSIONS) : (member_permissions - FREIGHT_BANK_PERMISSIONS)
		if(bank)
			member["payable"] = ishuman(current) && current.stat != DEAD
			member["share"] = max(0, freight_shares[WEAKREF(mind)])
		members += list(member)
	if(bank)
		return list("members" = members, "canManageAccess" = commander, "budget" = freight_payroll_budget, "budgetPercent" = freight_payroll_percent)
	var/list/history = list()
	for(var/list/entry as anything in freight_access_history)
		var/list/change = entry.Copy()
		var/list/before = change["before"] - FREIGHT_BANK_PERMISSIONS
		var/list/after = change["after"] - FREIGHT_BANK_PERMISSIONS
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
	if(("PAYROLL" in permissions) && !("FINANCE_VIEW" in permissions))
		return FALSE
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
	var/actor_name = actor.current?.real_name
	var/target_name = target.current?.real_name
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
	var/datum/computer_file/program/freight_manager/notification_program = target.freight_notification_program_ref?.resolve()
	if(notification_program?.notification_ship_ref?.resolve() == src && !freight_has_permission(target, "VIEW"))
		notification_program.clear_notification_binding()
	notify_freight_crew("[event]: [notification_actor_name] изменил права доступа для [notification_target_name].", "MANAGE_ACCESS")
	if(("PURCHASE" in permissions) && !("PURCHASE" in old_permissions))
		notify_freight_member(target, "Капитан разрешил вам покупать и продавать товары через счёт корабля. При стыковке терминал выберет этот счёт автоматически.", "PURCHASE")
	else if(("PURCHASE" in old_permissions) && !("PURCHASE" in permissions))
		if(target.current)
			to_chat(target.current, span_notice("Капитан отозвал ваше право на торговлю через счёт корабля."))
	else if(freight_has_permission(target, "VIEW"))
		notify_freight_member(target, "Капитан изменил ваши разрешения корабельной логистики.", "VIEW")
	return TRUE

/// Resolve one owned endpoint. Devices issued with the app already installed need not open it first.
/datum/overmap/ship/proc/freight_notification_program(datum/mind/recipient)
	var/mob/living/person = recipient?.current
	if(!istype(person) || QDELETED(person) || person.mind != recipient || person.stat == DEAD || !freight_has_permission(recipient, "VIEW"))
		return null
	var/datum/computer_file/program/freight_manager/program = recipient.freight_notification_program_ref?.resolve()
	if(program)
		if(program.notification_binding_valid(src, recipient))
			if(program.computer.enabled)
				return program
		else if(program.notification_mind_ref?.resolve() == recipient)
			program.clear_notification_binding()
	// Only notification events need this fallback; never scan inventories during UI updates.
	for(var/obj/item/modular_computer/pda/device in person.get_all_contents_type(/obj/item/modular_computer/pda))
		if(!device.enabled)
			continue
		var/datum/computer_file/program/freight_manager/candidate = device.find_file_by_name("freight_manager")
		if(istype(candidate) && candidate.bind_notification_recipient(person, src))
			return candidate
	return null

/// A queued alert retains the permission and audience of the original event.
/datum/overmap/ship/proc/freight_notification_allowed(datum/mind/recipient, required_permission, crew_scope)
	if(!freight_has_permission(recipient, required_permission))
		return FALSE
	if(isnull(crew_scope))
		return TRUE
	if(crew_scope == "captain")
		return freight_is_captain(recipient)
	if(crew_scope == "dispatch")
		return freight_is_captain(recipient) || freight_has_permission(recipient, "ACCEPT") || freight_has_permission(recipient, "DELIVER")
	return FALSE

/// Notify one authorized crew member and deliver a generic alert to their owned Freight Manager.
/datum/overmap/ship/proc/notify_freight_member(datum/mind/recipient, message, required_permission = "VIEW", crew_scope)
	var/mob/living/person = recipient?.current
	if(QDELETED(person) || !istype(person) || person.mind != recipient || !person.client || !freight_notification_allowed(recipient, required_permission, crew_scope))
		return FALSE
	try
		to_chat(person, span_notice(message))
		var/datum/computer_file/program/freight_manager/program = freight_notification_program(recipient)
		program?.queue_freight_alert(src, recipient, required_permission, crew_scope)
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
		if(notify_freight_member(crew_mind, message, required_permission, dispatch ? "dispatch" : "captain"))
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
		if(/area/shuttle/overmap_ship/hermes)
			return list(ACCESS_FREIGHT_PASSENGER, "hermes", "hermes_armory", ACCESS_HERMES_ENGINEER)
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
