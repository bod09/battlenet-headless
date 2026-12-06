#!/bin/bash
# Runs the image on this desktop with rootless Podman for testing.
#
# GPU: picks the first GPU using the given kernel driver (default amdgpu, the
# integrated Radeon) and selects it by PCI address, the same way compose.yaml
# does with GPU_PCI. Use another with: GPU_DRIVER=xe scripts/run-local.sh
#
# Data lives in ./data (ignored by git). The web login for this local test is
# in ./.env (ignored by git, not used by compose.yaml), created on
# the first run. Open https://localhost:3001 and accept the self-signed
# certificate, or http://localhost:3000 (browsers treat localhost as secure).
# Extra podman options can be passed in RUN_EXTRA.
set -euo pipefail
cd "$(dirname "$0")/.."

driver="${GPU_DRIVER:-amdgpu}"
pci=""
for d in /sys/class/drm/renderD*; do
    if [ "$(basename "$(readlink -f "$d/device/driver")")" = "$driver" ]; then
        pci=$(basename "$(readlink -f "$d/device")")
        break
    fi
done
if [ -z "$pci" ]; then
    echo "no GPU found for driver '$driver'" >&2
    exit 1
fi
echo "GPU: $pci ($driver)"

if [ ! -f .env ]; then
    umask 077
    printf 'CUSTOM_USER=bnet\nPASSWORD=%s\n' "$(head -c 18 /dev/urandom | base64 | tr -d '/+=')" > .env
    echo "created .env with a new web login"
fi

mkdir -p data/config data/games

podman rm -f battlenet-dev > /dev/null 2>&1 || true
exec podman run -d --name battlenet-dev \
    --env-file .env \
    -e TZ="$(timedatectl show -p Timezone --value 2>/dev/null || echo UTC)" \
    -e GPU_PCI="$pci" \
    ${RUN_EXTRA:-} \
    --device /dev/dri \
    --shm-size 2g \
    --ulimit nofile=524288:524288 \
    -v "$PWD/data/config:/config:Z" \
    -v "$PWD/data/games:/games:Z" \
    -p 127.0.0.1:3001:3001 \
    -p 127.0.0.1:3000:3000 \
    localhost/battlenet-headless:dev
