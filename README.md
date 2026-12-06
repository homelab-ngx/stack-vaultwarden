# stack-vaultwarden

[Vaultwarden](https://github.com/dani-garcia/vaultwarden), a password
manager server that the Bitwarden apps and browser extensions work with, as
a stack for [homelab-ngx](https://github.com/homelab-ngx/homelab-ngx). It
is built from nixpkgs, serves the web vault, and keeps its data in SQLite.

## Getting started

1. Add the stack: `homelab stacks add github:homelab-ngx/stack-vaultwarden`,
   or Add stack on the dashboard's Stacks page.
2. Set `ADMIN_TOKEN` on the stack's page, or with
   `homelab stacks var set vaultwarden ADMIN_TOKEN --secret --value-stdin`.
   Use a long random string, such as the output of
   `openssl rand -base64 48`. To keep only a hash of it in the stack, give
   its Argon2 hash instead and sign in to the admin page with the string
   itself. Once the stack runs,
   `homelab stacks shell vaultwarden -- vaultwarden hash` asks for the
   string and prints the hash.
3. To sign in through your OIDC provider, set its three variables now
   (see below).
4. Approve the grants and start the stack.
5. Open `https://vault.<your domain>/admin` and sign in with the token.
   Under Users, invite each person by email. Then open
   `https://vault.<your domain>`, choose Create account, and make the
   account with the invited email and a master password.

Sign-ups are off, so an account needs an invitation, or the OIDC provider.
With no mail server set, an invitation sends no email: the person creates
the account at the web vault with that address. A mail server, and every
other setting, can be set on the admin page. Those settings are saved in
`config.json` in the data folder and take the place of the stack's.

In the Bitwarden apps and extensions, choose Self-hosted when you sign in
and enter `https://vault.<your domain>` as the server URL. The apps need
HTTPS, which the route gives through the host's Caddy. Changes reach the
other open apps at once over a websocket on the same route.

The master password never leaves your devices. Neither the admin token nor
the provider can recover a vault whose master password is lost.

## Sign in through your OIDC provider

Any provider that serves `/.well-known/openid-configuration` works. A
person still needs a master password: the provider replaces only the
sign-in, not the key that unlocks the vault.

1. In your provider, add a client with a client secret and the redirect URL
   `https://vault.<your domain>/identity/connect/oidc-signin`.
2. Vaultwarden asks for the scopes `openid email profile`. It needs the
   `email` claim, and takes the name from `preferred_username`. A
   provider that sends `email_verified` as false is refused; one that
   sends no `email_verified` is refused too.
3. Set `OIDC_ISSUER_URL` to the `issuer` its discovery document names
   (such as `https://auth.example.com`), `OIDC_CLIENT_ID` and
   `OIDC_CLIENT_SECRET` on the stack's page, or with
   `homelab stacks var set vaultwarden <NAME> --value-stdin` (`--secret`
   for the secret).
4. Restart `vaultwarden.service` on the stack's page, or
   `homelab services restart vaultwarden-vaultwarden`. All three must be
   set, or Vaultwarden starts without single sign-on.

To sign in, enter your email and choose Use single sign-on. Any account
the provider lets through gets a Vaultwarden account at its first sign-in,
invited or not, so limit who may use the client in your provider. An
existing account with the same email is linked to the provider's account
at its first single sign-on.

A provider served by the same host, or on the internet, needs no grant.
One elsewhere on your network needs an egress grant:
`homelab stacks egress add vaultwarden <address> 443/tcp`.

## Backup and restore

The database is backed up as a copy, `db.sqlite3` in
`/var/backup/vaultwarden`, made with SQLite's backup command while
Vaultwarden runs. It holds the accounts, their encrypted vaults and the
organizations. The live database is left out, since a file copy of it can
catch a write halfway. The data folder adds:

- `attachments` and `sends`: files attached to items, and files sent with
  Send;
- `rsa_key.pem`: the key that signs sign-in tokens. Without it, every app
  has to sign in again;
- `config.json`: the settings saved on the admin page.

Vaults stay encrypted with each person's master password in the backup.
The admin token is a variable, not in the backup.

To restore, or to move an existing install in:

1. Stop `vaultwarden.service` on the stack's page, or
   `homelab services stop vaultwarden-vaultwarden`.
2. Restore both folders from your backup. Then copy
   `/var/backup/vaultwarden/db.sqlite3` to
   `/var/lib/vaultwarden/db.sqlite3`, owned by the `vaultwarden` user, and
   delete any `db.sqlite3-wal` and `db.sqlite3-shm` beside it. From an
   existing install, copy its data folder's contents into
   `/var/lib/vaultwarden` instead.
3. Start the service.

<!-- manifest:start -->
<!-- manifest:end -->

## License

MIT, see [LICENSE](LICENSE).
