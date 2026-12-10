# Workarounds

Everything this image carries to get around a problem in a part it is built from. Each one is extra code to keep working, so each has a reason, a place, a report where one exists, and a way to tell when it can go.

[findings.md](findings.md) has the full story of each and how it was tested. This page is the list to check when a part is updated.

## Reported upstream

When a report is closed, retest without the workaround and remove it if the problem is gone.

| Workaround | Where | Problem in | Report |
| --- | --- | --- | --- |
| Hands the foreground from Wine's taskbar to the top program window, so World of Warcraft logs in without being clicked first. | `tools/bnet-session.c` | Wine | [WineHQ 60941](https://bugs.winehq.org/show_bug.cgi?id=60941) |

## Fixed upstream, not yet in the image

These fixes are in Selkies' development builds only. The image's base carries Selkies 2.3.0, which has none of them. Remove each workaround when the base image carries a Selkies release newer than 2.3.0, after repeating the test in the last column on that image. The clipboard watcher is the exception and stays, for the reason in its row.

| Workaround | Where | Report and fix | Checked on a development build, workaround off |
| --- | --- | --- | --- |
| Drops the page's cursor-drawing requests during the image's own mouse captures, which otherwise restart the video encoder and corrupt a few frames at the end of each camera drag. | `bnet-input.js` (the part that drops `SET_NATIVE_CURSOR_RENDERING` and `p,` messages) | [selkies#695](https://github.com/selkies-project/selkies/issues/695), fixed by [`3a507c1`](https://github.com/selkies-project/selkies/commit/3a507c1efef2d6036d0106a873406c516d24bcf0) | On `d9ec049` (2026-12-08): two pointer lock and unlock cycles through the stock page: 4 cursor requests received, 0 encoder restarts (the log says "Cursor rendering changed live"). The same on 2.3.0: 4 restarts. The picture itself was not watched, the test client has no screen. |
| Watches the Wayland clipboard and takes over the X11 clipboard with each new text, so Wine stops pasting old text after a Windows program has copied something itself. | `clipboard-to-wine.sh`, started by `start.sh` | [selkies#696](https://github.com/selkies-project/selkies/issues/696), fixed by [`56bba4e`](https://github.com/selkies-project/selkies/commit/56bba4e3b4752495d6141dac55e259675292ed40) | On `d9ec049` (2026-12-08): Wine Notepad owning the clipboard, then five rounds of new local text and Ctrl+V through the stock page: all five pastes current, and the X11 clipboard owner changed at each one. The same on 2.3.0: the first text five times. **Keep this one anyway:** it also hides a race in Wine that the Selkies fix does not touch (a paste that lands within 2 ms of the clipboard changing gets old text every other time, see [findings.md](findings.md)). On `bfc7d88` (2026-12-09) with only the watcher running, 14 of 15 such pastes were current; without it, 6 of 15. |
| Keeps held keys down when a mouse capture ends. The page released every key at that moment, so walking stopped after each camera drag. | `bnet-input.js` (the part that replaces `resetKeyboard`) | [selkies#705](https://github.com/selkies-project/selkies/pull/705), our pull request, merged as [`90210ac`](https://github.com/selkies-project/selkies/commit/90210ac) | On `bfc7d88` (2026-12-09): W held, pointer lock taken and ended through the stock page: no key release at the unlock, and the release goes out when W is let go. The same on 2.3.0 and `d9ec049`: W released at the unlock. |
| Makes the page's hidden text field read-only on computers with a mouse, so the local desktop's text helpers do not swallow held keys (A, S and D with KDE's Plasma Keyboard). | `bnet-input.js` (the part that sets `readOnly`) | [selkies#697](https://github.com/selkies-project/selkies/issues/697). Our pull request [selkies#724](https://github.com/selkies-project/selkies/pull/724), merged as [`ea67bc0`](https://github.com/selkies-project/selkies/commit/ea67bc00258f009b22ea42566f8b6f2f4612879f), adds a `keyboard_keys_only` setting that does the same. | On a build of `ea67bc0` (2026-12-10, the bundle of a pull request branched from it), stock page, Plasma Keyboard on, real held keys, the setting given as `SELKIES_KEYBOARD_KEYS_ONLY`: off, A held 2 s reaches the session twice with no repeat while W repeats 36 times; on, A, S, D and W each repeat about 36 times. A value a browser stored from the page's own switch wins over the variable. When the base image carries it: set `SELKIES_KEYBOARD_KEYS_ONLY=true` as the image's default (not locked, so the switch in the page still turns it off for typing through an input method), repeat this, and drop this part. |

## Fixed in Mesa, not yet in the image

| Workaround | Where | Report and fix | Can go when |
| --- | --- | --- | --- |
| Switches Mesa's render compression off (`INTEL_DEBUG=noccs`) for the streaming server, on Intel GPUs where a check at start finds the bug. On Xe2 GPUs (Lunar Lake, Arc Battlemage) Mesa keeps the buffer the stream draws its own frames into compressed while reporting it as plain rows, and the stream turns into vertical stripes as soon as a second or a translucent window is on screen. Battle.net and the games keep compression. | `15-intel-compression.sh`, `gpu-buffer-check.py`, `start.sh` | [mesa#13729](https://gitlab.freedesktop.org/mesa/mesa/-/issues/13729), fixed by "iris: Disable compression on sharing without modifier" in Mesa 25.2.4. Debian 13 has 25.0.7. | The base image has Mesa 25.2.4 or newer. Debian 13 stays on 25.0, so that means a base image on Debian 14, or the base taking Mesa from Debian's backports (26.1.6 there passes the check on the B580). The check then passes by itself and the start log no longer has the "Intel GPU:" line, which is the sign to remove the three parts. |

## Not reported

No report exists for these. Some are worth one; the last column says what would let the workaround go.

| Workaround | Where | Problem in | Can go when |
| --- | --- | --- | --- |
| The same clipboard watcher also hides a race in Wine: a paste that lands within 2 ms of the X11 clipboard changing owner gets the previous text, every other time. Selkies sends new text and its Ctrl+V that close together when the text was copied with the stream already focused. | `clipboard-to-wine.sh` | Wine (`winex11.drv`). No report yet; WineHQ's tracker was searched on 2026-12-09 and has none for it. The nearest is [53334](https://bugs.winehq.org/show_bug.cgi?id=53334), the same lock seen from the other side. A draft is in hand. | With the watcher off, five rounds of new local text and Ctrl+V with no focus change all paste the new text into a Windows program. Today that gives `winecopy, round2, round2, round4, round4`. Details in [findings.md](findings.md). |
| Sends the local clipboard while the stream's tab is in front, not only when the browser window regains focus. | `bnet-clipboard.js` | Selkies | A copy made in another tab of the same window arrives without it, and five pastes in a row are current. |
| Sends every scroll as whole wheel steps. The page guesses wheel or touchpad and a wheel taken for a touchpad reaches the game as a fraction of a step. | `bnet-input.js` | Selkies | The wheel works every time in game without it. |
| Captures the mouse by itself while a button is held and the game has hidden its cursor. The page's gaming mode does the same but only by hand. | `bnet-input.js` | Selkies (missing feature) | The page offers this itself. |
| Runs everything in one Wine virtual desktop the size of the stream. The window manager maximises every window, which breaks Battle.net's fixed-size windows, and `SELKIES_WM_MAXIMIZE=false` had no effect. | `start.sh` | Selkies | Battle.net's windows keep their size without the virtual desktop. This also fixes the stream size, so removing it is a larger change. |
| Wayland mode (`PIXELFLUX_WAYLAND=true`). With the base image's default X server Battle.net's login page draws blank. | `Dockerfile` | base image (Xvfb) | Battle.net draws correctly on the default. |
| Links Nvidia's GBM backend into the folder this image's libgbm reads. The toolkit puts it where the host's distribution keeps it, and without it the session draws in software. | `10-nvidia.sh` | Nvidia Container Toolkit with a host and image of different distributions | The session draws on the Nvidia GPU from a Fedora host without the link. |
| Passes the whole `/dev/dri` in and picks the GPU by PCI address, removing the other GPUs' nodes. A single node passed in under another name loses hardware encoding. | `10-select-gpu.sh` | pixelflux and libva (identify the device by its kernel name) | A renamed node encodes on the GPU. The setting stays useful either way. |
| Keeps a window-less program running as the last one in the Wine desktop, so the desktop does not close when Battle.net has exited and the game quits. | `tools/bnet-session.c` | Wine (by design: a virtual desktop closes with its last program) | Not expected to change. |
| Unpacks WowUp from its installer with 7-Zip, writes its shortcuts, and does its updates. The installer exits under Wine without installing, and the app's own updater uses the same installer. | `start.sh`, `mklnk.py` | WowUp installer under Wine | The installer installs under Wine. |
| Starts WowUp with `--disable-gpu`. With GPU drawing its window stays white under Wine. | `start.sh` | Electron under Wine | The window draws without the flag. |
| Stores a window size for WowUp. On a first start it opens at its minimum size, and its edges cannot be dragged under Wine. | `wowup-window.py` | WowUp, Wine | WowUp opens at its default size and can be resized. |
| Turns off Proton's Xalia helper (`PROTON_USE_XALIA=0`). | `start.sh` | GE-Proton | Battle.net behaves the same with it on. |

## For the build only

| Workaround | Where | Problem in |
| --- | --- | --- |
| Builds in Docker's image format. Podman's own format drops the health check. | `scripts/build.sh` | Podman |

## Keeping this page right

- A new workaround gets a row in the same change, with the test that shows it is still needed.
- When a report is filed, move the row to the first table with the link.
- When a report is closed, find the fix, test a build that has it with the workaround off, and move the row to the second table with the result.
- When the base image, Selkies or GE-Proton is updated, go through the first three tables. Remove what the update makes unnecessary, after repeating its test.

## What watches upstream

`scripts/check-workarounds.py` has an entry for every row above whose end can be read from upstream: a fix reaching the base image's Selkies or Mesa, or a bug report being resolved. The "Check workarounds" workflow runs it every Monday and opens an issue in this repository when one of those happens, with what to retest. It removes nothing: a workaround only goes after its test has been repeated on a real GPU with it off.

- A row in the first three tables gets an entry in that script in the same change, or a note here on why it cannot have one.
- No entry: the clipboard watcher, which stays for the Wine race in the "Not reported" table.
- The rows under "Not reported" have nothing upstream to watch. They are retested by hand when the part they depend on is updated.
