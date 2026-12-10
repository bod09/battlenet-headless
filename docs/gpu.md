# GPU

One GPU does both jobs: it renders the game (Vulkan) and encodes the stream. When both happen on the same GPU the picture never passes through the CPU.

| GPU | Encoder | Tested on |
| --- | --- | --- |
| Intel | VA-API | Arc B580 (xe driver), with World of Warcraft at 1080p and 60 fps |
| AMD | VA-API | Radeon integrated graphics |
| Nvidia | NVENC | RTX 3090, driver 620.73.04, with Docker and with Podman |

## Intel and AMD

Nothing to set up. The kernel on the host has the driver and the image has the other half (Mesa). `/dev/dri` in `compose.yaml` passes the GPU in.

On Intel's newest GPUs (Lunar Lake, Arc Battlemage such as the B580) the start log has this line:

```
**** Intel GPU: this Mesa compresses the stream's own frame buffers (fixed in Mesa 25.2.4). Render compression is off for the streaming server. ****
```

That is the image working around a driver bug that would turn the stream into stripes whenever a second window is on screen ([workarounds.md](workarounds.md)). Nothing to do. Games are not slowed by it.

Pass the whole folder, as the file does. A single node passed in under another name (host `renderD129` as `renderD128`) loses hardware encoding.

## More than one GPU: `GPU_PCI`

A container that is given `/dev/dri` sees every GPU of the host, and without help the session takes the first one. That is not always the card meant for it: the list below is from the test server, where the first one belongs to the processor's own graphics and not to the Arc card.

`GPU_PCI` names the GPU to use by its PCI address, which is where the card sits on the board. Unlike the names under `/dev/dri` (`renderD128`, `renderD129`), it does not change between boots. The address is the first column of:

```
$ lspci | grep -Ei 'vga|display'
03:00.0 VGA compatible controller: Intel Corporation Battlemage G21 [Intel Graphics]
0c:00.0 VGA compatible controller: ASPEED Technology, Inc. ASPEED Graphics Family (rev 52)
11:00.0 VGA compatible controller: Advanced Micro Devices, Inc. [AMD/ATI] Granite Ridge [Radeon Graphics] (rev d1)
```

To use the Arc card here:

```yaml
      GPU_PCI: "03:00.0"
```

Keep the quotes: without them some YAML readers take the address for a number. The long form `0000:03:00.0` works too.

With it set, the game is drawn and the stream is encoded on that GPU, and the other GPUs are taken out of the container so that nothing can pick one of them. The log confirms the choice:

```
**** GPU_PCI=0000:03:00.0: rendering and encoding on /dev/dri/renderD129 (xe) ****
**** GPU nodes left in the container: card2 renderD129 ****
```

An address that has no usable GPU behind it gets a warning in the same place, and the first GPU is used.

## Nvidia

Nvidia's half of the driver has to be the same version as the driver on the host, so it cannot be in an image. The [Nvidia Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) on the host puts the host's own copy into the container at start.

On the host:

1. Nvidia driver 595.80 or newer. Older ones need kernel parameters, see the [base image's notes](https://docs.linuxserver.io/selkies/user-guide/gpu/).
2. The toolkit, installed as Nvidia's guide says, then set up for Docker: `sudo nvidia-ctk runtime configure --runtime=docker` and restart Docker.
3. `/dev/nvidia-modeset` must exist. If it does not: `sudo nvidia-modprobe --modeset`.

In `compose.yaml`, remove the `#` from the two Nvidia parts: the `/dev/nvidia-modeset` device and the `deploy` block.

The log then has:

```
**** Nvidia: host driver 620.73.04, libraries from the Nvidia Container Toolkit ****
```

and, once a browser is connected, `Zero-copy capture: ... encoded in place on NVENC`.

On a host that also has an Intel or AMD GPU, `GPU_PCI` picks between them as above.

What is tested and what is not is in [findings.md](findings.md).

## Checking that the GPU is used

With a browser connected, `docker logs battlenet 2>&1 | grep -E 'Encoder|Zero-copy'` should show a hardware encoder (`VAAPI` or `NVENC`) and a `Zero-copy capture` line. If not, [troubleshooting.md](troubleshooting.md#the-gpu-is-not-used) goes through where it can stop.
