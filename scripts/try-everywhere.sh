#!/usr/bin/env bash
# Only for this fork: starts the packed program on several distributions, each in a container.
#
#   scripts/try-everywhere.sh <folder with the downloads> <folder for the reports>
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
dist=$(cd "$1" && pwd)
report=$(cd "$2" && pwd)
failed=()
for image in ubuntu:22.04 ubuntu:24.04 debian:13 fedora:latest archlinux:latest; do
  echo "::group::$image"
  out=$report/${image/:/-}
  mkdir "$out"
  args=()
  # Mesa 23, the CPU driver of Ubuntu 22.04, shows see-through X11 windows black. Without
  # Composite there are none, and Mystify opens an ordinary window.
  if [ "$image" = ubuntu:22.04 ]; then args=(-e 'XVFB_ARGS=-extension Composite'); fi
  docker run --rm -v "$dist:/dist:ro" -v "$tools:/tools:ro" -v "$out:/report" "${args[@]}" "$image" \
    sh -c '/tools/test-linux-needs.sh && /tools/test-linux.sh /dist /report' || failed+=("$image")
  echo "::endgroup::"
done
echo "Failed on: ${failed[*]:-none}" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "${#failed[@]}" = 0 ]
