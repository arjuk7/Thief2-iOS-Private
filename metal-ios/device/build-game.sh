#!/usr/bin/env bash
set -euo pipefail
device=$(cd "$(dirname "$0")" && pwd)
root=$(cd "${1:?prepared build root}" && pwd)
sdk=iphoneos
target_arch=arm64
if [[ ${2:-} == simulator ]]; then
  sdk=iphonesimulator
  target_arch=$(uname -m)
else
  framework=$(cd "${2:?directory containing built RTGL1 framework}" && pwd)/RTGL1.framework
  test -f "$framework/shaders/RtRaygenPrimary.metallib"
fi
src="$root/engine/src"
git -C "$root/engine" apply --reverse --check "$device/engine-device.patch" 2>/dev/null || git -C "$root/engine" apply "$device/engine-device.patch"
git -C "$root/engine" apply --reverse --check "$device/resource-startup.patch" 2>/dev/null || git -C "$root/engine" apply "$device/resource-startup.patch"
git -C "$root/engine" apply --reverse --check "$device/guest-resources.patch" 2>/dev/null || git -C "$root/engine" apply "$device/guest-resources.patch"
git -C "$root/engine" apply --reverse --check "$device/enhanced-lighting.patch" 2>/dev/null || git -C "$root/engine" apply "$device/enhanced-lighting.patch"
git -C "$root/engine" apply --reverse --check "$device/presentation.patch" 2>/dev/null || git -C "$root/engine" apply "$device/presentation.patch"
git -C "$root/engine" apply --reverse --check "$device/touch-wheel.patch" 2>/dev/null || git -C "$root/engine" apply "$device/touch-wheel.patch"
git -C "$root/engine" apply --reverse --check "$device/phone-shadows.patch" 2>/dev/null || git -C "$root/engine" apply "$device/phone-shadows.patch"
cp "$device/phone_touch.inl" "$device/PhoneControls.h" "$src/unixsrc/render/"
for entry in "src/dark/drkinvui.cpp phone_inventory.inl" "src/framewrk/gen_bind.cpp phone_motion.inl"; do
  read -r unit bridge <<< "$entry"
  folder=$(dirname "$src/$unit")
  cp "$device/$bridge" "$device/PhoneControls.h" "$folder/"
  if ! grep -Fq "$bridge" "$src/$unit"; then
    printf '\n#include "%s"\n' "$bridge" >> "$src/$unit"
  fi
done
prefix="$root/prefix"
common=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_MACOSX_BUNDLE=OFF -DCMAKE_SYSTEM_NAME=iOS "-DCMAKE_OSX_SYSROOT=$sdk" "-DCMAKE_OSX_ARCHITECTURES=$target_arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY "-DCMAKE_INSTALL_PREFIX=$prefix")
if command -v ccache >/dev/null; then common+=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache); fi
fetch() {
  if [[ ! -d "$root/$1/.git" ]]; then git clone --quiet --depth=1 --branch "$3" "https://github.com/$2.git" "$root/$1"; fi
}
fetch SDL libsdl-org/SDL release-2.32.10
# Replay concurrent SDL contacts against the same gesture handler compiled into the game.
c++ -std=c++17 -I "$root/SDL/include" "$device/tests/touch-controls.cpp" -o "$root/test-touch"
"$root/test-touch"
fetch png pnggroup/libpng v1.6.54
fetch squirrel albertodemichelis/squirrel v3.2
fetch ogg xiph/ogg v1.3.5
fetch vorbis xiph/vorbis v1.3.7
git -C "$root/squirrel" apply --reverse --check "$device/squirrel-ios.patch" 2>/dev/null || git -C "$root/squirrel" apply "$device/squirrel-ios.patch"
cmake -S "$root/SDL" -B "$root/sdl-build" "${common[@]}" -DSDL_STATIC=ON -DSDL_SHARED=OFF -DSDL_TEST=OFF
cmake --build "$root/sdl-build" --target install --parallel 3
cmake -S "$root/png" -B "$root/png-build" "${common[@]}" -DPNG_SHARED=OFF -DPNG_STATIC=ON -DPNG_TESTS=OFF -DPNG_TOOLS=OFF
cmake --build "$root/png-build" --target install --parallel 3
cmake -S "$src" -B "$root/game-build" "${common[@]}" "-DSDL2_DIR=$prefix/lib/cmake/SDL2" "-DPNG_LIBRARY=$prefix/lib/libpng16.a" "-DPNG_PNG_INCLUDE_DIR=$prefix/include" "-DDARK_RTGL1_INCLUDE=$root/renderer/Include" "-DDARK_SQUIRREL_SOURCE=$root/squirrel" "-DDARK_OGG_SOURCE=$root/ogg" "-DDARK_VORBIS_SOURCE=$root/vorbis" "-DDARK_IOS_UI=$device/PhoneUI.m"
ninja -C "$root/game-build" -j3 -k8 thief2
app="$root/package/Payload/Thief2.app"
mkdir -p "$app/Frameworks" "$app/rt"
cp -R "$device/glyphs" "$app/"
cp "$root/game-build/thief-runner" "$app/Thief2"
if [[ $sdk == iphoneos ]]; then ditto "$framework" "$app/Frameworks/RTGL1.framework"; fi
cp "$root/renderer/Tools/BlueNoise_LDR_RGBA_128.ktx2" "$app/rt/"
cp "$device/BuildInfo.plist" "$app/Info.plist"
plutil -lint "$app/Info.plist"
if [[ $sdk == iphonesimulator ]]; then
  plutil -replace CFBundleSupportedPlatforms.0 -string iPhoneSimulator "$app/Info.plist"
  xcrun vtool -show-build "$app/Thief2" | grep -E 'platform +IOSSIMULATOR$'
  codesign --force --sign - "$app"
  exit 0
fi
xcrun vtool -show-build "$app/Thief2" | grep -E 'platform +IOS$'
otool -L "$app/Thief2"
ditto -c -k --keepParent "$root/package/Payload" "$root/Thief2-Metal-iPhone.ipa"
unzip -tq "$root/Thief2-Metal-iPhone.ipa"
shasum -a 256 "$root/Thief2-Metal-iPhone.ipa"
