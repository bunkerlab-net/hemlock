# SCIM 2.0

Use SCIM to provision people and groups in a realm. The server feature `scim-api:v1` is on by default. Each realm starts with the API off.

## Connect a provisioning client

1. Set `scimApiEnabled` to `true` in the realm file or with `PUT /admin/realms/{realm}`.
2. Use a confidential OpenID Connect client in that realm. Add an audience mapper that includes the public URL of the API in its access tokens. For example, use `https://login.example/realms/staff/scim/v2`, without a trailing slash.
3. Grant the user or service account the admin permissions it needs. For example, `view-users` lets it read users and groups. `manage-users` lets it provision them. Fine-grained admin permissions can restrict access to particular users and groups. Admin accounts and groups have limited representations and are not writable here.
4. Send the access token as a bearer token. Send request bodies as `application/scim+json` or `application/json`. Request `application/scim+json` responses. Errors use `application/json`.

```sh
base=https://login.example/realms/staff/scim/v2
curl -H "Authorization: Bearer $token" "$base/ServiceProviderConfig"
curl -G -H "Authorization: Bearer $token" "$base/Users" \
  --data-urlencode 'filter=emails.value eq "nora@example.org"' \
  --data-urlencode 'attributes=userName,name,groups'
```

## Search and change resources

`GET /Schemas` and `GET /ResourceTypes` describe the data. `Users` and `Groups` support `POST` on the collection and `GET`, `PUT`, `PATCH` and `DELETE` on `/{id}`. Omit `id` on create and include the matching `id` on `PUT`. To manage members, use `PATCH`. For example:

```sh
curl -X PATCH "$base/Groups/$group_id" \
  -H "Authorization: Bearer $token" -H 'Content-Type: application/scim+json' \
  -d '{"schemas":["urn:ietf:params:scim:api:messages:2.0:PatchOp"],
       "Operations":[{"op":"add","path":"members","value":[{"value":"'"$user_id"'"}]}]}'
```

A change through SCIM moves `meta.lastModified`. A change in the admin API, in the account console or at login does not. Resources from before an upgrade have no `lastModified` until SCIM changes them. When a client changes an email address, the user has to verify it again.

Changes to people from a directory go to that directory first. This includes their memberships in groups that the directory keeps.

List a collection with `GET` or send a search document to `POST /Users/.search` or `POST /Groups/.search`. `startIndex` starts at 1. `count` defaults to 100 and cannot exceed 100. Use `count=0` to get just the total. The server accepts `sortBy` and `sortOrder` but does not sort by them. `ServiceProviderConfig` reports sorting and bulk requests as unsupported.

Use `attributes` or `excludedAttributes` to select fields. Use a comma-separated string in a URL and an array in a search document. Request `groups` and `members` explicitly. Filters can contain up to 2048 characters and ten levels of nesting.

## Map profile attributes

The realm's user profile controls validation and access. `userName`, `emails`, `name.givenName`, `name.familyName` and `active` map to the username, email, first name, last name and enabled flag. To expose another profile attribute, set its `kc.scim.schema.attribute` annotation to a SCIM path. For example, use `title` or `urn:ietf:params:scim:schemas:extension:enterprise:2.0:User:employeeNumber`. Include the extension schema in `schemas` and send its fields in an object named after the schema.
