#!/usr/bin/env bash
set -euo pipefail
kit_dir=$(cd "$(dirname "$0")" && pwd)
source_dir=$(cd "${1:?provide the prepared source directory}" && pwd)
engine="$source_dir/engine/src"
test_build=$(mktemp -d)
trap 'rm -rf "$test_build"' EXIT
read -r -a sdl_flags <<<"$(pkg-config --cflags sdl2)"
read -r -a sdl_libs <<<"$(pkg-config --libs sdl2)"
includes=(-I"$engine/h" -I"$engine/inc" -I"$engine/unixsrc/platform" -I"$engine/unixsrc/render" -I"$source_dir/renderer/Include")
for dir in "$engine"/libsrc/*/ "$engine"/src/*/; do includes+=("-I$dir"); done
"${CXX:-g++}" -std=c++20 -Os -w -ffunction-sections -fdata-sections -include types.h -include platform_io.h \
    -DRGB_LIGHTING -DBIG_LIGHTMAPS -DSOFTWARE_RGB -DSCHEMA_LOADING -DDARK_RT -DTARGET_OS_IOS=1 \
    -include "$kit_dir/evidence/host-apple-declaration.h" "${includes[@]}" "${sdl_flags[@]}" \
    "$kit_dir/evidence/settings-test.cpp" -o "$test_build/settings-test" -Wl,--gc-sections "${sdl_libs[@]}" -lz
XDG_DATA_HOME="$test_build/prefs" "$test_build/settings-test"
