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
# Some of Mystify's tests depend on timing and fail now and then on a busy machine. One that is
# really broken also fails when the tests run one at a time.
tests() {
  local try
  for try in 1 2 3; do
    cargo test --locked --no-fail-fast "${crates[@]}" "$@" && return
    export RUST_TEST_THREADS=1
    echo "::warning::Tests failed, try $try of 3"
  done
  return 1
}
status=0
tests || status=1
tests --tests see_through_glass -- --ignored --nocapture || status=1
cargo build --locked --release -p mystify
# The source can be without these scripts, or have others.
mkdir -p scripts
cp /tools/package-linux.sh scripts/package-linux.sh
scripts/package-linux.sh
cp dist/linux/* /dist/
exit "$status"
