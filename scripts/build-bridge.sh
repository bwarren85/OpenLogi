#!/bin/sh
# Builds mxbar-bridge for both Mac architectures and packages it for Xcode:
#   app/Frameworks/MXBarBridge.xcframework  static library + C header + modulemap
#   app/MXBar/Generated/mxbar_bridge.swift  UniFFI Swift bindings
# Xcode runs this as a pre-build phase; it can also be run by hand.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
"$ROOT/scripts/check-toolchain.sh"

# Xcode runs build phases with a minimal PATH and its own SDK settings.
export PATH="$HOME/.cargo/bin:$PATH"
unset SDKROOT
# C dependencies (ring, under the asset fetch's TLS) need the macOS SDK's headers.
SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export SDKROOT
export MACOSX_DEPLOYMENT_TARGET=26.0

TARGETS="aarch64-apple-darwin x86_64-apple-darwin"
LIB=libmxbar_bridge.a
OUT="$ROOT/target/mxbar-bridge"
FRAMEWORK="$ROOT/app/Frameworks/MXBarBridge.xcframework"
GENERATED="$ROOT/app/MXBar/Generated"

for target in $TARGETS; do
    cargo build -p mxbar-bridge --lib --release --target "$target"
done

rm -rf "$OUT"
mkdir -p "$OUT/universal" "$OUT/headers" "$OUT/swift"
lipo -create $(for t in $TARGETS; do echo "target/$t/release/$LIB"; done) \
    -output "$OUT/universal/$LIB"

# The frameworks the Rust crates link against (from `--print native-static-libs`),
# so Swift picks them up through the modulemap with no extra Xcode settings.
BINDGEN="cargo run -q -p mxbar-bridge --features bindgen --bin uniffi-bindgen-swift --"
$BINDGEN "$OUT/universal/$LIB" "$OUT/headers" --headers --modulemap \
    --module-name mxbar_bridgeFFI --modulemap-filename module.modulemap \
    --link-frameworks CoreFoundation --link-frameworks Foundation \
    --link-frameworks IOKit --link-frameworks AVFoundation \
    --link-frameworks CoreMedia --link-frameworks CoreVideo
$BINDGEN "$OUT/universal/$LIB" "$OUT/swift" --swift-sources

rm -rf "$FRAMEWORK"
xcodebuild -create-xcframework \
    -library "$OUT/universal/$LIB" -headers "$OUT/headers" \
    -output "$FRAMEWORK" >/dev/null

mkdir -p "$GENERATED"
cp "$OUT"/swift/*.swift "$GENERATED/"

# Xcode copies the library out of the XCFramework before this phase runs,
# so on its own a build links the previous build's Rust code. Refresh that
# copy so every build links the library just made. (Its copy of the headers
# still lags, so a change to the bridge's API needs a second build.)
if [ -n "${BUILT_PRODUCTS_DIR:-}" ] && [ -f "$BUILT_PRODUCTS_DIR/$LIB" ]; then
    cp "$OUT/universal/$LIB" "$BUILT_PRODUCTS_DIR/$LIB"
fi
echo "mxbar-bridge: $FRAMEWORK"
