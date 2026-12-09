#!/bin/bash
#
# Linux 交叉编译脚本（无 Theos 依赖，只用 SDK + clang + ld64.lld）
#
#   ./tools/build-linux.sh            # 同时产出 roothide 与 rootless 两个 deb
#   ./tools/build-linux.sh roothide   # 只产出 roothide
#
# 需要：
#   SDK=/opt/theos/sdks/iPhoneOS16.5.sdk
#   LD64=/opt/theos/toolchain/linux/iphone/bin/ld64   （Apple ld 参数 -> ld64.lld 的转换壳）
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
THEOS="${THEOS:-/opt/theos}"
SDK="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
TCBIN="${TCBIN:-$THEOS/toolchain/linux/iphone/bin}"
CLANG="${CLANG:-$TCBIN/clang}"
LIPO="${LIPO:-$TCBIN/lipo}"
LD64="${LD64:-$TCBIN/ld64}"

PKG_ID="com.apelin.keyboarddock"
PKG_VER="1.3.3"
TWEAK="KBDock"
PREFS="KBDockPrefs"

[ -d "$SDK" ] || { echo "找不到 SDK: $SDK" >&2; exit 1; }
[ -x "$LD64" ] || { echo "找不到 ld64 包装器: $LD64（见 tools/ld64-shim.sh）" >&2; exit 1; }

build_variant() {
  local name="$1" archs="$2" prefix="$3" arch="$4"
  local stage; stage="$(mktemp -d)"
  local build; build="$(mktemp -d)"
  local out="$build"; mkdir -p "$out"

  local defs="-DAPELIN_PACKAGE_ID=\"$PKG_ID\" -DAPELIN_BUILD_ID=\"linux-$PKG_VER\""
  if [ "$name" = "roothide" ]; then
    defs="$defs -DAPELIN_BOOTSTRAP_ROOTHIDE=1"
  else
    defs="$defs -DAPELIN_BOOTSTRAP_ROOTLESS=1"
  fi

  local instname="$prefix/Library/MobileSubstrate/DynamicLibraries/$TWEAK.dylib"
  local dl="$stage$prefix/Library/MobileSubstrate/DynamicLibraries"
  local pb="$stage$prefix/Library/PreferenceBundles/$PREFS.bundle"
  local pl="$stage$prefix/Library/PreferenceLoader/Preferences"
  mkdir -p "$dl" "$pb" "$pl" "$stage/DEBIAN"

  # ---- tweak dylib
  # 先编译成 .o，再用 ld64 以 arm64 + 链式修复(-fixup_chains) 链接。
  # 链式修复是 arm64e 镜像的标准格式（原版 NiceLogX 的 arm64e 切片就是它）；
  # ld64.lld 的经典 bind opcode 流在 arm64e 进程里会被 dyld 判成 bad bind opcode。
  local slices=""
  for a in $archs; do
    local objdir="$out/obj-tweak-$a"; mkdir -p "$objdir"
    local objs=""
    for src in Sources/*.m; do
      local o="$objdir/$(basename "$src").o"
      "$CLANG" -target "$a-apple-ios15.0" -isysroot "$SDK" -c -fobjc-arc -O2 \
        -fvisibility=hidden -ISources -Ivendor $defs "$src" -o "$o"
      objs="$objs $o"
    done
    # shellcheck disable=SC2086
    "$LD64" -arch arm64 -platform_version ios 15.0 16.5 -syslibroot "$SDK" \
      -dylib -fixup_chains -adhoc_codesign -install_name "$instname" \
      -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics \
      -lobjc -lSystem -o "$out/$TWEAK.$a.raw" $objs
    python3 "$ROOT/tools/macho-fix.py" "$out/$TWEAK.$a.raw" "$out/$TWEAK.$a" "$PKG_ID.$TWEAK" "$a" >/dev/null
    slices="$slices $out/$TWEAK.$a"
  done
  # shellcheck disable=SC2086
  "$LIPO" -create -output "$out/$TWEAK.dylib" $slices
  cp "$out/$TWEAK.dylib" "$dl/$TWEAK.dylib"
  cp Resources/$TWEAK.plist "$dl/$TWEAK.plist"

  # ---- preference bundle
  slices=""
  for a in $archs; do
    local objdir="$out/obj-prefs-$a"; mkdir -p "$objdir"
    local objs=""
    for src in SourcesPrefs/*.m Sources/KBSettings.m Sources/KBStore.m Sources/KBButtons.m; do
      local o="$objdir/$(basename "$src").o"
      "$CLANG" -target "$a-apple-ios15.0" -isysroot "$SDK" -c -fobjc-arc -O2 \
        -fvisibility=hidden -ISources -ISourcesPrefs -Ivendor -Ivendor/prefsinclude $defs "$src" -o "$o"
      objs="$objs $o"
    done
    # shellcheck disable=SC2086
    "$LD64" -arch arm64 -platform_version ios 15.0 16.5 -syslibroot "$SDK" \
      -bundle -fixup_chains -adhoc_codesign -Fvendor -framework Preferences \
      -framework UIKit -framework Foundation -lobjc -lSystem \
      -o "$out/$PREFS.$a.raw" $objs
    python3 "$ROOT/tools/macho-fix.py" "$out/$PREFS.$a.raw" "$out/$PREFS.$a" "$PKG_ID.$PREFS" "$a" >/dev/null
    slices="$slices $out/$PREFS.$a"
  done
  # shellcheck disable=SC2086
  "$LIPO" -create -output "$pb/$PREFS" $slices
  cp Resources/Prefs/Info.plist "$pb/Info.plist"
  cp Resources/Prefs/$PREFS.plist "$pl/$PREFS.plist"

  cat > "$stage/DEBIAN/control" <<EOF
Package: $PKG_ID
Name: 键盘 Dock 栏
Version: $PKG_VER
Architecture: $arch
Description: 在键盘下方增加一排可自定义的多功能按钮（键盘 Dock 栏）：常用语分组、剪贴板历史、复制/粘贴/撤销/光标移动/换行/关闭键盘，可调整按钮与外观。
Maintainer: Apelin Dev
Author: Apelin Dev
Section: Tweaks
Depends: firmware (>= 15.0), preferenceloader, mobilesubstrate | ellekit
EOF

  mkdir -p "$ROOT/packages"
  local deb="$ROOT/packages/${PKG_ID}_${PKG_VER}_${arch}.deb"
  dpkg-deb -Zxz -b --root-owner-group "$stage" "$deb" >/dev/null
  echo "==> $deb"
  rm -rf "$stage" "$build"
}

want="${1:-all}"
case "$want" in
  roothide) build_variant roothide "arm64e arm64" "" "iphoneos-arm64e" ;;
  rootless) build_variant rootless "arm64e arm64" "/var/jb" "iphoneos-arm64" ;;
  all)
    build_variant roothide "arm64e arm64" "" "iphoneos-arm64e"
    build_variant rootless "arm64e arm64" "/var/jb" "iphoneos-arm64"
    ;;
  *) echo "用法: $0 [roothide|rootless|all]" >&2; exit 1 ;;
esac
