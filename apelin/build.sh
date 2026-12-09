#!/bin/sh
set -eu
: "${APELIN_PACKAGE_DIR:?run this through apelin_project_build}"
: "${APELIN_PROJECT_ROOT:?}" "${APELIN_BOOTSTRAP:?}" "${APELIN_ARCHITECTURE:?}"
: "${APELIN_BUILD_ID:?}" "${TMPDIR:?}"
: "${APELIN_PREFIX?}"

PKG_ID="com.apelin.keyboarddock"
PKG_VER="1.2.0"
TWEAK="KBDock"
PREFS="KBDockPrefs"

stage="$(mktemp -d "${TMPDIR:?}/stage.XXXXXX")"
trap 'rm -rf -- "${stage:?}"' EXIT

case "$APELIN_BOOTSTRAP" in
  roothide) ARCHS="arm64e" ;;
  *)        ARCHS="arm64 arm64e" ;;
esac

DEFS="-DAPELIN_PACKAGE_ID=\"$PKG_ID\" -DAPELIN_BUILD_ID=\"$APELIN_BUILD_ID\""
if [ "$APELIN_BOOTSTRAP" = "roothide" ]; then
  DEFS="$DEFS -DAPELIN_BOOTSTRAP_ROOTHIDE=1"
else
  DEFS="$DEFS -DAPELIN_BOOTSTRAP_ROOTLESS=1"
fi

OUT="${stage:?}/tmp/build"
mkdir -p "$OUT"
DL="$stage$APELIN_PREFIX/Library/MobileSubstrate/DynamicLibraries"
PB="$stage$APELIN_PREFIX/Library/PreferenceBundles/$PREFS.bundle"
PL="$stage$APELIN_PREFIX/Library/PreferenceLoader/Preferences"
mkdir -p "$DL" "$PB" "$PL" "$stage/DEBIAN"

tweak_srcs=$(ls Sources/*.m)
prefs_srcs="SourcesPrefs/*.m Sources/KBSettings.m Sources/KBStore.m Sources/KBButtons.m"

# ---- tweak dylib
slices=""
for a in $ARCHS; do
  # shellcheck disable=SC2086
  clang -arch "$a" -dynamiclib -fobjc-arc -O2 -fvisibility=hidden \
    -ISources -Ivendor $DEFS \
    -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics \
    -Lvendor -lsubstrate \
    -o "$OUT/$TWEAK.$a" $tweak_srcs
  slices="$slices $OUT/$TWEAK.$a"
done
# shellcheck disable=SC2086
lipo -create -output "$OUT/$TWEAK.dylib" $slices
ldid -S "$OUT/$TWEAK.dylib"
cp "$OUT/$TWEAK.dylib" "$DL/$TWEAK.dylib"
cp Resources/$TWEAK.plist "$DL/$TWEAK.plist"

# ---- preference bundle
slices=""
for a in $ARCHS; do
  # shellcheck disable=SC2086
  clang -arch "$a" -bundle -fobjc-arc -O2 -fvisibility=hidden \
    -ISources -ISourcesPrefs -Ivendor -Ivendor/prefsinclude $DEFS \
    -framework UIKit -framework Foundation \
    -Fvendor -framework Preferences \
    -o "$OUT/$PREFS.$a" $prefs_srcs
  slices="$slices $OUT/$PREFS.$a"
done
# shellcheck disable=SC2086
lipo -create -output "$PB/$PREFS" $slices
ldid -S "$PB/$PREFS"
cp Resources/Prefs/Info.plist "$PB/Info.plist"
cp Resources/Prefs/$PREFS.plist "$PL/$PREFS.plist"

printf '%s\n' \
  "Package: $PKG_ID" \
  "Name: 键盘 Dock 栏" \
  "Version: $PKG_VER" \
  "Architecture: $APELIN_ARCHITECTURE" \
  "Description: 在键盘下方增加一排可自定义的多功能按钮（键盘 Dock 栏），支持复制/粘贴/撤销/光标移动/换行/关闭键盘等，可在设置中调整按钮与外观。" \
  "Maintainer: Apelin Dev" \
  "Author: Apelin Dev" \
  "Section: Tweaks" \
  "Depends: firmware (>= 15.0), preferenceloader, mobilesubstrate | ellekit" > "$stage/DEBIAN/control"

dpkg-deb -b --root-owner-group "$stage" "$APELIN_PACKAGE_DIR/$PKG_ID.${PKG_VER}_$APELIN_ARCHITECTURE.deb"
