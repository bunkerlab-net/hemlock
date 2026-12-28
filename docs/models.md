# What replicas can do at the same time

Blood's `verify` explores orders of steps on two or three replicas. A use counts when the database accepts it, even if the replica dies before it replies. The tests replay each reachable transition on SQLite, except for the cache model.

| Code | Rule | Limit |
| --- | --- | --- |
| `marrow.once.consume` | At most one replica can take an authorization code, SAML artifact or UMA ticket, and none can take it after expiry. | One issued value, not the checks on its contents. |
| `vein.vigil` and `vein.petition` | Only one poll can take an approved device code and only one login can finish with a pushed request. | Expiry stops new polls and logins, not work already admitted. One login lifetime, not polling delays. |
| `antigen.duty`, `antigen.otp` and `antigen.recovery` | Only one login can claim a single-use mail link, recovery code, HOTP counter or non-reusable TOTP value. | A link belongs to its winning login; email verification and other repeatable actions don't count. Recovery codes and HOTP counters have no time limit. |
| `vein.grant` and `vein.rotation` | A refresh must pass the enabled and not-before checks, then claim a use within the reuse limit before the session ends. | One family, two generations, zero or one reuse. Online logout leaves offline sessions. A request can pass a policy check before a change or send an answer after logout. |
| `marrow.lease` | Only the current holder can do guarded work, and after a crash another replica can take the expired lease. | Time must advance and a worker must retry. No protection outside the guarded transaction. |
| `marrow.migrate_to` | Only one transaction can migrate at a time, and rollback releases the lock without installing a step. | SQLite tests transactions, not PostgreSQL advisory locks. |
| `hilum.Memory`, `antigen.Library`, `vein.Shelf` and `stem.key.Niche` | After a change commits, the next version check rules out older data, and cache fills never write data back to the database. | No time bound on requests already running or copies left in memory. No external caches. |

The cache model assumes that a realm ID never repeats a committed version. During a rolling upgrade, if an older replica deletes a realm without recording its last version, reimport still relies on the database clock.
