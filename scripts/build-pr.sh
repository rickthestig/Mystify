#!/usr/bin/env bash
# Only for this fork, see upstream-prs.yml and linux-releases.yml: runs in an empty ubuntu:22.04
# container with a pull request or a version of the original repository in /pr, and leaves the
# packed program in /dist.
set -euo pipefail
apt-get update
apt-get install -y --no-install-recommends build-essential pkg-config libasound2-dev libssl-dev \
  libvulkan1 mesa-vulkan-drivers fonts-dejavu-core git curl ca-certificates
curl --proto '=https' -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
export PATH="$HOME/.cargo/bin:$PATH"
git config --global --add safe.directory /pr
# See linux.yml.
export OPENSSL_STATIC=1 OPENSSL_LIB_DIR=/usr/lib/x86_64-linux-gnu OPENSSL_INCLUDE_DIR=/usr/include
cd /pr
crates=(-p rust-glass -p mystify -p mystify-player -p mystify-audio -p mystify-core -p mystify-proto)
status=0
cargo test --locked --no-fail-fast "${crates[@]}" || status=1
cargo test --locked --no-fail-fast "${crates[@]}" --tests see_through_glass -- --ignored --nocapture || status=1
cargo build --locked --release -p mystify
# The source can be without these scripts, or have others.
mkdir -p scripts
cp /tools/package-linux.sh scripts/package-linux.sh
scripts/package-linux.sh
cp dist/linux/* /dist/
exit "$status"
