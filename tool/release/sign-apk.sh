#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${ANDROID_HOME:?Missing Android SDK}" "${RUNNER_TEMP:?}"
tools="$ANDROID_HOME/build-tools/36.0.0"
input=$1
output=$2
work=$(mktemp -d "$RUNNER_TEMP/sign.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
keystore="$work/upload.p12"
if [[ "$GITHUB_EVENT_NAME" == workflow_dispatch ]]; then
  # Exercise the same signing path without accessing the release environment.
  export ANDROID_STORE_PASSWORD
  ANDROID_STORE_PASSWORD=$(openssl rand -hex 24)
  keytool -genkeypair -storetype PKCS12 -alias unvindictive -keyalg RSA \
    -keystore "$keystore" -storepass:env ANDROID_STORE_PASSWORD \
    -validity 1 -dname "CN=Preview" -noprompt
  ANDROID_CERT_SHA256=$(keytool -exportcert -keystore "$keystore" \
    -alias unvindictive -storepass:env ANDROID_STORE_PASSWORD | shasum -a 256 | cut -d' ' -f1)
else
  : "${ANDROID_KEYSTORE_BASE64:?Missing Android keystore}" "${ANDROID_STORE_PASSWORD:?}" "${ANDROID_CERT_SHA256:?}"
  printf '%s' "$ANDROID_KEYSTORE_BASE64" | openssl base64 -d -A > "$keystore"
  unset ANDROID_KEYSTORE_BASE64
fi

"$tools/zipalign" -c -P 16 4 "$input"
"$tools/apksigner" sign --ks "$keystore" --ks-key-alias unvindictive \
  --ks-pass env:ANDROID_STORE_PASSWORD --out "$output" "$input"
unset ANDROID_STORE_PASSWORD
certs=$("$tools/apksigner" verify --verbose --print-certs "$output")
actual=$(echo "$certs" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')
[[ "$actual" == "$ANDROID_CERT_SHA256" ]] || { echo 'Unexpected APK signing certificate' >&2; exit 1; }
package=$("$tools/aapt" dump badging "$output" | sed -n '1p')
[[ "$package" == "package: name='com.unvindictive.target' versionCode='$BUILD' versionName='$VERSION'"* ]] || {
  echo "Unexpected APK metadata: $package" >&2
  exit 1
}
shasum -a 256 "$output" > "$output.sha256"
echo "Verified $package"
