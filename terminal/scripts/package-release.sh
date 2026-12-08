#!/bin/zsh
# Staple the app before packaging it, then sign and notarize the DMG too.
set -euo pipefail
cd ${0:A:h:h}

app=dist/Fleck.app
: "${APPLE_DEVID_APP_CERT_NAME:?Developer ID Application identity is required}"

codesign --force --sign "$APPLE_DEVID_APP_CERT_NAME" --options runtime --timestamp \
  --entitlements Resources/Fleck.entitlements $app
codesign --verify --strict $app
team_id=$(codesign -dv --verbose=2 $app 2>&1 | sed -n 's/^TeamIdentifier=//p')

if [[ -n ${BRISA_NOTARY_PROFILE:-} ]]; then
  notary_args=(--keychain-profile "$BRISA_NOTARY_PROFILE")
else
  : "${APPLE_ID_USER:?Apple ID is required}"
  : "${APPLE_ID_PASS:?Apple app-specific password is required}"
  notary_args=(--apple-id "$APPLE_ID_USER" --password "$APPLE_ID_PASS" --team-id "$team_id")
fi

notarize() {
  local result=dist/notarization.json submission
  xcrun notarytool submit "$1" "${notary_args[@]}" --wait --timeout 25m --output-format json > $result
  cat $result
  if [[ $(plutil -extract status raw $result) != Accepted ]]; then
    submission=$(plutil -extract id raw $result)
    xcrun notarytool log $submission "${notary_args[@]}" || true
    return 1
  fi
}

archive=dist/Fleck-notarization.zip
/usr/bin/ditto -c -k --keepParent $app $archive
notarize $archive
xcrun stapler staple $app
xcrun stapler validate $app
rm -f $archive

BRISA_SKIP_BUILD=1 BRISA_SKIP_NOTARIZE=1 BRISA_DMG_LAYOUT=auto ./scripts/build-dmg.sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' $app/Contents/Info.plist)
dmg=dist/Fleck-$version.dmg
codesign --force --sign "$APPLE_DEVID_APP_CERT_NAME" --timestamp $dmg
notarize $dmg
xcrun stapler staple $dmg
xcrun stapler validate $dmg
codesign --verify --strict $app
codesign --verify --strict $dmg
spctl --assess --type execute --verbose=2 $app
spctl --assess --type open --context context:primary-signature --verbose=2 $dmg
shasum -a 256 $dmg
echo "Release ready: $dmg"
