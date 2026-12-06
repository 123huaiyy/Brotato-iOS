#!/usr/bin/env bash
# Clones upstream godotengine/godot 3.x (3.7.dev), applies Brotato-iOS patches,
# and builds libgodot.iphone.opt.arm64.a for iOS arm64 (zero JIT).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$ROOT/work/godot-out}"
GODOT_SHA="${GODOT_SHA:-c27334b08d6365a4e9c3edd0371e0e7ddd2d8f99}"
GODOT_DIR="$ROOT/work/godot-3x"

mkdir -p "$OUT_DIR" "$ROOT/work"

if [ ! -d "$GODOT_DIR/.git" ]; then
    echo "::group::Clone godotengine/godot 3.x @ $GODOT_SHA"
    mkdir -p "$GODOT_DIR"
    git -C "$GODOT_DIR" init
    git -C "$GODOT_DIR" remote add origin https://github.com/godotengine/godot.git
    git -C "$GODOT_DIR" fetch --depth 1 origin "$GODOT_SHA"
    git -C "$GODOT_DIR" checkout FETCH_HEAD
    echo "::endgroup::"
fi

echo "::group::Apply Brotato-iOS Godot 3.7.dev patches"
python3 "$ROOT/godot-patches/apply_patches.py" "$GODOT_DIR"
echo "::endgroup::"

echo "::group::Build libgodot.iphone.opt.arm64.a via SCons"
XCODE_DEV="$(xcode-select -p)"
IPHONE_TOOLCHAIN="$XCODE_DEV/Toolchains/XcodeDefault.xctoolchain"
IPHONE_SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

pushd "$GODOT_DIR" >/dev/null
scons -j"$JOBS" \
    platform=iphone \
    arch=arm64 \
    target=release \
    tools=no \
    optimize=speed \
    lto=none \
    deprecated=yes \
    IPHONEPATH="$IPHONE_TOOLCHAIN" \
    IPHONESDK="$IPHONE_SDK" \
    module_arkit_enabled=no \
    module_bullet_enabled=no \
    module_camera_enabled=no \
    module_csg_enabled=no \
    module_gridmap_enabled=no \
    module_mobile_vr_enabled=no \
    module_theora_enabled=no \
    module_visual_script_enabled=no \
    module_webm_enabled=no
popd >/dev/null

LIB_SRC="$(find "$GODOT_DIR/bin" -name 'libgodot*.a' | head -n 1)"
if [ ! -f "$LIB_SRC" ]; then
    echo "ERROR: libgodot*.a not found in $GODOT_DIR/bin" >&2
    ls -la "$GODOT_DIR/bin" >&2
    exit 1
fi
cp -f "$LIB_SRC" "$OUT_DIR/libgodot.iphone.opt.arm64.a"
echo "$GODOT_SHA" > "$OUT_DIR/GODOT_SHA.txt"
ls -lh "$OUT_DIR/libgodot.iphone.opt.arm64.a"
echo "::endgroup::"
