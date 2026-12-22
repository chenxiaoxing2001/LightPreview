#!/bin/bash
# 安装「轻预览」。
#   默认装到 ~/Applications（当前用户，不需要管理员权限）
#   加 --system 装到 /Applications（所有用户）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/轻预览.app"

TARGET_DIR="$HOME/Applications"
if [ "${1:-}" = "--system" ]; then
    TARGET_DIR="/Applications"
elif [ -n "${1:-}" ]; then
    echo "用法: ./install.sh [--system]"
    exit 1
fi

DEST="$TARGET_DIR/轻预览.app"

if [ ! -d "$APP" ]; then
    echo "还没构建，先运行 ./build.sh"
    exit 1
fi

case "$DEST" in
    "$HOME"/Applications/轻预览.app|/Applications/轻预览.app) ;;
    *) echo "目标路径异常，已中止: $DEST"; exit 1 ;;
esac

mkdir -p "$TARGET_DIR"
rm -rf "$DEST"
cp -R "$APP" "$DEST"

# 重新注册 LaunchServices 并刷新 QuickLook 缩略图缓存，确保 PNG / JFIF 等所有支持格式在访达正常显示预览图
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREGISTER" ]; then
    "$LSREGISTER" -f "$DEST" >/dev/null 2>&1 || true
fi
if command -v qlmanage >/dev/null 2>&1; then
    qlmanage -r >/dev/null 2>&1 || true
    qlmanage -r cache >/dev/null 2>&1 || true
fi

echo "已安装到 $DEST（已刷新访达缩略图缓存）"
open "$DEST"
