# Build stage: the one Windows program this image adds, bnet-session.exe (see
# tools/bnet-session.c). Only the finished program is copied into the image.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS tools
RUN apt-get update && \
    apt-get install -y --no-install-recommends gcc-mingw-w64-x86-64 && \
    rm -rf /var/lib/apt/lists/*
COPY tools/bnet-session.c /src/
RUN x86_64-w64-mingw32-gcc -O2 -s -Wall -Wextra -Werror -mwindows \
        -o /bnet-session.exe /src/bnet-session.c

# Battle.net in a browser: linuxserver's Selkies desktop base plus GE-Proton.
#
# The image holds no Blizzard files. Battle.net is installed on first start into
# the /config volume, so the image itself can be rebuilt or shared freely and the
# login and installs live only in your own storage.
#
# Debian trixie is the same generation as the Steam Linux Runtime that GE-Proton
# targets, so Proton runs here directly, without the pressure-vessel sandbox.
# That is what lets the container run with default Docker security settings.
# Pinned by digest, so a new base image (Selkies, Debian) arrives as a pull
# request from Dependabot and not silently with the next build.
FROM ghcr.io/linuxserver/baseimage-selkies:debiantrixie@sha256:8a46d5b8a7df3424f93f7a9296722d7ba02eb1e79e01a8b3a54fb05c829d2180

ARG DEBIAN_FRONTEND=noninteractive
ARG GE_PROTON_VERSION=GE-Proton11-17

# Wayland mode: Wine's windows then run on Xwayland. On the base image's default
# X server Battle.net's login page loads but draws blank. The screen is a fixed
# size (the browser scales it), which is also the resolution games run at, and
# the window manager adds no title bar because Wine's virtual desktop fills it.
# The size here is the default; RESOLUTION changes it (see 10-resolution.sh).
#
# Keys only: the page's text field over the stream is read-only, so a text
# helper of the local desktop (KDE's accents on a held key, for one) cannot
# swallow held keys. A default, not locked: the "Keys only" switch in the
# page's settings turns it off for a browser that types through an input method.
ENV TITLE="Battle.net" \
    PIXELFLUX_WAYLAND=true \
    SELKIES_MANUAL_WIDTH=1920 \
    SELKIES_MANUAL_HEIGHT=1080 \
    SELKIES_WM_DECORATIONS=false \
    SELKIES_KEYBOARD_KEYS_ONLY=true

# Libraries Proton's Wine needs when it runs outside the Steam runtime, the Mesa
# Vulkan and VA-API drivers for Intel and AMD, and small tools used for checks
# (vainfo, vulkaninfo). 32 bit copies are included because parts of Battle.net
# are 32 bit.
RUN dpkg --add-architecture i386 && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl python3 cabextract procps \
        vainfo vulkan-tools \
        intel-media-va-driver mesa-va-drivers \
        mesa-vulkan-drivers mesa-vulkan-drivers:i386 \
        libvulkan1 libvulkan1:i386 \
        libgl1 libgl1:i386 libglx-mesa0:i386 libgl1-mesa-dri libgl1-mesa-dri:i386 \
        libegl1 libegl1:i386 \
        libfreetype6 libfreetype6:i386 \
        libfontconfig1 libfontconfig1:i386 \
        libgnutls30t64 libgnutls30t64:i386 \
        libx11-6 libx11-6:i386 libxext6 libxext6:i386 \
        libxcursor1 libxcursor1:i386 libxrandr2 libxrandr2:i386 \
        libxi6 libxi6:i386 libxcomposite1 libxcomposite1:i386 \
        libxfixes3 libxfixes3:i386 libxrender1 libxrender1:i386 \
        libxinerama1 libxinerama1:i386 \
        libpulse0 libpulse0:i386 libasound2t64 libasound2t64:i386 \
        libsdl2-2.0-0 libudev1 libusb-1.0-0 && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# GE-Proton, pinned and checked against the release's own checksum file.
RUN mkdir -p /opt/proton/steam && \
    cd /tmp && \
    base="https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${GE_PROTON_VERSION}" && \
    name="${GE_PROTON_VERSION}-x86_64" && \
    curl -fsSL --retry 3 -o "${name}.tar.gz" "${base}/${name}.tar.gz" && \
    curl -fsSL --retry 3 -o "${name}.sha512sum" "${base}/${name}.sha512sum" && \
    sha512sum -c "${name}.sha512sum" && \
    tar -xzf "${name}.tar.gz" -C /opt/proton && \
    ln -s "$(ls -d /opt/proton/GE-Proton*/ | head -1)" /opt/proton/current && \
    test -f /opt/proton/current/proton && \
    rm -f "${name}.tar.gz" "${name}.sha512sum"

# 7-Zip unpacks WowUp from its installer (see root/opt/bnet/start.sh). Its own
# layer, after Proton, so adding it did not invalidate the Proton download.
RUN apt-get update && \
    apt-get install -y --no-install-recommends 7zip && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    7z | head -2

# oauth2-proxy, for AUTH=oidc: pinned and checked against the release's own
# checksum file. It runs as its own user, so the session cannot read its
# configuration.
ARG OAUTH2_PROXY_VERSION=v7.15.6
RUN cd /tmp && \
    name="oauth2-proxy-${OAUTH2_PROXY_VERSION}.linux-amd64" && \
    base="https://github.com/oauth2-proxy/oauth2-proxy/releases/download/${OAUTH2_PROXY_VERSION}" && \
    curl -fsSL --retry 3 -o "${name}.tar.gz" "${base}/${name}.tar.gz" && \
    curl -fsSL --retry 3 -o "${name}.tar.gz-sha256sum.txt" "${base}/${name}.tar.gz-sha256sum.txt" && \
    sha256sum -c "${name}.tar.gz-sha256sum.txt" && \
    tar -xzf "${name}.tar.gz" && \
    install -m 0755 "${name}/oauth2-proxy" /usr/local/bin/oauth2-proxy && \
    rm -rf "${name}" "${name}.tar.gz" "${name}.tar.gz-sha256sum.txt" && \
    useradd --system --no-create-home --shell /usr/sbin/nologin oauth2proxy && \
    apt-get update && \
    apt-get install -y --no-install-recommends iproute2 && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    oauth2-proxy --version

# Apprise sends the notifications (NOTIFY_URLS, see root/opt/bnet/notify.py).
# Debian's package, so it is updated with the base image.
RUN apt-get update && \
    apt-get install -y --no-install-recommends apprise && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    python3 -c 'import apprise; print("apprise", apprise.__version__)'

COPY root/ /
COPY --from=tools /bnet-session.exe /opt/bnet/bnet-session.exe

# Serve the web client from disk (the same files Selkies embeds) with one small
# script added, which keeps the session clipboard in step with the local one.
# The build fails if the page layout changes and the script cannot be added.
ENV SELKIES_WEB_ROOT=/usr/share/selkies/web
RUN sed -i 's|<script type="module" src="selkies-core.js"></script>|&<script src="bnet-clipboard.js"></script><script src="bnet-input.js"></script>|' /usr/share/selkies/web/index.html && \
    grep -q 'bnet-clipboard.js' /usr/share/selkies/web/index.html && \
    grep -q 'bnet-input.js' /usr/share/selkies/web/index.html

# Shows in "docker ps" whether the stream and the desktop are up (see the
# script). The first start creates the Wine prefix, hence the long start
# period. Docker restarts nothing because of it.
HEALTHCHECK --interval=30s --timeout=15s --start-period=5m --retries=3 \
    CMD ["/opt/bnet/healthcheck.sh"]
