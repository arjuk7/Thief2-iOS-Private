#!/usr/bin/env bash
set -euo pipefail
build_root="$(cd "${1:?Pass the directory created by prepare-sources.sh}" && pwd)"
rg_dir="$build_root/renderer"
shader_compiler="${GLSLANG_VALIDATOR:-$(command -v glslangValidator || command -v glslang || true)}"
[[ -x "$shader_compiler" ]] || { echo "A host glslang executable is required" >&2; exit 1; }
cmake -S "$rg_dir/Source/Metal/Tools" -B "$build_root/host-tools" -G "Unix Makefiles" \
  -DRG_SPIRV_CROSS_DIR="$build_root/SPIRV-Cross" -DCMAKE_BUILD_TYPE=Release
cmake --build "$build_root/host-tools" --target SpirvToMsl --parallel "${BUILD_JOBS:-2}"
translator="$build_root/host-tools/SpirvToMsl"
if [[ ${2:-device} == shaders ]]; then
  exec python3 "$rg_dir/Source/Metal/CompileShadersMetal.py" --sdk iphoneos --msl-only \
    --shaders "$rg_dir/Source/Shaders" --generated "$rg_dir/Source/Generated" \
    --build "$build_root/shader-temp" --output "$build_root/ios-shaders" \
    --spirv-to-msl "$translator" --glslang "$shader_compiler"
fi
[[ ${2:-device} == device ]] || { echo "Choose shaders or device" >&2; exit 1; }
xcodebuild -version
xcrun --sdk iphoneos metal --version
git -C "$rg_dir" submodule update --init --recursive -- Source/glaze Source/glm Source/cgltf
cmake -S "$rg_dir" -B "$build_root/iphone" -G Xcode \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DRG_WITH_METAL=ON -DRG_WITH_EXAMPLES=OFF \
  -DRG_HOST_SPIRV_TO_MSL="$translator" -DRG_GLSLANG="$shader_compiler"
cmake --build "$build_root/iphone" --target RayTracedGL1 --config Release --parallel "${BUILD_JOBS:-2}"
frame="$(find "$build_root/iphone" -type d -name RTGL1.framework -print -quit)"
[[ -n "$frame" && -s "$frame/RTGL1" && -s "$frame/RTGL1.metallib" && -s "$frame/shaders/RtRaygenPrimary.metallib" ]]
xcrun vtool -show-build "$frame/RTGL1" | tee "$build_root/framework-platform.txt"
grep -Eq 'platform +IOS$' "$build_root/framework-platform.txt"
echo "iPhone framework: $frame"
echo "App resource: $rg_dir/Tools/BlueNoise_LDR_RGBA_128.ktx2 -> rt/BlueNoise_LDR_RGBA_128.ktx2"
