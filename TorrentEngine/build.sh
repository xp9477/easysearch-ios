#!/bin/bash
set -euo pipefail
cd "$SRCROOT/TorrentEngine"
export PATH="${GOROOT:-$HOME/.local/go}/bin:$PATH:/opt/homebrew/bin:/usr/local/bin"
export GOOS=ios CGO_ENABLED=1
export CC="$(xcrun --sdk "$PLATFORM_NAME" -f clang)"
sdk="$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)"
suffix=""
if [[ "$PLATFORM_NAME" == iphonesimulator ]]; then suffix="-simulator"; fi
archives=()
for arch in $ARCHS; do
    case "$arch" in
        arm64) export GOARCH=arm64 ;;
        x86_64) export GOARCH=amd64 ;;
        *) exit 1 ;;
    esac
    export CGO_CFLAGS="-target $arch-apple-ios${IPHONEOS_DEPLOYMENT_TARGET}$suffix -isysroot $sdk"
    export CGO_CXXFLAGS="$CGO_CFLAGS" CGO_LDFLAGS="$CGO_CFLAGS"
    archive="$TARGET_TEMP_DIR/BT-$arch.a"
    go build -mod=readonly -tags nosqlite,noboltdb -buildmode=c-archive -trimpath -ldflags="-s -w" -o "$archive" .
    archives+=("$archive")
done
xcrun lipo -create "${archives[@]}" -output "$BUILT_PRODUCTS_DIR/libEasyBT.a"
