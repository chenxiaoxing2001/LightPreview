#!/bin/bash
# 打出可以直接发给别人的分发包：build/ 下的 .app → 安装包/ 里的 .dmg 和 .zip。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/轻预览.app"
DIST="$ROOT/安装包"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/support/Info.plist")
NAME="轻预览-$VERSION"
VOLUME="轻预览"
BACKGROUND="$ROOT/design/dmgbg/轻预览-DMG背景.png"

[ -d "$APP" ] || { echo "先运行 ./build.sh"; exit 1; }
[ -f "$BACKGROUND" ] || { echo "缺少底图: $BACKGROUND"; exit 1; }

rm -rf "$DIST"
mkdir -p "$DIST"

echo "==> 检查产物"
echo "    架构: $(lipo -archs "$APP/Contents/MacOS/LightPreview")"
codesign --verify --strict "$APP"

echo "==> 打包 zip（聊天工具/邮件发送用）"
ZIP_STAGE="$ROOT/build/zip-stage"
rm -rf "$ZIP_STAGE"
mkdir -p "$ZIP_STAGE"
cp -R "$APP" "$ZIP_STAGE/"
cp "$ROOT/support/第一次打开请看这里.txt" "$ZIP_STAGE/"
ditto -c -k --sequesterRsrc --keepParent "$ZIP_STAGE/轻预览.app" "$DIST/$NAME-mac.zip"
rm -rf "$ZIP_STAGE"

echo "==> 准备 DMG 内容"
STAGE="$ROOT/build/dmg-stage"
rm -rf "$STAGE"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/"
cp "$ROOT/support/第一次打开请看这里.txt" "$STAGE/"
ln -s /Applications "$STAGE/应用程序"
cp "$BACKGROUND" "$STAGE/.background/background.png"

RW="$ROOT/build/tmp-rw.dmg"
rm -f "$RW"
hdiutil create -volname "$VOLUME" -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$RW" >/dev/null

echo "==> 布置窗口（背景图 / 图标位置 / 隐藏工具栏）"
MOUNT_POINT="/Volumes/$VOLUME"
hdiutil detach "$MOUNT_POINT" -force >/dev/null 2>&1 || true
hdiutil attach -readwrite -noverify -noautoopen "$RW" >/dev/null
sleep 1

LAYOUT=$(osascript <<'APPLESCRIPT'
tell application "Finder"
    tell disk "轻预览"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        set the bounds of container window to {200, 200, 800, 628}
        set vo to the icon view options of container window
        set arrangement of vo to not arranged
        set icon size of vo to 128
        set background picture of vo to file ".background:background.png"

        set report to ""
        repeat with t in {{"轻预览.app", 150, 215}, {"应用程序", 450, 215}, {"第一次打开请看这里.txt", 80, 80}}
            set n to item 1 of t
            set x to item 2 of t
            set y to item 3 of t
            set position of item n of container window to {x, y}
            delay 0.2
            set p to position of item n of container window
            if p is not {x, y} then
                -- 访达有时会按自己的网格挪一下，按差值补一次
                set position of item n of container window to {x, y}
                delay 0.2
                set p to position of item n of container window
            end if
            set report to report & n & "=" & (item 1 of p) & "," & (item 2 of p) & ";"
        end repeat
        close
        open
        update without registering applications
        delay 2
        close
        return report
    end tell
end tell
APPLESCRIPT
)
echo "    实际位置: $LAYOUT"

sync
sleep 1

echo "==> 校验窗口设置"
DS_STORE="$MOUNT_POINT/.DS_Store"
[ -f "$DS_STORE" ] || { echo "访达没有写入 .DS_Store，布局没生效"; exit 1; }
if ! strings "$DS_STORE" | grep -q "background.png"; then
    echo "背景图没有设置进去"; exit 1
fi

python3 - "$LAYOUT" <<'PYCHECK'
import sys
raw = sys.argv[1].strip()
want = {"轻预览.app": (150, 215), "应用程序": (450, 215), "第一次打开请看这里.txt": (80, 80)}
got = {}
for part in raw.split(";"):
    if "=" not in part:
        continue
    name, xy = part.split("=", 1)
    x, y = xy.split(",")
    got[name] = (int(x), int(y))
bad = [name for name, target in want.items() if got.get(name) != target]
if bad:
    print("图标位置不符:", {n: got.get(n) for n in bad})
    sys.exit(1)
print("    背景 + 三个图标位置均已写入")
PYCHECK

hdiutil detach "$MOUNT_POINT" >/dev/null

echo "==> 压缩成只读 DMG"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DIST/$NAME.dmg" >/dev/null
rm -f "$RW"

# README 跟着分发包一起放，收到的人能直接看
cp "$ROOT/README.md" "$DIST/README.md"
chmod 644 "$DIST/README.md"

# 让收到的人能核对：只对两个安装包写校验值
( cd "$DIST" && shasum -a 256 *.dmg *.zip > SHA256.txt )

echo
echo "==> 完成"
ls -lh "$DIST"
