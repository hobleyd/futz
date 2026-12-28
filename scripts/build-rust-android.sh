#!/bin/sh
# Builds the Rust engine (core/) as the shared library the Android app loads.
# Gradle runs it (android/app/build.gradle.kts); also works standalone.
#
#   scripts/build-rust-android.sh <output folder> <abi>...
#
# An abi is arm64-v8a, x86_64, or host: this computer's own, for the unit
# tests that run on it. Each library goes in a folder named for its abi.
# ANDROID_NDK_HOME says where the NDK is (not needed for host).
set -eu

out=$1
shift
cd "$(dirname "$0")/../core"
PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"

# The oldest Android the app runs on: minSdk in android/app/build.gradle.kts.
api=29

for abi in "$@"; do
  mkdir -p "$out/$abi"
  if [ "$abi" = host ]; then
    cargo rustc --release --lib --features jni --crate-type cdylib
    cp target/release/libfutz_core.dylib "$out/host/" 2>/dev/null || cp target/release/libfutz_core.so "$out/host/"
    continue
  fi
  case $abi in
    arm64-v8a) target=aarch64-linux-android ;;
    x86_64) target=x86_64-linux-android ;;
    *) echo "Unknown abi $abi" >&2; exit 1 ;;
  esac
  bin=$(echo "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin)
  upper=$(echo "$target" | tr 'a-z-' 'A-Z_')
  lower=$(echo "$target" | tr - _)
  # Android can use 16 KB pages, which the library has to be aligned for.
  env "CARGO_TARGET_${upper}_LINKER=$bin/$target$api-clang" \
    "CARGO_TARGET_${upper}_RUSTFLAGS=-Clink-arg=-Wl,-z,max-page-size=16384" \
    "CC_$lower=$bin/$target$api-clang" "AR_$lower=$bin/llvm-ar" \
    cargo rustc --release --lib --features jni --crate-type cdylib --target "$target"
  cp "target/$target/release/libfutz_core.so" "$out/$abi/"
done
