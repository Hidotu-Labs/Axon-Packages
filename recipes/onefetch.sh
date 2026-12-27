#!/usr/bin/env bash
set -euo pipefail
name=onefetch
version="3.6.0"
source_url="https://github.com/o2sh/onefetch/archive/refs/tags/3.6.0.tar.gz"
source_sha256="116492e31d24e9f3a69701c6ab2774cb8a43deeadb72aa7d953ec9f0f91a074b"
source "$(dirname "$0")/archive-build.sh"

rust_binary onefetch
package
