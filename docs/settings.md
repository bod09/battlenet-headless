# Settings

Everything under `environment` in `compose.yaml`. Changing one needs `docker compose up -d` to recreate the container.

| Setting | Default | What it is |
| --- | --- | --- |
| `PUID`, `PGID` | 911 | The user and group the session runs as, and the owner of the two folders. |
| `TZ` | `Etc/UTC` | Time zone, for example `Europe/London`. |
| `AUTH` | `basic` | Who may open the stream: `basic`, `oidc` or `none`. See [login.md](login.md). |
| `CUSTOM_USER` | `abc` | User name for `basic`. |
| `PASSWORD` | none | Password for `basic`. Required with it. |
| `OIDC_ISSUER` | none | The provider's address. Required with `oidc`. |
| `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET` | none | The client created at the provider. Required with `oidc`. |
| `OIDC_ALLOWED_GROUPS` | everyone | Groups that get in, comma separated. |
| `OIDC_ALLOWED_EMAILS` | everyone | Addresses that get in, comma separated. |
| `OIDC_SESSION_HOURS` | 24 | Hours before a signed-in browser has to sign in again. |
| `OIDC_REDIRECT_URL` | worked out from the browser's address | The public callback address, behind a reverse proxy. |
| `RESOLUTION` | `1920x1080` | Size of the stream and of the desktop inside, so also the resolution of a fullscreen game. From 640x480 to 7680x4320. The browser scales the picture to its window. |
| `GPU_PCI` | the first GPU | Which GPU to use, by PCI address. See [gpu.md](gpu.md). |
| `WOWUP` | `false` | `"true"` adds the WowUp addon manager. See [games.md](games.md). |
| `NOTIFY_URLS` | none | Where notifications go: one or more [Apprise](https://github.com/caronc/apprise/wiki) addresses, comma separated. Empty means none are sent. See [notifications.md](notifications.md). |
| `NOTIFY_URLS_FILE` | none | A file holding the addresses, for a Docker secret. |
| `NOTIFY_EVENTS` | everything | What is reported: any of `signin`, `update`, `game`, comma separated. |

A value that cannot be used for `AUTH`, the login settings or `RESOLUTION` locks the container: nothing is served and the log says what is wrong.

The other lines of `compose.yaml`:

- `hostname`: the computer name the Windows programs see. Without it the name is the container's id, which changes every time the container is recreated.
- `shm_size`: shared memory, which the base image asks for.
- `ulimits`: the open-files limit. Wine and Battle.net need far more than the usual 1024.
- `devices`: the GPU. See [gpu.md](gpu.md).

## Your own programs in the container

A script mounted as a single file under `/custom-services.d/` is run as a service when the container starts, and started again if it stops:

```yaml
    volumes:
      - /path/to/my-service:/custom-services.d/my-service:ro
```

```bash
#!/usr/bin/with-contenv bash
exec s6-setuidgid abc python3 -u /config/my-script.py
```

The file must be executable. `s6-setuidgid abc` runs it as the session's user; without it the script runs as root. Its output goes to the container's log. Python 3 is in the image.

A service starts before the desktop and has no display of its own. A program that looks at or types into the session has to take `DISPLAY` from a program of the session.

## Environment for Wine and Proton

`config/bnet/bnet.env`, if it exists, is read as a shell script before Battle.net starts, for example:

```bash
export PROTON_LOG=1
```
