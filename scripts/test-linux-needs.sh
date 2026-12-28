#!/bin/sh
# Installs what Mystify and test-linux.sh need, in an empty container of a distribution.
set -eu
if command -v apt-get > /dev/null; then
  apt-get update
  apt-get install -y --no-install-recommends libasound2-dev libvulkan1 mesa-vulkan-drivers \
    libxkbcommon-x11-0 libx11-xcb1 libxcursor1 libxi6 xvfb xdotool imagemagick weston
elif command -v dnf > /dev/null; then
  dnf install -y --setopt=install_weak_deps=False alsa-lib vulkan-loader \
    mesa-vulkan-drivers libxkbcommon-x11 libX11-xcb libXcursor libXi xorg-x11-server-Xvfb xdotool \
    ImageMagick weston diffutils tar gzip
else
  pacman -Syu --noconfirm --needed alsa-lib vulkan-icd-loader vulkan-swrast \
    libxkbcommon-x11 libx11 libxcursor libxi xorg-server-xvfb xdotool imagemagick \
    weston diffutils
fi
