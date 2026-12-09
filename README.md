# battlenet-headless

Battle.net and its games in a Docker container with a GPU, played from a web browser.

- Battle.net installs itself on the first start. The login and the games live in two folders on the server and survive updates.
- The game is drawn and the stream is encoded on the same GPU: Intel, AMD or Nvidia.
- Login to the stream by password or by single sign-on (OIDC).
- Optional [WowUp](https://github.com/WowUp/WowUp.CF) addon manager for World of Warcraft, kept up to date.
- No Blizzard files in the image, and the launcher and game clients are unmodified.

Tested with World of Warcraft at 1080p and 60 fps on an Intel Arc B580.

![World of Warcraft running in the container](docs/images/game.jpg)

![Battle.net in the container, with the account and friends panel blurred](docs/images/launcher.jpg)

## Requirements

- A Linux server with Docker and Docker Compose.
- An Intel, AMD or Nvidia GPU with its driver working on the server. Nvidia also needs the Nvidia Container Toolkit ([GPU](docs/gpu.md)).
- A browser on the computer you play from. Chromium based browsers are the tested ones, and the only ones with copy and paste.

## Quick start

1. In [compose.yaml](compose.yaml), set the two folders and the password.
2. `docker compose up -d`
3. Open `https://SERVER:3001`, accept the self-signed certificate, and log in to Battle.net.

`latest` is the newest build. To stay on one version, name a [release](https://github.com/bod09/battlenet-headless/releases) in the `image` line.

## Guides

| | |
| --- | --- |
| [Setup](docs/setup.md) | First start, the two folders, the port, updating, health and logs. |
| [GPU](docs/gpu.md) | Intel and AMD, choosing between several GPUs, Nvidia. |
| [Login](docs/login.md) | Password, OIDC, and running behind a reverse proxy. |
| [Games and addons](docs/games.md) | Installing, bringing a game you already have, addons, WowUp. |
| [Notifications](docs/notifications.md) | A message when Battle.net needs signing in, or a game was updated or closed. |
| [Settings](docs/settings.md) | Every setting, and running your own programs in the container. |
| [Troubleshooting](docs/troubleshooting.md) | What the log says and what to do about it. |

## How it works

[Selkies](https://github.com/selkies-project/selkies) streams a desktop to the browser, on linuxserver's [baseimage-selkies](https://github.com/linuxserver/docker-baseimage-selkies). [GE-Proton](https://github.com/GloriousEggroll/proton-ge-custom) runs Battle.net and the games in that desktop. Battle.net and the games run unmodified, the way they do for people who play on a Linux desktop through Wine or Proton.

| | |
| --- | --- |
| [Development](docs/development.md) | Every part, the files in this repository, how updates and releases are handled. |
| [Findings](docs/findings.md) | What was learned on the way, and how each thing was tested. |
| [Workarounds](docs/workarounds.md) | The fixes carried for problems in other projects, with their upstream reports. |
| [AGENTS.md](AGENTS.md) | The short version for coding agents. |

## Known limits

- Battle.net sometimes asks for its password again after a game is closed. Blizzard's servers decide that, and there is no fix yet ([Troubleshooting](docs/troubleshooting.md#battlenet-asks-for-the-password-again)).
- Gamepads are untested.
- On Nvidia, Battle.net and Vulkan are tested, a game is not yet.
- One session at one fixed size (`RESOLUTION`), which is also the game's resolution.

## Contributing

Bugs and ideas go to [Issues](https://github.com/bod09/battlenet-headless/issues), which has a form for each. Security problems go through the private form in [SECURITY.md](SECURITY.md). A pull request says what was run, and shows the fix where there is something to see.

## Not affiliated with Blizzard

This project is not made, endorsed or supported by Blizzard Entertainment. Battle.net, World of Warcraft and the other game names are Blizzard's trademarks. Blizzard does not support running its games on Linux, so use this at your own risk and under Blizzard's terms.

## Licence

[GPL-3.0](LICENSE) for the files in this repository. The image also contains other projects under their own licences, listed in [Development](docs/development.md#licences). Battle.net and the games are Blizzard's and are not part of it.
