/// Regression coverage for freight payload identity, seals and multi-tile occupancy.
/datum/unit_test/overmap_freight/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/east = get_step(origin, EAST)
	var/turf/far_east = get_step(east, EAST)
	TEST_ASSERT_NOTNULL(far_east, "Freight test requires three contiguous cells.")
	var/obj/structure/closet/crate/freight_contract/crate = allocate(/obj/structure/closet/crate/freight_contract, origin)
	TEST_ASSERT(isnull(crate.material_drop) && !crate.material_drop_amount, "A contract crate must not yield free materials when deconstructed.")
	TEST_ASSERT(freight_payload_at(crate, origin), "The exact crate is selectable at its location.")
	TEST_ASSERT(!freight_payload_at(crate, east), "An adjacent tile cannot deliver this crate.")
	TEST_ASSERT(!overmap_freight_clear_tile(origin), "An occupied tile must reject new freight.")
	var/datum/export_report/crate_export_report = export_single_item(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += crate_export_report
	TEST_ASSERT(!QDELETED(crate), "A freight contract crate must survive direct export with delete_unsold enabled.")
	crate.after_open(null, TRUE)
	TEST_ASSERT(crate.seal_broken, "Opening a crate permanently breaks its seal.")
	qdel(crate)
	var/obj/structure/shipping_container/freight_contract/container = allocate(/obj/structure/shipping_container/freight_contract, origin)
	TEST_ASSERT_EQUAL(container.bound_width, 96, "Container must occupy three tiles horizontally.")
	TEST_ASSERT_EQUAL(container.bound_height, 32, "Container must occupy one tile vertically.")
	TEST_ASSERT(freight_payload_at(container, origin), "The container anchor must be selectable.")
	TEST_ASSERT(freight_payload_at(container, east), "The middle cell must select the same container.")
	TEST_ASSERT(freight_payload_at(container, far_east), "The final cell must select the same container.")
	TEST_ASSERT(!overmap_freight_clear_tile(far_east), "A container must reserve all three cells.")
	var/datum/export_report/container_export_report = export_single_item(container, dry_run = FALSE, delete_unsold = TRUE)
	allocated += container_export_report
	TEST_ASSERT(!QDELETED(container), "A freight shipping container must survive direct export with delete_unsold enabled.")
	qdel(container)

/datum/unit_test/overmap_docking/freight_lifecycle/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT_EQUAL(contract.deadline - world.time, 20 MINUTES, "Ordinary contracts have twenty minutes.")
	TEST_ASSERT(contract.check_validity(), "The initial contract must be on its own hull.")
	crate.after_open(null, TRUE)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Opening must fail without a console.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "One broken seal costs fifteen standing.")
	TEST_ASSERT(!contract.fail("Duplicate failure"), "A failure cannot be applied twice.")
	TEST_ASSERT(!contract.complete(), "A failed contract cannot pay out.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Repeated callbacks cannot reduce standing twice.")
	TEST_ASSERT(!contract.deadline_timer && !contract.audit_timer && contract.history_timer, "Only history cleanup survives a terminal state.")
	qdel(crate)

	var/obj/structure/closet/crate/freight_contract/lost = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/lost_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, lost)
	lost.forceMove(get_turf(bay))
	TEST_ASSERT_EQUAL(lost_contract.status, "failed", "Direct removal must fail immediately even without a console.")
	qdel(lost)
	var/obj/structure/closet/crate/freight_contract/destroyed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/destroyed_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, destroyed)
	qdel(destroyed)
	TEST_ASSERT_EQUAL(destroyed_contract.status, "failed", "QDELETING must fail the contract.")
	var/obj/structure/closet/crate/freight_contract/late = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/late_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, late)
	deltimer(late_contract.deadline_timer)
	late_contract.deadline = world.time
	late_contract.expire()
	TEST_ASSERT_EQUAL(late_contract.status, "failed", "An expired contract fails without UI polling.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 35, "Standing belongs to the issuing corporation.")
	qdel(late)

/// Existing native relocation must preserve an intact crate.
/datum/unit_test/overmap_docking/freight_native_relocation/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crate.anchored = TRUE
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Fixture propulsion is required.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "Native docking must complete.")
	TEST_ASSERT(overmap_freight_physical_dock(navigation), "Native and chart berth ownership must agree.")
	TEST_ASSERT(contract.check_validity(), "Native relocation must not fail the cargo.")
	var/datum/overmap/sector/space/sector = navigation.sector
	TEST_ASSERT(istype(sector), "The fixture must use a space sector.")
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	ship.record_away_crew(crew.mind)
	var/obj/machinery/computer/camera_advanced/freight_contract/outpost_console = allocate(__IMPLIED_TYPE__, space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(outpost_console.get_hull(crew), ship, "An outpost console selects the physically docked assigned hull.")
	outpost_console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(outpost_console.get_hull(), ship, "An active outpost session retains its physical hull.")
	TEST_ASSERT(navigation.depart(instant = TRUE), "Native departure must complete.")
	TEST_ASSERT(!outpost_console.get_hull(), "Departure invalidates the pinned outpost session instead of selecting another hull.")
	TEST_ASSERT(!overmap_freight_physical_dock(navigation), "Departed hulls cannot trade at their former berth.")
	TEST_ASSERT(contract.check_validity(), "The crate remains aboard after departure.")
	TEST_ASSERT(contract.complete(FALSE), "The lifecycle transition changes state once without a simulated payout.")
	TEST_ASSERT(!contract.complete(), "A completed contract cannot complete twice.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 60, "Completion rewards ten standing exactly once.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation
	var/obj/structure/closet/crate/freight_contract/removed_crate
	var/datum/overmap_freight_contract/removed_contract

/datum/unit_test/overmap_docking/freight_cancelled_relocation/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/retained = allocate(__IMPLIED_TYPE__, origin)
	retained.anchored = TRUE
	var/datum/overmap_freight_contract/retained_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, retained)
	removed_crate = allocate(__IMPLIED_TYPE__, get_step(origin, NORTH))
	removed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, removed_crate)
	ship.preflight_action = CALLBACK(src, PROC_REF(remove_during_preflight))
	TEST_ASSERT(!navigation.dock(instant = TRUE), "The real native approach must cancel.")
	TEST_ASSERT(!navigation.relocating && !navigation.berth_operation, "The cancelled worker must release its navigation state.")
	TEST_ASSERT_EQUAL(retained_contract.status, "active", "A crate still aboard cannot fail merely because a move cancelled.")
	TEST_ASSERT_EQUAL(removed_contract.status, "failed", "The relocation boundary immediately checks the removed crate.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 35, "Only the removed cargo incurs a penalty.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation/proc/remove_during_preflight()
	TEST_ASSERT(navigation.relocating && navigation.berth_operation, "The native preflight must own the relocation lock.")
	removed_crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(removed_contract.status, "active", "Intermediate relocation membership is not authoritative.")
	navigation.berth_operation.finish()

/// Manual transport must not be eligible for the old camera settlement path.
/datum/unit_test/overmap_docking/freight_manual_transport/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manually carried shipment is valid aboard the assigned hull.")
	var/mob/living/carbon/human/consistent/operator = allocate(__IMPLIED_TYPE__, origin)
	contract.settling = TRUE
	TEST_ASSERT(!entity.commit_freight_delivery(operator, contract, navigation, origin), "The camera path must never settle a manual shipment.")
	contract.settling = FALSE
	TEST_ASSERT(!contract.reward_paid, "An invalid camera delivery cannot pay.")
	crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(contract.status, "failed", "A manual shipment off the ship in free flight is lost.")

/// Regression: a manual shipment spawned at the source terminal must stay valid before boarding.
/// Destination-only off-hull validity failed such contracts immediately at acceptance.
/datum/unit_test/overmap_docking/freight_manual_source_pickup/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The fixture ship must dock at the source node.")
	var/datum/overmap/sector/space/sector = navigation.sector
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/turf/pickup = get_step(counter, NORTH)
	pickup = pickup.ChangeTurf(/turf/open/floor/plating, pickup.baseturfs, CHANGETURF_NO_AREA_CHANGE)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, pickup)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, sector, "Donk Co.", "Ol Corp", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manual shipment awaiting pickup at the source node remains valid ([contract.status]: [contract.failure_reason]).")
	TEST_ASSERT_EQUAL(contract.status, "active", "Source-node pickup must not fail the contract.")

/// Export and integrity hooks are tested against the actual cargo API.
/datum/unit_test/overmap_docking/freight_export_damage/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	var/datum/export_report/estimate = export_item_and_contents(crate, dry_run = TRUE, delete_unsold = FALSE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT_EQUAL(length(estimate.total_value), 0, "Contract crates cannot be recycled for credits.")
	var/datum/export_report/actual = export_item_and_contents(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += actual
	TEST_ASSERT_EQUAL(length(actual.total_value), 0, "Ordinary export cannot pay for contract cargo.")
	TEST_ASSERT(!QDELETED(crate), "Protected freight survives the native unsold deletion policy.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Export does not fail a protected contract.")
	qdel(crate)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Actual cargo deletion triggers a contract failure.")
	var/obj/structure/shipping_container/freight_contract/heavy = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/heavy_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "heavy", 1200, heavy)
	heavy.update_integrity(heavy.max_integrity * 0.75)
	TEST_ASSERT_EQUAL(heavy_contract.status, "active", "Minor damage does not destroy a heavy contract.")
	heavy.update_integrity(heavy.max_integrity * 0.5)
	TEST_ASSERT_EQUAL(heavy_contract.status, "failed", "Critical damage fails through the integrity signal.")

/datum/unit_test/overmap_docking/freight_packaging_history/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/failed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/failed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, failed)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "An active contract crate cannot be quoted.")
	failed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(failed_contract.status, "failed", "Opening a contract crate fails the original contract.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "Failed packaging stays protected.")
	qdel(failed_contract)
	TEST_ASSERT(!failed.freight_contract_ref, "Removing history must clear the old weak reference.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "The restriction does not depend on history.")
	var/obj/structure/closet/crate/freight_contract/completed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/completed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, completed)
	TEST_ASSERT(completed_contract.complete(FALSE), "A terminal completed record must be reachable without simulating a delivery payout.")
	completed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(completed, origin), 0, "A surviving completed package is not ordinary tare.")
	qdel(completed_contract)
	var/datum/export_report/quote = export_item_and_contents(completed, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += quote
	TEST_ASSERT(!length(quote.total_value), "Removing completed history must not unlock ordinary or pirate export.")

/datum/unit_test/overmap_docking/freight_recursive_export/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/outer = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner = allocate(__IMPLIED_TYPE__, origin)
	inner.forceMove(outer)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(inner)
	TEST_ASSERT(contract.check_validity(), "A nested passenger is still physically aboard.")
	var/datum/export_report/filtered = export_item_and_contents(outer, ignore_typecache = typecacheof(inner.type, only_root_path = TRUE))
	allocated += filtered
	TEST_ASSERT(!length(filtered.total_value) && !QDELETED(outer) && inner.loc == outer, "Ignoring a nested container for pricing must not hide its passenger.")
	var/datum/export_report/estimate = export_item_and_contents(outer, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT(!length(estimate.total_value), "Recursive quotes must reject a protected passenger and their containing object.")
	var/datum/export_report/actual = export_item_and_contents(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += actual
	TEST_ASSERT(!length(actual.total_value) && !QDELETED(outer) && !QDELETED(inner) && !QDELETED(passenger), "Recursive sale must neither pay nor delete a passenger through an ancestor.")
	contract.fail("Test terminal state")
	qdel(contract)
	var/datum/export_report/single = export_single_item(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += single
	TEST_ASSERT(!length(single.total_value) && passenger.loc == inner && inner.loc == outer && !QDELETED(outer), "Single-object export must also protect nested passengers after history removal.")
	var/obj/structure/closet/crate/freight_contract/freight_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/cargo_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, freight_cargo)
	cargo_contract.shipment_name = "Nested shipment"
	TEST_ASSERT(cargo_contract.create_freight_manifest(), "A freight crate issues its manifest.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = cargo_contract.attached_freight_manifest()
	TEST_ASSERT_NOTNULL(document, "The issued freight manifest is attached to the crate.")
	var/obj/structure/closet/crate/outer_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner_cargo = allocate(__IMPLIED_TYPE__, origin)
	inner_cargo.forceMove(outer_cargo)
	freight_cargo.forceMove(inner_cargo)
	TEST_ASSERT_EQUAL(cargo_contract.status, "failed", "Nesting material freight fails the active contract.")
	qdel(cargo_contract)
	var/datum/export_report/cargo_actual = export_item_and_contents(outer_cargo, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += cargo_actual
	TEST_ASSERT(!length(cargo_actual.total_value) && !QDELETED(outer_cargo) && !QDELETED(inner_cargo) && !QDELETED(freight_cargo) && !QDELETED(document), "Recursive sale must neither pay nor delete nested freight cargo and its manifest.")

/datum/unit_test/overmap_docking/freight_manifest_export/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.shipment_name = "Test shipment"
	TEST_ASSERT(contract.create_freight_manifest(), "Issue the waybill.")
	var/obj/item/paper/document = contract.attached_freight_manifest()
	var/datum/export_report/report = export_item_and_contents(crate, delete_unsold = TRUE)
	allocated += report
	TEST_ASSERT(!QDELETED(crate) && !QDELETED(document) && document.loc == crate, "Export preserves the crate and its waybill.")

/// A sender can replace the loot before takeoff, but neither the destination nor passengers can.
/datum/unit_test/overmap_docking/freight_sender_trap/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	entity.freight_reputation["Nanotrasen"] = 0
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "A distrusted carrier can still accept a recovery run.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The shipment must commit before sabotage is rolled.")
	entity.release_freight_offer(offer["id"], TRUE, token)
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT(crate.sender_trap in list("leak", "smoke"), "A sender at zero standing always replaces the merchandise.")
	TEST_ASSERT(!contract.incident_deadline && contract.incident_roll_pending, "No alarm runs at the berth.")
	entity.freight_reputation["Nanotrasen"] = 50
	TEST_ASSERT(contract.roll_cargo_incident(), "Improving standing cannot reroll an issued shipment.")
	TEST_ASSERT_EQUAL(contract.incident, crate.sender_trap, "The hidden fault replaces the normal event.")
	crate.bust_open()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Breach still fails the contract.")
	TEST_ASSERT(locate(/obj/effect/decal/cleanable/confetti) in origin, "The false bottom must open on a breach.")
	crate.bust_open()
	var/list/sender = overmap_freight_sender("Nanotrasen")
	for(var/item_type in sender["merchandise"])
		TEST_ASSERT(!(locate(item_type) in origin), "A rigged crate must not dispense merchandise.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Only the first breach costs standing.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 50, "The destination is unaffected.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50, "Passenger reviews are independent.")
	qdel(crate)
