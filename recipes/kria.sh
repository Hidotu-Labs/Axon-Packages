#!/usr/bin/env bash
set -euo pipefail
name=kria
version="2.1.0"
source_url="https://github.com/Kria-Labs/kria-lang/archive/f7e698c6498395ed462ae0134a7918ed9327bcb5.tar.gz"
source_sha256="b88051d4dc6d33322ea3d641c7dc23601abd98d1c13a19a188951fc927b885bd"
source "$(dirname "$0")/archive-build.sh"

rust_binary kria
install -Dm644 README.md "$usr/share/doc/kria/README.md"
install -Dm644 LICENSE "$usr/share/licenses/kria/LICENSE"
package
