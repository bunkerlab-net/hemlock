# clot

The cryptography of Hemlock: keys, signatures, tokens, certificates, password hashes and one-time codes. It has no state and no I/O of its own. Callers provide the random source and the clock.

Nobody has audited this package. Do not protect anything real with it until an independent audit has passed.

## Names

| Name | Meaning |
| --- | --- |
| `Platelet` | A public key: RSA, P-256, P-384, P-521, Ed25519, Ed448, X25519 or ML-DSA |
| `Thrombin` | A private key. Linear, so the compiler makes the owner call `wipe` |
| `Prothrombin` | A private key at rest, which tasks can share. It becomes a `Thrombin` for each use. Linear too |
| `Factor` | A shared secret for HMAC or symmetric encryption. Linear too |
| `Seal` | A signature algorithm, such as `RS256` |
| `MlDsa` | One of the three sizes of ML-DSA |
| `Scar` | A stored password hash |
| `ScarPolicy` | How new passwords are hashed |
| `Beat` | The settings of an HOTP or TOTP code |
| `Drip` | HMAC_DRBG, the internal random generator |
| `EnctypeKey` | A key of Kerberos: of a user, a service or a session |
| `Ring` | Internal arithmetic modulo an odd number |

`Curve`, `Certificate`, `Jwk`, `Jws`, `Jwe`, `Oaep`, `Wrapping` and `Cipher` keep their usual names.

## What it provides

- RSA key generation at 2048, 3072 and 4096 bits; RS and PS signatures with SHA-256, SHA-384 and SHA-512; OAEP and OAEP-256.
- ES256, ES384 and ES512 with RFC 6979 nonces, EdDSA with Ed25519 and Ed448, and key agreement on P-256, P-384, P-521 and X25519.
- ML-DSA-44, ML-DSA-65 and ML-DSA-87 from FIPS 204, with fresh random bytes in each signature. As with Ed448, there is no context string and no variant that signs a hash.
- JWK and JWKS, with ML-DSA as RFC 9964 defines it, RFC 7638 thumbprints, and the `kid` that Keycloak computes.
- JWS in compact form. The caller names the allowed algorithms on every check, and `none` does not exist.
- JWE in compact form: `dir`, `A128KW`, `A256KW`, `RSA-OAEP`, `RSA-OAEP-256` and the `ECDH-ES` family, with AES-GCM and AES-CBC-HMAC.
- XML encryption: AES-GCM and whole AES-CBC blocks with the padding supplied by the caller. The digest and MGF1 hash for RSA-OAEP can differ.
- PKCS#8, PKCS#1, SEC1 and SubjectPublicKeyInfo, in DER and PEM, both ways. An ML-DSA key can be read as a seed, expanded or both, and is written as its seed. A file whose parts contradict each other is refused.
- Self-signed version 3 certificates. The parser reads versions 1 and 3.
- Certificate chains for the attestations of security keys, by the rules of RFC 5280 that Java follows. `verify_rsa_sha1` and `verify_der` are for them too.
- Password hashes in Keycloak's `credentialData` and `secretData` JSON: `argon2` in versions 1.3 and 1.0, `pbkdf2-sha256`, `pbkdf2-sha512` and `pbkdf2`. `ScarPolicy.check` refuses settings that cost too much, and `Scar.decoy` costs as much as a real password and matches none. `antigen` decides how many hashes run at once.
- HOTP, TOTP, recovery codes and random identifiers.
- The encryption of Kerberos 5 with AES: types 17 and 18 (RFC 3962) and 19 and 20 (RFC 8009), with their checksums and the keys of passwords. The most iterations for a password are 131,072.

## What is ours and what is official

| Part | Source |
| --- | --- |
| RSA key generation and every RSA private operation | Ours |
| RSA signature verification | `tls` |
| P-256 and P-384 | `tls` |
| P-521 | Ours |
| Ed25519, X25519, HMAC, SHA-2, PBKDF2, Argon2, AES-GCM with 128 and 256-bit keys | `std` |
| Ed448 and ML-DSA | Ours, on SHAKE from `std` |
| Kerberos encryption, and PBKDF2 with SHA-384 | Ours, on our own AES and HMAC from `std` |
| AES-CBC, AES key wrap and AES-192, on our own AES | Ours |
| DER writing, PEM, key files, certificates, JOSE | Ours. Some DER readers are from `tls` |

We wrote a part only where `std` and `tls` have none or keep it private.

## How private keys are protected

- An RSA private operation works on blinded numbers with a fixed sequence of steps. The result is checked with the public key before it is released, so a calculation error returns `Fault` and not a signature that reveals the key.
- Every failed decryption returns the same error, `Undecryptable`.
- Our AES has no lookup tables, so memory access does not depend on the key.
- Keys, secrets and hashes do not print themselves.

## Known weaknesses

- Constant time is a design goal, and the compiler does not promise it. In one release build for x86-64, no jump in the Ed448 arithmetic or in ML-DSA signing depended on a secret, except where FIPS 204 throws away an attempt or a random number. Which memory is read was only checked by reading the source. Nobody has looked at the other algorithms in this way.
- An ML-DSA signature takes several attempts, so its time varies. The number depends on the key, the message and fresh random bytes, and FIPS 204 allows it to show. The time also depends on how many hints the finished signature has, which anyone can read in it.
- A key that was imported without its seed is stored in the expanded form, which is 2.5 to 4.9 KB.
- `std.crypto` and `tls` are pre-alpha, and their authors advise against production use.
- Wiping is incomplete. Copies can stay in registers, on the stack and in `Vec` storage that has moved. A trap ends the process without wiping, and memory is not locked against swapping.
- `Factor.expose`, `Jwe.decrypt` and `Thrombin.decrypt` return bytes that the caller must protect.
- `check_attestation_chain` checks a chain in the order that it came in, up to a certificate that the caller trusts. It is not for TLS or signed documents: it does not look at names, purposes or revocation, and builds no path. A certificate with name constraints is refused. `is_signed_by` checks one signature. `Certificate` does not compare its dates with the clock.
- Loading a private RSA key does not test whether its factors are prime, because that takes tens of milliseconds. Call `Thrombin.is_sound` on keys that an administrator uploads.

## Differences from Keycloak

- RSA keys below 2048 bits, with an exponent below 65537 or above 2^33, or with more than two primes are refused.
- `RSA1_5`, encrypted PEM files and compressed JWE (`zip`) are not supported.
- One-time codes have 6 to 8 digits.
- ML-DSA is not in Keycloak 26.8.4. The JOSE names are those of RFC 9964. `at_hash` uses SHAKE256 with 64 bytes, as Keycloak's main branch does.
- Ed448 public keys of small order are refused, and so is a PKCS#8 file with a public key that does not belong to the private key.
- Tokens and keys must use canonical base64url, name each JSON member once, and give elliptic curve coordinates in full length. A header with `crit` is refused.
- Keycloak gives realm keys version 1 certificates. Ours are version 3, with the extensions that Keycloak's version 3 generator writes.
- HMAC secrets shorter than the hash are accepted, as in Keycloak, because existing clients have them.

## Tests

The vectors in `src/vectors_tests.blood` are from Wycheproof and the RFCs. The keys in `src/fixtures_tests.blood` were made with OpenSSL for these tests.
Those in `src/lattice_vectors_tests.blood` are a selection from RFC 8032, RFC 9881, RFC 9964, Wycheproof and NIST's ACVP, and one key from OpenSSL. Wycheproof has the Apache License 2.0.

```sh
blood test packages/clot
blood bench packages/clot
```
