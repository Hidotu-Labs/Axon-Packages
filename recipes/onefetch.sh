#!/usr/bin/env bash
set -euo pipefail
name=onefetch
version="3.5.0"
source_url="https://github.com/o2sh/onefetch/archive/refs/tags/3.5.0.tar.gz"
source_sha256="6536120c1d5d1a8a4de1aca8da58ed3b38fc8d54dfa93cb09e754cb8a9945fe3"
source "$(dirname "$0")/archive-build.sh"

rust_binary onefetch
package
