# Build recipes

Package recipes belong in this directory and should be named `<package>.sh`. Each recipe should pin its upstream source version and SHA-256 checksum, build into a temporary staging root, and produce the same `usr/` layout used by the archives in `pkgs/`.

Source `build-env.sh` before configuring or compiling. It sets Linux x86-64 as the target and forces generic x86-64-v2 flags for C, C++, Rust, and Go. Do not use `-march=native`, `-march=x86-64-v3` or newer, or compiler auto-detection: these make artifacts depend on the build machine or newer CPU features. The v2 baseline requires a 64-bit x86 CPU with SSE3, SSSE3, SSE4.1, SSE4.2, and POPCNT support.

Ascension is treated as Linux-ABI-compatible, so recipes use the Linux target and do not need a separate architecture build. Packages that need Ascension-specific runtime behavior must preserve or add that behavior in their source patches; the target flags alone do not provide kernel or syscall compatibility.

All user-space recipes are tracked by `scripts/update.py`. Run a recipe with
`bash recipes/<package>.sh`. The shared `archive-build.sh` helper downloads
and verifies GitHub source archives for fd, fzf, Kria, lsof, onefetch and
ripgrep. The updater reads literal version, source and output fields from the
scripts. Keep those fields in sync when changing a recipe.

Bash, lsof, TCC and coreutils check runtime platform reporting with an
injected uname implementation for both Linux and Ascension. These checks
exercise the display paths on Linux. Full kernel compatibility still requires
testing on a real Ascension system.

The htop, tmux, jq and rsync recipes use `private-libs.sh` on Ubuntu 24.04
with `patchelf`. Matching libraries and their copyright notices travel with
each archive. The loader searches `/usr/lib/axon/<package>` relative to the
installed executable or library, keeping the system library namespace intact.
Each recipe checks which files the loader resolves and runs a smoke test.
A local `.axon1` version suffix lets installed clients receive a packaging
fix without changing the upstream source version.
