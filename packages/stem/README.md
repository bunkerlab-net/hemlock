# stem

What a new realm contains, the keys of a realm, and the first start of a server. The behaviour is that
of Keycloak 26.8.4, and the tests compare it with exports of a real one.

## Start of a server

```blood
// After the migrations and before the server is ready. All replicas may call it at the same moment.
let first = stem.Bootstrap { username, password, client_id, client_secret }
first.check()?
let started = stem.start(first, stem.Features {})?
// One for the whole process. Tasks share it.
let niche = stem.key.Niche.new()
defer niche.close()
```

`start` makes the realm `master` and its first administrators in one transaction, exactly once. It
returns `Existing` on every later start and ignores the administrators then. If it fails, the server must
not become ready, and the next start tries again.

The server reads the settings and passes them on as plain values:

| Setting | Field of `Bootstrap` |
| --- | --- |
| `HEMLOCK_BOOTSTRAP_ADMIN_USERNAME` | `username`, or `temp-admin` if unset |
| `HEMLOCK_BOOTSTRAP_ADMIN_PASSWORD` | `password`. Unset means no user |
| `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_ID` | `client_id`, or `temp-admin` if unset |
| `HEMLOCK_BOOTSTRAP_ADMIN_CLIENT_SECRET` | `client_secret`. Unset means no client |

`check` refuses a name without its password or secret. Keycloak does not start then either. Keycloak
also has `bootstrap-admin-expiration`, but 26.8.4 reads it and does nothing with it.

## Realms

- `stem.sprout(id, settings, features, creator)` makes a realm, and `stem.transplant` makes one with keys that exist already. Either all of it is there or nothing.
- `stem.seed` describes a new realm in the form of an export, without touching a database. Change a
  default there.
- `stem.adopt` makes a realm of a whole export, and gives back a `Directory` with the ids of what it made. Users and organizations come after it, from `serum`.
- `stem.harvest` reads a realm back in the form of an export. `Yield` says what to leave out, such as private keys.
- `stem.add_admin` and `stem.add_admin_client` add an administrator to a server that already runs.
- `stem.Features` holds the feature switches that change a new realm, with Keycloak's defaults.

## Keys

| Task | Call |
| --- | --- |
| Sign or encrypt | `niche.ring_for(realm_id, use, algorithm)`, then `keys.active(use, algorithm, now)`. It makes a missing key |
| Check a token | `niche.ring(realm_id)`, then `keys.verify(token)` |
| The same, when the request already knows the realm's version | `niche.ring_at(realm_id, version)`, without a query |
| Answer `GET /admin/realms/{realm}/keys` | `keys.metadata(now)` |
| Add or change a key | `stem.key.create` and `stem.key.update` |

```blood
let ring = niche.ring(realm_id)?
defer ring.release()
let is_valid = ring.with { keys => (try keys.verify(token)).is_ok() }
```

- A `Ring` holds private keys. The compiler refuses code that does not release it, or that takes a key
  out of it. A task that fails or is cancelled still runs the `defer`.
- `with_secrets` returns the private keys too. Only an export may use it. Everything else lists
  components through `marrow`, which leaves the secrets out.
- Log `keys.broken`. It names keys that could not be loaded, and why, without their contents.
- Making an RSA key takes 0.1 to 0.2 s. Never do it inside a transaction.
- `key.half_hash(token)` is the `at_hash` of a token that this key signed.
- An ML-DSA signature has 2,420 to 4,627 bytes. Check the header limits of everything between a client
  and its services before a client gets such tokens.
- To retire a key, first add the new one, then set `active` to `false` on the old one. It still checks
  tokens. Delete it when the last of them has expired.

## Differences from Keycloak

- `java-keystore` and RSA with 1024 bits are refused: see
  [decisions.md](../../docs/parity/decisions.md).
- `mldsa-generated` makes keys for ML-DSA, with the names and settings of Keycloak's main branch.
  Keycloak 26.8.4 has no such provider. New realms do not get such a key.
- A key that a realm makes for `ECDH-ES` stores which algorithm it is for. Keycloak forgets that.
- The certificate of an EC key is stored. Keycloak makes a new one each time that it loads the key.
- Certificates are X.509 version 3. Keycloak writes version 1.
- Two replicas that miss the same key end with one. In Keycloak, each may make its own.

## Tests

`testdata/` holds exports of Keycloak 26.8.4, recorded by `scripts/record-realms.sh`. The secrets in them
are masked, or are throwaway keys. When a test finds a difference, it prints what each side has.

`blood test packages/stem` uses SQLite only. `scripts/test-marrow.sh` also uses PostgreSQL.
