# Troubleshooting

Start with `docker ps` (healthy or not) and `docker logs battlenet 2>&1 | grep '\*\*\*\*'`, which shows this image's own notices.

## Nothing answers on the port

The container has locked itself because of a setting. The log has two lines like:

```
**** ERROR: AUTH=basic needs PASSWORD ****
**** LOCKED: nothing is served until this is fixed ****
```

Fix the setting and run `docker compose up -d`.

## Unhealthy, with "Permission denied" on the config folder

The host enforces SELinux and the folders are not labelled for the container. Add `:Z` to both volumes (see [setup.md](setup.md#before-the-first-start)).

## The page does not load

The address must start with `https://`. Plain `http://` gets no answer, or with `AUTH: oidc` the message "Client sent an HTTP request to an HTTPS server". The certificate warning that follows is expected (see [setup.md](setup.md#first-start)).

## The GPU is not used

The picture is slow or the CPU is busy, and `docker logs battlenet 2>&1 | grep -E 'Encoder|Zero-copy'` shows no hardware encoder with a browser connected. Work from the host inwards.

**1. Does the host have a driver for the card?**

```
$ lspci -k | grep -EA3 'VGA|Display'
03:00.0 VGA compatible controller: Intel Corporation Battlemage G21 [Intel Graphics]
	Kernel driver in use: xe
$ ls /dev/dri/by-path
pci-0000:03:00.0-card
pci-0000:03:00.0-render
pci-0000:0c:00.0-card
```

The card needs a `Kernel driver in use` line and a `-render` entry. A container shares the host's kernel, so a card the host's kernel does not know cannot be used from any container, whatever is in the image. Without those two, the kernel is too old for the card: update the host's system to one with a newer kernel. Intel's Arc B series, for example, needs Linux 6.12 or newer (the test server runs 6.12 with a B580), while the image's own half of the driver is new enough already.

A chip with a `-card` entry but no `-render` entry, like the server board's management chip at `0c:00.0` above, can show a console and nothing more.

**2. Is the GPU in the container?**

```
**** No GPU in the container: drawing and encoding on the CPU. Pass /dev/dri in (see docs/gpu.md). ****
```

This line in the log means the `devices` part of `compose.yaml` is missing or the host has no `/dev/dri`. Everything still works without a GPU, only far too slowly for a game.

**3. Is it the right GPU?**

With more than one, set `GPU_PCI` ([gpu.md](gpu.md#more-than-one-gpu-gpu_pci)). The log line beginning `GPU_PCI=` names the GPU and driver in use.

**4. Can it draw and encode?**

Use the render node from that log line:

```
$ docker exec -u abc -e DISPLAY=:0 battlenet vulkaninfo --summary | grep deviceName
	deviceName         = Intel(R) Graphics (BMG G21)
	deviceName         = llvmpipe (LLVM 19.1.7, 256 bits)
$ docker exec battlenet vainfo --display drm --device /dev/dri/renderD129 | grep -E 'Driver version|H264.*Enc'
vainfo: Driver version: Intel iHD driver for Intel(R) Gen Graphics - 25.2.3 ()
      VAProfileH264Main               : VAEntrypointEncSlice
      VAProfileH264High               : VAEntrypointEncSlice
      VAProfileH264ConstrainedBaseline: VAEntrypointEncSlice
```

Vulkan has to list the card itself; `llvmpipe` alone is the CPU. The second command is for Intel and AMD and has to list H264 with an `Enc` entry, which is what the stream is encoded with. (Nvidia encodes with NVENC, see below.)

A card that draws but has no encode entries is a host matter too. On Intel the usual cause is firmware the kernel could not load (`dmesg | grep -iE 'guc|huc'` on the host), which comes with the host's `linux-firmware` package: see the [media driver's notes](https://github.com/intel/media-driver#known-issues-and-limitations). This one is from Intel's documentation and other people's reports, not reproduced here.

## Games install to C: and not into the games folder

`config/bnet/logs/start.log` says why: either nothing is mounted at `/games`, or the folder is not writable for `PUID` and `PGID`.

## Battle.net asks for the password again

Blizzard's servers sometimes ask a saved login to prove itself again when Battle.net starts, most often when it comes back after a game. When that check does not pass, Battle.net drops the saved login and shows its login page. It is decided on Blizzard's side and there is no fix for it here yet; the detail is in [findings.md](findings.md). Logging in again restores it.

## Battle.net is gone while a game runs

That is intended. It closes when a game starts and comes back when the game is closed (see [games.md](games.md#when-a-game-starts)).

## "To show your cursor, press Esc" keeps appearing

It is the browser's own notice for a captured mouse, and a page cannot turn it off. In fullscreen (Ctrl+Shift+F) it appears once.

## Copy and paste does not work

It needs a Chromium based browser with clipboard access allowed for the page. Text only.

## Held keys do nothing, or type accented letters

Some on-screen keyboards and input methods on the local computer offer accented letters when a key is held, and the key then never reaches the game. The image turns on Selkies' "Keys only" setting to avoid this: the stream takes the keyboard as keys, not as text. If you need an input method to type into the stream, open the stream's side menu, then Screen Settings, and switch "Keys only" off.

## The stream turns into vertical stripes

On an Intel GPU, when a second window opens over the game or a window is translucent, and it clears when that window closes: a bug in Mesa on Intel's newest GPUs, which the image works around at start ([GPU](gpu.md)). Look for a line starting with `**** Intel GPU:` in the log. A warning there means the workaround did not take. No such line on an affected GPU means the check could not run, and `INTEL_DEBUG=noccs` under `environment` in `compose.yaml` does the same by hand, for the games as well.

## No notification arrives

Send a test message and read what it says:

```bash
docker exec battlenet /opt/bnet/notify.py --test
```

- `no addresses, nothing to do`: `NOTIFY_URLS` is empty, or the container was not recreated after it was set.
- `an address in NOTIFY_URLS was not understood`: the address is not in a form Apprise knows. Its wiki has the form for [every service](https://github.com/caronc/apprise/wiki#notification-services).
- `ERROR: could not send`: the address was understood and the service refused it or could not be reached. Check the token, and that the container can reach the internet.
- `sent: Test notification` and nothing on the phone: the service accepted it, so look there (the wrong user key, a muted device).

The lines starting with `**** notify:` in `docker logs battlenet` say what was set up at start and list every message sent since. See [notifications.md](notifications.md).

## More

[findings.md](findings.md) has the detail behind each of these, and how it was tested.
