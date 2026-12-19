#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
tools=${BUILD_TOOLS:-"$ANDROID_HOME/build-tools/36.0.0"}
platform=${ANDROID_JAR:-"$ANDROID_HOME/platforms/android-37.0/android.jar"}
dist=../../../editor/dist
key=${W1_DEBUG_KEY:-"$HOME/.android/w1-debug.jks"}
mkdir -p "$(dirname "$key")"
if [[ ! -e "$key" ]]; then
  keytool -genkeypair -keystore "$key" -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug" -keyalg RSA -validity 3650
fi

build_apk() {
  local src=$1 package=$2 apk=$3 out permissions
  out=$(mktemp -d)
  mkdir "$out/assets" "$out/classes"
  if [[ "$package" == preview ]]; then
    cp "$dist/index.html" "$out/assets/"
  fi
  java -m jdk.compiler/com.sun.tools.javac.Main -source 8 -target 8 -classpath "$platform" -d "$out/classes" "$src"/*.java
  "$tools/d8" --min-api 26 --lib "$platform" --output "$out" "$out"/classes/org/commonplace/writing/"$package"/*.class
  "$tools/aapt2" link -I "$platform" --manifest "$src/AndroidManifest.xml" --min-sdk-version 26 --target-sdk-version 37 -A "$out/assets" -o "$out/app.apk"
  (cd "$out" && touch -t 200001010000 classes.dex && zip -Xq app.apk classes.dex)
  "$tools/zipalign" -f 4 "$out/app.apk" "$out/aligned.apk"
  "$tools/apksigner" sign --ks "$key" --ks-pass pass:android --out "$apk" "$out/aligned.apk"
  "$tools/apksigner" verify --verbose "$apk"
  permissions=$("$tools/aapt" dump permissions "$apk")
  echo "$permissions"
  if grep -q 'uses-permission' <<< "$permissions"; then
    echo "Unexpected permissions in isolated W1 build" >&2
    exit 1
  fi
}

build_apk . preview "$dist/Commonplace-W1.apk"
unzip -p "$dist/Commonplace-W1.apk" assets/index.html | cmp - "$dist/index.html"
if [[ ${1:-} == --with-tests ]]; then
  build_apk test test "$dist/W1-test.apk"
fi
