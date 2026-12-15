# Upstream integration boundaries

Changes relative to PrimEra codex/space-overmap:

- **role_tablet_presets.dm**: restored to baseline. Freight Manager is installed by the modular preset hook (pda_presets.dm) only on cargo role PDAs, while ship, patrol and command presets declare it explicitly. Native default and role-specific programs remain intact; the explicit freight_command preset is not installed twice. Failed storage deletes the newly created program.
- **click.dm**: retain the narrow Freight Manager type check added by P2-032. The click control is otherwise discarded before ClickOn; native interceptors do not incur conversion.
- **exports.dm**: retain the root-level transaction guard from P2-033. COMSIG_ITEM_PRE_EXPORT is dispatched per sellable atom, not for the entire root before dry-run or deletion; moving protection solely there would permit partial export or deletion.
- **map_view.dm**: retain general null/HUD lifetime checks, HUD migration and reuse of an existing popup plane group. They are generic view ownership behavior, not a freight-only policy; reverting them without a HUD lifecycle test is unsafe.
- **computer.dm**: retain generic active/idle program null/deletion checks, including when a program closes or switches itself during processing.
- **tgui.dm**: retain the generic null user guard in open().

No history is rewritten to split old generic fixes. Future upstream merges should evaluate these generic lifecycle fixes independently of freight gameplay. Keep freight-specific code in the module except the minimal click/export integration. No extra TGUI host checks or new global processing hooks were added.
