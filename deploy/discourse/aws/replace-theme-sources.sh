#!/usr/bin/env bash
# Replace complete theme sources so removed modules cannot survive an upgrade.
# Called only after a reviewed release is unpacked; this does not import themes.
set -euo pipefail
release_dir="${1:?Pass unpacked release directory}"
shared="${2:?Pass shared release directory}"
workspace=$(mktemp -d "$shared/.theme-sources.XXXXXX")
replaced=()
restore_on_failure() {
  local code=$? name
  trap - EXIT
  if (( code != 0 )); then
    for name in ${replaced[@]+"${replaced[@]}"}; do
      rm -rf -- "$shared/$name"
      if test -e "$workspace/previous-$name"; then
        mv "$workspace/previous-$name" "$shared/$name" || exit "$code"
      fi
    done
  fi
  rm -rf -- "$workspace"
  exit "$code"
}
trap restore_on_failure EXIT
for name in sidebar interface; do
  mkdir "$workspace/$name"
  tar -xzf "$release_dir/svdex-$name.tar.gz" -C "$workspace/$name"
  test -f "$workspace/$name/about.json"
done
for name in sidebar interface; do
  if test -e "$shared/$name"; then
    previous="$release_dir/previous-$name-sources"
    test ! -e "$previous"
    cp -a "$shared/$name" "$previous"
  fi
done
for name in sidebar interface; do
  if test -e "$shared/$name"; then mv "$shared/$name" "$workspace/previous-$name"; fi
  replaced+=("$name")
  mv "$workspace/$name" "$shared/$name"
done
