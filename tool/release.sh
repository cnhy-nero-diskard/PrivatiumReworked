#!/bin/sh
# Makes a release out of what is on main: builds both apps, confirms that they
# are what the installed ones take for an update, keeps the APK and tags the
# commit. It stops at the first thing that is wrong, and changes nothing but this
# Mac. Then it asks whether to put the release on GitHub, where anyone can
# download the APK. If that fails, or has to wait, run this again: it builds
# nothing then, and goes on from there. See Release builds in the README.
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

app=build/macos/Build/Products/Release/Privatium.app
info() { plutil -extract "$1" raw -o - "$app/Contents/Info.plist"; }
version_of_app() {
  echo "$(info CFBundleShortVersionString)+$(info CFBundleVersion)"
}

# What an APK says about itself, which aapt2 has written down in $badging.
in_badging() { printf '%s\n' "$badging" | sed -n "$1"; }

# The note about the APK in $1, which lets a phone find the release on GitHub. Its
# fields are those of UpdateNote, in lib/updates/update_note.dart. What is there
# now can't be changed or left out later, as any version since 1.3.0 reads it.
note_about() {
  jq -n --arg version "$version" --argjson build "$build" \
    --argjson size "$(wc -c < "$1" | tr -d ' ')" \
    --arg sha256 "$(shasum -a 256 "$1" | cut -d ' ' -f 1)" \
    --arg news "$news" \
    --arg android "$(in_badging "s/^[min]*[Ss]dkVersion:'\([0-9]*\)'.*/\1/p")" \
    '{$version, $build, $size, $sha256, $news}
      + if $android == "" then {} else {android: ($android | tonumber)} end'
}

# What is new in this version, by the CHANGELOG.md of a commit.
read_news() {
  news=$(git show "$1:CHANGELOG.md" |
    sed -n "/^## $(echo "$version" | sed 's/\./\\./g') *\$/,/^## /p" |
    sed -e '/^## /d' -e '/[^[:space:]]/,$!d')
  [ -n "$news" ] || stop "CHANGELOG.md doesn't say what's new in $version."
}

# The names of the files that the release on GitHub has, and where they are.
list_files() {
  gh release view "$tag" --json assets \
    --jq '.assets[] | "\(.name) \(.url)"'
}

# Where GitHub has the file with the name $1. Nothing if it isn't in $files.
url_of() {
  printf '%s\n' "$files" | while read -r name url; do
    [ "$name" != "$1" ] || echo "$url"
  done
}

# Whether the release on GitHub still needs the file in $1.
is_missing() { [ -n "$1" ] && [ -z "$(url_of "${1##*/}")" ]; }

# Puts on GitHub what isn't there yet: all of it, the rest of what was cut off, or
# only a file. Nobody else sees a new release before all of its files are there.
send() {
  git push origin "refs/tags/$tag" || return 1
  case $is_draft in
    true)
      gh release upload "$tag" "$copy" ${note:+"$note"} --clobber &&
        gh release edit "$tag" --verify-tag --draft=false --latest
      ;;
    false)
      # The note comes last, as phones go by it.
      for file in "$copy" "$note"; do
        if is_missing "$file"; then
          gh release upload "$tag" "$file" || return 1
        fi
      done
      ;;
    *)
      cat > "$work/notes.md" << END
$news

## Install it on Android

Download the APK below on the phone and open it. Android asks whether the browser may install apps, and then whether to update Privatium. It goes over the version that is there, and the journal stays.

**Don't uninstall Privatium if Android refuses the update.** That deletes the journal on the phone.

The app for the Mac isn't here, as each Mac builds its own. See [Release builds]($page/blob/$tag/README.md#release-builds).

SHA-256 of the APK: \`$(shasum -a 256 "$copy" | cut -d ' ' -f 1)\`
END
      gh release create "$tag" "$copy" ${note:+"$note"} --verify-tag --latest \
        --title "Privatium $version" --notes-file "$work/notes.md"
      ;;
  esac
}

# Gets what is at $2 as anyone does, so without the sign-in of the GitHub CLI.
get() {
  curl --fail --silent --show-error --location --output "$work/$1" "$2"
}

# Asks whether the release that was kept and tagged should go on GitHub. Does what
# is missing for that, and says what is left to do.
publish() {
  page=$(gh repo view --json url --jq .url) || stop "
Privatium $version is kept and tagged on this Mac, but it isn't confirmed on GitHub.
That needs a connection and the GitHub CLI. Install that with brew install gh,
sign in with gh auth login, and run this again."
  work=$(mktemp -d)
  trap 'rm -r "$work"' EXIT

  # By the name that the app asks for. Empty for a release from before there were
  # notes.
  note=
  if [ -f "$kept_note" ]; then
    note=$work/update.json
    cp "$kept_note" "$note"
  fi

  # Empty if there is no release. A draft is one that only you can see.
  is_draft=$(gh release view "$tag" --json isDraft --jq .isDraft \
    2> /dev/null || true)
  files=
  if [ "$is_draft" = false ]; then
    files=$(list_files) || stop "
GitHub didn't say whether it has the files of $version. Run this again."
  fi

  if is_missing "$copy" || is_missing "$note"; then
    printf '
Should it go on GitHub now? That pushes the tag %s, and anyone can download the
APK from %s/releases then. Phones with 1.3.0 or later
find it there by themselves.
Type yes to go on: ' "$tag" "$page"
    read -r answer || answer=
    if [ "$answer" != yes ]; then
      echo "
The APK of $version isn't on GitHub. Run this again when it should be."
      say_what_is_left ""
      return
    fi
    send || stop "
Not all of Privatium $version is on GitHub. Run this again to go on from here."
    files=$(list_files) || files=
  fi

  url=$(url_of "${copy##*/}")
  if [ -z "$url" ] || ! get apk "$url"; then
    stop "
Privatium $version is on GitHub, but its APK couldn't be downloaded to compare it.
Run this again for that."
  fi
  cmp -s "$work/apk" "$copy" || stop "
What GitHub has isn't the APK that was kept here, so nobody should install it. Take
it down, and run this again:
gh release delete $tag"

  # Where the app looks. See lib/updates/github_releases.dart.
  latest=$page/releases/latest/download/update.json
  if [ -n "$note" ]; then
    { get note "$latest" && cmp -s "$work/note" "$note"; } || stop "
Privatium $version is on GitHub, but its note isn't where phones look, so none of
them would find this release:
$latest
GitHub can take a moment for that, so run this again. If it still isn't there,
take the release down, and run this once more:
gh release delete $tag"
  fi

  echo "
Privatium $version is on GitHub, and anyone can download its APK there:
$page/releases/tag/$tag"
  in_browser="
   - Open that page in its browser, and download the APK."
  if [ -z "$note" ]; then
    echo "It was made before releases had a note for phones, so they don't find it there."
    say_what_is_left "$in_browser"
  else
    echo "Phones with 1.3.0 or later find it within a day, or at once with \"Check now\"."
    say_what_is_left "
   - Open Privatium on it, go to Settings > About, open the page of the update, and
     press \"Check now\". That works if 1.3.0 or later is on the phone.$in_browser"
  fi
}

# With $1 as the first way to update a phone.
say_what_is_left() {
  echo "
What is left to do, in this order:

1. Update your phone, in any of these ways:$1
   - Open the Privatium that is still on this Mac, go to Settings > Send update, and
     choose the APK below. Privatium on the phone finds it with its next sync.
   - Over a cable, use adb install -r with it.
   $copy
2. Only then replace that Privatium. Your journal isn't in it."
  if [ ! -d "$app" ] || [ "$(version_of_app)" != "$full" ]; then
    echo "   The new one isn't in the build folder any more, so build it again first:
   git switch --detach $tag
   flutter build macos --release --dart-define-from-file=.env.google
   git switch main"
  fi
  # Without rm, files that only the old version had would stay in the app, and
  # break its signature.
  echo "   Quit the old one before this:
   rm -r /Applications/Privatium.app
   ditto $app /Applications/Privatium.app"
}

# What is on main, and nothing else

branch=$(git branch --show-current)
[ "$branch" = main ] ||
  stop "A release is made from main, and this is ${branch:-no branch at all}."

changes=$(git status --porcelain)
[ -z "$changes" ] || stop "These aren't committed:
$changes"

# Tags too, as a release can have been made on another Mac.
# Git says nothing by itself if it is because of a tag.
git fetch --quiet --tags origin main ||
  stop "There is no release, because Git couldn't get what is on GitHub. If it \
doesn't say why, a tag there is on another commit than the one here."
ahead=$(git rev-list --count origin/main..main)
behind=$(git rev-list --count main..origin/main)
case $ahead,$behind in
  0,0) ;;
  0,*) stop "main is behind GitHub, by $behind. Pull first." ;;
  *,0) stop "GitHub is behind main, by $ahead. Merge that there first." ;;
  *) stop "main and GitHub have gone different ways, by $ahead and $behind." ;;
esac

# A version and a build number of its own

full=$(sed -n 's/^version: *//p' pubspec.yaml)
echo "$full" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+' ||
  stop "The version in pubspec.yaml is $full, and not like 1.1.0+4."
version=${full%+*}
build=${full#*+}
tag=v$version
copy=$kept/Privatium-$full.apk
kept_note=$kept/Privatium-$full.json

# This very release can be there already, without being on GitHub. All of it comes
# from the tag and the APK that was kept then, as main can have changed since.
if git rev-parse --quiet --verify "refs/tags/$tag" > /dev/null; then
  tagged=$(git show "$tag:pubspec.yaml" | sed -n 's/^version: *//p')
  [ "$tagged" = "$full" ] || stop "There is a release $version already, which is \
$tagged. Raise the version in pubspec.yaml."
  git merge-base --is-ancestor "$tag" main ||
    stop "There is a tag $tag already, but on a commit that isn't in main."
  has_note=false
  needed="this file"
  if git cat-file -e "$tag:lib/updates/github_releases.dart" 2> /dev/null; then
    has_note=true
    needed="both files"
    restore="$copy
$kept_note"
  else
    restore=$copy
  fi
  [ -f "$copy" ] || stop "There is a release $version already. For a new one, raise the version in
pubspec.yaml. To put that one on GitHub, get $needed back from your copy, as another
build would be another file:
$restore"
  if [ "$has_note" = true ] && [ ! -f "$kept_note" ]; then
    stop "The note for release $version is missing. Get it back from your copy:
$kept_note"
  fi
  read_news "$tag"
  echo "There is a release $version already, so nothing is built. For a new one, raise the
version in pubspec.yaml."
  publish
  exit
fi

# Those of all releases that there is a tag or an APK of.
earlier() {
  for each in $(git tag --list 'v*'); do
    git show "$each:pubspec.yaml" | sed -n 's/^version: *[0-9.]*+//p'
  done
  [ ! -d "$kept" ] || find "$kept" -name '*.apk' |
    sed -n 's/.*+\([0-9]*\)\.apk$/\1/p'
}
last=$(earlier | sort -n | tail -n 1)
[ "$build" -gt "${last:-0}" ] ||
  stop "The build number is $build, but the last release had $last. Raise it in \
pubspec.yaml, or no device would take this for an update."

read_news HEAD

# What Git doesn't have, but a release needs

[ -f android/key.properties ] ||
  stop "There is no android/key.properties, so the app can't be signed. See \
Release builds in the README."
[ -f .env.google ] ||
  stop "There is no .env.google, and the app for the Mac can't sync without \
it. See Set up Google Drive in the README."

command -v jq > /dev/null ||
  stop "There is no jq, which makes the note about the release. macOS has it \
from version 15 on, and brew install jq gets it for an older one."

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
run tool/check_identity.sh release "$apk"
run tool/check_identity.sh release "$app"

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
# The newest ones that are there.
tools=$(find "$sdk/build-tools" -name apksigner | sort -V | tail -n 1)
tools=$(dirname "$tools")

badging=$("$tools/aapt2" dump badging "$apk")
in_apk=$(in_badging \
  "s/^package:.* versionCode='\([^']*\)' versionName='\([^']*\)'.*/\2+\1/p")
[ "$in_apk" = "$full" ] || stop "$apk is $in_apk, and not $full."
in_app=$(version_of_app)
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

mkdir -p "$kept"
cp "$apk" "$copy.new"
note_about "$copy.new" > "$kept_note.new" || stop "
There is no release, because its note couldn't be made."
# Only a name for the commit. A signed one, or one with a message, would have
# your name and address in it.
git tag --no-sign "$tag"
# The APK comes last, as there is only a release once that is there.
mv "$kept_note.new" "$kept_note"
mv "$copy.new" "$copy"

echo "
Privatium $version ($build) is built, and this commit has the tag $tag. The APK is in
$copy"
publish
