#!/bin/sh
# Builds the Rust engine (core/) as a static library for the platform Xcode is
# building. Run as a pre-build script phase; also works standalone.
set -eu

cd "$(dirname "$0")/../core"

case "${PLATFORM_NAME:-iphoneos}" in
  iphonesimulator) target=aarch64-apple-ios-sim ;;
  *) target=aarch64-apple-ios ;;
esac

# Xcode exports SDKROOT and friends for the iOS SDK, which confuses cargo's own
# toolchain discovery (and the cc build of SQLite), so start from a
# clean environment. GitHub's macOS runners have Homebrew's rustup, which is
# keg-only: cargo is in its opt/ bin, not ~/.cargo/bin or /opt/homebrew/bin.
env -i \
  HOME="$HOME" \
  PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/bin:/bin" \
  IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-26.1}" \
  cargo build --release --target "$target"

# For Xcode's dependency analysis: a Makefile-style dependency file naming the
# library and every source file cargo read to build it, so the phase only runs
# when one of them changes.
if [ -n "${DERIVED_FILE_DIR:-}" ]; then
  lib="$PWD/target/$target/release/libfutz_core"
  mkdir -p "$DERIVED_FILE_DIR"
  sed "1s|^[^:]*:|$lib.a:|" "$lib.d" > "$DERIVED_FILE_DIR/build-rust.d"
fi
