# What replicas can do at the same time

Blood's `verify` explores orders of steps, not wall-clock time. A use counts when the database accepts it, even if the replica dies before it replies. A crash loses local work, not a committed write.

| Code | Rule | Limit |
| --- | --- | --- |
| `marrow.once.consume` | At most one replica can take an authorization code, SAML artifact or UMA ticket, and none can take it after expiry. | One issued value, not the checks on its contents. |
| `vein.vigil` and `vein.petition` | Only one poll can take an approved device code and only one login can finish with a pushed request. | Expiry stops new polls and logins, not a login already under way. |
| `antigen.duty`, `antigen.otp` and `antigen.recovery` | Only one login can claim a single-use mail link, recovery code, HOTP counter or non-reusable TOTP value. | A link belongs to its winning login; email verification and other repeatable actions don't count. Recovery codes and HOTP counters have no time limit. |
| `vein.grant` and `vein.rotation` | A refresh needs a live session, enabled user and client, a token at or after not-before and uses left in its family. | Online logout doesn't end an offline session. A request can finish sending tokens it earned before logout. |
| `marrow.lease` | Only the current holder can do guarded work, and after a crash another replica can take the expired lease. | Work outside the guarded transaction isn't protected. |
| `marrow.migrate_to` | Only one transaction can migrate at a time, and rollback releases the lock without installing a step. | SQLite tests transactions, not PostgreSQL advisory locks. |
| `hilum.Memory`, `vein.Shelf` and `stem.key.Niche` | A request that reads the version after a change commits cannot use an older value or write one back to the database. | No time bound on requests already running or copies left in memory. |
