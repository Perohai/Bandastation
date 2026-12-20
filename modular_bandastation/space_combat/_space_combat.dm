/// Collision tear; power is the impact speed: repairable wall tears and barrier damage.
#define SHIP_HIT_IMPACT "impact"
/// Kinetic shell; power is the heavy impact radius of a native explosion at the struck plating.
#define SHIP_HIT_KINETIC "kinetic"
/// Electromagnetic pulse; power is the heavy pulse radius at the struck plating.
#define SHIP_HIT_EMP "emp"

/// Maximum distance a prototype shell travels in the sector.
#define OVERMAP_AUTOCANNON_RANGE 260
/// Velocity of the prototype shell, in sector units per second.
#define OVERMAP_AUTOCANNON_SPEED 55
/// Keep confirmed impacts past a normal console refresh.
#define OVERMAP_KINETIC_IMPACT_MEMORY (2 SECONDS)
/// Keep only the strongest crew cue when multiple weapons hit together.
#define OVERMAP_IMPACT_FEEDBACK_WINDOW (0.25 SECONDS)
#define OVERMAP_IMPACT_FEEDBACK_HULL 2
#define OVERMAP_IMPACT_FEEDBACK_HEAVY 3
/// Effective impact strength of an unshielded heavy kinetic round.
#define OVERMAP_IMPACT_HEAVY_STRENGTH 3
/// Leave time for the camera to settle between heavy groups.
#define OVERMAP_IMPACT_SHAKE_COOLDOWN (0.75 SECONDS)
/// Speed multiplier for the physical projectile segment.
#define OVERMAP_AUTOCANNON_LOCAL_SPEED 3
/// Half angle of the mount, measured from its axis.
#define OVERMAP_AUTOCANNON_ARC 45
/// Maximum deviation in degrees per round, biased towards the selected bearing.
#define OVERMAP_AUTOCANNON_SPREAD 1.5
/// Time to cycle the feed after the last round of a burst.
#define OVERMAP_AUTOCANNON_RELOAD (3 SECONDS)
/// Energy taken from the gun area for each shell.
#define OVERMAP_AUTOCANNON_SHOT_ENERGY (5 KILO JOULES)
#define OVERMAP_AUTOCANNON_CAPACITY (3 * OVERMAP_AUTOCANNON_SHOT_ENERGY)

/// Power required for a fully open set of drive regulators.
/// Electrical cost per unit of thrust, including the eight two-unit drives on Argos.
#define OVERMAP_COMBAT_ENGINE_UNIT_POWER (2.5 KILO WATTS)
/// Idle power for regulator electronics and thrust readiness.
#define OVERMAP_COMBAT_ENGINE_IDLE_LOAD 0.15
#define OVERMAP_SHIP_SHIELD_HOLD_POWER (5 KILO WATTS)
/// Maximum power stored as charge after sustaining the field.
#define OVERMAP_SHIP_SHIELD_RECHARGE_POWER (8 KILO WATTS)
#define OVERMAP_SHIP_SHIELD_CAPACITY (2000 KILO JOULES)
#define OVERMAP_SHIP_SHIELD_START_CHARGE (500 KILO JOULES)
#define OVERMAP_SHIP_SHIELD_KINETIC_IMPACT (45 KILO JOULES)
#define OVERMAP_SHIP_SHIELD_RECOVERY (60 SECONDS)

/// A pod can follow a ship within this distance from the launch point.
#define OVERMAP_DROP_POD_RANGE 260
#define OVERMAP_DROP_POD_SPEED 25
#define OVERMAP_DROP_POD_PREPARE (4 SECONDS)
#define OVERMAP_DROP_POD_MIN_FLIGHT (5 SECONDS)
/// Terminal braking indication before the scheduled touchdown.
#define OVERMAP_DROP_POD_BRAKING_TIME (2 SECONDS)
#define OVERMAP_DROP_POD_REPORT_TIME (30 SECONDS)
/// Iron sheets held by a launch rack for one capsule.
#define OVERMAP_DROP_POD_IRON_COST 10
/// Time for one loaded rack to assemble a launchable capsule.
#define OVERMAP_DROP_POD_ASSEMBLY_TIME (10 SECONDS)
/// Gas volume of a fitted cabin, in litres.
#define OVERMAP_DROP_POD_CABIN_VOLUME 500
/// Time an opened, spent capsule remains on the landing tile.
#define OVERMAP_DROP_POD_SPENT_TIME (5 SECONDS)

/// Hostile capture keeps the target free to manoeuvre for this long.
#define OVERMAP_BOARDING_TIME (OVERMAP_SPACE_MOORING_TIME + 15 SECONDS)
/// Highest relative ship speed (absolute for a fixed installation), in sector units per second.
#define OVERMAP_BOARDING_SPEED 1
/// Uninterrupted powered preparation to break a hostile collar.
#define OVERMAP_BOARDING_RELEASE_TIME (90 SECONDS)

/// Prototype energy tether: sector distance, winch speed and rated force in native motion units.
#define OVERMAP_HARPOON_RANGE 104
#define OVERMAP_HARPOON_REEL_SPEED 1
#define OVERMAP_HARPOON_FORCE 250
/// Spring and critical damping coefficients per unit of reduced mass, in native seconds.
#define OVERMAP_HARPOON_STIFFNESS 0.25
#define OVERMAP_HARPOON_DAMPING 1
/// Fleet calibration: Raven's nominal 1 unit/s² resistance settles below the boarding threshold.
#define OVERMAP_HARPOON_STABILIZATION_GAIN 1.25
/// Initial engagement reaches one nominal force in this time, without capping mature demand.
#define OVERMAP_HARPOON_STABILIZATION_RAMP (3 SECONDS)
/// Energizing the transverse field plus load/motion-dependent work, paid from the weapons circuit.
#define OVERMAP_HARPOON_STABILIZATION_IDLE (0.5 KILO WATTS)
#define OVERMAP_HARPOON_STABILIZATION_POWER (8 KILO WATTS)
#define OVERMAP_HARPOON_STABILIZATION_SPEED 8
/// Optional operations cannot spend the next machinery interval's basic holding reserve.
#define OVERMAP_HARPOON_HOLD_RESERVE (2 SECONDS)
/// Winch headroom and bridge warning as fractions of the field's rated force.
#define OVERMAP_HARPOON_WINCH_LOAD 0.9
#define OVERMAP_HARPOON_WARNING_LOAD 0.75
/// Field integrity falls only above rated load; a 150% shock collapses it immediately.
#define OVERMAP_HARPOON_INTEGRITY 100
#define OVERMAP_HARPOON_BREAK_LOAD 1.5
#define OVERMAP_HARPOON_WEAR 20
/// The field's capacitor draws from the existing weapons circuit.
#define OVERMAP_HARPOON_HOLD_POWER (1 KILO WATTS)
#define OVERMAP_HARPOON_REEL_POWER (4 KILO WATTS)
#define OVERMAP_HARPOON_HOLD "hold"
#define OVERMAP_HARPOON_IN "in"
#define OVERMAP_HARPOON_OUT "out"

/** Registers the ship combat module: hull hits and the ship-to-ship combat built on them. */
/datum/modpack/space_combat
	name = "Космический бой"
	desc = "Попадания по корпусу кораблей овермапы и бой между кораблями."
	author = "junkky"
