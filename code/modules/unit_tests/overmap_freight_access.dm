/// Real crew assignments, not mere presence or ID access, authorize ship contract operation.
/datum/unit_test/overmap_docking/freight_crew/Run()
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	stranger.mind_initialize()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT(!length(entity.freight_crew_minds()), "Start with a warm empty roster.")
	ship.record_away_crew(crew.mind)
	var/list/roster = entity.freight_crew_minds()
	TEST_ASSERT(crew.mind in roster, "Registration invalidates the empty roster.")
	roster.Cut()
	TEST_ASSERT(crew.mind in entity.freight_crew_minds(), "Callers cannot edit the cached roster.")
	crew.mind.release_away_mission_seat()
	TEST_ASSERT(!length(entity.freight_crew_minds()), "Departure removes a member immediately.")
	ship.record_away_crew(crew.mind)
	TEST_ASSERT(overmap_freight_crew_member(crew.mind, ship), "The ship's assigned crew can operate freight.")
	TEST_ASSERT(!overmap_freight_crew_member(stranger.mind, ship), "A stranger on the deck is not crew.")
	TEST_ASSERT_EQUAL(overmap_freight_hull_for_user(crew), ship, "Initial PDA binding resolves the assigned hull.")
	crew.forceMove(get_turf(bay))
	TEST_ASSERT_EQUAL(overmap_freight_hull_for_user(crew), ship, "Crew logistics remains bound when the operator leaves the ship.")
	TEST_ASSERT(!overmap_freight_hull_for_user(stranger), "The PDA resolver rejects non-crew even when they stand on the hull.")
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT(console.hull_contains(get_turf(ship), ship), "The ship's own deck belongs to its hull.")
	TEST_ASSERT(!console.hull_contains(get_turf(bay), ship), "An unrelated area at the same z-level is not part of the hull.")
	console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(console.get_hull(), ship, "A valid pinned hull is retained.")
	console.forceMove(get_turf(bay))
	TEST_ASSERT(!console.get_hull(), "A pinned console outside its hull cannot silently rebind.")
	console.current_user = crew
	console.remove_eye_control(crew)
	TEST_ASSERT(!console.current_user && !console.session_hull_ref && !console.session_camera_ref, "Cleanup releases the session with no client.")

/// The owned notification endpoint is deliberately separate from a running application or remote eye.
/datum/unit_test/overmap_docking/freight_notification_binding/Run()
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	stranger.mind_initialize()
	ship.record_away_crew(crew.mind)
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/obj/item/modular_computer/pda/crew/freight_command/device = allocate(__IMPLIED_TYPE__, get_turf(crew))
	device.forceMove(crew)
	TEST_ASSERT(device.turn_on(null, FALSE), "The issued device needs power.")
	var/datum/computer_file/program/freight_manager/program = device.find_file_by_name("freight_manager")
	TEST_ASSERT_NOTNULL(program, "The issued PDA contains the installed manager.")
	TEST_ASSERT(!device.active_program && !program.viewer_ref, "No application has been opened.")
	TEST_ASSERT_EQUAL(entity.freight_notification_program(crew.mind), program, "An unopened owned PDA can receive alerts.")
	TEST_ASSERT(program.notification_binding_valid(entity, crew.mind), "The endpoint records live ownership and membership.")
	TEST_ASSERT(program.bind_application_session(crew), "Open the independent UI binding.")
	program.release_application_session()
	TEST_ASSERT(!program.viewer_ref && !program.ship_ref, "Closing the UI drops its session state.")
	TEST_ASSERT_EQUAL(entity.freight_notification_program(crew.mind), program, "Closing the UI preserves the notification endpoint.")
	device.forceMove(stranger)
	TEST_ASSERT(!program.notification_binding_valid(entity, crew.mind), "A moved device cannot notify its former holder.")
	TEST_ASSERT_NULL(entity.freight_notification_program(crew.mind), "The fallback never searches another person's inventory.")
	TEST_ASSERT_NULL(entity.freight_notification_program(stranger.mind), "Holding the PDA does not grant crew rights.")
	device.forceMove(crew)
	TEST_ASSERT_EQUAL(entity.freight_notification_program(crew.mind), program, "Reacquiring the owned device permits a fresh binding.")
	crew.mind.release_away_mission_seat()
	TEST_ASSERT(!program.notification_binding_valid(entity, crew.mind), "Leaving the crew invalidates the endpoint.")
	TEST_ASSERT_NULL(entity.freight_notification_program(crew.mind), "A stale device binding cannot bypass revoked access.")

/datum/unit_test/overmap_docking/freight_ship_pass/Run()
	var/obj/item/card/id/card = allocate(/obj/item/card/id, get_turf(ship))
	card.access = list(ACCESS_CARGO, "freight_passenger")
	TEST_ASSERT(!card.set_freight_pass(ship, FALSE), "A stale revoke must be rejected.")
	TEST_ASSERT(!card.set_freight_pass(ship, TRUE), "An unknown hull grants nothing.")
	ship.area_type = /area/shuttle/overmap_ship/hermes
	var/original_id = ship.shuttle_id
	ship.shuttle_id = "trade_hermes_2"
	var/obj/docking_port/mobile/overmap_ship/other = allocate(/obj/docking_port/mobile/overmap_ship/unit_test_docking, get_turf(bay), list(get_area(bay)))
	other.area_type = ship.area_type
	TEST_ASSERT(card.set_freight_pass(ship, TRUE), "An additional Hermes can issue a pass.")
	TEST_ASSERT(!card.set_freight_pass(other, FALSE), "A different hull of the same type cannot revoke the pass.")
	TEST_ASSERT("hermes_engineer" in card.GetAccess(), "A full pass includes the engineering deck.")
	card.access -= "freight_passenger"
	card.access |= list(ACCESS_MEDICAL, "hermes")
	TEST_ASSERT("freight_passenger" in card.GetAccess(), "The full pass still covers the cabin.")
	TEST_ASSERT(card.set_freight_pass(ship, FALSE), "The issuer can remove the pass.")
	TEST_ASSERT(!card.set_freight_pass(ship, FALSE), "Repeated revoke must fail.")
	TEST_ASSERT(!("freight_passenger" in card.GetAccess()) && !("hermes_engineer" in card.GetAccess()), "Only temporary access expires.")
	TEST_ASSERT((ACCESS_MEDICAL in card.access) && (ACCESS_CARGO in card.access) && ("hermes" in card.access), "Independent changes must survive.")
	ship.area_type = /area/shuttle/overmap_ship/mule
	TEST_ASSERT(card.set_freight_pass(ship, TRUE) && (ACCESS_SYNDICATE in card.GetAccess()), "Mule access is ship specific.")
	TEST_ASSERT(!(ACCESS_CENT_SPECOPS in card.GetAccess()), "The Mule cannot issue patrol access.")
	var/obj/item/storage/wallet/wallet = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.forceMove(wallet)
	TEST_ASSERT(ACCESS_SYNDICATE in wallet.GetAccess(), "Wallets must include active passes.")
	wallet.forceMove(get_turf(bay))
	ship.shuttle_id = original_id
	qdel(other, force = TRUE)
	TEST_ASSERT(!(ACCESS_SYNDICATE in wallet.GetAccess()), "Wallets must not cache temporary access.")
	TEST_ASSERT(!(ACCESS_SYNDICATE in card.GetAccess()), "A Mule pass must not grant syndicate access outside the hull.")

/// Guest cabin access is separate from permanent permissions on the ID card.
/datum/unit_test/overmap_docking/freight_guest_pass/Run()
	var/obj/item/card/id/advanced/freight_passenger/passenger_card = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT("freight_passenger" in passenger_card.access, "The permanent passenger card owns its access.")
	TEST_ASSERT(passenger_card.set_freight_guest_pass(TRUE), "A guest pass can be issued to the permanent passenger card.")
	TEST_ASSERT(passenger_card.freight_guest_pass && ("freight_passenger" in passenger_card.GetAccess()), "Guest access is active while issued.")
	TEST_ASSERT(passenger_card.set_freight_guest_pass(FALSE), "The guest pass can be revoked.")
	TEST_ASSERT(!passenger_card.freight_guest_pass && ("freight_passenger" in passenger_card.access) && ("freight_passenger" in passenger_card.GetAccess()), "Revoking a guest pass preserves permanent card access.")
	var/obj/item/card/id/card = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.access = list(ACCESS_CARGO)
	TEST_ASSERT(!card.set_freight_guest_pass(2), "Invalid guest pass states are rejected.")
	TEST_ASSERT(card.set_freight_guest_pass(TRUE), "A generic card can receive a guest pass.")
	TEST_ASSERT(("freight_passenger" in card.GetAccess()) && (ACCESS_CARGO in card.GetAccess()), "Guest access is included dynamically.")
	TEST_ASSERT(!("freight_passenger" in card.access) && (ACCESS_CARGO in card.access), "Guest access does not mutate permanent card permissions.")
	var/obj/item/storage/wallet/wallet = allocate(__IMPLIED_TYPE__, get_turf(ship))
	card.forceMove(wallet)
	TEST_ASSERT("freight_passenger" in wallet.GetAccess(), "Wallets include a card's active guest pass.")
	TEST_ASSERT(card.set_freight_guest_pass(FALSE), "The guest pass can be revoked from a wallet.")
	TEST_ASSERT(!("freight_passenger" in wallet.GetAccess()) && (ACCESS_CARGO in wallet.GetAccess()), "Wallet access follows guest revocation without touching permanent permissions.")

/// Boarding view access does not grant the delivery permission required to redirect cargo.
/datum/unit_test/overmap_docking/freight_boarding_permission
	parent_type = /datum/unit_test/overmap_docking/ship_pair

/datum/unit_test/overmap_docking/freight_boarding_permission/Run()
	var/obj/docking_port/mobile/overmap_ship/attacker_hull = ship
	var/datum/overmap/ship/attacker = ship.overmap_ship
	var/obj/docking_port/mobile/overmap_ship/victim = host_ship
	var/turf/console_tile = get_turf(victim)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(/obj/machinery/computer/camera_advanced/freight_contract, console_tile)
	console.set_is_operational(TRUE)
	var/mob/living/carbon/human/consistent/captain = allocate(/mob/living/carbon/human/consistent, get_turf(attacker_hull))
	captain.mind_initialize()
	captain.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/hermes/captain))
	attacker_hull.record_away_crew(captain.mind)
	var/mob/living/carbon/human/consistent/observer = allocate(/mob/living/carbon/human/consistent, get_step(console_tile, NORTH))
	observer.mind_initialize()
	observer.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/hermes/loader))
	attacker_hull.record_away_crew(observer.mind)
	TEST_ASSERT(attacker.set_freight_access(captain.mind, REF(observer.mind), list("VIEW")), "The captain can assign the observer profile.")
	var/datum/overmap/ship_docking/boarding/link = allocate(/datum/overmap/ship_docking/boarding, navigation, host_navigation)
	link.flush = TRUE
	link.collar = new /datum/overmap/dock_gangway/ship_to_ship()
	TEST_ASSERT_EQUAL(console.boarding_receiver(victim, link), attacker_hull, "The paired attacker hull resolves as the redirect destination.")
	TEST_ASSERT(attacker.freight_has_permission(observer.mind, "VIEW"), "The observer keeps the inspection permission.")
	TEST_ASSERT(!attacker.freight_has_permission(observer.mind, "DELIVER"), "VIEW alone does not grant the redirect permission.")
	TEST_ASSERT(attacker.set_freight_access(captain.mind, REF(observer.mind), list("VIEW", "DELIVER")), "The captain can add delivery access.")
	TEST_ASSERT(attacker.freight_has_permission(observer.mind, "DELIVER"), "An operator with DELIVER can redirect captured cargo.")

/// Switching PDA tabs may reduce data work but never grants permissions.
/datum/unit_test/freight_manager_page_subscription/Run()
	TEST_ASSERT(overmap_freight_manager_page_allowed("overview", FALSE), "Every authorized viewer can open the overview.")
	TEST_ASSERT(overmap_freight_manager_page_allowed("camera", FALSE), "Viewers may inspect the camera.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("finance", FALSE), "Viewing logistics does not grant financial access.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("access", FALSE), "Financial viewing does not grant access management.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("finance", TRUE), "Even commanders use the dedicated bank for financial data.")
	TEST_ASSERT(overmap_freight_manager_page_allowed("access", TRUE), "A captain may subscribe to the access roster.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed("invalid", TRUE), "Unknown pages fail closed.")
	TEST_ASSERT(!overmap_freight_manager_page_allowed(null, TRUE), "Missing pages fail closed.")
	TEST_ASSERT(overmap_freight_console_page_allowed("offers", TRUE), "A carrier may subscribe to the offers tab.")
	TEST_ASSERT(overmap_freight_console_page_allowed("manifest", TRUE), "A carrier may subscribe to its manifest.")
	TEST_ASSERT(overmap_freight_console_page_allowed("manifest", FALSE), "A non-carrier uses the manifest.")
	TEST_ASSERT(!overmap_freight_console_page_allowed("offers", FALSE), "A non-carrier cannot subscribe to cargo offers.")
	TEST_ASSERT(!overmap_freight_console_page_allowed("finance", TRUE) && !overmap_freight_console_page_allowed(null, TRUE), "Unknown and absent native tabs are rejected.")

/// PDA camera discovery must resolve one camera per physical deck without ambiguity.
/datum/unit_test/overmap_carrier_multideck/freight_camera_decks/Run()
	host_ship.ship_bank = TRUE
	var/datum/overmap/ship/entity = host_ship.overmap_ship
	var/turf/lower = get_turf(host_ship)
	var/turf/upper = get_turf(upper_helm)
	TEST_ASSERT_NOTEQUAL(lower.z, upper.z, "The fixture needs distinct lower and upper decks.")

	var/cargo_link = "unit_test_multideck_[REF(src)]"
	var/obj/machinery/camera/freight_contract/lower_camera = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/camera/freight_contract/upper_camera = allocate(__IMPLIED_TYPE__, upper)
	lower_camera.cargo_link = cargo_link
	upper_camera.cargo_link = cargo_link

	var/list/available_decks = entity.get_freight_camera_decks(cargo_link)
	TEST_ASSERT(lower.z in available_decks, "The lower-deck freight camera must be discoverable.")
	TEST_ASSERT(upper.z in available_decks, "The upper-deck freight camera must be discoverable.")
	available_decks.Cut()
	TEST_ASSERT(length(entity.get_freight_camera_decks(cargo_link)) == 2, "Editing a returned list cannot change the camera projection.")
	var/empty_link = "unit_test_empty_[REF(src)]"
	var/obj/machinery/camera/freight_contract/new_camera = allocate(__IMPLIED_TYPE__, lower)
	new_camera.cargo_link = "inactive_[empty_link]"
	TEST_ASSERT(!length(entity.get_freight_camera_decks(empty_link)), "Cache the absence of a linked camera.")
	new_camera.cargo_link = empty_link
	TEST_ASSERT(!length(entity.get_freight_camera_decks(empty_link)), "Passive discovery retains the bounded negative snapshot.")
	TEST_ASSERT(lower.z in entity.get_freight_camera_decks(empty_link, TRUE), "Explicit refresh finds a newly linked camera immediately.")
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(empty_link, lower.z, TRUE), new_camera, "A real operation resolves a live unique camera.")
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(cargo_link, lower.z), lower_camera, "The lower deck resolves its own camera.")
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(cargo_link, upper.z), upper_camera, "The upper deck resolves its own camera.")

	var/obj/machinery/computer/camera_advanced/freight_contract/lower_console = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/computer/camera_advanced/freight_contract/upper_console = allocate(__IMPLIED_TYPE__, upper)
	lower_console.cargo_link = cargo_link
	upper_console.cargo_link = cargo_link
	TEST_ASSERT_EQUAL(lower_console.get_cargo_camera(host_ship), lower_camera, "A local console prefers the camera on its own deck.")
	TEST_ASSERT_EQUAL(upper_console.get_cargo_camera(host_ship), upper_camera, "An upper-deck console does not bind to the lower-deck camera.")

	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, lower)
	crew.mind_initialize()
	host_ship.record_away_crew(crew.mind)
	crew.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander))
	var/datum/freight_operation_session/lower_session = allocate(/datum/freight_operation_session, crew, entity, lower_camera, TRUE)
	TEST_ASSERT(lower_session.is_authorized(crew, lower, TRUE), "A live PDA session validates its assigned crew member and camera tile.")
	TEST_ASSERT(!entity.accept_freight_offer(lower_session, "unit_test_missing_offer", null), "The acceptance entry point rejects a session without an authenticated client.")
	TEST_ASSERT(!entity.deliver_freight_contract(lower_session, "unit_test_missing_contract", lower), "The delivery entry point rejects a session without an authenticated client.")
	TEST_ASSERT(!lower_session.is_authorized(crew, upper, TRUE), "A session cannot submit a tile from another deck or camera.")
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, lower)
	stranger.mind_initialize()
	var/datum/freight_operation_session/stranger_session = allocate(/datum/freight_operation_session, stranger, entity, lower_camera, TRUE)
	TEST_ASSERT(!stranger_session.is_authorized(stranger, lower, TRUE), "A person on the hull without a crew assignment cannot use the service.")
	lower_session.invalidate()
	TEST_ASSERT(!lower_session.is_authorized(crew, lower, TRUE), "Closing the owning interface invalidates its capability.")
	var/mob/living/carbon/human/consistent/logistician = allocate(__IMPLIED_TYPE__, lower)
	logistician.mind_initialize()
	logistician.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_engineer))
	host_ship.record_away_crew(logistician.mind)
	TEST_ASSERT(entity.freight_is_captain(crew.mind), "The mission's declared commander receives ship captain authority.")
	TEST_ASSERT_EQUAL(overmap_freight_purchase_ship(crew), entity, "The captain resolves their own ship for node purchases.")
	TEST_ASSERT_EQUAL(overmap_freight_purchase_ship(logistician), entity, "Ordinary crew can spend the ship account by default.")
	TEST_ASSERT_NULL(overmap_freight_purchase_ship(stranger), "A person without a ship cannot spend a ship account.")
	host_ship.freight_carrier = TRUE
	TEST_ASSERT(entity.freight_has_permission(crew.mind, "MANAGE_ACCESS"), "The captain always retains access administration.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "PURCHASE"), "Ordinary crew receive purchase rights by default.")
	TEST_ASSERT(entity.freight_has_permission(logistician.mind, "ACCEPT") && entity.freight_has_permission(logistician.mind, "DELIVER"), "Ordinary crew can accept and deliver contracts by default.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list("VIEW", "ACCEPT", "DELIVER")), "The captain can grant the logistics profile.")
	TEST_ASSERT(entity.freight_notification_allowed(logistician.mind, "VIEW", "dispatch"), "Operational crew receive dispatch alerts.")
	TEST_ASSERT(!entity.freight_notification_allowed(logistician.mind, "VIEW", "captain"), "Operational crew cannot receive captain-only alerts.")
	var/datum/freight_operation_session/logistics_session = allocate(/datum/freight_operation_session, logistician, entity, lower_camera, TRUE)
	TEST_ASSERT(logistics_session.is_authorized(logistician, lower, TRUE, "ACCEPT"), "An assigned logistician can accept cargo.")
	TEST_ASSERT(logistics_session.is_authorized(logistician, lower, TRUE, "DELIVER"), "An assigned logistician can deliver cargo.")
	TEST_ASSERT(!entity.set_freight_access(crew.mind, REF(logistician.mind), list("ACCEPT")), "Operational rights cannot be granted without the required VIEW permission.")
	TEST_ASSERT(!entity.freight_has_permission(logistician.mind, "FINANCE_VIEW") && !entity.freight_has_permission(logistician.mind, "MANAGE_ACCESS"), "A logistics profile cannot inspect finances or administer access.")
	TEST_ASSERT(isnull(entity.freight_finance_data(logistician.mind)), "A logistics profile cannot read the ship finance ledger.")
	TEST_ASSERT(isnull(entity.freight_access_data(logistician.mind)), "A logistics profile cannot read the crew access roster.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list("VIEW", "FINANCE_VIEW")), "The captain can replace the assigned profile.")
	TEST_ASSERT(!entity.freight_notification_allowed(logistician.mind, "VIEW", "dispatch"), "A queued dispatch fails closed after operational rights are revoked.")
	TEST_ASSERT(!entity.freight_notification_allowed(logistician.mind, "ACCEPT", null), "A queued direct alert still requires its original permission.")
	TEST_ASSERT(entity.freight_notification_allowed(logistician.mind, "VIEW", null), "Direct VIEW notices remain authorized.")
	TEST_ASSERT(!logistics_session.is_authorized(logistician, lower, TRUE, "ACCEPT"), "Revoking ACCEPT invalidates pending acceptance without revoking VIEW.")
	TEST_ASSERT(!logistics_session.is_authorized(logistician, lower, TRUE, "DELIVER"), "Revoking DELIVER invalidates pending delivery without revoking VIEW.")
	TEST_ASSERT_NOTNULL(entity.freight_finance_data(logistician.mind), "A financial profile can read the ship finance ledger.")
	TEST_ASSERT(isnull(entity.freight_access_data(logistician.mind)), "A financial profile cannot read the crew access roster.")
	TEST_ASSERT(entity.set_freight_access(crew.mind, REF(logistician.mind), list()), "The captain can revoke all access.")
	TEST_ASSERT(!entity.freight_has_permission(logistician.mind, "VIEW"), "Revoked crew lose access immediately.")
	TEST_ASSERT(isnull(entity.freight_finance_data(logistician.mind)), "Revoking access also blocks the finance read model.")
	TEST_ASSERT(!entity.set_freight_access(logistician.mind, REF(stranger.mind), list("VIEW")), "A non-captain cannot grant permissions.")
	TEST_ASSERT_EQUAL(length(entity.freight_access_history), 3, "Grant, profile change and revoke are audited.")

	var/duplicate_link = "unit_test_ambiguous_[REF(src)]"
	var/turf/duplicate_tile = get_step(lower, NORTH)
	TEST_ASSERT_NOTNULL(duplicate_tile, "The fixture needs another tile on the lower deck.")
	var/obj/machinery/camera/freight_contract/duplicate_first = allocate(__IMPLIED_TYPE__, lower)
	var/obj/machinery/camera/freight_contract/duplicate_second = allocate(__IMPLIED_TYPE__, duplicate_tile)
	duplicate_first.cargo_link = duplicate_link
	duplicate_second.cargo_link = "inactive_[duplicate_link]"
	TEST_ASSERT_EQUAL(entity.get_freight_camera_for_deck(duplicate_link, lower.z), duplicate_first, "Prime the unique camera cache.")
	duplicate_second.cargo_link = duplicate_link
	TEST_ASSERT(!entity.get_freight_camera_for_deck(duplicate_link, lower.z, TRUE), "Two cameras on the same deck must be rejected as ambiguous.")
	var/list/ambiguous_decks = entity.get_freight_camera_decks(duplicate_link)
	TEST_ASSERT(!(lower.z in ambiguous_decks), "An ambiguous deck must not be offered by the PDA selector.")

/// Only the camera's sight response is controlled. All hull and tile checks are real.
/obj/machinery/camera/freight_contract/unit_test_visibility
	var/alist/test_sight = alist()

/obj/machinery/camera/freight_contract/unit_test_visibility/can_see()
	return test_sight.Copy()

/datum/unit_test/overmap_docking/freight_visibility/Run()
	var/turf/origin = get_turf(ship)
	var/turf/target = get_step(origin, NORTH)
	var/obj/machinery/camera/freight_contract/unit_test_visibility/camera = allocate(__IMPLIED_TYPE__, origin)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, origin)
	camera.test_sight += target
	TEST_ASSERT(console.camera_covers(target, ship, camera), "Initially the target appears in the cached view.")
	camera.test_sight = alist()
	TEST_ASSERT(console.camera_covers(target, ship, camera), "The display may retain the one-second snapshot.")
	TEST_ASSERT(!console.camera_covers(target, ship, camera, TRUE), "Critical operations must reject the target using current sight.")
