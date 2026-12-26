#!/usr/bin/env bash
set -euo pipefail
name=fd
version="10.5.2"
source_url="https://github.com/sharkdp/fd/archive/refs/tags/v10.5.2.tar.gz"
source_sha256="8991b6504cac33c00528050622dfe3f2a0db1be1a6faf99f69b46d1a8f737dc5"
source "$(dirname "$0")/archive-build.sh"

rust_binary fd
make install prefix=/usr DESTDIR="$stage"
gzip -n "$usr/share/man/man1/fd.1"
install -Dm644 LICENSE-MIT -t "$usr/share/licenses/fd"
package
