#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$ROOT/work/host-test"
rm -rf "$WORK"
mkdir -p "$WORK"

echo "::group::Compile C helpers (BrotatoZipArchive + BrotatoStexTranscoder) for macOS host"
clang -O2 -c "$ROOT/native/BrotatoZipArchive.c" -o "$WORK/BrotatoZipArchive.o"
clang -O2 -c "$ROOT/native/BrotatoStexTranscoder.c" -o "$WORK/BrotatoStexTranscoder.o"
echo "::endgroup::"

echo "::group::Compile & run BrotatoAutoCompat Swift unit tests"
cat > "$WORK/HostBridge.h" << 'EOF'
#include "BrotatoZipArchive.h"
#include "BrotatoStexTranscoder.h"
EOF

swiftc -O \
    -import-objc-header "$WORK/HostBridge.h" \
    -I "$ROOT/native" \
    "$ROOT/native/compat/BrotatoAutoCompat.swift" \
    "$ROOT/tests/AutoCompatTests.swift" \
    "$WORK/BrotatoZipArchive.o" \
    "$WORK/BrotatoStexTranscoder.o" \
    -lz \
    -o "$WORK/AutoCompatTests"

"$WORK/AutoCompatTests"
echo "::endgroup::"
