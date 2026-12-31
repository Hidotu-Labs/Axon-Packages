#!/usr/bin/env bash
set -euo pipefail
name=kria
version="2.2.0"
source_url="https://github.com/Kria-Labs/kria-lang/archive/e097f21748a5f8e889ef7b91bbdd05b8f2f55318.tar.gz"
source_sha256="29bbff50e2008c9d1b2762f8b205f8123ad76e4a278529b70d735b4ebc96dd9c"
source "$(dirname "$0")/archive-build.sh"

rust_binary kria
install -Dm644 README.md "$usr/share/doc/kria/README.md"
install -Dm644 LICENSE "$usr/share/licenses/kria/LICENSE"
package
