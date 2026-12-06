#!/bin/bash
# Sets up who may open the stream, from AUTH:
#
#   basic  a user name and password, checked by the streaming server itself
#          (CUSTOM_USER and PASSWORD). The default.
#   oidc   single sign-on through an OpenID Connect provider such as Pocket ID.
#          oauth2-proxy answers on the published port and only passes signed-in
#          users through. The streaming server moves to a loopback-only port,
#          so there is no way around the proxy from outside the container.
#   none   no login at all. Only for a network where everyone who can reach
#          the port may use the session.
#
# Anything wrong with the settings locks the container: the streaming server
# is bound to loopback and nothing answers on the published port. A mistake
# must never end in an open stream.

ENVDIR=/run/s6/container_environment
PROXYDIR=/run/oauth2-proxy
say() { echo "**** auth: $* ****"; }

setenv() { printf '%s' "$2" > "$ENVDIR/$1"; }
dropenv() { rm -f "$ENVDIR/$1"; }

lock() {
    echo "**** ERROR: $* ****"
    echo "**** LOCKED: nothing is served until this is fixed ****"
    setenv SELKIES_ADDR 127.0.0.1
    setenv CUSTOM_PORT 3900
    setenv CUSTOM_HTTPS_PORT 3901
    dropenv PASSWORD
    setenv SELKIES_ENABLE_BASIC_AUTH false
    rm -rf "$PROXYDIR"
    exit 0
}

rm -rf "$PROXYDIR"
mode=$(printf '%s' "${AUTH:-basic}" | tr '[:upper:]' '[:lower:]')

# The provider's secret is only for the proxy. Take it out of the environment
# that the session (Wine, the games, their addons) inherits.
secret="${OIDC_CLIENT_SECRET:-}"
if [ -z "$secret" ] && [ -n "${OIDC_CLIENT_SECRET_FILE:-}" ]; then
    secret=$(cat "$OIDC_CLIENT_SECRET_FILE" 2>/dev/null)
fi
dropenv OIDC_CLIENT_SECRET

# A mistake found in another setting (see 10-resolution.sh) gets the same
# answer as a mistake here.
[ -s /run/bnet-lock ] && lock "$(cat /run/bnet-lock)"

case "$mode" in
basic)
    [ -n "${PASSWORD:-}" ] || lock "AUTH=basic needs PASSWORD"
    say "basic: user name and password"
    ;;
none)
    dropenv PASSWORD
    setenv SELKIES_ENABLE_BASIC_AUTH false
    say "none: NO LOGIN. Anyone who can reach the port controls the session"
    ;;
oidc)
    issuer="${OIDC_ISSUER:-}"
    issuer="${issuer%/}"
    [[ "$issuer" =~ ^https?://[A-Za-z0-9._~:/?#@!\&=+%-]+$ ]] || lock "AUTH=oidc needs OIDC_ISSUER, the provider's address, for example https://id.example.com"
    [ -n "${OIDC_CLIENT_ID:-}" ] || lock "AUTH=oidc needs OIDC_CLIENT_ID"
    [ -n "$secret" ] || lock "AUTH=oidc needs OIDC_CLIENT_SECRET (or OIDC_CLIENT_SECRET_FILE)"
    hours="${OIDC_SESSION_HOURS:-24}"
    [[ "$hours" =~ ^[0-9]+$ ]] && [ "$hours" -ge 1 ] || lock "OIDC_SESSION_HOURS must be a whole number of hours"
    if [ -n "${OIDC_REDIRECT_URL:-}" ]; then
        [[ "$OIDC_REDIRECT_URL" =~ ^https://[A-Za-z0-9._~:/-]+/oauth2/callback$ ]] || lock "OIDC_REDIRECT_URL must look like https://HOST:PORT/oauth2/callback"
    fi

    # The streaming server: loopback only, no login of its own, out of the way
    # of the published port.
    setenv SELKIES_ADDR 127.0.0.1
    setenv CUSTOM_PORT 3900
    setenv CUSTOM_HTTPS_PORT 3901
    dropenv PASSWORD
    setenv SELKIES_ENABLE_BASIC_AUTH false

    install -d -m 0700 -o oauth2proxy -g oauth2proxy "$PROXYDIR"
    # Written by a program, not by pasting values into a template, so that no
    # setting can break out of its quotes.
    OIDC_SECRET_VALUE="$secret" OIDC_ISSUER_VALUE="$issuer" OIDC_HOURS="$hours" python3 - "$PROXYDIR" <<'PY' || lock "could not write the proxy configuration"
import base64, json, os, sys

out = sys.argv[1]
env = os.environ
q = json.dumps  # a JSON string is a valid TOML basic string


def items(name):
    return [v.strip() for v in env.get(name, "").split(",") if v.strip()]


groups, emails = items("OIDC_ALLOWED_GROUPS"), items("OIDC_ALLOWED_EMAILS")
lines = [
    'provider = "oidc"',
    f"oidc_issuer_url = {q(env['OIDC_ISSUER_VALUE'])}",
    f"client_id = {q(env['OIDC_CLIENT_ID'])}",
    f"client_secret = {q(env['OIDC_SECRET_VALUE'])}",
    'code_challenge_method = "S256"',
    'scope = "openid profile email groups"',
    'oidc_groups_claim = "groups"',
    # Whether the provider marks an address as verified is not what decides
    # access here: the provider's own user list, and the groups and addresses
    # below, do.
    "insecure_oidc_allow_unverified_email = true",
    "skip_provider_button = true",
    'upstreams = ["http://127.0.0.1:3900/"]',
    'http_address = "127.0.0.1:4180"',
    'https_address = ":3001"',
    f"tls_cert_file = {q(out + '/cert.pem')}",
    f"tls_key_file = {q(out + '/cert.key')}",
    # A new key at every start: restarting the container signs everyone out.
    f"cookie_secret = {q(base64.urlsafe_b64encode(os.urandom(32)).decode())}",
    'cookie_name = "_bnet_session"',
    "cookie_secure = true",
    "cookie_httponly = true",
    'cookie_samesite = "lax"',
    f"cookie_expire = {q(env['OIDC_HOURS'] + 'h')}",
    "request_logging = false",
    "auth_logging = true",
    "standard_logging = true",
]
if env.get("OIDC_REDIRECT_URL"):
    lines.append(f"redirect_url = {q(env['OIDC_REDIRECT_URL'])}")
if groups:
    lines.append("allowed_groups = [" + ", ".join(q(g) for g in groups) + "]")
if emails:
    with open(out + "/emails", "w") as f:
        f.write("\n".join(emails) + "\n")
    lines.append(f"authenticated_emails_file = {q(out + '/emails')}")
else:
    lines.append('email_domains = ["*"]')

fd = os.open(out + "/oauth2-proxy.cfg", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as f:
    f.write("\n".join(lines) + "\n")
PY
    chown -R oauth2proxy:oauth2proxy "$PROXYDIR"
    chmod 0600 "$PROXYDIR"/*
    who="everyone the provider signs in for this client"
    [ -n "${OIDC_ALLOWED_GROUPS:-}" ] && who="members of: ${OIDC_ALLOWED_GROUPS}"
    [ -n "${OIDC_ALLOWED_EMAILS:-}" ] && who="$who; addresses: ${OIDC_ALLOWED_EMAILS}"
    say "oidc: sign-in through $issuer"
    say "oidc: allowed: $who"
    ;;
*)
    lock "AUTH must be basic, oidc or none (got '$mode')"
    ;;
esac
