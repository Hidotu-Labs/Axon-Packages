#!/usr/bin/env bash
set -euo pipefail
name=fzf
version="0.76.0"
source_url="https://github.com/junegunn/fzf/archive/refs/tags/v0.76.0.tar.gz"
source_sha256="9e2d0314b6c580c56a64c23cafa652a61df43ca6682b8dcdc8f03187f452a811"
source "$(dirname "$0")/archive-build.sh"

go build -mod=readonly -trimpath -ldflags "-s -w -X main.version=$version -X main.revision=axon" -o "$usr/bin/fzf" .
"$usr/bin/fzf" --version | grep -F "$version"
install -m755 bin/fzf-tmux "$usr/bin/"
install -Dm644 man/man1/*.1 -t "$usr/share/man/man1"
install -Dm644 shell/{completion,key-bindings}.{bash,fish,zsh} -t "$usr/share/fzf"
install -Dm644 LICENSE -t "$usr/share/licenses/fzf"
package
