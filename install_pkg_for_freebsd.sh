#!/bin/sh
#
# OpenKernel development environment setup for FreeBSD.
#
# It installs everything the Makefile needs
# (nasm, xorriso, mtools, QEMU, grub2-pcbsd for grub-mkrescue) with pkg and
# builds the i686-elf cross compiler from GNU sources when it is missing, so
# that `gmake` and `gmake iso` work out of the box (`gmake run` additionally
# needs --patch-makefile or a manual audio backend change). GNU make is
# required because the project Makefile uses patsubst/filter, which FreeBSD's
# bmake does not implement.
#
# OpenBSD and NetBSD have no tested grub-mkrescue package and are not
# supported by this script; it stops with an explanation instead of
# pretending that `make iso` will work there.
#
# Differences from the Linux script (install_pkg_for_linux.sh):
#   * POSIX sh (FreeBSD's /bin/sh) and gmake: neither binutils/GCC nor this
#     repository's Makefile can be built with BSD make, so GNU make is
#     installed and `gmake` is the command to use for the project.
#   * Install steps use sudo when the script is not run as root, so the build
#     itself does not run as root.
#   * QEMU has no PulseAudio backend on a stock FreeBSD host. `make run` uses
#     '-audiodev pa'; pass --patch-makefile to switch it to oss.
#
# Usage:
#   ./install_pkg_for_freebsd.sh [options]
#
# Options:
#   --skip-update      Do not refresh the pkg catalogues before installing
#   --upgrade          Also run 'pkg upgrade' for the installed packages
#   --skip-cross       Do not build the i686-elf cross compiler ('make' fails)
#   --patch-makefile   Rewrite the audio backend in the Makefile for FreeBSD
#                      (creates Makefile.bak once; requires the file in $PWD)
#   --verify-only      Print the tool checklist only; installs nothing
#   -h, --help         Show this help and exit
#
# Environment variables:
#   OPENKERNEL_GCC_VERSION        GCC version to build      (default: 14.2.0)
#   OPENKERNEL_BINUTILS_VERSION   binutils version to build (default: 2.43)
#   OPENKERNEL_CROSS_PREFIX       Install prefix            (default: /usr/local)
#   OPENKERNEL_CROSS_BUILD_DIR    Build directory
#                                 (default: /var/tmp/openkernel-cross)
#   OPENKERNEL_BUILD_JOBS         Parallel jobs (default: number of CPUs)

set -eu
umask 022

# ---------------------------------------------------------------------------
# Options and configuration
# ---------------------------------------------------------------------------
SKIP_UPDATE=0
UPGRADE=0
SKIP_CROSS=0
PATCH_MAKEFILE=0
VERIFY_ONLY=0

GCC_VERSION="${OPENKERNEL_GCC_VERSION:-14.2.0}"
BINUTILS_VERSION="${OPENKERNEL_BINUTILS_VERSION:-2.43}"
CROSS_PREFIX="${OPENKERNEL_CROSS_PREFIX:-/usr/local}"
WORK_DIR="${OPENKERNEL_CROSS_BUILD_DIR:-/var/tmp/openkernel-cross}"
JOBS="${OPENKERNEL_BUILD_JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}"
# FreeBSD's make(1) cannot build binutils/GCC; the GNU one is installed as gmake.
MAKE_BIN="${MAKE_BIN:-gmake}"

if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
else
    SUDO="sudo"
fi

# SHA-256 of the official GNU release tarballs, checked before every build.
# Pinned only for the default versions: overriding a version turns the check
# off because the pinned hash would not match anymore.
GCC_SHA256=""
BINUTILS_SHA256=""
if [ "$GCC_VERSION" = "14.2.0" ];   then GCC_SHA256="a7b39bc69cbf9e25826c5a60ab26477001f7c08d85cec04bc0e29cabed6f3cc9"; fi
if [ "$BINUTILS_VERSION" = "2.43" ]; then BINUTILS_SHA256="b53606f443ac8f01d1d5fc9c39497f2af322d99e14cea5c0b4b124d630379365"; fi

export PATH="$CROSS_PREFIX/bin:/usr/local/bin:/usr/local/sbin:${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}"

REQUIRED_TOOLS="nasm gmake i686-elf-gcc i686-elf-ld qemu-system-i386 qemu-img grub-mkrescue xorriso"
OPTIONAL_TOOLS="git"

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
    C_RESET=$(printf '\033[0m')
    C_RED=$(printf '\033[31m') C_GREEN=$(printf '\033[32m')
    C_YELLOW=$(printf '\033[33m') C_BLUE=$(printf '\033[34m')
else
    C_RESET='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE=''
fi

info()    { printf '%sℹ %s%s\n' "$C_BLUE" "$*" "$C_RESET"; }
success() { printf '%s✔ %s%s\n' "$C_GREEN" "$*" "$C_RESET"; }
warn()    { printf '%s⚠ %s%s\n' "$C_YELLOW" "$*" "$C_RESET"; }
error()   { printf '%s✖ %s%s\n' "$C_RED" "$*" "$C_RESET" >&2; }
die()     { error "$*"; exit 1; }

row_ok()   { printf '  %s✔ %-22s%s %s\n' "$C_GREEN" "$1" "$C_RESET" "$2"; }
row_bad()  { printf '  %s✖ %-22s%s %s\n' "$C_RED" "$1" "$C_RESET" "$2"; }
row_warn() { printf '  %s⚠ %-22s%s %s\n' "$C_YELLOW" "$1" "$C_RESET" "$2"; }

usage() {
    cat <<'EOF'
OpenKernel development environment setup (FreeBSD)

Usage:
  ./install_pkg_for_freebsd.sh [options]

Options:
  --skip-update      Do not refresh the pkg catalogues before installing
  --upgrade          Also run 'pkg upgrade' for the installed packages
  --skip-cross       Do not build the i686-elf cross compiler ('make' fails)
  --patch-makefile   Rewrite the audio backend in the Makefile for FreeBSD
                     (creates Makefile.bak once; requires the file in $PWD)
  --verify-only      Print the tool checklist only; installs nothing
  -h, --help         Show this help and exit

Environment variables:
  OPENKERNEL_GCC_VERSION        GCC version to build      (default: 14.2.0)
  OPENKERNEL_BINUTILS_VERSION   binutils version to build (default: 2.43)
  OPENKERNEL_CROSS_PREFIX       Install prefix            (default: /usr/local)
  OPENKERNEL_CROSS_BUILD_DIR    Build directory
                                (default: /var/tmp/openkernel-cross)
  OPENKERNEL_BUILD_JOBS         Parallel jobs (default: number of CPUs)

Note: only FreeBSD is supported. OpenBSD and NetBSD lack a tested
grub-mkrescue package, so 'make iso' cannot be guaranteed there.
EOF
}

# ---------------------------------------------------------------------------
# Small portable helpers (BSD has no sha256sum and no df --output)
# ---------------------------------------------------------------------------

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v sha256 >/dev/null 2>&1; then
        sha256 -q "$1"
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | awk '{print $NF}'
    else
        die "No SHA-256 tool found (sha256, sha256sum, shasum or openssl)."
    fi
}

free_kb() {
    df -k "$1" 2>/dev/null | awk 'NR==2 {print $4}'
}

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
while [ $# -gt 0 ]; do
    case "$1" in
        --skip-update)    SKIP_UPDATE=1 ;;
        --upgrade)        UPGRADE=1 ;;
        --skip-cross)     SKIP_CROSS=1 ;;
        --patch-makefile) PATCH_MAKEFILE=1 ;;
        --verify-only)    VERIFY_ONLY=1 ;;
        -h|--help)        usage; exit 0 ;;
        *)                die "Unknown option: $1 (use --help)" ;;
    esac
    shift
done

if [ "$SKIP_UPDATE" = 1 ] && [ "$UPGRADE" = 1 ]; then
    die "--skip-update and --upgrade cannot be combined."
fi

printf '%s\n' "======================================" \
    "  OpenKernel Dev Setup (FreeBSD)" \
    "======================================" ""

# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

# Only FreeBSD is covered; the check runs before anything is installed.
check_platform() {
    local os
    os="$(uname -s)"
    case "$os" in
        FreeBSD) success "Detected FreeBSD $(uname -r)" ;;
        OpenBSD|NetBSD)
            die "$os is not supported: this script needs a tested grub-mkrescue package and the FreeBSD pkg/ports layout. Use FreeBSD, or build the ISO with grub-mkrescue on a Linux host."
            ;;
        *) die "Unsupported system: $os. Use install_pkg_for_linux.sh on Linux or install_pkg_for_macos.sh on macOS." ;;
    esac
}

# The base system supplies clang; GCC needs a host C and C++ compiler.
check_host_toolchain() {
    local t
    for t in cc c++ tar; do
        command -v "$t" >/dev/null 2>&1 ||
            die "Host tool '$t' is missing; it should be part of the FreeBSD base system."
    done
    success "Host C/C++ toolchain present ($(cc --version 2>/dev/null | head -n1))"
}

bootstrap_pkg() {
    if ! command -v pkg >/dev/null 2>&1; then
        info "Bootstrapping pkg(8)..."
        $SUDO /usr/sbin/pkg bootstrap -y || die "pkg bootstrap failed."
    fi
    success "pkg(8) available"
}

install_packages() {
    if [ "$SKIP_UPDATE" = 0 ]; then
        info "Refreshing pkg catalogues..."
        $SUDO pkg update || warn "pkg update failed; continuing with the existing catalogues."
        success "pkg catalogues refreshed"
    fi

    if [ "$UPGRADE" = 1 ]; then
        info "Upgrading installed packages..."
        $SUDO pkg upgrade -y || warn "Some packages could not be upgraded; continuing."
    fi

    info "Installing packages..."
    # grub2-pcbsd (grub-mkrescue + /usr/local/lib/grub/i386-pc) is installed
    # separately so an older catalogue without it cannot abort the rest.
    # gmake, bison/flex and the gmp/mpfr/mpc headers are for the cross build.
    # The FreeBSD package for libmpc is called 'mpc' (math/mpc), unlike the
    # 'libmpc'/'-devel' names used on Linux.
    $SUDO pkg install -y \
        nasm xorriso mtools qemu \
        gmake gmp mpfr mpc texinfo bison flex \
        curl xz git python3 ||
        die "pkg could not install the required packages."
    success "Packages installed"

    mkdir -p "$CROSS_PREFIX/bin" 2>/dev/null ||
        $SUDO mkdir -p "$CROSS_PREFIX/bin"
}

check_makefile_audio() {
    if [ ! -f Makefile ]; then
        warn "No Makefile in $PWD; skipping the 'make run' audio check."
        return 0
    fi
    if ! grep -q -e '-audiodev pa' Makefile; then
        return 0
    fi
    if [ "$PATCH_MAKEFILE" = 1 ]; then
        [ -f Makefile.bak ] || cp Makefile Makefile.bak
        if perl -pi -e 's/-audiodev pa,id=snd0/-audiodev oss,id=snd0/' Makefile; then
            success "Makefile patched: QEMU audio backend is now oss (backup: Makefile.bak)"
        else
            die "Could not patch the Makefile audio backend."
        fi
    else
        warn "'make run' uses -audiodev pa; a stock FreeBSD QEMU does not provide it."
        warn "Fix it with: ./install_pkg_for_freebsd.sh --patch-makefile"
        warn "or edit the run rule yourself: -audiodev oss,id=snd0"
    fi
}

download_file() {
    local url="$1" dest="$2" sha="${3:-}"

    if [ -s "$dest" ]; then
        info "Using cached $(basename "$dest")"
    else
        info "Downloading $url"
        curl -fL --retry 3 --connect-timeout 30 -C - -o "$dest.part" "$url" ||
            { rm -f "$dest.part"; curl -fL --retry 3 --connect-timeout 30 -o "$dest.part" "$url"; }
        mv "$dest.part" "$dest"
    fi

    if [ -n "$sha" ]; then
        local actual
        actual="$(sha256_of "$dest")"
        if [ "$actual" != "$sha" ]; then
            rm -f "$dest"
            die "Checksum mismatch for $(basename "$dest") — the download may be tampered with or corrupt. It has been deleted; run the script again to re-download it."
        fi
        success "Checksum verified for $(basename "$dest")"
    fi
}

extract_once() {
    local tarball="$1" extract_dir="$2" name="$3"
    local marker="$extract_dir/.${name}-extracted"

    if [ -f "$marker" ] && [ -d "$extract_dir/$name" ]; then
        return 0
    fi
    info "Extracting $name..."
    rm -rf "${extract_dir:?}/$name"
    if ! tar -xf "$tarball" -C "$extract_dir"; then
        rm -f "$tarball"
        die "Failed to extract $(basename "$tarball") — the download may be corrupt. It has been deleted; run the script again to re-download it."
    fi
    touch "$marker"
}

cross_compiler_works() {
    command -v i686-elf-gcc >/dev/null 2>&1 || return 1
    command -v i686-elf-ld >/dev/null 2>&1 || return 1

    local tmp
    tmp="$(mktemp -d)" || return 1
    if printf 'void kernel_entry(void) {}\n' > "$tmp/smoke.c" &&
        i686-elf-gcc -m32 -ffreestanding -O2 -Wall -Wextra -c "$tmp/smoke.c" -o "$tmp/smoke.o" 2>/dev/null &&
        i686-elf-ld -m elf_i386 -e kernel_entry "$tmp/smoke.o" -o "$tmp/smoke.elf" 2>/dev/null; then
        rm -rf "$tmp"
        return 0
    fi
    rm -rf "$tmp"
    return 1
}

# Configures, builds and installs one component. The install step runs as
# root when the prefix is /usr/local, the build itself does not.
build_component() {
    local label="$1" srcdir="$2" builddir="$3" log="$4" build_tgt="$5" install_tgt="$6"
    shift 6

    info "Building $label (log: $log)..."
    rm -f "$builddir/.status"
    (
        if cd "$builddir" &&
            "$srcdir/configure" --target=i686-elf --prefix="$CROSS_PREFIX" "$@" &&
            $MAKE_BIN -j"$JOBS" $build_tgt &&
            $SUDO $MAKE_BIN $install_tgt; then
            echo 0 > "$builddir/.status"
        else
            echo 1 > "$builddir/.status"
        fi
    ) 2>&1 | tee "$log"

    if [ "$(cat "$builddir/.status" 2>/dev/null || echo 1)" != 0 ]; then
        tail -n 20 "$log" >&2 || true
        die "$label build failed (full log: $log)."
    fi
    success "$label installed"
}

ensure_cross_compiler() {
    if cross_compiler_works; then
        success "i686-elf cross compiler already installed ($(i686-elf-gcc --version | head -n1))"
        return 0
    fi

    if command -v i686-elf-gcc >/dev/null 2>&1; then
        warn "i686-elf-gcc is installed but failed the smoke test; rebuilding it."
    fi

    if [ "$SKIP_CROSS" = 1 ]; then
        warn "--skip-cross given: i686-elf-gcc/i686-elf-ld were NOT installed, 'make' will fail."
        return 0
    fi

    info "Building binutils $BINUTILS_VERSION + GCC $GCC_VERSION for i686-elf."
    warn "The first run takes roughly 15-40 minutes; later runs skip this step."

    mkdir -p "$WORK_DIR" || die "Cannot create $WORK_DIR; set OPENKERNEL_CROSS_BUILD_DIR."

    local avail_kb
    avail_kb="$(free_kb "$WORK_DIR")"
    case "$avail_kb" in
        ''|*[!0-9]*) warn "Could not determine free disk space in $WORK_DIR; continuing anyway." ;;
        *)
            if [ "$avail_kb" -lt 4194304 ]; then
                die "Not enough free disk space in $WORK_DIR (need ~4 GB, found $((avail_kb / 1024)) MB). Set OPENKERNEL_CROSS_BUILD_DIR to a larger filesystem."
            fi
            ;;
    esac

    local src="$WORK_DIR/src"
    local extract="$WORK_DIR/extract"
    mkdir -p "$src" "$extract" "$WORK_DIR/build-binutils" "$WORK_DIR/build-gcc"

    download_file "https://ftp.gnu.org/gnu/binutils/binutils-$BINUTILS_VERSION.tar.xz" \
        "$src/binutils-$BINUTILS_VERSION.tar.xz" "$BINUTILS_SHA256"
    download_file "https://ftp.gnu.org/gnu/gcc/gcc-$GCC_VERSION/gcc-$GCC_VERSION.tar.xz" \
        "$src/gcc-$GCC_VERSION.tar.xz" "$GCC_SHA256"

    extract_once "$src/binutils-$BINUTILS_VERSION.tar.xz" "$extract" "binutils-$BINUTILS_VERSION"
    extract_once "$src/gcc-$GCC_VERSION.tar.xz" "$extract" "gcc-$GCC_VERSION"

    build_component binutils "$extract/binutils-$BINUTILS_VERSION" \
        "$WORK_DIR/build-binutils" "$WORK_DIR/build-binutils.log" \
        "" install --disable-nls --disable-werror --disable-gprofng

    # The gmp/mpfr/mpc headers and libraries live under /usr/local on BSD.
    build_component GCC "$extract/gcc-$GCC_VERSION" \
        "$WORK_DIR/build-gcc" "$WORK_DIR/build-gcc.log" \
        "all-gcc all-target-libgcc" "install-gcc install-target-libgcc" \
        --enable-languages=c --without-headers --disable-multilib --disable-nls \
        --disable-werror --disable-threads --disable-libssp --disable-libgomp \
        --disable-libquadmath \
        --with-gmp=/usr/local --with-mpfr=/usr/local --with-mpc=/usr/local

    info "Smoke-testing the new toolchain..."
    cross_compiler_works || die "The cross compiler was built but failed to compile a test file (see $WORK_DIR/build-gcc.log)."
    success "i686-elf cross compiler installed ($(i686-elf-gcc --version | head -n1))"

    # The install steps ran as root, so the build trees now contain root-owned
    # files; remove them with the same privileges or the user-level rm fails.
    $SUDO rm -rf "$WORK_DIR/build-binutils" "$WORK_DIR/build-gcc"
    rm -rf "$extract"
}

# grub2-pcbsd provides the wrapper; the module directory is next to it under
# /usr/local so grub-mkrescue finds i386-pc automatically.
ensure_grub_mkrescue() {
    if command -v grub-mkrescue >/dev/null 2>&1; then
        success "grub-mkrescue available"
        return 0
    fi

    info "Installing grub-mkrescue..."
    if $SUDO pkg install -y grub2-pcbsd >/dev/null 2>&1 &&
        command -v grub-mkrescue >/dev/null 2>&1; then
        success "grub-mkrescue installed"
        return 0
    fi

    # Last resort: some catalogue layouts only carry the metaport name.
    if $SUDO pkg install -y grub2 >/dev/null 2>&1 &&
        command -v grub-mkrescue >/dev/null 2>&1; then
        success "grub-mkrescue installed"
        return 0
    fi

    warn "grub-mkrescue could not be installed; 'make iso' will fail."
    warn "Search the catalogue with: pkg search grub"
    return 0
}

grub_modules_dir() {
    local d
    for d in "$CROSS_PREFIX/lib/grub/i386-pc" /usr/local/lib/grub/i386-pc; do
        [ -d "$d" ] && { printf '%s\n' "$d"; return 0; }
    done
    return 1
}

qemu_oss() {
    command -v qemu-system-i386 >/dev/null 2>&1 || return 1
    qemu-system-i386 -audiodev help 2>&1 | grep -q oss
}

verify_tools() {
    local missing=0 t path modules

    echo ""
    info "Verification (tools used by the Makefile):"
    for t in $REQUIRED_TOOLS; do
        if path="$(command -v "$t" 2>/dev/null)"; then
            row_ok "$t" "$path"
        else
            row_bad "$t" "missing"
            missing=$((missing + 1))
        fi
    done

    if command -v i686-elf-gcc >/dev/null 2>&1; then
        if cross_compiler_works; then
            row_ok "i686-elf-gcc test" "compiles and links a test file"
        else
            row_bad "i686-elf-gcc test" "installed but failed to compile"
            missing=$((missing + 1))
        fi
    fi

    if modules="$(grub_modules_dir)"; then
        row_ok "grub i386-pc modules" "$modules"
    else
        row_bad "grub i386-pc modules" "missing (grub-mkrescue cannot build an ISO)"
        missing=$((missing + 1))
    fi

    for t in $OPTIONAL_TOOLS; do
        if path="$(command -v "$t" 2>/dev/null)"; then
            row_ok "$t" "$path (optional)"
        else
            row_warn "$t" "missing (optional)"
        fi
    done

    if command -v qemu-system-i386 >/dev/null 2>&1; then
        if qemu_oss; then
            row_ok "qemu audio backend" "oss available"
        else
            row_warn "qemu audio backend" "no oss support, \"make run\" audio may fail"
        fi
    fi

    if [ "$missing" -gt 0 ]; then
        echo ""
        warn "$missing required tool(s) missing. Run './install_pkg_for_freebsd.sh' to install them."
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
if [ "$VERIFY_ONLY" = 1 ]; then
    verify_tools || exit 1
    echo ""
    success "All required tools are present."
    exit 0
fi

check_platform
check_host_toolchain
bootstrap_pkg
install_packages
check_makefile_audio
ensure_cross_compiler
ensure_grub_mkrescue

if verify_tools; then
    echo ""
    success "OpenKernel development environment is ready!"
    info "Next steps: gmake && gmake iso && gmake run"
    info "The project Makefile uses GNU make extensions; FreeBSD's bmake cannot build it."
else
    exit 1
fi
