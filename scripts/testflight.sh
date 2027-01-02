#!/bin/bash
set -euo pipefail
umask 077

require() {
  local name
  for name in "$@"; do
    if [[ -z "${!name:-}" ]]; then
      echo "::error::Fehlender Wert: $name" >&2
      exit 1
    fi
  done
}

# Only run on an ephemeral GitHub-hosted macOS runner.
require RUNNER_TEMP GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT
work=$(mktemp -d "$RUNNER_TEMP/signing.XXXXXXXX")
ipa="$RUNNER_TEMP/SwipeClean.ipa"
cleanup() {
  if [[ -n "${keychain:-}" ]]; then
    security list-keychains -d user -s "${previous[@]}" || true
    security delete-keychain "$keychain" || true
  fi
  if [[ -n "${installed:-}" ]]; then rm -f "$installed"; fi
  rm -rf "$work"
}
trap cleanup EXIT

case "${1:-}" in
  upload)
    require APP_STORE_CONNECT_API_KEY_BASE64 APP_STORE_CONNECT_KEY_ID APP_STORE_CONNECT_ISSUER_ID
    [[ "$APP_STORE_CONNECT_KEY_ID" =~ ^[A-Za-z0-9]+$ && -s "$ipa" ]]
    cd "$work"
    mkdir private_keys
    printf '%s' "$APP_STORE_CONNECT_API_KEY_BASE64" | base64 -D > "private_keys/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
    unset APP_STORE_CONNECT_API_KEY_BASE64
    xcrun altool --upload-app -f "$ipa" --api-key "$APP_STORE_CONNECT_KEY_ID" --api-issuer "$APP_STORE_CONNECT_ISSUER_ID"
    exit 0
    ;;
  sign) require BUILD_CERTIFICATE_BASE64 P12_PASSWORD BUILD_PROVISION_PROFILE_BASE64 APPLE_TEAM_ID BUNDLE_ID ;;
  *) exit 2 ;;
esac

printf '%s' "$BUILD_PROVISION_PROFILE_BASE64" | base64 -D > "$work/profile.mobileprovision"
printf '%s' "$BUILD_CERTIFICATE_BASE64" | base64 -D > "$work/dist.p12"
unset BUILD_CERTIFICATE_BASE64 BUILD_PROVISION_PROFILE_BASE64
security cms -D -i "$work/profile.mobileprovision" > "$work/profile.plist"
uuid=$(python3 - "$work" <<'PY'
import datetime, os, pathlib, plistlib, sys, uuid
root = pathlib.Path(sys.argv[1])
profile = plistlib.loads((root / "profile.plist").read_bytes())
team, bundle = os.environ["APPLE_TEAM_ID"], os.environ["BUNDLE_ID"]
ent = profile["Entitlements"]
if (team not in profile["TeamIdentifier"] or
    ent["application-identifier"] != profile["ApplicationIdentifierPrefix"][0] + "." + bundle or
    ent.get("get-task-allow") or profile.get("ProvisionsAllDevices") or
    "ProvisionedDevices" in profile or "iOS" not in profile["Platform"]):
    sys.exit("App Store Connect-Profil für Team und explizite iOS-Bundle-ID erforderlich.")
if profile["ExpirationDate"] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
    sys.exit("Provisioning Profile abgelaufen.")
identifier = str(uuid.UUID(profile["UUID"])).upper()
options = dict(method="app-store-connect", destination="export", teamID=team,
               signingStyle="manual", signingCertificate="Apple Distribution",
               provisioningProfiles={bundle: identifier}, manageAppVersionAndBuildNumber=False)
(root / "ExportOptions.plist").write_bytes(plistlib.dumps(options))
print(identifier)
PY
)

previous=()
while IFS= read -r entry; do previous+=("$entry"); done < <(security list-keychains -d user | sed -E 's/^ *"//;s/"$//')
keychain="$work/dist.keychain-db"
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/dist.p12" -k "$keychain" -P "$P12_PASSWORD" -T /usr/bin/codesign
unset P12_PASSWORD
rm "$work/dist.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain" "${previous[@]}"
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
[[ ! -e "$profiles/$uuid.mobileprovision" ]]
installed="$profiles/$uuid.mobileprovision"
cp "$work/profile.mobileprovision" "$installed"

build="$((100 + GITHUB_RUN_NUMBER)).$GITHUB_RUN_ATTEMPT"
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean -configuration Release \
  -destination generic/platform=iOS -archivePath "$work/SwipeClean.xcarchive" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" CURRENT_PROJECT_VERSION="$build" PRIVATE_CLOUD=NO \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="Apple Distribution" PROVISIONING_PROFILE_SPECIFIER="$uuid" archive
xcodebuild -exportArchive -archivePath "$work/SwipeClean.xcarchive" \
  -exportOptionsPlist "$work/ExportOptions.plist" -exportPath "$work/export"
mv "$work/export/SwipeClean.ipa" "$ipa"
ditto -x -k "$ipa" "$work/check"
app="$work/check/Payload/SwipeClean.app"
codesign --verify --strict --deep "$app"
[[ $(plutil -extract CFBundleIdentifier raw "$app/Info.plist") == "$BUNDLE_ID" ]]
[[ $(plutil -extract CFBundleVersion raw "$app/Info.plist") == "$build" ]]
echo "IPA geprüft: $BUNDLE_ID ($build)"
