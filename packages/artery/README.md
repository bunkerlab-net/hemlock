# artery

SAML 2.0 for Hemlock: XML, canonicalization, signatures, encryption, messages, metadata and bindings.
It has no HTTP endpoints and no realm logic. It reads no clock: every check takes the time as a parameter.
The [identity provider](../vein/README.md#saml-single-sign-on) lives in `vein`.

## How to use it

To accept a response:

1. Get a `Document` from `read_post`, `read_redirect`, or `parse` and `from_soap`.
2. Read `Document.unverified()` only to find out who claims to have sent it.
3. Call `crossmatch` if the message is signed, or `decrypt` and then `crossmatch_children` if only its assertions are.
   Both consume the document and return `Matched`, which holds only what was signed. Both refuse the whole message if
   any signature in it is bad.
4. Decrypt the assertions of a signed message, and names, with `Matched.decrypt`, after the signature around them was
   checked. That signature covers them as they were sent, which is encrypted.
5. Read the types with `from_element`, and call `Assertion.check` with the `issuer` that the keys belong to.

To send one, build it (`Login.to_response` makes Keycloak's login response), then `seal_children`, `encrypt_assertions` and
`seal`, in that order. A redirect is signed in the query instead, by `signed_redirect_url`.

The caller does the rest, as Keycloak's endpoints do:

- Refuse a response whose `Status.is_success` is false, or whose issuer is not the expected one.
- Compare `Destination` with `same_address`. A signed message must have one.
- Match `InResponseTo` of the response with the request that was sent. If there was one, a response without it is wrong.
- Remember the IDs of one-time assertions.
- Answer every refusal with the same words, from `Hemolysis` to a bad signature to a failed check. See below.
- Compare `valid_until` of metadata, and of the role in it, with the time. Refuse addresses that are not `http` or `https`.

## Keys

Keys stay behind four services. `artery` never sees a private key.

| Service | Does |
| --- | --- |
| `Sealer` | signs |
| `Crossmatcher` | verifies, with the keys that are trusted for one sender |
| `Transferrin` | wraps and unwraps content keys with RSA-OAEP |
| `Membrane` | AES, in CBC and GCM |

What `KeyInfo` says about a key is a hint for choosing among trusted keys. It never adds a key.

## Supported

- **XML 1.0** with namespaces, in UTF-8, ASCII, ISO-8859-1 and ISO-8859-2. `Limits` bounds bytes, depth, nodes,
  attributes, namespaces and names.
- **Canonicalization:** Exclusive C14N 1.0 with prefix lists and Canonical XML 1.0, both with and without comments.
- **Signatures:** RSA-SHA256 and RSA-SHA512, the same with RSA-PSS (`RSA_SHA256_MGF1`, `RSA_SHA512_MGF1`), and ECDSA with
  SHA-256, SHA-384 and SHA-512. Digests are SHA-256, SHA-384 and SHA-512.
- **Encryption:** AES-128, AES-192 and AES-256 in GCM and CBC. Keys travel by RSA-OAEP, as `rsa-oaep` or `rsa-oaep-mgf1p`.
- **Messages:** `AuthnRequest`, `Response`, `LogoutRequest`, `LogoutResponse`, `ArtifactResolve` and `ArtifactResponse`.
- **Envelopes:** SOAP 1.1 and ECP.
- **Metadata** for identity providers and service providers.
- **Bindings:** HTTP-Redirect, HTTP-POST and HTTP-Artifact (type 4).

## Refused, and why

| Refused | Because |
| --- | --- |
| `DOCTYPE` and every entity except the five of XML | They read local files and grow without bound. |
| RSA-SHA1 and SHA-1 digests, unless `Rules.allow_sha1` is set | SHA-1 collisions can be made. We never sign with it. |
| DSA-SHA1 | It is as weak. Keycloak accepts it. |
| RSA 1.5 key transport | Its padding lets a sender recover other people's keys. Keycloak accepts it. |
| A signature that is not a child of what it signs, more than one of them, more than one `Reference`, an empty `URI`, or an `Object` | Signature wrapping needs one of these. |
| Transforms other than enveloped-signature and exclusive canonicalization | XSLT and XPath run the sender's code and hide what was signed. |
| Two elements with the same ID | A reference must have one meaning. |
| Unknown or repeated children of a SAML element | What we skip may be a restriction. What occurs twice can be read two ways. |
| A repeated parameter of the redirect binding, in any spelling | The one that is verified must be the one that is used. |
| More than 8 encrypted elements in a document | Each one costs an RSA operation. |

A decryption that fails returns `Hemolysis`, which says nothing more. A sender who learned the reason could decrypt
messages. If the wrapped key does not open, the work continues with a random key, so that the time says nothing either.
The implementations of `Transferrin` and `Membrane` must run in constant time for this to hold.

This is not enough where only the assertion is signed. Its signature is inside the ciphertext, so changed ciphertext is
decrypted before anything is checked, and a changed CBC message sometimes decrypts to well-formed XML. A sender who can
tell that from the other failures, by the answer or by the time that the signature check takes, has the same oracle.
Keycloak has this weakness too. Partners should sign the response and use GCM.

These parts are read past, as in Keycloak: `Advice`, `AuthzDecisionStatement`, `SubjectLocality`, `AuthnContextDecl` and
`Scoping`. In metadata, so are organizations, contacts and all roles but the two above.

## Differences from Keycloak

- `Matched` has no comments, because no accepted transform covers them. Text on both sides of a comment is joined, so
  `admin<!---->@evil.example` is one name.
- An unsigned part never becomes visible through a signed one, so there is no switch for it. The one exception is
  `Element.declarations`: exclusive canonicalization skips namespaces that no name uses. The readers ignore those, also in
  attribute values that are XML, where Keycloak keeps them.
- Like Keycloak, a bad signature anywhere spoils the message. It may also be one that Keycloak accepts and we refuse, such
  as DSA-SHA1. In a redirect, Keycloak looks only at the query and at the first assertion. We look at all of them.
- At most 4 signed elements may nest. An artifact response with a response with an assertion has 3.
- A time without a zone is UTC, as SAML core §1.3.3 says. Keycloak treats such an assertion as invalid for some hours.
- A boolean that is neither `true`, `false`, `1` nor `0` is an error. Keycloak reads it as `false`.
- `NotOnOrAfter` and `Reason` of a `LogoutRequest`, `ProxyRestriction` and `StatusDetail` are written. Keycloak drops them.
- `cacheDuration` is written as `PT3600S`. Keycloak writes the same duration in a longer form.
- ECDSA has no names in Keycloak's `saml.signature.algorithm`. Ours are `ECDSA_SHA256`, `ECDSA_SHA384` and `ECDSA_SHA512`.
- For `CERT_SUBJECT`, the caller passes the subject as Java prints it, because `artery` does not read certificates.
- A relative namespace name is canonicalized as written. Canonical XML says to refuse it, and xmllint does. Nothing in
  SAML uses one, and the signature covers the name either way.

## Tests

The vectors come from the W3C recommendations, from Keycloak 26.8.4, from xmlsec1 1.3.13 and from OpenSSL. Two groups of W3C
examples are adapted. Those with a DTD have its effects written out, and the one that selects nodes with XPath uses a whole
element. The example about entity references does not apply.

`tls` has no RSA decryption and std has no AES-CBC, so the tests carry a slow AES, checked against FIPS 197, and a stand-in
for RSA-OAEP. The content keys of the foreign documents were unwrapped beforehand.
