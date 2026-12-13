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

echo "已安装到 $DEST"
open "$DEST"
