#!/usr/bin/env bash
set -euo pipefail

recipe_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$recipe_dir/.." && pwd)
work_dir=$(mktemp -d)
source_archive="$work_dir/strace-7.4.tar.xz"
source_url="https://strace.io/files/7.4/strace-7.4.tar.xz"
source_sha256="0f25f761009ddf1da342570ee30ebcda48306a30a88c3689aa99f7ee8f4ec2b4"
source_dir="$work_dir/strace-7.4"
stage_dir="$work_dir/stage"
output="$repo_root/pkgs/strace-7.4-x86_64.tar.gz"

trap 'rm -rf "$work_dir"' EXIT

curl -fL --retry 2 -o "$source_archive" "$source_url"
printf '%s  %s\n' "$source_sha256" "$source_archive" | sha256sum -c -
tar -xJf "$source_archive" -C "$work_dir"
source "$recipe_dir/build-env.sh"

cd "$source_dir"
./configure --prefix=/usr --enable-mpers=no CFLAGS="$CFLAGS"
make -j2
make install DESTDIR="$stage_dir"

mkdir -p "$repo_root/pkgs"
(
    cd "$stage_dir"
    tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner -cf - usr |
        gzip -n > "$output"
)
printf 'Built %s (%s bytes)\n' "$output" "$(stat -c '%s' "$output")"
