#!/usr/bin/env bash
set -euo pipefail
root=.buildlog/16k-smart-import
app="$root/Todorbit-verification-only-app.apk"
fixture="$root/Todorbit-verification-only-fixture.apk"
mapfile -t serials < <(adb devices | awk '$1 ~ /^emulator-[0-9]+$/ && $2 == "device" {print $1}')
[[ "${#serials[@]}" == 1 ]]
(cd "$root" && sha256sum --check SHA256SUMS.txt)
status=0
python tools/smart_import/android_delivery.py \
  --adb "$(command -v adb)" --aapt "$ANDROID_HOME/build-tools/36.0.0/aapt2" \
  --device "${serials[0]}" \
  --app "$app" --app-hash "$(sha256sum "$app" | cut -d' ' -f1)" \
  --fixture-apk "$fixture" --fixture-hash "$(sha256sum "$fixture" | cut -d' ' -f1)" \
  "${SMART_IMPORT_SCENARIO:-all}" > "$root/runtime.json" || status=$?
jq -c 'if .FailureDiagnostics then .FailureDiagnostics |= map_values({Reason, VisiblePackages}) else . end' "$root/runtime.json"
exit "$status"
