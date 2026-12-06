# Login to the stream

`AUTH` picks who may open the stream. This is the login to the stream itself, before and apart from the Battle.net login inside it.

| `AUTH` | What it does |
| --- | --- |
| `basic` | A user name and password (`CUSTOM_USER`, `PASSWORD`), asked for by the browser. |
| `oidc` | Single sign-on through an OpenID Connect provider, for example [Pocket ID](https://pocket-id.org). |
| `none` | No login. Anyone who can reach the port controls the session and the Battle.net account logged in there. |

A missing or wrong setting (no password, an unknown mode, an incomplete OIDC setup) locks the container: nothing answers on the port, `docker ps` shows it unhealthy, and the log says why. It never ends in an open stream.

## OIDC

Shown with Pocket ID; any OpenID Connect provider works the same way.

1. In the provider, create an OIDC client. Its callback address is the address you open the stream at plus `/oauth2/callback`, for example `https://SERVER:3001/oauth2/callback`.
2. In `compose.yaml`, set `AUTH: oidc`, `OIDC_ISSUER` to the provider's address, and `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET` to the client's. `CUSTOM_USER` and `PASSWORD` are not used and can go.
3. Decide who gets in. Restrict the client to a user group in the provider, or set `OIDC_ALLOWED_GROUPS` or `OIDC_ALLOWED_EMAILS` (comma separated), or both. With none of these, every user the provider knows gets in.
4. `docker compose up -d`. Opening the stream now goes to the provider first.

The log confirms it:

```
**** auth: oidc: sign-in through https://id.example.com ****
**** auth: oidc: allowed: members of: games ****
**** auth: sign-in proxy starting on port 3001 ****
```

- A signed-in browser stays signed in for `OIDC_SESSION_HOURS` (24 unless set).
- `https://SERVER:3001/oauth2/sign_out` signs a browser out.
- Recreating or restarting the container signs everyone out.
- Someone who signs in but is not in an allowed group gets a 403 page.

How it is built: [oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) answers on port 3001 and the streaming server moves to a port that only listens inside the container, so there is no way around the sign-in.

## Behind a reverse proxy

A reverse proxy in front gives the stream a name and a real certificate. The container serves HTTPS with its self-signed certificate, so the proxy has to connect over HTTPS and accept that certificate. With Caddy:

```
games.example.com {
    reverse_proxy https://SERVER_IP:3001 {
        transport http {
            tls_insecure_skip_verify
        }
    }
}
```

A plain `reverse_proxy SERVER_IP:3001` fails with "Client sent an HTTP request to an HTTPS server".

With `AUTH: oidc`, also set `OIDC_REDIRECT_URL: https://games.example.com/oauth2/callback` and register that same address as the callback at the provider.
