# Freight cache policy

Caches are read-only projections for display. Neither a UI snapshot nor a cached route grants authority to mutate a contract, account, reservation or permissions.

| Data | Owner/key | Lifetime and invalidation | Critical actions |
| --- | --- | --- | --- |
| Core and terminal | routes.dm static weakrefs, z level | 2 s; invalid or moved weakref causes rescan; negative lookup expires too | fresh=TRUE; pass resolved core to terminal lookup; check power, panel, linkage |
| Routes | ship, corporation | 2 s fallback for external site/reservation changes; reset on observed sector, berth or navigation transition change | fresh=TRUE before acceptance; repeat after ghost poll |
| Deck camera | ship, cargo link/deck | 2 s; validate weakref, deck, link, hull, power; ambiguous/absent result retries after TTL | unique fresh camera check in operation session |
| Camera visibility | camera instance | 1 s; origin change or expiry; destroyed with camera | fresh visibility and placement check |
| Crew/manifest | ship | 5 s fallback; invalidate_freight_crew_cache when roster changes | direct live membership and permission check; fresh member resolution before access mutation or bonus |
| UI | shared domain serializers, console/PDA | readiness and permissions per request currently; common event-invalidated snapshot tracked separately as P2-037 | always revalidate independently of display data |

Use FREIGHT_*_CACHE_TTL constants rather than new magic intervals. Avoid a generic cache framework. Static weakrefs do not retain deleted machines. Keep physical location, balance, permission and ownership checks live; never store an authorization decision in a display cache. Re-resolve infrastructure after any yielding interaction. Within a synchronous operation reuse the resolved context or terminal; do not pass display-only data into a critical mutation.

Route changes caused by other ships and remote machinery changes use the short TTL fallback; no global hooks into berth competition are introduced.
