#!/bin/bash
# 构建「轻预览」（Universal：Apple 芯片 + Intel）。
# 只用系统自带的 clang / Command Line Tools，不需要 Xcode 工程。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/轻预览.app"
MIN_MACOS="11.0"
ARCHS=(arm64 x86_64)

COMMON=(-fobjc-arc -O2 -Wall -Wno-unused-parameter)
LIBS=(-framework Cocoa -framework QuartzCore -framework UniformTypeIdentifiers)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD/obj"

echo "==> 编译 App（${ARCHS[*]}，最低 macOS $MIN_MACOS）"
SLICES=()
for arch in "${ARCHS[@]}"; do
    mkdir -p "$BUILD/obj/$arch"
    clang "${COMMON[@]}" -target "${arch}-apple-macos${MIN_MACOS}" "${LIBS[@]}" \
        -o "$BUILD/obj/$arch/LightPreview" \
        "$ROOT"/src/*.m
    SLICES+=("$BUILD/obj/$arch/LightPreview")
done
lipo -create -output "$APP/Contents/MacOS/LightPreview" "${SLICES[@]}"
echo "    架构: $(lipo -archs "$APP/Contents/MacOS/LightPreview")"

cp "$ROOT/support/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 图标"
ICONSET="$BUILD/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET" "$BUILD/tools"
clang "${COMMON[@]}" -target "arm64-apple-macos${MIN_MACOS}" -framework Cocoa \
    -o "$BUILD/tools/makeicon" "$ROOT/tools/makeicon.m"
"$BUILD/tools/makeicon" "$ICONSET"
if command -v iconutil >/dev/null 2>&1 && iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null; then
    echo "    图标生成成功"
elif [ -f "$ROOT/support/AppIcon.icns" ]; then
    cp "$ROOT/support/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
    echo "    已复用 support/AppIcon.icns"
fi

echo "==> 签名（ad-hoc）"
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true
codesign --verify --strict "$APP" && echo "签名校验通过"

echo "==> 完成: $APP"
