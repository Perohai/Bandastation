/// Extend the native preset installation, without replacing role-specific starting_programs.
/// The explicit freight_command preset already includes the app.
/obj/item/modular_computer/pda/crew/install_default_programs()
	. = ..()
	if(/datum/computer_file/program/freight_manager in starting_programs)
		return
	var/datum/computer_file/program/freight_manager/program = new
	if(!store_file(program))
		qdel(program)
