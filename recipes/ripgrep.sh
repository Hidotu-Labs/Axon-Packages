#!/usr/bin/env bash
set -euo pipefail
name=ripgrep
version="16.0.0.axon1"
source_url="https://github.com/BurntSushi/ripgrep/archive/refs/tags/16.0.0.tar.gz"
source_sha256="17e7a1a0db80ed9618a0963c7ae4aecb8fce25c70cf7ebed514daf2b38a0d153"
source "$(dirname "$0")/archive-build.sh"

PCRE2_SYS_STATIC=1 rust_binary rg --features pcre2
"$usr/bin/rg" --pcre2-version
rg="$usr/bin/rg"
mkdir -p "$usr/share/"{man/man1,bash-completion/completions,fish/vendor_completions.d,zsh/site-functions}
"$rg" --generate man | gzip -n > "$usr/share/man/man1/rg.1.gz"
"$rg" --generate complete-bash > "$usr/share/bash-completion/completions/rg"
"$rg" --generate complete-fish > "$usr/share/fish/vendor_completions.d/rg.fish"
"$rg" --generate complete-zsh > "$usr/share/zsh/site-functions/_rg"
install -Dm644 README.md -t "$usr/share/doc/ripgrep"
install -Dm644 COPYING LICENSE-MIT UNLICENSE -t "$usr/share/licenses/ripgrep"
package
