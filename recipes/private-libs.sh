# Collect matching runtime libraries from the Ubuntu build environment.
# Keep them private so installing Axon packages cannot replace system libraries.
bundle_libraries() {
    local name=$1 target=$2 spec soname package dir
    shift 2
    dir="$stage_dir/usr/lib/axon/$name"
    for spec in "$@"; do
        soname=${spec%:*}
        package=${spec#*:}
        install -Dm755 "/usr/lib/x86_64-linux-gnu/$soname" "$dir/$soname"
        install -Dm644 "/usr/share/doc/$package/copyright" \
            "$stage_dir/usr/share/licenses/$name/$package.copyright"
    done
    # RPATH also covers indirect dependencies (e.g. ncursesw -> tinfo).
    patchelf --force-rpath --set-rpath "\$ORIGIN/../lib/axon/$name" "$target"
    local resolved
    resolved=$(ldd "$target")
    printf '%s\n' "$resolved"
    for spec in "$@"; do
        soname=${spec%:*}
        grep -F "/axon/$name/$soname " <<< "$resolved"
    done
}
