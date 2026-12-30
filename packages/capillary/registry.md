# Docker registry

The users of a realm can log in at a registry with `docker login`, and then push and pull. The feature `docker` is off by default. Start the server with `HEMLOCK_FEATURES=docker` to turn it on.

## Connect a registry

1. Create a client with the protocol `docker-v2`. Its client ID is the name of the registry service.
2. Download the settings for the registry from the admin API:

   ```sh
   curl -H "Authorization: Bearer $token" \
     "https://login.example/admin/realms/staff/clients/$id/installation/providers/docker-v2-registry-config-file"
   ```

   `docker-v2-variable-override` gives the same as options for `docker run`. `docker-v2-compose-yaml` is an archive with a whole registry for development.
3. Save the certificate of the realm's RS256 key as a PEM file. The admin API shows it with `GET /admin/realms/staff/keys`.
4. Add both to the configuration of the registry:

   ```yaml
   auth:
     token:
       realm: https://login.example/realms/staff/protocol/docker-v2/auth
       service: dock
       issuer: https://login.example/realms/staff
       rootcertbundle: /etc/docker/registry/realm.pem
   ```

A registry trusts only the certificates in this file. When the realm gets a new RS256 key, add its certificate before the key becomes active. The file can hold several.

### Version 3 of the registry

Version 3 finds the key in another way, and refuses the tokens with `rootcertbundle`. Use the setting `jwks` instead, with a file that has the key. Its `kid` has to be the one in the header of a token:

```sh
url=https://login.example/realms/staff/protocol
kid=$(curl -u "$username" "$url/docker-v2/auth?service=dock" |
  jq -r '.token | split(".")[0] | gsub("-"; "+") | gsub("_"; "/") | @base64d | fromjson | .kid')
curl "$url/openid-connect/certs" |
  jq --arg kid "$kid" '{keys: [.keys[] | select(.alg == "RS256") | {kty, alg, use, n, e, kid: $kid}]}' > realm.jwks
```

## Decide what users may do

A new client has the mapper `docker-v2-allow-all-mapper`, which allows every user of the realm everything that the program asks for. Without this mapper, users can log in and do nothing else.

The usual flow `docker auth` asks only for the password, so a user with a second factor gets a token without it. The flow that the realm has bound for Docker decides this.

Tokens are valid as long as the access tokens of the realm. No session is stored. The endpoint follows the protection against guessing passwords, and refuses users who are switched off or have a required action to do.

## Check it

`scripts/test-registry.sh` starts Hemlock and a registry, and logs in, pushes and pulls with `docker`.
