/// Ship/cargo roles that use the shared freight board receive the app on their role PDA.
/obj/item/modular_computer/pda/crew/proc/needs_freight_manager()
	return FALSE

/obj/item/modular_computer/pda/crew/heads/quartermaster/needs_freight_manager()
	return TRUE

/obj/item/modular_computer/pda/crew/cargo/needs_freight_manager()
	return TRUE

/obj/item/modular_computer/pda/crew/shaftminer/needs_freight_manager()
	return TRUE

/obj/item/modular_computer/pda/crew/install_default_programs()
	. = ..()
	if(!needs_freight_manager() || (/datum/computer_file/program/freight_manager in starting_programs))
		return
	var/datum/computer_file/program/freight_manager/program = new
	if(!store_file(program))
		qdel(program)

/// Command PDAs are the only devices that need a second ID slot for access management.
/obj/item/modular_computer/pda/crew/heads/quartermaster/Initialize(mapload)
	. = ..()
	ADD_TRAIT(src, TRAIT_MODPC_TWO_ID_SLOTS, INNATE_TRAIT)

/// Patrol crew use a dedicated preset instead of altering every generic crew PDA.
/obj/item/modular_computer/pda/crew/patrol
	starting_programs = list(/datum/computer_file/program/freight_manager)
