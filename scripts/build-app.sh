#!/bin/zsh
set -euo pipefail

project_root=${0:A:h:h}
app=$project_root/dist/Fleck.app
version=1.0.0
build_number=${FLECK_BUILD_NUMBER:-$(date +%Y%m%d%H%M)}
minimum_macos=13.0

cd $project_root
if [[ ${FLECK_UNIVERSAL:-1} == 1 ]]; then
  architectures=(--arch arm64 --arch x86_64)
else
  architectures=()
fi
# Swift's universal build can record the deployment target as the SDK version,
# which makes AppKit use legacy styling. Keep these two versions distinct.
sdk_path=$(xcrun --sdk macosx --show-sdk-path)
sdk_version=$(xcrun --sdk macosx --show-sdk-version)
build_options=(--sdk "$sdk_path"
  -Xlinker -platform_version -Xlinker macos -Xlinker "$minimum_macos" -Xlinker "$sdk_version")
swift build -c release $architectures $build_options
products=$(swift build -c release $architectures $build_options --show-bin-path)

# Check every slice before packaging; an incorrect SDK restores legacy AppKit
# styling, while an incorrect minimum can prevent the app launching on older Macs.
binary_architectures=($(xcrun lipo -archs "$products/Fleck"))
for architecture in $binary_architectures; do
  build_version=$(xcrun vtool -arch "$architecture" -show-build "$products/Fleck")
  recorded_sdk=$(awk '$1 == "sdk" { print $2 }' <<< "$build_version")
  recorded_minimum=$(awk '$1 == "minos" { print $2 }' <<< "$build_version")
  if [[ $recorded_sdk != $sdk_version || $recorded_minimum != $minimum_macos ]]; then
    print -u2 "Binary ($architecture) records SDK $recorded_sdk and minimum macOS $recorded_minimum; expected $sdk_version and $minimum_macos"
    exit 1
  fi
done

rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $products/Fleck $app/Contents/MacOS/Fleck
cp -R Resources/zsh $app/Contents/Resources/zsh
cp -R Resources/shell $app/Contents/Resources/shell
cp -R Resources/bin $app/Contents/Resources/bin
cp -R Resources/fonts $app/Contents/Resources/fonts
cp Resources/Fleck.icns $app/Contents/Resources/Fleck.icns
cp -R Sources/Fleck/Resources/*.lproj $app/Contents/Resources/
cp -R Resources/licenses $app/Contents/Resources/licenses
for resource_bundle in $products/*.bundle(N); do
  cp -R $resource_bundle $app/Contents/Resources/
done

cat > $app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Fleck</string>
  <key>CFBundleDisplayName</key><string>Fleck</string>
  <key>CFBundleIdentifier</key><string>com.jdpurcell.fleck</string>
  <key>CFBundleExecutable</key><string>Fleck</string>
  <key>CFBundleIconFile</key><string>Fleck</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>${build_number}</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Kevin Arias and J.D. Purcell</string>
  <key>LSMinimumSystemVersion</key><string>$minimum_macos</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key><string>com.jdpurcell.fleck</string>
      <key>CFBundleURLSchemes</key><array><string>fleck</string></array>
    </dict>
    <dict>
      <key>CFBundleURLName</key><string>SSH</string>
      <key>CFBundleURLSchemes</key><array><string>ssh</string></array>
      <key>LSHandlerRank</key><string>Alternate</string>
    </dict>
  </array>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Folder</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key><array><string>public.folder</string></array>
    </dict>
  </array>
  <key>NSServices</key>
  <array>
    <dict>
      <key>NSMenuItem</key><dict><key>default</key><string>Open in Fleck</string></dict>
      <key>NSMessage</key><string>openInFleck</string>
      <key>NSPortName</key><string>Fleck</string>
      <key>NSSendFileTypes</key><array><string>public.folder</string></array>
      <key>NSRequiredContext</key><dict/>
    </dict>
  </array>
  <key>NSAppleEventsUsageDescription</key><string>A program running in Fleck wants to control another app.</string>
  <key>NSMicrophoneUsageDescription</key><string>A program running in Fleck wants to use the microphone.</string>
  <key>NSCameraUsageDescription</key><string>A program running in Fleck wants to use the camera.</string>
  <key>NSContactsUsageDescription</key><string>A program running in Fleck wants to read your contacts.</string>
  <key>NSCalendarsUsageDescription</key><string>A program running in Fleck wants to read your calendars.</string>
  <key>NSLocationUsageDescription</key><string>A program running in Fleck wants to access your location.</string>
  <key>NSPhotoLibraryUsageDescription</key><string>A program running in Fleck wants to read your photos.</string>
</dict>
</plist>
PLIST

identities=$(security find-identity -v -p codesigning 2>/dev/null || true)
identity=${FLECK_SIGN_IDENTITY:-}
if [[ -z $identity ]]; then
  for kind in "Developer ID Application" "Apple Development"; do
    identity=$(print -r -- $identities | sed -n "s/.*\"\($kind: [^\"]*\)\".*/\1/p" | head -1)
    [[ -n $identity ]] && break
  done
fi

if [[ -n $identity ]]; then
  codesign --force --options runtime --timestamp \
    --entitlements Resources/Fleck.entitlements --sign $identity $app
  echo "Signed with: $identity"

  notary_profile=${FLECK_NOTARY_PROFILE:-fleck}
  if [[ $identity == "Developer ID Application:"* && ${FLECK_SKIP_NOTARIZE:-0} != 1 ]]; then
    if xcrun notarytool history --keychain-profile $notary_profile >/dev/null 2>&1; then
      archive=$project_root/dist/Fleck-notarize.zip
      rm -f $archive
      /usr/bin/ditto -c -k --keepParent $app $archive
      echo "Submitting for notarization…"
      xcrun notarytool submit $archive --keychain-profile $notary_profile --wait
      rm -f $archive
      xcrun stapler staple $app
      spctl -a -vv $app
    else
      echo "Not notarized: missing profile '$notary_profile' (xcrun notarytool store-credentials $notary_profile …)"
    fi
  fi
else
  codesign --force --deep --sign - $app
  echo "Signed ad hoc: no certificate"
fi
echo $app
