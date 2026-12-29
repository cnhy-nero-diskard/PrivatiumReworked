#!/bin/sh
# Checks which app a build is. Only a release build may be the one with the real
# journal. A debug build that goes by the same name opens that journal, and
# migrates it.
#
#   tool/check_identity.sh debug path/to/app-debug.apk
#   tool/check_identity.sh release path/to/Privatium.app
set -eu

kind=${1:?debug or release}
app=${2:?an .apk or an .app}
expected=io.github.cnhynerodiskard.privatium
case $kind in
  release) ;;
  debug) expected=$expected.debug ;;
  *) echo "It is debug or release, not $kind." >&2; exit 2 ;;
esac

case $app in
  *.app)
    found=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' \
      "$app/Contents/Info.plist")
    # The signature is what macOS goes by.
    signed=$(codesign -dv "$app" 2>&1 | sed -n 's/^Identifier=//p')
    if [ "$signed" != "$found" ]; then
      echo "$app says $found, but is signed as $signed." >&2
      exit 1
    fi
    ;;
  *.apk)
    sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
    # The newest one that is there.
    aapt=$(find "$sdk/build-tools" -name aapt2 -type f | sort -V | tail -n 1)
    [ -n "$aapt" ] || { echo "There is no aapt2 in $sdk." >&2; exit 2; }
    found=$("$aapt" dump packagename "$app")
    ;;
  *) echo "It is an .apk or an .app, not $app." >&2; exit 2 ;;
esac

if [ "$found" != "$expected" ]; then
  echo "$app is $found, but a $kind build has to be $expected." >&2
  exit 1
fi
echo "$app is $found."
