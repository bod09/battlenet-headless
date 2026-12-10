# Development

How the image is put together and kept current. For what was learned on the way, see [findings.md](findings.md).

## Why Wine/Proton and not native

- Blizzard ships no Linux client and the game is closed source. Porting or modifying the client, or writing a custom client for Blizzard's servers, breaks the terms and gets accounts banned (Warden). Not an option.
- Wine/Proton with DXVK (DX11) or vkd3d-proton (DX12) runs it at near-native speed with the client unmodified, which is how people play Blizzard's games on a Linux desktop. Blizzard does not support it officially. That is the route.

## Prior art

- games-on-whales/gow PR #352: a Battle.net image for their Wolf streaming server (Moonlight, not a browser). Source of several fixes used here: the open-files limit, the stale Agent file, the Battle.net config defaults.
- St4NNi/wow-docker: WoW-specific, draws on the host's own display, so desktop only.
- fdu/docker-battlenet (2021), thisSIDEofRANDOM/docker-bnet (2018): abandoned.
- Steam-Headless/docker-steam-headless: noVNC web desktop plus Sunshine.

## Stack

What each part is and what it is for, from the browser inwards.

| Part | What it does here |
| --- | --- |
| Your browser | Shows the stream and sends mouse, keyboard and gamepad input back. Video is decoded with the browser's WebCodecs API, which only works over HTTPS (or on localhost). |
| [Selkies](https://github.com/selkies-project/selkies) 2.3 | The piece that makes it work in a browser. It serves the web page on ports 3000 (HTTP) and 3001 (HTTPS), carries video, sound and input over a WebSocket, and handles the web login, clipboard and virtual gamepads. |
| pixelflux (part of Selkies) | Captures the screen and encodes it as H.264 on the GPU (VA-API on Intel and AMD, NVENC on Nvidia), on the same GPU that renders the game. |
| pcmflux (part of Selkies) | Captures the sound from PulseAudio and encodes it as Opus. |
| Selkies' Wayland compositor and Xwayland | The screen inside the container: a headless display with no monitor attached, 1920x1080 unless `RESOLUTION` says otherwise. Wine's windows run on Xwayland. |
| [linuxserver baseimage-selkies](https://github.com/linuxserver/docker-baseimage-selkies) (Debian trixie) | The base image: packages all of the above with an init system, the `abc` user and the `/config` volume layout. |
| Mesa | The GPU drivers in the container, for Intel and AMD: Vulkan for the game and VA-API for the video encoder. They talk to the host's kernel driver through `/dev/dri`. Nvidia's equivalents come from the host (see [gpu.md](gpu.md)). |
| [GE-Proton](https://github.com/GloriousEggroll/proton-ge-custom) 11-17 | Runs the Windows programs. It is Wine plus DXVK (DirectX 11 to Vulkan) and vkd3d-proton (DirectX 12 to Vulkan). Run directly, without the Steam runtime sandbox. |
| Wine virtual desktop | One fixed-size window that holds every Battle.net and game window, so the streaming layer has a single window to show. |
| Battle.net and the games | Blizzard's own launcher and game clients, unmodified. Installed at first start into `/config`, never part of the image. |
| [WowUp CF](https://github.com/WowUp/WowUp.CF) (optional) | Addon manager. The Windows build, in the same Wine prefix as Battle.net, so it reads Battle.net's own list of installed games. Downloaded at first start into `/config`, not part of the image. |
| [oauth2-proxy](https://github.com/oauth2-proxy/oauth2-proxy) 7.15 (only with `AUTH=oidc`) | The OIDC login. Answers on the published port, sends visitors to the identity provider, and passes only signed-in users on to Selkies. |
| [Apprise](https://github.com/caronc/apprise) (only with `NOTIFY_URLS`) | Sends the notifications, to whichever service the address names. Debian's package. |
| `root/opt/bnet/start.sh` | The glue: creates the Wine prefix, installs Battle.net, starts it, and starts it again if it exits. |
| Docker Compose | Runs the container on the server with the GPU device, the two storage folders and a restart policy. |
| GitHub Actions and ghcr.io | Build the image from this repository and host it, so the server only pulls. |

## Licences

The files in this repository are under [GPL-3.0](../LICENSE). The image is built from other projects, unmodified, each under its own licence:

| Part | Licence |
| --- | --- |
| linuxserver baseimage-selkies | GPL-3.0 |
| Selkies, pixelflux, pcmflux | MPL-2.0 |
| GE-Proton | BSD-3-Clause for Proton's own code. It bundles Wine (LGPL-2.1), DXVK (zlib) and vkd3d-proton (LGPL-2.1). |
| oauth2-proxy | MIT |
| Debian packages, Mesa among them | each its own, in `/usr/share/doc/*/copyright` in the image |

Not in the image: WowUp CF (GPL-3.0) is downloaded at first start, Nvidia's libraries come from the host, and Battle.net and the games are Blizzard's, installed by the user under Blizzard's terms.

## Layout

- `Dockerfile`: linuxserver Selkies base (Debian trixie) plus pinned GE-Proton.
- `root/opt/bnet/start.sh`: creates the prefix, installs Battle.net on first start, then keeps it running. Also installs and updates WowUp.
- `root/custom-cont-init.d/20-auth.sh`, `root/etc/s6-overlay/s6-rc.d/svc-oauth2-proxy`: the `AUTH` modes and the sign-in proxy.
- `root/custom-cont-init.d/10-select-gpu.sh`: the `GPU_PCI` setting, for hosts with more than one GPU.
- `root/custom-cont-init.d/15-intel-compression.sh`, `root/opt/bnet/gpu-buffer-check.py`: finds a Mesa bug on newer Intel GPUs by measuring it and switches render compression off for the streaming server (see [workarounds.md](workarounds.md)).
- `root/custom-cont-init.d/10-resolution.sh`: the `RESOLUTION` setting.
- `root/custom-cont-init.d/10-nvidia.sh`: checks that the Nvidia Container Toolkit did its part and repairs one path.
- `root/opt/bnet/healthcheck.sh`: the health check.
- `root/custom-cont-init.d/30-notify.sh`, `root/etc/s6-overlay/s6-rc.d/svc-notify`, `root/opt/bnet/notify.py`: notifications. The first stores the `NOTIFY_URLS` addresses where only root reads them, the service follows Battle.net's log, and the events `start.sh` leaves for it, and sends through Apprise.
- `tools/bnet-session.c`: the one Windows program the image adds, built in a stage of the Dockerfile. Keeps the Wine desktop open and gives new windows the keyboard (see [findings.md](findings.md)).
- `root/opt/bnet/clipboard-to-wine.sh`: passes text arriving from the browser on to Wine.
- `root/usr/share/selkies/web/bnet-clipboard.js`, `bnet-input.js`: two small scripts added to the Selkies page: clipboard sync, and game input (mouse capture, held keys, scroll wheel).
- `root/custom-cont-init.d/10-games.sh`, `root/opt/bnet/install-path.py`: make the games folder writable and make drive `D:` Battle.net's default install location.
- `root/opt/bnet/mklnk.py`: writes a Windows shortcut file, for the WowUp Start menu entry.
- `root/opt/bnet/wowup-window.py`: stores a window size for WowUp in its preferences.
- `compose.yaml`: the Docker Compose setup, with every setting in it.
- `docs/`: setup guides, the findings from development, and [workarounds.md](workarounds.md): every fix carried for another project's problem, with its upstream report.
- `.github/workflows/build.yml`: builds the image, pushes it from `main`, and makes a release from a version tag.
- `.github/ISSUE_TEMPLATE/`, `.github/pull_request_template.md`, `SECURITY.md`: the forms for issues and pull requests, and where to report a security problem.
- `AGENTS.md`: the short version of this page for coding agents.
- `.github/workflows/updates.yml`, `scripts/check-updates.py`, `.github/dependabot.yml`: propose updates as pull requests.
- `.github/workflows/workarounds.yml`, `scripts/check-workarounds.py`: look upstream every week for a fix that makes a workaround unnecessary, and open an issue to retest it ([workarounds.md](workarounds.md)).
- `scripts/build.sh`, `scripts/run-local.sh`: build and run on the desktop with Podman.

## Staying up to date

Nothing in the image floats: every outside part is pinned, and GitHub proposes each update as a pull request. Releases wait a week before they are proposed, so one that gets pulled or patched in its first days never lands here. Nothing merges by itself.

| Part | Pinned by | Who proposes the update | Wait |
| --- | --- | --- | --- |
| Base image (Selkies, Debian) | digest in the `Dockerfile` | Dependabot, weekly | 7 days |
| GE-Proton | version in the `Dockerfile`, checksum checked | `updates.yml`, weekly | 7 days |
| oauth2-proxy | version in the `Dockerfile`, checksum checked | `updates.yml`, weekly | 7 days, none for a published security fix |
| Actions used by the workflows | version tag | Dependabot, weekly | 7 days |
| Debian packages (Mesa, Wine's libraries, Apprise) | Debian stable | rebuilt from scratch every Monday | Debian's own |
| Battle.net, the games | not ours | update themselves | |
| WowUp | not in the image | the container, at start and every six hours | none |

Every pull request gets the image built as a check. That proves it builds, not that the game still runs: try the built image before merging, GE-Proton updates above all. Merging to `main` publishes `latest`; the server takes it with `docker compose pull && docker compose up -d`.

## Releases

A release is a version tag on `main`:

```
git tag v1.2.3 && git push origin v1.2.3
```

The build workflow then publishes the image as `1.2.3` and makes the release page with the changes since the last one. `latest` is not moved by a tag: it always follows `main`. Tag a commit only after its `latest` image has been tried with a real game.

## Development notes

- First deployment target: TrueNAS 25.10 with an Intel Arc B580 (xe driver), run with Docker Compose. The container shares the host kernel, so the GPU's kernel driver is the host's: check that `/dev/dri/renderD*` exists there.
- Local testing: rootless Podman on a Radeon iGPU, with `scripts/build.sh` and `scripts/run-local.sh`. `GPU_DRIVER=xe scripts/run-local.sh` picks another GPU by kernel driver, and `RUN_EXTRA` passes more options to Podman.
- Big files and test output go in `data/` and `test-output/` (ignored by git).
