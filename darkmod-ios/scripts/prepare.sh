#!/usr/bin/env bash
set -euo pipefail
port=$(cd "$(dirname "$0")/.." && pwd)
root=${1:?pass an empty or previously prepared build directory}
rev=4a14e1ab186160394ed37dc8c204104bc725b218
donor="$root/mobile"
if [[ ! -d "$donor/.git" ]]; then
  mkdir -p "$donor"
  git -C "$donor" init -q
  git -C "$donor" remote add origin https://github.com/glKarin/com.n0n3m4.diii4a.git
  git -C "$donor" sparse-checkout init --cone
  git -C "$donor" sparse-checkout set Q3E/src/main/jni/darkmod Q3E/src/main/assets/pak/darkmod \
    Q3E/src/main/jni/deplibs/{SDL2/include,libjpeg,libpng,libvorbis,libogg,pugixml,curl,minizip}
  git -C "$donor" fetch -q --filter=blob:none --depth=1 origin "$rev"
  git -C "$donor" checkout -q --detach FETCH_HEAD
fi
test "$(git -C "$donor" rev-parse HEAD)" = "$rev"
engine="$donor/Q3E/src/main/jni/darkmod"
if ! git -C "$donor" apply --reverse --check "$port/engine.patch" 2>/dev/null; then
  git -C "$donor" apply "$port/engine.patch"
fi
python3 "$port/scripts/shaders.py" "$donor/Q3E/src/main/assets/pak/darkmod/glprogs.pk4" "$root/resources/z_tdm_ios.pk4"
