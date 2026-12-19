/** A prepared resin nest uses native buckling, rescue and embryo sustenance. */
/obj/structure/bed/nest/banda
	desc = "Смоляное гнездо, готовое к использованию. Здесь взрослый ксеноморф может оплести жертву коконом."
	/// Owned shell, released as soon as the prey is freed.
	var/obj/structure/xeno_cocoon/cocoon
	/// A second adult cannot replace the captive during preparation.
	var/preparing = FALSE

/obj/structure/bed/nest/banda/Destroy()
	QDEL_NULL(cocoon)
	return ..()

/** Validate both before and after preparing the shell, including the physical body. */
/obj/structure/bed/nest/banda/proc/can_cocoon(mob/living/carbon/prey, mob/living/carbon/alien/adult/banda/user)
	return !QDELETED(src) && !QDELETED(prey) && !QDELETED(user) && istype(user) && !user.incapacitated && !user.resting && isturf(user.loc) && user.Adjacent(src) && prey.loc == loc && !prey.buckled && !has_buckled_mobs() && ishuman(prey)

/obj/structure/bed/nest/banda/user_buckle_mob(mob/living/being_buckled, mob/user, check_loc = TRUE)
	if(preparing || !can_cocoon(being_buckled, user))
		return FALSE
	preparing = TRUE
	var/datum/xeno_hive/hive = get_xeno_hive()
	var/duration = hive.cocoon_time * (hive.purchased["capture"] ? 0.5 : 1)
	var/ready = do_after(user, duration, target = being_buckled, extra_checks = CALLBACK(src, PROC_REF(can_cocoon), being_buckled, user))
	preparing = FALSE
	if(!ready || !can_cocoon(being_buckled, user))
		return FALSE
	var/datum/component/xeno_biomass_body/body = get_xeno_biomass_body(being_buckled)
	if(!body || !buckle_mob(being_buckled))
		return FALSE
	cocoon = new(loc, src, being_buckled)
	return TRUE

/obj/structure/bed/nest/banda/post_unbuckle_mob(mob/living/being_unbuckled)
	. = ..()
	QDEL_NULL(cocoon)

/** The shell never owns the body: destroying it rescues the captive. */
/obj/structure/xeno_cocoon
	name = "resin cocoon"
	desc = "Смоляная оболочка удерживает пленника на гнезде и постепенно выкачивает кровь. Разрушьте кокон или разорвите его руками, чтобы освободить жертву."
	icon = 'icons/mob/nonhuman-player/alien.dmi'
	icon_state = "nestoverlay"
	anchored = TRUE
	density = FALSE
	max_integrity = 100
	layer = ABOVE_MOB_LAYER
	/// Nest owns this shell; both references are released on teardown.
	var/obj/structure/bed/nest/banda/nest
	/// Captive stays on its turf, allowing normal facehuggers, surgery and rescue.
	var/mob/living/carbon/prey

/obj/structure/xeno_cocoon/Initialize(mapload, obj/structure/bed/nest/banda/nest, mob/living/carbon/prey)
	. = ..()
	src.nest = nest
	src.prey = prey
	if(!nest || !prey)
		return INITIALIZE_HINT_QDEL
	RegisterSignal(prey, COMSIG_QDELETING, PROC_REF(prey_deleted))
	START_PROCESSING(SSobj, src)

/obj/structure/xeno_cocoon/Destroy()
	STOP_PROCESSING(SSobj, src)
	if(!QDELETED(prey))
		UnregisterSignal(prey, COMSIG_QDELETING)
	if(!QDELETED(nest))
		nest.cocoon = null
		if(prey?.buckled == nest)
			nest.unbuckle_mob(prey)
	prey = null
	nest = null
	return ..()

/obj/structure/xeno_cocoon/proc/prey_deleted(datum/source)
	SIGNAL_HANDLER
	prey = null
	qdel(src)

/obj/structure/xeno_cocoon/attack_hand(mob/living/user, list/modifiers)
	. = ..()
	if(. || QDELETED(nest) || QDELETED(prey) || !user.Adjacent(src) || user.incapacitated)
		return
	return nest.user_unbuckle_mob(prey, user)

/** Drain blood and leave the intact body available for rescue and revival. */
/obj/structure/xeno_cocoon/process(seconds_per_tick)
	if(QDELETED(nest) || QDELETED(prey) || prey.buckled != nest || prey.loc != loc || nest.loc != loc)
		qdel(src)
		return
	if(prey.get_organ_by_type(/obj/item/organ/body_egg/alien_embryo))
		return
	if(prey.get_blood_volume() <= 0)
		return
	var/datum/xeno_hive/hive = get_xeno_hive()
	var/drain_rate = hive.blood_drain_rate
	if(hive.purchased["processing"])
		drain_rate *= hive.blood_drain_processing_multiplier
	var/drained = -prey.adjust_blood_volume(-drain_rate * seconds_per_tick)
	if(drained <= 0)
		return
	var/datum/component/xeno_biomass_body/body = prey.GetComponent(/datum/component/xeno_biomass_body)
	body?.pay_blood_drain(drained)
