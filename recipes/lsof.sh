#!/usr/bin/env bash
set -euo pipefail
name=lsof
version="4.99.7.axon1"
source_url="https://github.com/lsof-org/lsof/archive/refs/tags/4.99.7.tar.gz"
source_sha256="bac1b0acbc50aede42fc97dffaa0b0475e97973e36a6351de5f349c6155afc68"
source "$(dirname "$0")/archive-build.sh"

patch -p1 < "$recipe_dir/lsof-ascension.patch"
autoreconf -fi
export SOURCE_DATE_EPOCH=1
./configure --prefix=/usr --libdir=/usr/lib --disable-static --without-selinux --enable-security --enable-no-sock-security
make -j2
make install DESTDIR="$stage"
gzip -n "$usr/share/man/man8/lsof.8"
install -Dm644 COPYING -t "$usr/share/licenses/lsof"
LD_LIBRARY_PATH="$usr/lib" bash "$recipe_dir/check-platform.sh" "$usr/bin/lsof" -v
package
