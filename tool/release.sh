#!/bin/sh
# Makes a release out of what is on main. It stops at the first thing that is
# wrong with it, and changes nothing but this Mac. See Release builds in the
# README.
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
  [ ! -d "$kept" ] || find "$kept" -name '*.apk' | sed 's/.*+\(.*\)\.apk/\1/'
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

check() {
  printf '\n> %s\n' "$*"
  "$@" || stop "
There is no release, because this has failed: $*"
}
check flutter pub get
check dart format --output=none --set-exit-if-changed .
check flutter analyze
check flutter test
check flutter build apk --debug
check flutter build macos --debug
check tool/check_identity.sh debug build/app/outputs/flutter-apk/app-debug.apk
check tool/check_identity.sh debug \
  build/macos/Build/Products/Debug/Privatium.app

# Or they were about something else than what is on main.
changes=$(git status --porcelain)
[ -z "$changes" ] || stop "There is no release, because the checks have changed \
these:
$changes"

echo "
$version ($build) can be released."
