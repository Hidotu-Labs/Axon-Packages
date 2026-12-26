# Axon-Packages
Packages for Axon package manager

## Automatic updates

[Update Axon packages](https://github.com/Hidotu-Labs/Axon-Packages/actions/workflows/update.yml)
checks upstream every day at 03:23 UTC (06:23 in Istanbul). To check immediately,
choose **Run workflow** on `main`. GitHub hosts all compilation and publishing.
The workflow uses the repository token and needs permission to push to `main`.

The updater tracks all 22 user-space packages. The Ascension kernel stays on
its separate AvoryOS build process. Lua stays on 5.4 for ABI compatibility,
Nano on 9.x, and Bash on the 5.3 patch series. TCC follows fast-forward changes
to its upstream development branch, using the commit count as the snapshot
number. A change to TCC's base version requires review of its patch. Kria
follows increases in the default branch's Cargo package version.

Each changed package builds from a pinned archive or commit on its own
Ubuntu x86-64 runner with read-only repository access. A separate job checks
the archives and pushes the successful packages, updated recipes and
`packages.txt` together. It replaces the old archive and updates the version,
byte count, URL and SHA-256 while keeping the description and dependencies.
A failed build leaves the old package in place and is retried on the next run.
If another push advances main during a build, the publish push can be rejected.
Run the workflow again against the new head.

Automatic publication trusts upstream sources. SHA-256 pins detect changes
between discovery and compilation. They do not authenticate a new upstream
release. SQLite also provides a SHA3-256 digest checked during discovery.
To pause updates, disable the workflow in GitHub Actions.

For offline tests use `python3 -B scripts/test_update.py` with Python 3.12+
from the repository root. For a read-only upstream check run
`python3 scripts/update.py plan` with an authenticated GitHub CLI.
Neither command builds packages.
