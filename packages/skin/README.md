# skin

The sign-in pages and the mails of Hemlock. This package turns small view types into finished HTML. It has no routes,
sessions or storage, and it needs no capabilities.

## How to use it

```blood
let tag = skin.choose_tongue(realm_languages, realm_default, skin.TongueWishes { cookie, accept_language })
let tongue = skin.Tongue.new(tag, realm_default, realm.localization_texts)
let sheet = skin.Asset.stylesheet(skin.Look { accent: skin.parse_colour("#1460aa") })   // can be kept
let frame = skin.Frame {
    tongue,
    brand: skin.Brand { name: "St. Alban Hospital" },
    stylesheet,          // a `Url` that ends in `sheet.name`
    icon,                // a `Url` that ends in `skin.Asset.icon().name`
    look,                // the `Look` of the stylesheet
    action,              // where the form goes
}
let body = skin.login_page(frame, skin.LoginView { username: "ada", error: tongue.say("invalidUserMessage", []) })
```

- Send `CONTENT_SECURITY_POLICY` with the page. The pages need no more than it allows. A realm can set a policy of its own,
  and then that one counts. Do not add `form-action`: Chromium applies it to the redirect that ends a login.
- Serve the assets with `Asset.for_name(name)`. The name holds the colour and a hash of the content, so any replica can
  answer for a page that another one drew.
- Make a `Url` with `Url.web`, or with `Url.app` for a link back to an application, which may have its own scheme. Both
  refuse scripts. A view takes `Option<Url>` where a link can be missing.
- Texts in a view are finished. Make them with `Tongue.say(key, words)`, which shows a text that is no message key as it
  is, or with `Tongue.say_advanced` for text that an administrator wrote.
- A frame describes one request. Set `attempt`, `offers_other_methods` and `notice` only when Keycloak's
  `AuthenticationContextBean` and `FreeMarkerLoginFormsProvider` do.

### Security keys and passkeys

Browsers offer these to scripts only, so their pages load this script. `Stay.page_with_script` in `hilum` does what this takes:

- Set `script` in the frame to the address of `Asset.script`, which `Asset.for_name` serves. The page then loads it.
- Send `SCRIPT_SECURITY_POLICY` with the page. It adds `script-src 'self'`, and nothing else has to change.
- Write the settings from `antigen.passkey` into the attribute `data-webauthn` of the form. `Attr.of` escapes them.

The script finds the elements by the ids of Keycloak's templates, and the fields need these names too:

| Element | What it has |
| --- | --- |
| `form#register` | `data-webauthn` with `RegisterPage.settings`, the texts `data-label` and `data-label-prompt`, and the hidden fields `clientDataJSON`, `attestationObject`, `publicKeyCredentialId`, `authenticatorLabel`, `transports`, `authenticatorAttachment` and `error` |
| `#registerWebAuthn` | The button that begins a registration |
| `form#webauth` | `data-webauthn` with `LoginPage.settings`, and the hidden fields `clientDataJSON`, `authenticatorData`, `signature`, `credentialId`, `userHandle` and `error` |
| `#authenticateWebAuthnButton` | The button or link that begins a login |
| `form#authn_select` | A hidden field `authn_use_chk` with the `key_id` of each key, if the user is known |
| `#rememberMe` | If the page has it, the form sends `rememberMe` with `on` or `off` |
| `#kc-form-login`, `#kc-form-passkey-button` | Only on `login-passkeys-conditional-authenticate`: both are `hidden` at first, and the script shows one |

To offer passkeys on the login page, add the attribute `data-offer` to `form#webauth`, and give the username field
`autocomplete="username webauthn"`. The browser then lists passkeys in that field. Set the cookie `KC_AUTH_SESSION_HASH` as
Keycloak does, without `HttpOnly`: the script opens a dialog by itself only once in each login session.

If something goes wrong, the field `error` has what the browser said, and the form is sent all the same. One click is
enough: further ones do nothing until the server answers. If somebody goes back to the page, the button works again, but the
challenge was used, so the server has to answer with a new page.

The buttons are hidden until the script runs, and a browser without scripts reads why nothing happens. `key.blood` has the
pages, and `KeyOffer` is what `login_page`, `login_username_page` and `login_password_page` take to offer passkeys.

### Frames and the end of a logout

`Asset.iris()` is the script for pages that work inside or around frames. `iris_page(script, role)` draws a page for a frame
of an application: the session status of OpenID Connect Session Management, and the two steps of the test for third-party
cookies. Send `IRIS_SECURITY_POLICY` with it, because any site may show it. `farewell_page` loads the logout page of each
application in a frame and then goes on. Without the script it has a link.

### Pages

| Page | Keycloak template |
| --- | --- |
| `login_page`, `login_username_page`, `login_password_page` | `login`, `login-username`, `login-password` |
| `select_method_page` | `select-authenticator` |
| `login_otp_page`, `otp_setup_page` | `login-otp`, `login-config-totp` |
| `login_recovery_page`, `recovery_setup_page` | `login-recovery-authn-code-input`, `login-recovery-authn-code-config` |
| `update_password_page` | `login-update-password` |
| `register_page`, `update_profile_page`, `update_email_page` | `register`, `login-update-profile`, `update-email` |
| `forgotten_page`, `otp_reset_page`, `confirm_address_page` | `login-reset-password`, `login-reset-otp`, `login-verify-email` |
| `terms_page`, `delete_credential_page`, `delete_account_page`, `link_provider_page` | `terms`, `delete-credential`, `delete-account-confirm`, `link-idp-action` |
| `key_page`, `passkey_page` | `webauthn-authenticate`, `login-passkeys-conditional-authenticate` |
| `key_register_page`, `key_problem_page` | `webauthn-register`, `webauthn-error` |
| `relay_page` | The page of `form_post` |
| `ticketless_page` | The page for a browser without a Kerberos ticket |
| `info_page`, `error_page`, `code_page`, `CLI_SPLASH` | `info`, `error`, `code`, `cli_splash` |
| `expired_page`, `logout_page`, `consent_page` | `login-page-expired`, `logout-confirm`, `login-oauth-grant` |
| `select_organization_page` | `select-organization` |
| `review_profile_page`, `confirm_link_page`, `confirm_override_page`, `link_mail_page` | `idp-review-user-profile`, `login-idp-link-confirm`, `login-idp-link-confirm-override`, `login-idp-link-email` |
| `device_code_page` | `login-oauth2-device-verify-user-code` |
| `farewell_page` | `frontchannel-logout` |

Not drawn yet, with the unit of [order.md](../../docs/parity/order.md) that needs them:

| Keycloak template | Unit |
| --- | --- |
| `login-x509-info` | U26 |
| `saml-post-form` | U42 |
| `link-idp-action` | U43 |
| `oid4vc-credential-offer` | U59 |
| `login-oid4vp` | U60 |

## Mails

`Mail` has one case for each of Keycloak's email templates. `Mail.write` gives the subject, the plain text and the HTML.
`packages/syringe` sends them, so only that package and the preview call this.

- A name in a mail comes from somebody. It is one line, it is escaped, and it cannot become a link: an invisible character
  stands in every address, also in `ward.example`. The message texts and those of a realm may hold the markup that
  `sanitize` allows, and also harmless styles.
- The paragraph with nothing but the link of the mail becomes the button. If its text is the address itself, the button
  says the subject. A translation without the link gets a button too.
- A mail loads nothing by itself. Only a text of the realm can have a picture. The layout is a table with the styles in the
  elements, because mail programs ignore the rest. Programs that know `prefers-color-scheme` get the dark colours.
- Dates look the same in every language, such as `2026-12-24 10:15 UTC`.
- `workflow-notification` has no version for HTML in Keycloak's messages, so its plain text follows from its HTML.

## Design

One line, the vessel, runs from the top of the window to the main button. It is full beside everything that is done, pale
beside an empty field, and cut on the error page. Whatever acts has one square corner, where the vessel enters.
In a mail the same line runs from a drop beside the realm's name to the button.

`Pigment.of(theme, accent)` makes all colours from one accent. `Pigment.tone` and `Pigment.ink` take the roles
from `ui.tokens`, so a console built with `ui` can use the same colours. Spaces and radii are the constants of `ui.tokens`.

## Escaping

A `str` is text, and `Html` escapes it. `Attr` refuses names that take an address or a script, `Url` holds only harmless
addresses, and `Markup` comes only from `sanitize`. `Html.raw_trusted` is the only way around that.

`sanitize` keeps the elements and attributes that Keycloak's `kcSanitize` keeps, except `style` and `onclick="history.go(-1)"`,
which the policy above blocks.

## Lost without scripts

| Keycloak does with a script | Here |
| --- | --- |
| Show the password | Not possible: CSS cannot unmask a password field. Some browsers have their own button. |
| Notice a login in another tab | Not possible without reloading the page and losing what was typed. The server must check for a session when a form arrives. |
| Close the language menu with Escape or a click elsewhere, and move in it with arrow keys | The menu opens and closes with a click, Enter or Space, and Tab moves through it. |
| Block a second click on a submit button or a provider | The server must accept the first request and ignore the second. |
| Check a new password while typing | The server checks it. |
| Copy the code of `code.ftl` with a button | The code is in a read-only field. |
| Print, download or copy new recovery codes | The browser can print the page, which has a layout for paper, and copy the list. |
| Format a number while the user types (`kcNumberFormat`) | The field takes the number as it is typed. |
| Add a value to an attribute with several | A page has one empty line more than there are values. |

## Languages

`src/tongues` holds the messages of Keycloak 26.8.4 in 41 languages. After an update of Keycloak, write them again, with
the list of ids and fields that a test compares:

```sh
blood run mirror.transcribe.main -- .tmp/ref/keycloak packages/skin/src
```

A message that a language lacks comes from its parent language, then from the realm's default language, then from English.
So does a message whose pattern Java's `MessageFormat` would refuse. The Georgian `error-invalid-multivalued-size` is one.

`Tongue.phrases(volume)` lists all messages of a theme type, also those for email, the account console and the admin
console.

## For the script

A page that answers a form has `place` in its frame: the address that shows the page again. The script gives it to the
browser with `history.replaceState`, so that a step back and a reload load the page, and the browser does not ask whether to
send the form again. `Stay.page_at` in `hilum` does this. Pages that answer a link have no `place` and no script. Without
scripts the browser asks.

`relay_page` holds one form with the attribute `data-relay`. The script sends it as soon as the page is there. Without scripts
the user presses the button "Continue".

## Look at the pages and mails

```sh
blood run mirror.main -- 8090
```

To try the script for security keys, open the address that this prints. It keeps its users in memory:

```sh
blood run mirror.passkey.main -- 8091
```

Do this in Chromium after each change of the script, with a virtual authenticator from the tab WebAuthn of the developer
tools (`ctap2`, `internal`, with resident keys and user verification):

1. Register a passkey, and log in with the button, from the username field, and with a double click.
2. Untick user verification and log in. The page shows `NotAllowedError`. Go back, tick it again and click: the server has to
   answer that the page was sent before.
3. Add `?realm={"webAuthnPolicyPasswordlessCreateTimeout":1}` to `/login`, untick the simulation of presence, and wait for the
   timeout.
4. Register with an authenticator of the kind `u2f` and `usb`, close the question for a label, and log in with it.
5. The console shows no error and nothing about the Content-Security-Policy.
