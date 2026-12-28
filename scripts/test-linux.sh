#!/usr/bin/env bash
# Tries the finished Linux downloads the way someone who just downloaded them would: checks the
# checksums, unpacks the archive, and starts the program with an empty profile, once on X11 and
# once on Wayland. Nobody signs in and nothing plays.
#
#   scripts/test-linux.sh dist/linux [folder for screenshots and output]
#
# Needs Xvfb, xdotool, ImageMagick, weston and a Vulkan driver; lavapipe, the one on the CPU, will do.
set -euo pipefail
dist=$(cd "$1" && pwd)
mkdir -p "${2:-linux-test}"
report=$(cd "${2:-linux-test}" && pwd)
work=$(mktemp -d)
started=()
cleanup() {
  for pid in "${started[@]}"; do kill "$pid" 2>/dev/null || true; done
  wait 2>/dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT

fail() {
  echo "::error::$*"
  for file in "$report"/*.txt; do
    [ -s "$file" ] && { echo "--- ${file##*/}"; tail -n 40 "$file"; }
  done
  exit 1
}
# until_true <seconds> <command...>
until_true() {
  local end=$((SECONDS + $1))
  shift
  until "$@"; do
    [ "$SECONDS" -lt "$end" ] || return 1
    sleep 0.5
  done
}
# A new, empty home for each start, so nothing on this machine helps or hurts.
fresh_home() {
  home=$work/$1
  mkdir -p "$home/run"
  chmod 700 "$home/run"
  clean=(env -u DISPLAY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS
    HOME="$home" XDG_DATA_HOME="$home/data" XDG_CACHE_HOME="$home/cache"
    XDG_CONFIG_HOME="$home/config" XDG_RUNTIME_DIR="$home/run" MYSTIFY_CACHE="$home/cache/mystify"
    LANG=C.UTF-8 LC_ALL=C.UTF-8)
}
alive() { kill -0 "$1" 2>/dev/null; }
no_crash() {
  local log=$home/data/mystify/logs/last-crash.log
  if [ -e "$log" ]; then
    cp "$log" "$report/$1-crash.txt"
    fail "$1: Mystify wrote a crash report"
  fi
}

# Older versions of weston want the file name of the backend, newer ones its short name.
weston_backend() {
  local major
  major=$(weston --version | sed -n 's/^weston \([0-9]*\).*/\1/p')
  if [ "${major:-0}" -ge 13 ]; then echo headless; else echo headless-backend.so; fi
}

echo "== Files"
cd "$dist"
sha256sum -c SHA256SUMS.txt
archives=(Mystify-*-linux-x86_64.tar.gz)
if [ "${#archives[@]}" != 1 ] || [ ! -f "${archives[0]}" ]; then fail "expected one archive in $dist"; fi
name=${archives[0]%.tar.gz}
tar -xzf "${archives[0]}" -C "$work"
app=$work/$name/Mystify
for file in Mystify mystify.desktop mystify.png INSTALL.txt; do
  [ -s "$work/$name/$file" ] || fail "the archive has no $file"
done
[ -x "$app" ] || fail "Mystify in the archive is not executable"
cmp "$app" "$name" || fail "the archive holds another program than $name"

echo "== Libraries"
ldd "$app" | tee "$report/libraries.txt"
! grep -q "not found" "$report/libraries.txt" || fail "a library is missing"

echo "== X11"
fresh_home x11
# shellcheck disable=SC2086 # XVFB_ARGS can hold more than one word.
"${clean[@]}" Xvfb -displayfd 3 -screen 0 1400x900x24 -nolisten tcp ${XVFB_ARGS:-} 3> "$work/display" \
  > "$report/xvfb.txt" 2>&1 &
started+=($!)
until_true 20 test -s "$work/display" || fail "X11: Xvfb did not start"
display=:$(cat "$work/display")
"${clean[@]}" DISPLAY="$display" "$app" > "$report/x11.txt" 2>&1 &
pid=$!
started+=("$pid")
window() {
  alive "$pid" || fail "X11: Mystify stopped while starting"
  id=$(DISPLAY=$display xdotool search --onlyvisible --name '^Mystify$' 2>/dev/null | head -1)
  [ -n "$id" ]
}
until_true 60 window || fail "X11: no window after 60 seconds"
# An empty window is one colour. The first screen has thousands.
drawn() {
  alive "$pid" || fail "X11: Mystify stopped while drawing"
  DISPLAY=$display import -window "$id" "$report/x11.png" 2>/dev/null || return 1
  colours=$(identify -format %k "$report/x11.png")
  [ "$colours" -ge 200 ]
}
until_true 30 drawn || fail "X11: the window stayed empty (${colours:-0} colours)"
sleep 10
drawn || fail "X11: the window went empty"
no_crash X11
echo "drew $colours colours, and still runs after 10 seconds"
kill "$pid"
wait "$pid" 2>/dev/null || true

echo "== Wayland"
fresh_home wayland
"${clean[@]}" weston --backend="$(weston_backend)" --width=1400 --height=900 --idle-time=0 \
  --socket=mystify-test --log="$report/weston.txt" > /dev/null 2>&1 &
started+=($!)
until_true 20 test -S "$home/run/mystify-test" || fail "Wayland: weston did not start"
"${clean[@]}" WAYLAND_DISPLAY=mystify-test WAYLAND_DEBUG=1 "$app" > "$work/messages" 2>&1 &
pid=$!
started+=("$pid")
# With WAYLAND_DEBUG every message is written down. The compositor says that it showed a picture
# (newer Mesa asks for that), or gives its buffer back once it is done with it.
shown() {
  alive "$pid" || { tail -n 200 "$work/messages" > "$report/wayland.txt"; fail "Wayland: Mystify stopped while starting"; }
  grep -q 'xdg_toplevel.*set_title("Mystify")' "$work/messages" &&
    grep -q 'wl_surface.*attach(wl_buffer' "$work/messages" &&
    grep -Eq 'wp_presentation_feedback.*presented\(|wl_buffer.*release\(\)' "$work/messages"
}
until_true 60 shown || { tail -n 200 "$work/messages" > "$report/wayland.txt"; fail "Wayland: no picture reached the screen"; }
sleep 10
shown
no_crash Wayland
echo "showed its window, and still runs after 10 seconds"
echo "== All good"
