{ config, pkgs, ... }:

# Vaultwarden from nixpkgs' module, with its SQLite database.
#
# It runs in /var/lib/vaultwarden: db.sqlite3 holds the users, their
# encrypted vaults, organizations and devices; attachments/ and sends/ hold
# the files attached to items and sent with Send; rsa_key.pem is the key
# that signs sign-in tokens; config.json holds the settings saved on the
# admin page, which win over the environment. icon_cache/ and tmp/ are made
# again.

let
  dataDir = "/var/lib/vaultwarden";
  dumpDir = "/var/backup/vaultwarden";
  port = 8222;

  # A copy of the database, made with SQLite's backup API, so a backup never
  # holds it caught halfway through a write.
  dumpDb = pkgs.writeShellScript "vaultwarden-dump" ''
    set -eu
    install -d -m 0700 ${dumpDir}
    db=${dataDir}/db.sqlite3
    if [ ! -f "$db" ]; then
      echo "no database yet"
      exit 0
    fi
    rm -f ${dumpDir}/db.sqlite3.new
    ${pkgs.sqlite}/bin/sqlite3 "$db" ".backup '${dumpDir}/db.sqlite3.new'"
    mv ${dumpDir}/db.sqlite3.new ${dumpDir}/db.sqlite3
  '';

  # Vaultwarden's address, the admin token when ADMIN_TOKEN is set, and
  # sign-in through an OIDC provider when OIDC_ISSUER_URL, OIDC_CLIENT_ID
  # and OIDC_CLIENT_SECRET are set. Vaultwarden reads these from its
  # environment at start. Runs as root ("+"), since /run/secrets is root's;
  # systemd reads the file before Vaultwarden starts.
  startEnv = pkgs.writeShellScript "vaultwarden-env" ''
    set -eu
    value() { if [ -s "/run/secrets/$1" ]; then cat "/run/secrets/$1"; fi; }
    # A value in double quotes for an EnvironmentFile, with \ " ` and $
    # escaped, so an Argon2 hash (which holds "$") is read as it is.
    quote() { printf '"%s"' "$(printf '%s' "$1" | sed 's/[\\"`$]/\\&/g')"; }
    env=/run/vaultwarden/start.env
    rm -f "$env"
    umask 077
    domain=$(value HOMELAB_DOMAIN)
    admin=$(value ADMIN_TOKEN)
    issuer=$(value OIDC_ISSUER_URL)
    client=$(value OIDC_CLIENT_ID)
    secret=$(value OIDC_CLIENT_SECRET)
    {
      echo "DOMAIN=$(quote "https://vault.$domain")"
      if [ -n "$admin" ]; then
        echo "ADMIN_TOKEN=$(quote "$admin")"
      fi
      if [ -n "$issuer" ] && [ -n "$client" ] && [ -n "$secret" ]; then
        echo "SSO_ENABLED=true"
        echo "SSO_AUTHORITY=$(quote "''${issuer%/}")"
        echo "SSO_CLIENT_ID=$(quote "$client")"
        echo "SSO_CLIENT_SECRET=$(quote "$secret")"
      fi
    } > "$env"
  '';
in
{
  services.vaultwarden = {
    enable = true;
    dbBackend = "sqlite";
    config = {
      # Caddy and the health probe reach it on the stack's address.
      ROCKET_ADDRESS = "0.0.0.0";
      ROCKET_PORT = port;
      # Accounts come from an invitation on the admin page, or through the
      # OIDC provider when it is set.
      SIGNUPS_ALLOWED = false;
      # Live sync for the web vault and the apps, on the same port, at
      # /notifications/hub.
      ENABLE_WEBSOCKET = true;
      # Caddy passes the client's address on in this header.
      IP_HEADER = "X-Forwarded-For";
    };
  };

  systemd.services.vaultwarden.serviceConfig = {
    RuntimeDirectory = "vaultwarden";
    ExecStartPre = [ "+${startEnv}" ];
    EnvironmentFile = [ "-/run/vaultwarden/start.env" ];
  };

  systemd.services.vaultwarden-dump = {
    description = "Copy Vaultwarden's database for a backup";
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = dumpDb;
    };
  };

  # sqlite3 for a restore, and vaultwarden for `vaultwarden hash`, which
  # makes an Argon2 hash of an admin token.
  environment.systemPackages = [
    pkgs.sqlite
    config.services.vaultwarden.package
  ];
}
