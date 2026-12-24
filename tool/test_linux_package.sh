#!/bin/bash
# Installs the finished .deb package in a clean system, checks that it brings
# every library, and starts the app. Needs Docker. Another system can be named,
# such as debian:13.
set -euo pipefail
cd "$(dirname "$0")/.."

docker run --rm -v "$PWD/dist:/dist:ro" "${1:-ubuntu:24.04}" \
  bash -euc '
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -qq --no-install-recommends \
    /dist/Project-VortexQ8-Linux.deb > /dev/null

  # Vulkan is only needed for a graphics chip.
  missing=$(ldd /opt/project-vortexq8/lib/*.so | grep "not found" |
    grep -v libvulkan || true)
  # The window looks for these when it opens.
  for library in libEGL.so.1 libGL.so.1 libGLESv2.so.2; do
    ldconfig -p | grep -q "$library" || missing+=" $library"
  done
  if [ -n "$missing" ]; then
    echo "The package does not bring: $missing"
    exit 1
  fi

  apt-get install -qq xvfb xauth > /dev/null
  useradd --create-home sam
  status=0
  su sam -c "timeout 15 xvfb-run project-vortexq8" &> /tmp/app.log || status=$?
  cat /tmp/app.log
  # 124 means that the app was still running at the end.
  if [ $status != 124 ] || grep -qi "could not start\|unhandled" /tmp/app.log ||
    [ ! -f /home/sam/.local/share/com.vortexq8.app/settings.hive ]; then
    echo "The app did not start."
    exit 1
  fi
  echo "The package works."
'
