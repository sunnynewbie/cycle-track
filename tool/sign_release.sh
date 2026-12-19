#!/usr/bin/env bash
# Signs a release APK so it installs over versions up to v1.4.0, which were
# signed with the maintainer's debug key.
#
#   tool/sign_release.sh <in.apk> <out.apk>
#
# The signing lineage proves the old key handed over to the release key:
# Android 9+ moves to the release key and keeps app data. Android 7-8 don't
# support rotation and keep verifying the old key. Needs JAVA_HOME,
# ANDROID_HOME, android/key.properties, the old debug keystore, and
# signing-lineage.bin next to the release keystore (created if missing).
set -euo pipefail
cd "$(dirname "$0")/.."
in=$1 out=$2
prop() { sed -n "s/^$1=//p" android/key.properties | tr -d '\r'; }
ks=$(prop storeFile)
alias=$(prop keyAlias)
export KS_PASS; KS_PASS=$(prop storePassword)
old_ks=${OLD_KEYSTORE:-$HOME/.android/debug.keystore}
lineage="$(dirname "$ks")/signing-lineage.bin"
tools=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
apksigner() { "$JAVA_HOME/bin/java" -jar "$tools/lib/apksigner.jar" "$@"; }

if [ ! -f "$lineage" ]; then
  apksigner rotate --out "$lineage" \
    --old-signer --ks "$old_ks" --ks-key-alias androiddebugkey --ks-pass pass:android \
    --new-signer --ks "$ks" --ks-key-alias "$alias" --ks-pass env:KS_PASS
fi
apksigner sign --lineage "$lineage" --rotation-min-sdk-version 28 \
  --v4-signing-enabled false --out "$out" \
  --ks "$old_ks" --ks-key-alias androiddebugkey --ks-pass pass:android \
  --next-signer --ks "$ks" --ks-key-alias "$alias" --ks-pass env:KS_PASS \
  "$in"
apksigner verify --verbose --print-certs "$out"
