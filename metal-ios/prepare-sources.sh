#!/usr/bin/env bash
set -euo pipefail
kit_dir="$(cd "$(dirname "$0")" && pwd)"
build_root="${1:?Pass a working directory for the donor sources}"
mkdir -p "$build_root"
build_root="$(cd "$build_root" && pwd)"
checkout() {
  local dir="$build_root/$1" url="$2" sha="$3"
  if [[ ! -d "$dir" ]]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
  fi
  [[ "$(git -C "$dir" remote get-url origin)" == "$url" ]] || { echo "Unexpected origin in $dir" >&2; exit 1; }
  if ! git -C "$dir" rev-parse --verify -q HEAD >/dev/null; then
    git -C "$dir" fetch --depth=1 origin "$sha"
    git -C "$dir" switch --detach FETCH_HEAD
  fi
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$sha" ]] || { echo "Unexpected revision in $dir" >&2; exit 1; }
}
apply_change() {
  local dir="$build_root/$1" patch="$kit_dir/$2"
  if git -C "$dir" apply --reverse --check "$patch" 2>/dev/null; then return; fi
  git -C "$dir" apply --check "$patch"
  git -C "$dir" apply "$patch"
}
checkout engine https://github.com/loui1989/thief-rt-mac.git 7b9cabc233d665291412123c323f18fef7faef64
checkout renderer https://github.com/loui1989/RayTracedGL1.git 871a1445353123235e360fc83cd42ad6cedafb93
checkout SPIRV-Cross https://github.com/KhronosGroup/SPIRV-Cross.git 7affe74d77f93a622bb5002789d5332d32e512ee
apply_change engine engine-ios.patch
apply_change renderer rtgl1-ios.patch
apply_change renderer device/metal-lightmaps.patch
apply_change renderer device/metal-frame-lifetime.patch
