#!/usr/bin/env bash
# Makes the Linux downloads and their checksums out of target/release/Mystify.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^version = "\(.*\)"$/\1/p' "$root/Cargo.toml" | head -1)
target=${CARGO_TARGET_DIR:-$root/target}
out=$root/dist/linux
# The app looks for this exact name when it updates itself. See asset_name in
# crates/mystify/src/updater.rs.
program=Mystify-$version-linux-x86_64
rm -rf "$out"
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

install -m 755 "$target/release/Mystify" "$out/$program"
# The archive adds what a launcher needs: a desktop entry, an icon and how to install them.
mkdir "$work/$program"
install -m 755 "$out/$program" "$work/$program/Mystify"
install -m 644 "$root/packaging/linux/mystify.desktop" "$root/packaging/linux/INSTALL.txt" \
  "$root/LICENSE" "$work/$program/"
install -m 644 "$root/assets/logo-256.png" "$work/$program/mystify.png"
tar -czf "$out/$program.tar.gz" --owner=0 --group=0 --numeric-owner -C "$work" "$program"
(cd "$out" && sha256sum "$program" "$program.tar.gz" > SHA256SUMS.txt)
ls -l "$out"
