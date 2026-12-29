#!/bin/zsh
# Makes the key that release builds for Android are signed with, and tells Gradle where it is.
# It is only needed once. See Release builds in the README.
set -eu
umask 077
export LC_ALL=C

key=$HOME/Privatium-key/privatium.jks
properties=${0:A:h:h}/android/key.properties
for file in $key $properties; do
  [[ ! -e $file ]] || { print -r "There is a key already, see $file"; exit 1 }
done

# The keytool that comes with macOS only says that there is no Java.
keytool=(
  ${JAVA_HOME:-/nowhere}/bin/keytool(N)
  /Applications/Android\ Studio.app/Contents/jbr/Contents/Home/bin/keytool(N)
)
(( $#keytool )) || { print "Install Android Studio first, or set JAVA_HOME."; exit 1 }

IFS= read -rs "password?Choose a password for the key, with 12 characters or more: "; print
IFS= read -rs "again?The same password again: "; print
[[ $password == $again ]] || { print "Those two were different."; exit 1 }
[[ $#password -ge 12 && $password != *[^\ -~]* && $password != ' '* ]] || {
  print "Use 12 characters or more, without accents, and no space at the start."; exit 1
}
export password

mkdir -p $key:h
$keytool[1] -genkeypair -keystore $key -storetype PKCS12 -storepass:env password \
  -alias privatium -keyalg RSA -keysize 4096 -validity 36500 -dname CN=Privatium 2>/dev/null
print -r "storeFile=$key
storePassword=${password//\\/\\\\}
keyAlias=privatium" > $properties

print -r "
The key is in $key:h.
Keep a copy of that folder and the password somewhere else. Without them, the app on a
phone can't be updated any more, only uninstalled together with its journal.

For the Android client in your Google Cloud project:"
$keytool[1] -list -v -keystore $key -storepass:env password 2>/dev/null | grep -o 'SHA1: .*'
