# Freight cache policy

Caches are read-only projections for display. Neither a UI snapshot nor a cached route grants authority to mutate a contract, account, reservation or permissions.

| Data | Owner/key | Lifetime and invalidation | Critical actions |
| --- | --- | --- | --- |
| Core and terminal | routes.dm static weakrefs, z level | 2 s; invalid or moved weakref causes rescan; negative lookup expires too | fresh=TRUE; pass resolved core to terminal lookup; check power, panel, linkage |
| Routes | ship, all eligible destinations minus the requesting corporation | 2 s fallback for external site/reservation changes; reset on observed sector, berth or navigation transition change | fresh=TRUE before acceptance; repeat after ghost poll |
| Deck camera | ship, cargo link/deck | 2 s; validate weakref, deck, link, hull, power; ambiguous/absent result retries after TTL | unique fresh camera check in operation session |
| Camera visibility | camera instance | 1 s; origin change or expiry; destroyed with camera | fresh visibility and placement check |
| Crew/manifest | ship | Separate away roster and station index, 5 s fallback. Joining and releasing a seat invalidate both. | Live checks on membership and permission, fresh member resolution before access changes and bonuses. |
| Freight Manager nodes | ship, page, acceptance permission, source, active and reserved counts | One world tick. Freight events and route invalidation clear the shared view. | Revalidate at acceptance. |
| Trade hub input pad | core, input pad and pad subtree | 1 s; atom enter/exit/init/delete in the subtree and closet open/close invalidate it; accept/reward sale and core destruction clear it | Sales pass fresh candidates and quantities; reward sale recomputes live and clears the snapshot. |
| Ship windows | individual TGUI | Ship signals coalesce within a tick. Fallback is 5 s for the PDA, 2 s for the ordinary console, 1 s during freight cooldowns or when displaying active contract deadlines. Camera and boarding keep normal updates. | Status checks continue. Signals contain no account or freight data. |

Call `ship_ui_changed("freight")` after a logistics change, `ship_ui_changed("bank")` after a financial change, or `ship_ui_changed()` for shared changes such as access and roster edits. A signal requests a new read for the current viewer. It does not authorize an action. Reused tablet windows restore normal updates before the next app selects its own policy.

Use FREIGHT_*_CACHE_TTL constants rather than new magic intervals. Avoid a generic cache framework. Static weakrefs do not retain deleted machines. Keep physical location, balance, permission and ownership checks live; never store an authorization decision in a display cache. Re-resolve infrastructure after any yielding interaction. Within a synchronous operation reuse the resolved context or terminal; do not pass display-only data into a critical mutation.

Route changes caused by other ships and remote machinery changes use the short TTL fallback; no global hooks into berth competition are introduced.
