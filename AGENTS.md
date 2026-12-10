# Notes for coding agents

Battle.net and its games in a GPU container, streamed to a browser. The image is a linuxserver Selkies base plus GE-Proton and a handful of shell scripts. [docs/development.md](docs/development.md) explains every part and lists the files; read its Stack and Layout sections first.

## Build and run

```
scripts/build.sh        # builds localhost/battlenet-headless:dev with Podman, log in test-output/
scripts/run-local.sh    # runs it as container battlenet-dev, data in ./data
```

- `GPU_DRIVER=xe scripts/run-local.sh` picks the GPU by kernel driver (default `amdgpu`).
- `RUN_EXTRA="-e AUTH=none" scripts/run-local.sh` passes more options to Podman. The stream is then at `http://localhost:3000`.
- The build takes minutes and downloads GE-Proton. Run it in the background.
- `podman logs battlenet-dev`: lines between `****` are this image's own notices.
- A picture of the desktop inside: `podman exec -u abc battlenet-dev sh -c 'DISPLAY=:0 xwd -root -silent' > shot.xwd`.

There is no test suite. A change is tested by building the image, running it and looking: the log notices, `podman inspect --format '{{.State.Health.Status}}' battlenet-dev`, and the picture.

## Rules

- **Test the real thing.** CI only proves that the image builds. A change to start-up, the GPU scripts, login or input has to be run before it is called done. Say what was run and what was not; [docs/findings.md](docs/findings.md) keeps that record, including what is still untested.
- **Docs move with the code.** A new or changed setting goes into `compose.yaml`, [docs/settings.md](docs/settings.md) and the guide it belongs to, in the same change. Commands and outputs shown in the docs are real ones, not written from memory.
- **Workarounds are tracked.** A fix for a problem in Selkies, Wine, the base image or any other part gets a row in [docs/workarounds.md](docs/workarounds.md) in the same change: what it does, where it is, the upstream report if there is one, and the test that shows it is still needed. If upstream can announce its end (a fix reaching the base image, a report being resolved), it also gets an entry in `scripts/check-workarounds.py`.
- **Fail closed.** A wrong login setting locks the container (see `lock()` in `root/custom-cont-init.d/20-auth.sh`); it never falls back to an open stream. Keep it that way.
- **Nothing of Blizzard's and nothing of Nvidia's in the image.** Battle.net installs itself at first start into `/config`. Nvidia's libraries come from the host. The launcher and the game clients are never modified.
- **No secrets in the repository or the log.** `.env` and `data/` are ignored by git. Do not print `PASSWORD` or the OIDC secret.
- **Pinned parts change through pull requests.** The base image digest, GE-Proton and oauth2-proxy are pinned in the `Dockerfile` and updated by `.github/workflows/updates.yml` and Dependabot. Do not bump them in passing.
- **`compose.yaml` stays short.** One line per setting with at most a short comment after it. Explanations go in `docs/`.
- **Issues and pull requests show the thing.** A pull request follows `.github/pull_request_template.md`: the linked issue, what was run, and for anything visible a picture of the problem and of the fix. When working from an issue, reproduce it first with the reporter's steps and settings.
- **Large files and test output** go in `data/` and `test-output/`, both ignored by git.

## Where things are

| To change | Look at |
| --- | --- |
| What happens at container start | `root/custom-cont-init.d/` (run in name order) |
| Starting Battle.net, the prefix, WowUp | `root/opt/bnet/start.sh` |
| Login modes | `root/custom-cont-init.d/20-auth.sh`, `root/etc/s6-overlay/s6-rc.d/svc-oauth2-proxy/` |
| GPU choice, Nvidia, the Intel compression workaround | `root/custom-cont-init.d/10-select-gpu.sh`, `10-nvidia.sh`, `15-intel-compression.sh` |
| Mouse, keyboard and clipboard in the browser | `root/usr/share/selkies/web/` |
| Notifications | `root/opt/bnet/notify.py`, `root/custom-cont-init.d/30-notify.sh` |
| The Windows helper | `tools/bnet-session.c` |
| Image build and releases | `.github/workflows/build.yml` |
