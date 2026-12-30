#!/bin/sh
# Makes a release out of what is on main: builds both apps, confirms that they
# are what the installed ones take for an update, keeps the APK and tags the
# commit. It stops at the first thing that is wrong, and changes nothing but this
# Mac. See Release builds in the README.
#
#   tool/release.sh
set -eu
cd "$(dirname "$0")/.."

# The APK of every release is kept in here, out of the way of `flutter clean`.
kept=${PRIVATIUM_RELEASES:-$HOME/Privatium-releases}

stop() {
  echo "$1" >&2
  exit 1
}

run() {
  printf '\n> %s\n' "$*"
  "$@" || stop "
There is no release, because this has failed: $*"
}

# What is on main, and nothing else

branch=$(git branch --show-current)
[ "$branch" = main ] ||
  stop "A release is made from main, and this is ${branch:-no branch at all}."

changes=$(git status --porcelain)
[ -z "$changes" ] || stop "These aren't committed:
$changes"

# Tags too, as a release can have been made on another Mac.
git fetch --quiet --tags origin main
ahead=$(git rev-list --count origin/main..main)
behind=$(git rev-list --count main..origin/main)
case $ahead,$behind in
  0,0) ;;
  0,*) stop "main is behind GitHub, by $behind. Pull first." ;;
  *,0) stop "GitHub is behind main, by $ahead. Merge that there first." ;;
  *) stop "main and GitHub have gone different ways, by $ahead and $behind." ;;
esac

# What Git doesn't have, but a release needs

[ -f android/key.properties ] ||
  stop "There is no android/key.properties, so the app can't be signed. See \
Release builds in the README."
[ -f .env.google ] ||
  stop "There is no .env.google, and the app for the Mac can't sync without \
it. See Set up Google Drive in the README."

# A version and a build number of its own

full=$(sed -n 's/^version: *//p' pubspec.yaml)
echo "$full" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+' ||
  stop "The version in pubspec.yaml is $full, and not like 1.1.0+4."
version=${full%+*}
build=${full#*+}

! git rev-parse --quiet --verify "refs/tags/v$version" > /dev/null ||
  stop "There is a release $version already. Raise the version in pubspec.yaml."

# Those of all releases that there is a tag or an APK of.
earlier() {
  for tag in $(git tag --list 'v*'); do
    git show "$tag:pubspec.yaml" | sed -n 's/^version: *[0-9.]*+//p'
  done
  [ ! -d "$kept" ] || find "$kept" -name '*.apk' |
    sed -n 's/.*+\([0-9]*\)\.apk$/\1/p'
}
last=$(earlier | sort -n | tail -n 1)
[ "$build" -gt "${last:-0}" ] ||
  stop "The build number is $build, but the last release had $last. Raise it in \
pubspec.yaml, or no device would take this for an update."

section=$(sed -n "/^## $(echo "$version" | sed 's/\./\\./g') *\$/,/^## /p" \
  CHANGELOG.md | grep -v '^## ' || true)
[ -n "$(echo "$section" | tr -d '[:space:]')" ] ||
  stop "CHANGELOG.md doesn't say what's new in $version."

# The checks of the README. test/release_test.dart compares them.

run flutter pub get
run dart format --output=none --set-exit-if-changed .
run flutter analyze
run flutter test
run flutter build apk --debug
run flutter build macos --debug
run tool/check_identity.sh debug build/app/outputs/flutter-apk/app-debug.apk
run tool/check_identity.sh debug build/macos/Build/Products/Debug/Privatium.app

# Or they were about something else than what is on main.
changes=$(git status --porcelain)
[ -z "$changes" ] || stop "There is no release, because the checks have changed \
these:
$changes"

# Both apps

run flutter build apk --release --target-platform android-arm64
run flutter build macos --release --dart-define-from-file=.env.google
apk=build/app/outputs/flutter-apk/app-release.apk
app=build/macos/Build/Products/Release/Privatium.app
run tool/check_identity.sh release "$apk"
run tool/check_identity.sh release "$app"

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
# The newest ones that are there.
tools=$(find "$sdk/build-tools" -name apksigner | sort -V | tail -n 1)
tools=$(dirname "$tools")

in_apk=$("$tools/aapt2" dump badging "$apk" | sed -n \
  "s/^package:.* versionCode='\([^']*\)' versionName='\([^']*\)'.*/\2+\1/p")
[ "$in_apk" = "$full" ] || stop "$apk is $in_apk, and not $full."
info() { plutil -extract "$1" raw -o - "$app/Contents/Info.plist"; }
in_app=$(info CFBundleShortVersionString)+$(info CFBundleVersion)
[ "$in_app" = "$full" ] || stop "$app is $in_app, and not $full."

# The same key as before, or no phone takes it for an update

# What macOS has by itself only says that there is no Java.
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr\
/Contents/Home}"

# The fingerprint of the key that an APK is signed with.
key_of() {
  signature=$("$tools/apksigner" verify --print-certs "$1" 2>&1) ||
    stop "
There is no release, because Android wouldn't accept $1:
$signature"
  printf '%s\n' "$signature" | sed -n "s/.*certificate $2 digest: //p"
}
key=$(key_of "$apk" SHA-256)

before=$([ ! -d "$kept" ] || find "$kept" -name '*.apk' |
  sed 's/.*+\(.*\)\.apk$/\1 &/' | sort -n | tail -n 1 | cut -d ' ' -f 2-)
if [ -n "$before" ]; then
  key_before=$(key_of "$before" SHA-256)
  [ "$key" = "$key_before" ] ||
    stop "
There is no release, because it is signed with another key than
$before.
Phones would refuse this update, and uninstalling the app for it deletes the
journal on them. Build it with the key of that one instead."
else
  echo "
There is no APK of an earlier release in $kept,
so compare the key yourself. This one is signed with the key that has the SHA-1
$(key_of "$apk" SHA-1 | tr a-f A-F | sed 's/../&:/g; s/:$//')
which has to be the one of the Android client in your Google Cloud project."
  printf 'Is it? Type yes to go on: '
  read -r answer || answer=
  [ "$answer" = yes ] || stop "
There is no release."
fi

# All is well, so it can be kept

copy=$kept/Privatium-$full.apk
mkdir -p "$kept"
cp "$apk" "$copy.new"
# Only a name for the commit. A signed one, or one with a message, would have
# your name and address in it.
git tag --no-sign "v$version"
mv "$copy.new" "$copy"

# Without rm, files that only the old version had would stay in the app, and break
# its signature.
echo "
Privatium $version ($build) is built, and this commit has the tag v$version. What is
left to do, in this order:

1. Push the tag:
   git push origin v$version
2. Send the APK to your phone. Open the Privatium that is still on this Mac, go to
   Settings > Send update, and choose
   $copy
   Over a cable, adb install -r does the same.
3. Only then replace that Privatium. Your journal isn't in it. Quit it first:
   rm -r /Applications/Privatium.app
   ditto $app /Applications/Privatium.app"
