# epitope

The checks of security keys and passkeys: sections 7.1 and 7.2 of
[W3C Web Authentication Level 3](https://www.w3.org/TR/webauthn-3/). The package has no state and does no I/O.
[`antigen`](../antigen/README.md#security-keys-and-passkeys) adds the challenge, the user and the database. Use that,
unless you write something like it.

An epitope is the part of an antigen that the body recognizes.

## Use

```blood
// What the page asked for, and what the browser sent back as bytes.
let expected = epitope.Expected { challenge, origins: ["https://login.example.org"], rp_id: "example.org", needs_verification: true }
let accepted = epitope.Acceptance { algorithms: [.ES256, .RS256] }
let made = epitope.register(expected, accepted, roots, now_ms, client_data, attestation_object)?

// Store made.id, made.key.write() and made.sign_count. Later:
let known = epitope.Known { key: made.key, sign_count, can_have_backup: .Some(made.flags.can_have_backup()) }
let entered = epitope.log_in(expected, known, client_data, authenticator_data, signature)?
```

Both functions fail with `Rejected`. Its `text()` has the words of `webauthn4j`, the library in Keycloak, so logs and
events look the same.

## What callers must do

- Take a new random challenge for each page, and let it work once.
- Refuse a credential id that is registered already.
- Find the credential by its id among those of the user, and check the user handle.
- Store `sign_count` after each login, and only if nobody else changed it since it was read.

## What it knows

An attestation is what an authenticator says about itself. It is checked only if `Acceptance.wants_attestation` or
`Acceptance.models` is set. A browser or a password manager can send one that nobody asked for. Nobody is refused because of
it, and the credential counts as one with the format `none`.

| Attestation | Checked |
| --- | --- |
| `none` | There is no statement |
| `packed` | Self attestation, or a chain and the requirements for its first certificate |
| `fido-u2f` | The signature over the U2F message |
| `tpm` | The structures of TPM 2.0, and the requirements for the certificate of the attestation key. It has to name a maker, a model and a version, and any name will do |
| `android-key` | The key description in the certificate |
| `android-safetynet` | The signed answer of Google, and its age |
| `apple` | The nonce in the certificate |

Certificates have to lead to one of the `roots`, by the rules of `clot.check_attestation_chain`. Without roots, no
attestation with a certificate is accepted.

The algorithms are ES256, ES384, ES512, RS256, RS384, RS512, RS1, Ed25519, Ed448, ML-DSA-44, ML-DSA-65 and ML-DSA-87.

## Differences from Keycloak

- Ed448 and ML-DSA are new, with the numbers of RFC 9864 and RFC 9964. A realm has to name them in its policy.
- An attestation that nobody asked for is not checked. Keycloak checks it, and its certificates too.
- `apple` is accepted after the checks of section 8.8. Keycloak 26.8.4 refuses that format.
- A credential without an id is refused.
- An answer from a page inside a frame of another site is refused, as in Keycloak. A realm has no setting for such sites.
- A certificate with an RSA key below 2048 bits, or with a signature by RSA-PSS or SHA-1, is not accepted in a chain.
- A chain may end with an older certificate of a trusted root whose time is over.
- Revocation lists are not read, as in Keycloak.

## Tests

- `testdata/w3c.json` has the vectors of section 16 of the specification.
- `testdata/real.json` has recordings of real authenticators in every format.
- `forge_tests.blood` is an authenticator in software. The tests with it change one thing at a time for each step of
  sections 7.1 and 7.2, and for each rule of a format.
- `hostile_tests.blood` damages answers, certificates and keys at random. Nothing may trap.

`NOTICE` says where the files come from. Nobody has audited this package.
