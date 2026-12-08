#!/bin/zsh
set -euo pipefail

project_root=${0:A:h:h}
app=$project_root/dist/Fleck.app
notary_profile=${BRISA_NOTARY_PROFILE:-fleck}

cd $project_root
if [[ ${BRISA_SKIP_BUILD:-0} != 1 ]]; then
  ./scripts/build-app.sh
fi

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" $app/Contents/Info.plist)
dmg=$project_root/dist/Fleck-$version.dmg
volume="Fleck $version"
work=$(mktemp -d)
staging=$work/staging
writable=$work/writable.dmg
device=
style_pid=
watchdog_pid=
cleanup() {
  [[ -n $style_pid ]] && kill $style_pid 2>/dev/null || true
  [[ -n $watchdog_pid ]] && kill $watchdog_pid 2>/dev/null || true
  [[ -n $device ]] && hdiutil detach $device -quiet -force || true
  rm -rf $work
}
trap cleanup EXIT

layout=${BRISA_DMG_LAYOUT:-finder}
case $layout in
  finder|auto|plain) ;;
  *) echo "unknown DMG layout: $layout" >&2; exit 1 ;;
esac
mkdir -p $staging
/usr/bin/ditto $app $staging/Fleck.app
ln -s /Applications $staging/Applications
if [[ $layout != plain ]]; then
  mkdir -p $staging/.background
  swift scripts/dmg-background.swift Resources/fonts 1 $work/background.png
  swift scripts/dmg-background.swift Resources/fonts 2 $work/background@2x.png
  tiffutil -cathidpicheck $work/background.png $work/background@2x.png -out $work/background.tiff >/dev/null
  tiffutil -lzw $work/background.tiff -out $staging/.background/background.tiff >/dev/null

  hdiutil create -volname $volume -srcfolder $staging -fs HFS+ -format UDRW -ov $writable >/dev/null
  attached=$(hdiutil attach $writable -readwrite -noverify -noautoopen)
  device=$(print -r -- $attached | awk '/^\/dev\// { print $1; exit }')
  mount_point=$(print -r -- $attached | sed -n 's|^/dev/[^[:space:]]*[[:space:]]*Apple_HFS[[:space:]]*||p' | head -1)

  osascript - ${mount_point:t} <<'APPLESCRIPT' &
on run arguments
  set volumeName to item 1 of arguments
  tell application "Finder"
    tell disk volumeName
      open
      set current view of container window to icon view
      set toolbar visible of container window to false
      set statusbar visible of container window to false
      set bounds of container window to {220, 140, 880, 588}
      set viewOptions to icon view options of container window
      set arrangement of viewOptions to not arranged
      set icon size of viewOptions to 120
      set text size of viewOptions to 13
      set background picture of viewOptions to file ".background:background.tiff"
      set position of item "Fleck.app" of container window to {180, 180}
      set position of item "Applications" of container window to {480, 180}
      update without registering applications
      delay 1
      close
      open
      delay 1
      set bounds of container window to {220, 140, 880, 588}
      update without registering applications
      delay 2
      close
    end tell
  end tell
end run
APPLESCRIPT
  style_pid=$!
  if [[ $layout == auto ]]; then
    # Bound Finder automation in CI without an external timeout utility.
    (
      zmodload zsh/zselect
      zselect -t 3000 || true
      kill $style_pid 2>/dev/null || true
    ) &
    watchdog_pid=$!
  fi
  styled=0
  if wait $style_pid; then styled=1; fi
  style_pid=
  [[ -n $watchdog_pid ]] && kill $watchdog_pid 2>/dev/null || true
  watchdog_pid=

  if [[ $styled == 0 && $layout == finder ]]; then
    echo "no se pudo dar formato a la ventana del DMG: permite que esta terminal controle Finder en Ajustes del Sistema > Privacidad y seguridad > Automatización" >&2
    exit 1
  fi

  if [[ $styled == 1 ]]; then
    for attempt in {1..20}; do
      [[ -s $mount_point/.DS_Store ]] && break
      sleep 0.5
    done
    if [[ ! -s $mount_point/.DS_Store ]]; then
      if [[ $layout == finder ]]; then
        echo "Finder did not save the DMG layout" >&2
        exit 1
      fi
      styled=0
    fi
  fi
  rm -rf $mount_point/.fseventsd
  sync
  if [[ $styled == 1 ]]; then
    hdiutil detach $device -quiet
  else
    hdiutil detach $device -quiet -force
  fi
  device=
  if [[ $styled == 1 ]]; then
    rm -f $dmg
    hdiutil convert $writable -format UDZO -imagekey zlib-level=9 -ov -o $dmg >/dev/null
  else
    echo "Finder layout unavailable; creating a plain DMG instead."
    layout=plain
  fi
fi
if [[ $layout == plain ]]; then
  rm -rf $staging/.background
  hdiutil create -volname $volume -srcfolder $staging -fs HFS+ -format UDZO -ov $dmg >/dev/null
fi

if [[ ${BRISA_SKIP_NOTARIZE:-0} == 1 ]]; then
  echo "sin firmar ni notarizar: $dmg"
  exit 0
fi

identity=$(security find-identity -v -p codesigning 2>/dev/null \
  | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
if [[ -z $identity ]]; then
  echo "falta certificado Developer ID Application" >&2
  exit 1
fi
codesign --force --timestamp --sign $identity $dmg

echo "enviando DMG a notarizar…"
xcrun notarytool submit $dmg --keychain-profile $notary_profile --wait
xcrun stapler staple $dmg
spctl -a -t open --context context:primary-signature -vv $dmg

shasum -a 256 $dmg
echo $dmg
