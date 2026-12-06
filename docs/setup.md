# Setup

What `compose.yaml` does not say by itself. Every setting is listed in [settings.md](settings.md).

## Before the first start

- **Two folders.** Set the left-hand paths under `volumes`. Both must belong to the user in `PUID` and `PGID`. The container fixes the owner of the folders themselves at start, but not of files already inside them.
- **SELinux.** On a host that enforces it (Fedora, RHEL), add `:Z` to both volumes, as in `/path/to/config:/config:Z`. Without it the container cannot read the folders and stays unhealthy.
- **Login.** Set `PASSWORD`, or switch `AUTH` (see [login.md](login.md)). With `AUTH: basic` and no password the container locks itself: nothing answers on the port and the log says why.
- **GPU.** Intel and AMD work as the file is. More than one GPU, or Nvidia: see [gpu.md](gpu.md).

## First start

`docker compose up -d`, then open `https://SERVER:3001`.

- The browser warns about the certificate. It is self-signed, made by the container at first start and kept in the config folder. The address must be `https`: browsers only decode the video on a secure page.
- The first start creates the Wine prefix and runs Battle.net's installer on screen. This takes a few minutes. Later starts go straight to Battle.net.
- Log in to Battle.net in the stream. The login is kept in the config folder and survives updates.

## The port

The stream is served on port 3001, over HTTPS. Whoever can open it and get past its login controls the session, and with it the Battle.net account logged in there.

To listen on one address only, put it in front of the port: `"100.64.0.1:3001:3001"`.

For a name and a real certificate, put a reverse proxy in front (see [login.md](login.md#behind-a-reverse-proxy)).

## The two folders

| In the container | In Battle.net | What is in it |
| --- | --- | --- |
| `/config` | drive `C:` (under `bnet/pfx/drive_c`) | The Wine prefix, Battle.net, its login, WowUp, the certificate and the logs. |
| `/games` | drive `D:` | The games, one plain folder each, for example `games/World of Warcraft`. |

Battle.net offers `D:` as the place to install, so games land in the games folder. With nothing mounted at `/games` they go to `C:`, inside the config folder.

Back up the config folder to keep the login and settings. The games folder can be downloaded again.

## Updating

```
docker compose pull && docker compose up -d
```

This replaces the container. Battle.net, the login and the games are in the two folders and stay. Battle.net and the games update themselves, as on Windows.

Do it while no game is running: recreating the container closes everything in it.

`latest` is the newest build. To stay on one version until you choose to move, name a [release](https://github.com/bod09/battlenet-headless/releases) in the `image` line, as in `ghcr.io/bod09/battlenet-headless:1.0.0`.

## Health and logs

- `docker ps` shows `healthy` when the port answers and the desktop inside is running. A new container has five minutes to get there. Battle.net is not part of the check, because it exits on purpose while a game runs. Docker restarts nothing because of the result.
- `docker logs battlenet`: the container's own log. Lines between `****` are this image's notices: the GPU chosen, the stream size, the login mode, and any mistake in the settings.
- `config/bnet/logs/start.log`: when Battle.net and the desktop were started and why.
- `config/bnet/pfx/drive_c/users/steamuser/AppData/Local/Battle.net/Logs/`: Battle.net's own logs.

## Closing the browser

The session keeps running with no browser open. Battle.net, a game and anything else in it carry on, and opening the address again shows it where it is.
