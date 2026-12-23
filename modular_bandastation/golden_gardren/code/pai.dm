/datum/golden_gardren_pai
	var/obj/item/pai_card/card
	var/mob/living/silicon/pai/pai
	/// The mech physically carrying the card.
	var/obj/vehicle/sealed/mecha/golden_gardren_base/host
	var/obj/vehicle/sealed/mecha/golden_gardren_base/home
	var/obj/vehicle/sealed/mecha/golden/golden
	var/obj/vehicle/sealed/mecha/gardren/gardren
	var/obj/vehicle/sealed/mecha/golden_gardren/combined
	var/obj/vehicle/sealed/mecha/golden_gardren_base/selected
	var/preferred_seat = VEHICLE_CONTROL_DRIVE
	var/obj/vehicle/sealed/mecha/golden_gardren_base/controlled
	var/control_flags = NONE
	/// Each grant gets a new number, even if the same card was removed and reinstalled.
	var/revision = 0
	var/online = FALSE
	var/transferring = FALSE
	var/datum/action/innate/golden_gardren_pai/select_controls
	var/list/control_actions

/datum/golden_gardren_pai/New(obj/vehicle/sealed/mecha/golden_gardren_base/mech, obj/item/pai_card/installed)
	card = installed
	pai = card.pai
	host = mech
	online = !!pai.client
	RegisterSignals(card, list(COMSIG_MOVABLE_MOVED, COMSIG_QDELETING), PROC_REF(on_card_moved))
	RegisterSignal(pai, COMSIG_QDELETING, PROC_REF(eject_card))
	RegisterSignal(pai, COMSIG_MOB_LOGIN, PROC_REF(on_login))
	RegisterSignal(pai, COMSIG_MOB_LOGOUT, PROC_REF(on_logout))
	RegisterSignal(pai, COMSIG_PAI_TRY_FOLD_OUT, PROC_REF(block_holoform))
	RegisterSignal(pai, COMSIG_MOVABLE_MOVED, PROC_REF(on_pai_moved))
	RegisterSignal(pai, COMSIG_MOB_CLICKON, PROC_REF(on_click))
	RegisterSignal(pai, COMSIG_MOB_SAY, PROC_REF(on_say))
	RegisterSignals(pai, list(SIGNAL_ADDTRAIT(TRAIT_INCAPACITATED), SIGNAL_REMOVETRAIT(TRAIT_INCAPACITATED)), PROC_REF(refresh))
	select_controls = new
	select_controls.link = src
	select_controls.Grant(pai)
	if(istype(mech, /obj/vehicle/sealed/mecha/golden_gardren))
		var/obj/vehicle/sealed/mecha/golden_gardren/frame = mech
		combined = frame
		golden = frame.docked_golden
		gardren = frame.docked_gardren
	else
		home = mech
		if(istype(mech, /obj/vehicle/sealed/mecha/golden))
			golden = mech
		else
			gardren = mech
	for(var/obj/vehicle/sealed/mecha/golden_gardren_base/linked_mech as anything in list(golden, gardren, combined))
		watch_mech(linked_mech)
	selected = mech
	refresh()

/datum/golden_gardren_pai/Destroy(force)
	set_controls(null, NONE)
	QDEL_NULL(select_controls)
	for(var/obj/vehicle/sealed/mecha/golden_gardren_base/mech as anything in list(golden, gardren, combined))
		if(mech?.pai_link == src)
			mech.pai_link = null
	card = null
	pai = null
	host = null
	home = null
	golden = null
	gardren = null
	combined = null
	selected = null
	return ..()

/datum/golden_gardren_pai/proc/watch_mech(obj/vehicle/sealed/mecha/golden_gardren_base/mech)
	if(!mech || mech.pai_link == src)
		return
	mech.pai_link = src
	RegisterSignal(mech, COMSIG_QDELETING, PROC_REF(on_mech_deleted))
	RegisterSignal(mech, COMSIG_MOVABLE_MOVED, PROC_REF(refresh))

/datum/golden_gardren_pai/proc/unwatch_mech(obj/vehicle/sealed/mecha/golden_gardren_base/mech)
	if(mech?.pai_link != src)
		return
	mech.pai_link = null
	UnregisterSignal(mech, list(COMSIG_QDELETING, COMSIG_MOVABLE_MOVED))

/datum/golden_gardren_pai/proc/usable()
	return online && !transferring && !QDELETED(card) && !QDELETED(pai) && !QDELETED(host) && isturf(host.loc) && card.pai == pai && card.loc == host && pai.loc == card && !pai.holoform && pai.stat == STABLE && !pai.incapacitated

/datum/golden_gardren_pai/proc/role_available(obj/vehicle/sealed/mecha/golden_gardren_base/mech, seat)
	if(QDELETED(mech) || mech.pai_link != src || !isturf(mech.loc) || mech.completely_disabled || mech.get_integrity() <= 0 || golden_gardren_is_ejecting(mech))
		return FALSE
	if(mech.z != host.z || (combined && mech != combined))
		return FALSE
	var/mob/pilot = mech.find_seat_occupant(seat)
	return QDELETED(pilot) || IS_UNCONSCIOUS(pilot)

/datum/golden_gardren_pai/proc/available_flags(obj/vehicle/sealed/mecha/golden_gardren_base/mech)
	if(!usable())
		return NONE
	if(mech != combined)
		return role_available(mech, VEHICLE_CONTROL_DRIVE) ? FULL_MECHA_CONTROL : NONE
	var/seat = preferred_seat
	if(!role_available(mech, seat))
		seat = seat == VEHICLE_CONTROL_DRIVE ? VEHICLE_CONTROL_EQUIPMENT : VEHICLE_CONTROL_DRIVE
		if(!role_available(mech, seat))
			return NONE
	return seat == VEHICLE_CONTROL_DRIVE ? GOLDEN_GARDREN_MAIN_SEAT : GOLDEN_GARDREN_WEAPONS_SEAT

/datum/golden_gardren_pai/proc/flags_for(obj/vehicle/sealed/mecha/golden_gardren_base/mech, mob/user)
	if(user == pai && mech == controlled && control_flags == available_flags(mech))
		return control_flags
	return NONE

/datum/golden_gardren_pai/proc/refresh()
	SIGNAL_HANDLER
	if(transferring)
		return
	var/obj/vehicle/sealed/mecha/golden_gardren_base/target = combined || selected
	var/flags = available_flags(target)
	if(controlled == target && control_flags == flags && flags)
		return
	set_controls(target, flags)

/// Check for unmanned systems only after both operators have finished switching seats.
/datum/golden_gardren_pai/proc/set_controls(obj/vehicle/sealed/mecha/golden_gardren_base/target, flags)
	var/obj/vehicle/sealed/mecha/golden_gardren_base/previous = controlled
	if(previous)
		controlled = null
		control_flags = NONE
		revision = 0
		if(!QDELETED(pai))
			if(pai.remote_control == previous)
				pai.remote_control = null
			ADD_TRAIT(pai, TRAIT_IMMOBILIZED, PAI_FOLDED)
			SStgui.close_user_uis(pai, previous)
			to_chat(pai, span_notice("Управление [previous.name] отключено."))
		QDEL_LIST(control_actions)
	if(flags)
		controlled = target
		control_flags = flags
		var/static/next_revision = 1
		revision = next_revision
		next_revision++
		pai.remote_control = target
		REMOVE_TRAIT(pai, TRAIT_IMMOBILIZED, PAI_FOLDED)
		grant_controls()
		to_chat(pai, span_notice("Управление передано вам: [target.name][target == combined ? (flags & VEHICLE_CONTROL_DRIVE ? " — пилот" : " — стрелок") : ""]."))
	if(!QDELETED(previous))
		previous.drop_unmanned_systems()
	update_eye()

/datum/golden_gardren_pai/proc/update_eye()
	if(!QDELETED(pai) && pai.client && !QDELETED(card))
		pai.client.perspective = EYE_PERSPECTIVE
		pai.client.set_eye(controlled || card)

/datum/golden_gardren_pai/proc/grant_controls()
	var/list/paths = list(/datum/action/vehicle/sealed/mecha/mech_view_stats)
	if(controlled == combined)
		paths += /datum/action/vehicle/sealed/mecha/golden_gardren_separate
	else
		paths += /datum/action/vehicle/sealed/mecha/golden_gardren_combine
	if(control_flags & VEHICLE_CONTROL_DRIVE)
		paths += /datum/action/vehicle/sealed/mecha/strafe
		if(controlled.GetComponent(/datum/component/golden_gardren_phasing))
			paths += /datum/action/vehicle/sealed/mecha/golden_gardren_phasing
	if(control_flags & VEHICLE_CONTROL_MELEE && controlled.GetComponent(/datum/component/golden_gardren_fist))
		paths += list(/datum/action/vehicle/sealed/mecha/golden_gardren_fist, /datum/action/vehicle/sealed/mecha/golden_gardren_fist_squeeze)
	if(control_flags & VEHICLE_CONTROL_EQUIPMENT)
		paths += /datum/action/vehicle/sealed/mecha/mech_toggle_safeties
		if(controlled == combined)
			paths += /datum/action/vehicle/sealed/mecha/ivanov_strike/golden_gardren
		if(controlled.GetComponent(/datum/component/golden_gardren_shield))
			paths += /datum/action/vehicle/sealed/mecha/golden_gardren_shield
	for(var/path in paths)
		var/datum/action/button = controlled.generate_action_type(path)
		button.Grant(pai)
		LAZYADD(control_actions, button)

/datum/golden_gardren_pai/proc/on_login()
	SIGNAL_HANDLER
	online = TRUE
	// Login sets the standard card perspective after the base signal.
	addtimer(CALLBACK(src, PROC_REF(refresh)), 0)

/datum/golden_gardren_pai/proc/on_logout()
	SIGNAL_HANDLER
	online = FALSE
	refresh()

/datum/golden_gardren_pai/proc/on_card_moved()
	SIGNAL_HANDLER
	if(!transferring && (QDELETED(card) || card.loc != host))
		qdel(src)

/datum/golden_gardren_pai/proc/on_pai_moved()
	SIGNAL_HANDLER
	if(pai.loc != card)
		eject_card()

/datum/golden_gardren_pai/proc/block_holoform()
	SIGNAL_HANDLER
	to_chat(pai, span_warning("Голограмма недоступна, пока куб установлен в мехе."))
	return COMPONENT_PAI_BLOCK_FOLD_OUT

/datum/golden_gardren_pai/proc/on_say(datum/source, list/speech_args)
	SIGNAL_HANDLER
	if(!QDELETED(host))
		host.display_speech_bubble(source, speech_args)

/datum/golden_gardren_pai/proc/on_click(datum/source, atom/target, list/modifiers)
	SIGNAL_HANDLER
	var/toggle_safety = LAZYACCESS(modifiers, MIDDLE_CLICK)
	// Let ClickOn handle ordinary Shift-click examination even while both seats are occupied.
	if(LAZYACCESS(modifiers, SHIFT_CLICK) && !toggle_safety && !LAZYACCESS(modifiers, CTRL_CLICK) && !LAZYACCESS(modifiers, ALT_CLICK))
		return NONE
	var/flags = flags_for(controlled, pai)
	if(!flags || (!toggle_safety && !can_see(controlled, target, 7)))
		return COMSIG_MOB_CANCEL_CLICKON
	var/mob/living/silicon/pai/operator = pai
	var/punch = (flags & VEHICLE_CONTROL_MELEE) && !operator.combat_mode && !toggle_safety && !LAZYACCESS(modifiers, SHIFT_CLICK) && !controlled.weapons_safety && controlled.Adjacent(target)
	if(punch)
		operator.set_combat_mode(TRUE)
	controlled.on_mouseclick(operator, target, modifiers)
	if(punch && !QDELETED(operator))
		operator.set_combat_mode(FALSE)
	return COMSIG_MOB_CANCEL_CLICKON

/datum/golden_gardren_pai/proc/on_mech_deleted(obj/vehicle/sealed/mecha/golden_gardren_base/mech)
	SIGNAL_HANDLER
	if(mech == host)
		eject_card()
		return
	unwatch_mech(mech)
	if(mech == golden)
		golden = null
	if(mech == gardren)
		gardren = null
	if(mech == home)
		home = null
	if(mech == selected)
		selected = host
	refresh()

/datum/golden_gardren_pai/proc/eject_card()
	SIGNAL_HANDLER
	var/obj/item/pai_card/ejected = card
	var/turf/drop_turf = get_turf(host)
	var/was_installed = ejected?.loc == host
	qdel(src)
	if(was_installed && !QDELETED(ejected) && drop_turf)
		ejected.forceMove(drop_turf)

/datum/golden_gardren_pai/proc/can_connect_pair(obj/vehicle/sealed/mecha/golden/left, obj/vehicle/sealed/mecha/gardren/right)
	return (!golden || golden == left) && (!gardren || gardren == right) && (!left.pai_link || left.pai_link == src) && (!right.pai_link || right.pai_link == src)

/datum/golden_gardren_pai/proc/connect_pair(obj/vehicle/sealed/mecha/golden/left, obj/vehicle/sealed/mecha/gardren/right)
	if(!can_connect_pair(left, right))
		return FALSE
	golden = left
	gardren = right
	watch_mech(left)
	watch_mech(right)
	return TRUE

/datum/golden_gardren_pai/proc/merge_into(obj/vehicle/sealed/mecha/golden_gardren/frame, obj/vehicle/sealed/mecha/golden/left, obj/vehicle/sealed/mecha/gardren/right, mob/left_operator, mob/right_operator)
	connect_pair(left, right)
	set_controls(null, NONE)
	combined = frame
	selected = frame
	if(right_operator == pai)
		preferred_seat = VEHICLE_CONTROL_DRIVE
	else if(left_operator == pai)
		preferred_seat = VEHICLE_CONTROL_EQUIPMENT
	watch_mech(frame)
	finish_transfer(frame)

/datum/golden_gardren_pai/proc/split_from_frame(obj/vehicle/sealed/mecha/golden_gardren_base/next_control)
	set_controls(null, NONE)
	unwatch_mech(combined)
	combined = null
	var/obj/vehicle/sealed/mecha/golden_gardren_base/carrier = home || gardren
	selected = next_control || carrier
	finish_transfer(carrier)

/datum/golden_gardren_pai/proc/finish_transfer(obj/vehicle/sealed/mecha/golden_gardren_base/carrier)
	if(carrier)
		host = carrier
		card.forceMove(host)
	transferring = FALSE
	refresh()

/datum/action/innate/golden_gardren_pai
	name = "Резервное управление"
	desc = "Выбрать свободное место или связанный мех."
	button_icon = 'modular_bandastation/golden_gardren/icons/actions.dmi'
	button_icon_state = "pai_control"
	check_flags = AB_CHECK_CONSCIOUS
	var/datum/golden_gardren_pai/link

/datum/action/innate/golden_gardren_pai/Trigger(mob/clicker, trigger_flags)
	if(..() && link?.usable())
		INVOKE_ASYNC(link, TYPE_PROC_REF(/datum/golden_gardren_pai, choose_control))

/datum/golden_gardren_pai/proc/choose_control()
	var/obj/vehicle/sealed/mecha/golden_gardren/frame = combined
	var/list/choices = list()
	if(combined)
		if(role_available(combined, VEHICLE_CONTROL_DRIVE))
			choices["Пилот"] = VEHICLE_CONTROL_DRIVE
		if(role_available(combined, VEHICLE_CONTROL_EQUIPMENT))
			choices["Стрелок"] = VEHICLE_CONTROL_EQUIPMENT
	else
		if(role_available(golden, VEHICLE_CONTROL_DRIVE))
			choices["Голден"] = golden
		if(role_available(gardren, VEHICLE_CONTROL_DRIVE))
			choices["Гардрен"] = gardren
	if(!length(choices))
		to_chat(pai, span_notice("Экипаж управляет мехом. Доступна голосовая связь."))
		return
	var/choice = tgui_input_list(pai, "Выберите доступный пульт.", "Резервное управление", choices, timeout = 15 SECONDS)
	if(QDELETED(src) || !choice || !usable() || frame != combined)
		return
	if(combined)
		if(!isnum(choices[choice]) || !role_available(combined, choices[choice]))
			return
		preferred_seat = choices[choice]
	else
		if(isnum(choices[choice]) || !role_available(choices[choice], VEHICLE_CONTROL_DRIVE))
			return
		selected = choices[choice]
	refresh()
