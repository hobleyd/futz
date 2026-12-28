#!/bin/sh
# Builds Futz for Android (debug) and runs it on the one device or emulator
# that's connected (or the one ANDROID_SERIAL names).
#
#   tools/android-debug.sh [FUTZ_DEBUG_...=value ...]
#
# The FUTZ_DEBUG_ ones open a particular screen, as DebugLaunch.kt describes:
#
#   tools/android-debug.sh FUTZ_DEBUG_LAB=chemist FUTZ_DEBUG_LAB_HINTS=5
#
# Installs over the top, which keeps the app's data.
set -e
cd "$(dirname "$0")/../android"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
adb="$ANDROID_HOME/platform-tools/adb"
./gradlew -q :app:assembleDebug
"$adb" install -r app/build/outputs/apk/debug/app-debug.apk
set -- "$@" --
while [ "$1" != -- ]; do
  set -- "$@" -e "${1%%=*}" "'${1#*=}'"
  shift
done
shift
"$adb" shell am start -S -n au.com.sharpblue.futz/.MainActivity "$@"
