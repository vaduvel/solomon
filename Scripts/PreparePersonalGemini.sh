#!/bin/bash
# Called by Xcode Run, never by Build, Test or Archive.
set +x
set -euo pipefail
umask 077

[[ "$CONFIGURATION" == Debug && "$PLATFORM_NAME" == iphoneos ]] || exit 0
[[ -n "$TARGET_DEVICE_IDENTIFIER" && "$TARGET_DEVICE_IDENTIFIER" != *placeholder* ]] || exit 0
[[ "$TARGET_NAME" == SolomonApp && "$FULL_PRODUCT_NAME" == SolomonApp.app ]] || exit 0
app="$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME"
bundle="$PRODUCT_BUNDLE_IDENTIFIER"
device="$TARGET_DEVICE_IDENTIFIER"
[[ -d "$app" && -n "$bundle" && "$bundle" == "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" ]] || exit 1
/usr/bin/codesign --verify "$app" || exit 1

scratch="$(/usr/bin/mktemp -d -t solomon-personal)"
trap '/bin/rm -f "$scratch/pair" "$scratch/ready"; /bin/rmdir "$scratch" 2>/dev/null || true' EXIT
domain=(--device "$device" --domain-type appDataContainer --domain-identifier "$bundle")
cache="Library/Caches/ro.solomon.personal-v1"

# The marker contains no credentials. Ordinary relaunches need no Mac Keychain reads.
if /usr/bin/xcrun devicectl device copy from "${domain[@]}" --source "$cache.ready" --destination "$scratch/ready" >/dev/null 2>&1 &&
   [[ "$(/bin/cat "$scratch/ready")" == "hydrogen-v1" ]]; then
    exit 0
fi

# On the first Run, Xcode may not have installed the signed product yet.
# Install only that product on the selected paired iPhone before writing its private container.
/usr/bin/xcrun devicectl device install app --device "$device" "$app" >/dev/null || exit 1
for service in wearthis-gemini-advisor wearthis-gemini-import; do
    if ! /usr/bin/security find-generic-password -a wearthis-ios -s "$service" -w >> "$scratch/pair" 2>/dev/null; then
        printf '%s\n' 'error: Solomon nu a primit acces la cele două intrări din Keychain.' >&2
        exit 1
    fi
done
/usr/bin/xcrun devicectl device copy to "${domain[@]}" --source "$scratch/pair" --destination "$cache.pending" >/dev/null
