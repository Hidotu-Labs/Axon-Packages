# Shared by the GitHub source archive recipes.
recipe_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$recipe_dir/build-env.sh"
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT
stage="$work_dir/stage"
usr="$stage/usr"
mkdir -p "$usr/bin" "$work_dir/src"
cd "$work_dir/src"
curl -fsSL --retry 3 "$source_url" -o ../source.tar.gz
printf '%s  %s\n' "$source_sha256" ../source.tar.gz | sha256sum -c -
tar xzf ../source.tar.gz --strip-components=1

package() {
    local output="$recipe_dir/../pkgs/$name-$version-x86_64.tar.gz"
    mkdir -p "$recipe_dir/../pkgs"
    tar -C "$stage" --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -cf - usr |
        gzip -n > "$work_dir/package.tar.gz"
    mv "$work_dir/package.tar.gz" "$output"
}

rust_binary() {
    cargo build --locked --release --bin "$@"
    install -m755 "target/release/$1" "$usr/bin/"
    "$usr/bin/$1" --version | grep -F "${version%.axon1}"
}
