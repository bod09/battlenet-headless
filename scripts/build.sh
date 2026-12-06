#!/bin/bash
# Builds the image with Podman. Downloads the base image and GE-Proton (a few GB)
# on the first run. The full log goes to test-output/ on real disk.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p test-output
log="test-output/build-$(date +%Y%m%d-%H%M%S).log"
echo "build log: $log"
# Docker format, as the published image has: Podman's own format drops the
# health check.
podman build --format docker -t localhost/battlenet-headless:dev . 2>&1 | tee "$log"
