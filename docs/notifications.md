# Notifications

The container can tell you when it needs you. It sends through [Apprise](https://github.com/caronc/apprise), so the message can go to Pushover, ntfy, Gotify, Discord, Telegram, email and many more. Off unless `NOTIFY_URLS` is set.

## Setting it up

Put the address of your service in `compose.yaml`. Apprise's wiki has the form for [every service](https://github.com/caronc/apprise/wiki#notification-services). For Pushover it is your user key and an application token:

```yaml
    environment:
      NOTIFY_URLS: "pover://USER_KEY@APP_TOKEN"
```

Several addresses go in the one setting, separated by commas or spaces. `NOTIFY_URLS_FILE` names a file holding them, for a Docker secret.

Recreate the container (`docker compose up -d`), then send a test message:

```bash
docker exec battlenet /opt/bnet/notify.py --test
```

The log line says whether it went out. The message itself is the proof that the address is right.

## What is reported

| Name | When | Message |
| --- | --- | --- |
| `signin` | Battle.net has been open for two minutes and nobody is signed in. Once, until someone signs in. | Battle.net needs signing in |
| `update` | Battle.net finished updating a game, or itself. | World of Warcraft was updated |
| `update` | An update has been pending for three minutes without starting. | An update for World of Warcraft is waiting |
| `game` | A game is no longer running: closed by the player, or crashed. The two are not told apart. | World of Warcraft was closed |

`NOTIFY_EVENTS` picks from the names, comma separated, for example `signin,update`. Left out, everything is reported.

Nothing here is specific to one game. Sign-in and updates are read from Battle.net's own log, where every game is "a product" with the same lines, and a game's name is the folder it is installed in.

## Good to know

- The addresses hold access tokens. They are kept in a file only root can read and removed from the environment of the session, so Battle.net, the games and their addons cannot see them. They are never written to the log.
- A game counts as closed about ten seconds after its last program is gone, the same moment Battle.net is started again.
- Whether the container is up and healthy is not reported. Docker's health status says that (`docker ps`), and a monitor outside the container, such as Uptime Kuma, is the right thing to watch it: a stopped container or a server that is down cannot send anything itself.
- A mistake in `NOTIFY_URLS` or `NOTIFY_EVENTS` turns notifications off and says so in the log (lines starting with `**** notify:`). It does not lock the container.
