#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
${CC:-gcc} -shared -fPIC -x c - -o "$tmp/platform.so" <<'C'
#include <stdlib.h>
#include <string.h>
#include <sys/utsname.h>
int uname(struct utsname *name) {
    memset(name, 0, sizeof *name);
    strcpy(name->sysname, getenv("AXON_TEST_SYSNAME"));
    return 0;
}
C
for kernel in Linux Ascension; do
    output=$(AXON_TEST_SYSNAME=$kernel LD_PRELOAD="$tmp/platform.so" "$@" 2>&1)
    printf '%s\n' "$output"
    grep -qi "$kernel" <<< "$output"
    if [[ $kernel == Ascension ]] && grep -Eqi '(^|[^[:alpha:]])linux([^[:alpha:]]|$)' <<< "$output"; then
        exit 1
    fi
done
