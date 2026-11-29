#!/usr/bin/env bash
# Reuse the verified device library while its build inputs match the first release.
# Otherwise compile from the pinned renderer sources in the supplied checkout.
set -euo pipefail
kit=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "${1:?prepared source root}" && pwd)
mkdir -p "${2:?framework destination}"
dest=$(cd "$2" && pwd)
release=https://github.com/arjuk7/Thief2-iOS-Private/releases/download/iphone-test-46227677596/Thief2-Metal-iPhone.ipa
expected=a7636c5c1fb9444097b5832105c52e468ebf74b512078b31b7e1d7f1941972b9
inputs=$(cd "$kit" && cat rtgl1-ios.patch device/metal-lightmaps.patch device/metal-frame-lifetime.patch prepare-sources.sh build-renderer.sh | shasum -a 256 | cut -d' ' -f1)
if [[ "$inputs" == f68726eac036b71420ce73724d15b3df18fa7b7608e4039a6ac43c863843a7c8 ]] && curl -fsSL --retry 2 "$release" -o "$dest/seed.ipa"; then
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
