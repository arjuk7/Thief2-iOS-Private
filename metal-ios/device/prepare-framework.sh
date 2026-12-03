#!/usr/bin/env bash
# Reuse the verified device library while its build inputs match the known-good device release.
# Otherwise compile from the pinned renderer sources in the supplied checkout.
set -euo pipefail
kit=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "${1:?prepared source root}" && pwd)
mkdir -p "${2:?framework destination}"
dest=$(cd "$2" && pwd)
release=https://github.com/arjuk7/Thief2-iOS-Private/releases/download/iphone-test-46270259563/Thief2-Metal-iPhone.ipa
expected=f9a72bcf42bbf0b721d08774c4821fa42a5da56540e82a79c05a34ab95ab0e29
inputs=$(cd "$kit" && cat rtgl1-ios.patch device/metal-lightmaps.patch device/metal-frame-lifetime.patch prepare-sources.sh build-renderer.sh | shasum -a 256 | cut -d' ' -f1)
if [[ "$inputs" == 7207479edc3192309d2172dc10610a7d9c669f7e03cc09e67fd9b4894d68ea75 ]] && curl -fsSL --retry 2 "$release" -o "$dest/seed.ipa"; then
  echo "$expected  $dest/seed.ipa" | shasum -a 256 -c -
  unzip -oq "$dest/seed.ipa" 'Payload/Thief2.app/Frameworks/RTGL1.framework/*' -d "$dest/seed"
  ditto "$dest/seed/Payload/Thief2.app/Frameworks/RTGL1.framework" "$dest/RTGL1.framework"
else
  command -v glslangValidator || command -v glslang || brew install glslang
  xcrun --sdk iphoneos metal --version || xcodebuild -downloadComponent MetalToolchain
  bash "$kit/build-renderer.sh" "$root" device
  frame=$(find "$root/iphone" -type d -name RTGL1.framework -print -quit)
  ditto "$frame" "$dest/RTGL1.framework"
fi
xcrun vtool -show-build "$dest/RTGL1.framework/RTGL1" | grep -E 'platform +IOS$'
