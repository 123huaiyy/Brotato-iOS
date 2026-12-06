#!/usr/bin/env bash
# Compiles Brotato-iOS native C/ObjC++/SwiftUI/SwiftSteam layer and links with
# prebuilt libgodot.iphone.opt.arm64.a -> out/Brotato-iOS-Shell-unsigned.ipa.
# Contains ZERO copyrighted game files; Brotato.pck & official icons are injected locally.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_LIB_DIR="${GODOT_LIB_DIR:-$ROOT/work/godot-out}"
GODOT_LIB="$GODOT_LIB_DIR/libgodot.iphone.opt.arm64.a"
WORK="$ROOT/work/ios-link"
OUT="$ROOT/out"
MIN_IOS="16.0"

if [ ! -f "$GODOT_LIB" ]; then
    echo "ERROR: Missing $GODOT_LIB" >&2
    exit 1
fi

rm -rf "$WORK" "$OUT"
mkdir -p "$WORK/obj" "$WORK/Payload/Brotato.app" "$OUT"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
CC="$(xcrun --sdk iphoneos -f clang)"
CXX="$(xcrun --sdk iphoneos -f clang++)"
SWIFTC="$(xcrun --sdk iphoneos -f swiftc)"
TARGET_TRIPLE="arm64-apple-ios${MIN_IOS}"
COMMON_CFLAGS=(-isysroot "$SDK" -arch arm64 -miphoneos-version-min="$MIN_IOS" -O2)

echo "::group::Compile C & Objective-C helpers"
"$CC" "${COMMON_CFLAGS[@]}" -I "$ROOT/native" -c "$ROOT/native/BrotatoZipArchive.c" -o "$WORK/obj/BrotatoZipArchive.o"
"$CC" "${COMMON_CFLAGS[@]}" -I "$ROOT/native" -c "$ROOT/native/BrotatoStexTranscoder.c" -o "$WORK/obj/BrotatoStexTranscoder.o"
"$CC" "${COMMON_CFLAGS[@]}" -I "$ROOT/native/workshop/SwiftSteam" -c "$ROOT/native/workshop/SwiftSteam/chunk_zip.c" -o "$WORK/obj/chunk_zip.o"
"$CC" "${COMMON_CFLAGS[@]}" -I "$ROOT/native/workshop/SwiftSteam" -c "$ROOT/native/workshop/SwiftSteam/lzma_shim.c" -o "$WORK/obj/lzma_shim.o"
"$CC" "${COMMON_CFLAGS[@]}" -I "$ROOT/native/workshop/SwiftSteam" -c "$ROOT/native/workshop/SwiftSteam/zstd_edu.c" -o "$WORK/obj/zstd_edu.o"
"$CC" "${COMMON_CFLAGS[@]}" -fobjc-arc -I "$ROOT/native" -c "$ROOT/native/SVDownloader.m" -o "$WORK/obj/SVDownloader.o"
echo "::endgroup::"

echo "::group::Compile Swift (AutoCompat + Minimalist Touch UI + Steam Workshop + NexusMods + LCModHub Bridge)"
SWIFT_FILES=()
while IFS= read -r -d '' f; do
    SWIFT_FILES+=("$f")
done < <(find "$ROOT/native/compat" "$ROOT/native/ui" "$ROOT/native/workshop" -name '*.swift' -print0 | sort -z)

echo "Compiling ${#SWIFT_FILES[@]} Swift source files..."
"$SWIFTC" \
    -target "$TARGET_TRIPLE" \
    -sdk "$SDK" \
    -O \
    -whole-module-optimization \
    -module-name BrotatoSwift \
    -parse-as-library \
    -import-objc-header "$ROOT/native/BrotatoBridgingHeader.h" \
    -I "$ROOT/native" \
    -I "$ROOT/native/workshop/SwiftSteam" \
    -emit-objc-header \
    -emit-objc-header-path "$WORK/BrotatoSwift-Swift.h" \
    -emit-object \
    -o "$WORK/obj/BrotatoSwift.o" \
    "${SWIFT_FILES[@]}"
echo "::endgroup::"

echo "::group::Compile Objective-C++ Godot <-> Swift bridge"
"$CXX" "${COMMON_CFLAGS[@]}" \
    -std=c++17 \
    -fobjc-arc \
    -I "$ROOT/native" \
    -I "$WORK" \
    -c "$ROOT/native/BrotatoNativeBridge.mm" \
    -o "$WORK/obj/BrotatoNativeBridge.o"
echo "::endgroup::"

echo "::group::Link final iOS arm64 Brotato Mach-O executable"
SWIFT_LIB_DIR="$(dirname "$SWIFTC")/../lib/swift/iphoneos"
CLANG_RT_DIR="$("$CC" -print-resource-dir)/lib/darwin"

"$CXX" \
    -isysroot "$SDK" \
    -arch arm64 \
    -miphoneos-version-min="$MIN_IOS" \
    -ObjC \
    -Wl,-dead_strip \
    -L"$SWIFT_LIB_DIR" \
    -L"$SDK/usr/lib/swift" \
    -Wl,-rpath,/usr/lib/swift \
    "$WORK/obj/BrotatoNativeBridge.o" \
    "$WORK/obj/BrotatoSwift.o" \
    "$WORK/obj/BrotatoZipArchive.o" \
    "$WORK/obj/BrotatoStexTranscoder.o" \
    "$WORK/obj/SVDownloader.o" \
    "$WORK/obj/chunk_zip.o" \
    "$WORK/obj/lzma_shim.o" \
    "$WORK/obj/zstd_edu.o" \
    "$GODOT_LIB" \
    -framework AVFoundation \
    -framework AudioToolbox \
    -framework Combine \
    -framework CoreAudio \
    -framework CoreFoundation \
    -framework CoreGraphics \
    -framework CoreImage \
    -framework CoreMedia \
    -framework CoreMotion \
    -framework CoreText \
    -framework CoreVideo \
    -framework CryptoKit \
    -framework Foundation \
    -framework GameController \
    -framework MediaPlayer \
    -framework Metal \
    -framework Network \
    -framework OpenGLES \
    -framework QuartzCore \
    -framework Security \
    -framework SwiftUI \
    -framework SystemConfiguration \
    -framework UIKit \
    -framework UniformTypeIdentifiers \
    -framework WebKit \
    -weak_framework CoreHaptics \
    -weak_framework AVFAudio \
    -lz \
    -llzma \
    -liconv \
    -lcompression \
    -lc++ \
    -o "$WORK/Payload/Brotato.app/Brotato"

chmod 0755 "$WORK/Payload/Brotato.app/Brotato"
cp -f "$ROOT/native/Info.plist" "$WORK/Payload/Brotato.app/Info.plist"
printf 'APPL????' > "$WORK/Payload/Brotato.app/PkgInfo"

file "$WORK/Payload/Brotato.app/Brotato"
otool -L "$WORK/Payload/Brotato.app/Brotato"
ls -lh "$WORK/Payload/Brotato.app/Brotato"
echo "::endgroup::"

echo "::group::Package Brotato-iOS-Shell-unsigned.ipa"
pushd "$WORK" >/dev/null
zip -q -r -y "$OUT/Brotato-iOS-Shell-unsigned.ipa" Payload
popd >/dev/null
ls -lh "$OUT/Brotato-iOS-Shell-unsigned.ipa"
echo "::endgroup::"
