#!/bin/sh
# Builds Futz for Android (release, optimised) and installs it on your phone.
#
#   tools/android-device.sh [serial]
#
# With no argument it uses the one phone, tablet or emulator that's connected
# (`adb devices` lists them).
#
# Installs with `adb install -r`, over the top, which keeps the app's data
# (the game in progress and your stats). Never uninstall first: that deletes
# them. If it says the signatures don't match, the Futz on the phone was
# signed with another key (a release has the one in android/key.properties if
# that's there, or else this computer's debug key).
set -e
cd "$(dirname "$0")/../android"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
[ -z "$1" ] || export ANDROID_SERIAL="$1"
adb="$ANDROID_HOME/platform-tools/adb"
"$adb" get-state >/dev/null
./gradlew -q :app:assembleRelease
"$adb" install -r app/build/outputs/apk/release/app-release.apk
