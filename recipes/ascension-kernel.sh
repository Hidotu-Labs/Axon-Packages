#!/usr/bin/env bash
set -euo pipefail

recipe_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$recipe_dir/.." && pwd)

AVORYOS_DIR="${AVORYOS_DIR:-/home/offihito/AvoryOS}"
KERNEL_PATH="${AVORYOS_DIR}/kernel/bin-x86_64/kernel"
OUT_REPO="$repo_root"
PKG_VERSION=""
URL_BASE="https://raw.githubusercontent.com/Hidotu-Labs/Axon-Packages/main/pkgs"

usage() {
    cat <<'EOF'
Usage: ascension-kernel.sh [OPTIONS]

Package a built AvoryOS kernel ELF into pkgs/ascension-kernel-<ver>-x86_64.tar.gz
with an embedded .INSTALL deployment scriptlet, and update packages.txt.

Options:
  --kernel <path>     Path to built kernel ELF (default: $AVORYOS_DIR/kernel/bin-x86_64/kernel)
  --version <ver>     Explicit package version (default: <BUILD_VERSION>.<YYYYMMDD>.<BUILD_TAG>)
  --out-repo <dir>    Target Axon-Packages directory (default: repo root)
  --url-base <url>    Base URL for pkgs/ directory in packages.txt
  -h, --help          Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --kernel)
            [ "$#" -ge 2 ] || { echo "error: --kernel requires a path" >&2; exit 1; }
            KERNEL_PATH="$2"
            shift
            ;;
        --version)
            [ "$#" -ge 2 ] || { echo "error: --version requires a value" >&2; exit 1; }
            PKG_VERSION="$2"
            shift
            ;;
        --out-repo)
            [ "$#" -ge 2 ] || { echo "error: --out-repo requires a path" >&2; exit 1; }
            OUT_REPO="$2"
            shift
            ;;
        --url-base)
            [ "$#" -ge 2 ] || { echo "error: --url-base requires a URL" >&2; exit 1; }
            URL_BASE="${2%/}"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

if [ ! -f "$KERNEL_PATH" ] || [ ! -s "$KERNEL_PATH" ]; then
    echo "error: built kernel not found at '$KERNEL_PATH'" >&2
    echo "hint: build the kernel first with: make -C '${AVORYOS_DIR}' kernel" >&2
    exit 1
fi

MAGIC="$(od -An -tx1 -N4 "$KERNEL_PATH" 2>/dev/null | tr -d ' \n')"
if [ "$MAGIC" != "7f454c46" ]; then
    echo "error: '$KERNEL_PATH' is not a valid ELF binary" >&2
    exit 1
fi

BUILD_VERSION="${BUILD_VERSION:-}"
if [ -z "$BUILD_VERSION" ] && [ -f "${AVORYOS_DIR}/GNUmakefile" ]; then
    BUILD_VERSION="$(awk -F':=|\\?=' '$1 ~ /^BUILD_VERSION[[:space:]]*$/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' "${AVORYOS_DIR}/GNUmakefile" || true)"
fi
BUILD_VERSION="${BUILD_VERSION:-3.0.0}"

BUILD_TAG="${BUILD_TAG:-}"
if [ -z "$BUILD_TAG" ]; then
    if [ -d "${AVORYOS_DIR}/kernel/src" ] && [ -f "${AVORYOS_DIR}/scripts/kernel-build-tag.py" ]; then
        BUILD_TAG="$(python3 "${AVORYOS_DIR}/scripts/kernel-build-tag.py" 2>/dev/null || true)"
    fi
    if [ -z "$BUILD_TAG" ] && [ -f "${AVORYOS_DIR}/build/kernel-build-tag" ]; then
        BUILD_TAG="$(awk '{ print $2; exit }' "${AVORYOS_DIR}/build/kernel-build-tag" 2>/dev/null || true)"
    fi
fi
BUILD_TAG="${BUILD_TAG:-dev}"

if [ -z "$PKG_VERSION" ]; then
    SAFE_BASE_VER="${BUILD_VERSION//-/.}"
    DATE_STAMP="$(date -u +%Y%m%d)"
    PKG_VERSION="${SAFE_BASE_VER}.${DATE_STAMP}.${BUILD_TAG}"
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/avory-pkg-kernel.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT

STAGE_DIR="${WORK_DIR}/stage"
mkdir -p "${STAGE_DIR}/usr/lib/avoryos"

cp -f "$KERNEL_PATH" "${STAGE_DIR}/usr/lib/avoryos/kernel"
if command -v strip >/dev/null 2>&1; then
    strip --strip-all "${STAGE_DIR}/usr/lib/avoryos/kernel"
fi
chmod 0644 "${STAGE_DIR}/usr/lib/avoryos/kernel"

KERNEL_SHA256="$(sha256sum "${STAGE_DIR}/usr/lib/avoryos/kernel" | awk '{print $1}')"
printf '%s  kernel\n' "$KERNEL_SHA256" > "${STAGE_DIR}/usr/lib/avoryos/kernel.sha256"
chmod 0644 "${STAGE_DIR}/usr/lib/avoryos/kernel.sha256"

cat > "${STAGE_DIR}/usr/lib/avoryos/kernel.version" <<EOF
PACKAGE=ascension-kernel
VERSION=${PKG_VERSION}
BUILD_VERSION=${BUILD_VERSION}
BUILD_TAG=${BUILD_TAG}
EOF
chmod 0644 "${STAGE_DIR}/usr/lib/avoryos/kernel.version"

cat > "${STAGE_DIR}/.INSTALL" <<'INSTALL_EOF'
_avory_sha256() {
    sha256sum "$1" | awk '{print tolower($1); exit}'
}

_avory_resolve_esp_dev() {
    if [ -n "${AVORY_ESP_DEV:-}" ]; then
        [ -e "$AVORY_ESP_DEV" ] || return 2
        printf '%s\n' "$AVORY_ESP_DEV"
        return 0
    fi
    local fstab="${AVORY_FSTAB:-/etc/fstab}"
    if [ -r "$fstab" ]; then
        local spec dev=""
        spec="$(awk '!/^[[:space:]]*(#|$)/ && $2 == "/boot/efi" { print $1; exit }' "$fstab" 2>/dev/null || true)"
        case "$spec" in
            UUID=*|PARTUUID=*|LABEL=*|PARTLABEL=*)
                command -v findfs >/dev/null 2>&1 && dev="$(findfs "$spec" 2>/dev/null || true)"
                if [ -z "$dev" ] && command -v blkid >/dev/null 2>&1; then
                    dev="$(blkid -t "$spec" -o device 2>/dev/null | head -n1 || true)"
                fi
                ;;
            /*)
                dev="$spec"
                ;;
        esac
        if [ -n "$dev" ] && [ -e "$dev" ]; then
            printf '%s\n' "$dev"
            return 0
        fi
    fi
    if command -v blkid >/dev/null 2>&1 && command -v mdir >/dev/null 2>&1; then
        local dev=""
        while IFS= read -r dev; do
            [ -n "$dev" ] || continue
            if MTOOLS_SKIP_CHECK=1 mdir -b -i "$dev" ::/boot/limine/limine.conf >/dev/null 2>&1 || \
               MTOOLS_SKIP_CHECK=1 mdir -b -i "$dev" ::/EFI/avoryos/BOOTX64.EFI >/dev/null 2>&1; then
                printf '%s\n' "$dev"
                return 0
            fi
        done < <(blkid -t TYPE=vfat -o device 2>/dev/null || true)
    fi
    return 1
}

_deploy_kernel() {
    local stage="${AVORY_KERNEL_STAGE:-/usr/lib/avoryos/kernel}"
    local boot_dir="${AVORY_BOOT_DIR:-/boot}"
    local esp_mount="${AVORY_ESP_MOUNT:-/boot/efi}"

    if [ ! -f "$stage" ] || [ ! -s "$stage" ]; then
        echo "error: staged kernel missing or empty: $stage" >&2
        return 1
    fi

    local magic
    magic="$(od -An -tx1 -N4 "$stage" 2>/dev/null | tr -d ' \n' || true)"
    if [ "$magic" != "7f454c46" ]; then
        echo "error: staged kernel is not a valid ELF image: $stage" >&2
        return 1
    fi

    if [ -f "${stage}.sha256" ]; then
        local expected actual
        expected="$(awk '{print tolower($1); exit}' "${stage}.sha256")"
        actual="$(_avory_sha256 "$stage")"
        if [ -z "$expected" ] || [ "$expected" != "$actual" ]; then
            echo "error: SHA-256 verification failed for $stage" >&2
            return 1
        fi
    fi

    mkdir -p "$boot_dir" || return 1
    local boot_kernel="${boot_dir}/kernel"
    local boot_prev="${boot_dir}/kernel.prev"
    local backed_up=0

    if [ -f "$boot_kernel" ] && [ "$(_avory_sha256 "$boot_kernel")" != "$(_avory_sha256 "$stage")" ]; then
        cp -f "$boot_kernel" "${boot_prev}.tmp" || return 1
        sync
        mv -f "${boot_prev}.tmp" "$boot_prev" || return 1
        backed_up=1
    fi

    cp -f "$stage" "${boot_kernel}.new" || return 1
    chmod 0644 "${boot_kernel}.new" 2>/dev/null || true
    sync
    mv -f "${boot_kernel}.new" "$boot_kernel" || return 1
    sync

    local limine_conf="${boot_dir}/limine/limine.conf"
    if [ -f "$boot_prev" ] && [ -f "$limine_conf" ] && \
       ! grep -qF "/AvoryOS (Previous Kernel)" "$limine_conf"; then
        cp -f "$limine_conf" "${limine_conf}.tmp" || return 1
        if [ -s "${limine_conf}.tmp" ] && [ "$(tail -c1 "${limine_conf}.tmp" | wc -l)" -eq 0 ]; then
            printf '\n' >> "${limine_conf}.tmp"
        fi
        cat >> "${limine_conf}.tmp" <<'LIMINE_EOF'

/AvoryOS (Previous Kernel)
    protocol: limine
    path: boot():/boot/kernel.prev
    cmdline: init=/sbin/init splash quiet
    resolution: 1280x800
LIMINE_EOF
        mv -f "${limine_conf}.tmp" "$limine_conf" || return 1
    fi

    local esp_mounted=0
    if grep -q " ${esp_mount} " /proc/mounts 2>/dev/null; then
        esp_mounted=1
    elif [ -d "${esp_mount}/EFI" ] || [ -d "${esp_mount}/boot" ]; then
        esp_mounted=1
    fi

    if [ "$esp_mounted" -eq 1 ]; then
        echo ":: Updating mounted ESP at ${esp_mount}..."
        mkdir -p "${esp_mount}/EFI/BOOT" "${esp_mount}/EFI/avoryos" "${esp_mount}/boot/limine" || return 1
        if [ -f "$boot_prev" ]; then
            cp -f "$boot_prev" "${esp_mount}/boot/kernel.prev.tmp" || return 1
            sync
            mv -f "${esp_mount}/boot/kernel.prev.tmp" "${esp_mount}/boot/kernel.prev" || return 1
        fi
        cp -f "$boot_kernel" "${esp_mount}/boot/kernel.tmp" || return 1
        sync
        mv -f "${esp_mount}/boot/kernel.tmp" "${esp_mount}/boot/kernel" || return 1
        if [ -f "$limine_conf" ]; then
            local dst
            for dst in \
                "${esp_mount}/EFI/BOOT/limine.conf" \
                "${esp_mount}/EFI/avoryos/limine.conf" \
                "${esp_mount}/boot/limine/limine.conf" \
                "${esp_mount}/limine.conf"; do
                cp -f "$limine_conf" "${dst}.tmp" || return 1
                mv -f "${dst}.tmp" "$dst" || return 1
            done
        fi
        sync
    else
        local esp_dev="" rc=0
        esp_dev="$(_avory_resolve_esp_dev)" || rc=$?
        if [ "$rc" -eq 2 ]; then
            echo "error: AVORY_ESP_DEV does not exist: ${AVORY_ESP_DEV:-}" >&2
            return 1
        elif [ "$rc" -eq 0 ] && [ -n "$esp_dev" ]; then
            if ! command -v mcopy >/dev/null 2>&1 || ! command -v mmd >/dev/null 2>&1; then
                echo "error: mtools (mcopy/mmd) is required to update unmounted ESP $esp_dev" >&2
                return 1
            fi
            echo ":: Updating EFI System Partition ($esp_dev) via mtools..."
            local d
            for d in "::/EFI" "::/EFI/BOOT" "::/EFI/avoryos" "::/boot" "::/boot/limine"; do
                MTOOLS_SKIP_CHECK=1 mmd -D s -i "$esp_dev" "$d" >/dev/null 2>&1 || true
            done
            if [ -f "$boot_prev" ]; then
                MTOOLS_SKIP_CHECK=1 mcopy -o -i "$esp_dev" "$boot_prev" ::/boot/kernel.prev || return 1
            fi
            MTOOLS_SKIP_CHECK=1 mcopy -o -i "$esp_dev" "$boot_kernel" ::/boot/kernel || return 1
            if [ -f "$limine_conf" ]; then
                local dst
                for dst in "::/EFI/BOOT/limine.conf" "::/EFI/avoryos/limine.conf" "::/boot/limine/limine.conf" "::/limine.conf"; do
                    MTOOLS_SKIP_CHECK=1 mcopy -o -i "$esp_dev" "$limine_conf" "$dst" || return 1
                done
            fi
            sync
        else
            echo ":: No EFI System Partition detected; staged ${boot_kernel} without ESP sync."
        fi
    fi

    local new_ver=""
    if [ -f "${stage}.version" ]; then
        new_ver="$(awk -F= '$1 == "VERSION" { print $2; exit }' "${stage}.version")"
    fi
    echo "==> Kernel deployed to ${boot_kernel}${new_ver:+ (version ${new_ver})}."
    if [ "$backed_up" -eq 1 ]; then
        echo "==> Previous kernel saved to ${boot_prev} (Limine entry: AvoryOS (Previous Kernel))."
    fi
    echo "==> Reboot to boot the updated kernel."
}

post_install() {
    _deploy_kernel
}

post_upgrade() {
    _deploy_kernel
}
INSTALL_EOF
chmod 0644 "${STAGE_DIR}/.INSTALL"

mkdir -p "${OUT_REPO}/pkgs"
ARCHIVE_NAME="ascension-kernel-${PKG_VERSION}-x86_64.tar.gz"
ARCHIVE_PATH="${OUT_REPO}/pkgs/${ARCHIVE_NAME}"

(
    cd "$STAGE_DIR"
    tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner -cf - .INSTALL usr |
        gzip -n > "${ARCHIVE_PATH}.tmp"
)
mv -f "${ARCHIVE_PATH}.tmp" "$ARCHIVE_PATH"

ARCHIVE_SIZE="$(stat -c '%s' "$ARCHIVE_PATH")"
ARCHIVE_SHA256="$(sha256sum "$ARCHIVE_PATH" | awk '{print $1}')"
MANIFEST_LINE="ascension-kernel|${PKG_VERSION}|${ARCHIVE_SIZE}|${URL_BASE}/${ARCHIVE_NAME}|AvoryOS Ascension kernel image||${ARCHIVE_SHA256}"

PACKAGES_TXT="${OUT_REPO}/packages.txt"
TMP_MANIFEST="${WORK_DIR}/packages.txt"
if [ -f "$PACKAGES_TXT" ]; then
    awk -v newline="$MANIFEST_LINE" '
        BEGIN { replaced = 0 }
        /^ascension-kernel\|/ {
            if (!replaced) {
                print newline
                replaced = 1
            }
            next
        }
        { print }
        END {
            if (!replaced) {
                print newline
            }
        }
    ' "$PACKAGES_TXT" > "$TMP_MANIFEST"
else
    printf '%s\n' "$MANIFEST_LINE" > "$TMP_MANIFEST"
fi
mv -f "$TMP_MANIFEST" "$PACKAGES_TXT"

printf 'Packaged %s (%s bytes, sha256 %s)\n' "$ARCHIVE_PATH" "$ARCHIVE_SIZE" "$ARCHIVE_SHA256"
printf 'Updated %s\n' "$PACKAGES_TXT"
