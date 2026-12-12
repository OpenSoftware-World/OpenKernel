#!/bin/sh
#
# OpenKernel development environment setup for macOS.
#
# Prepares a macOS host with Homebrew for OpenKernel development: installs the
# tools the Makefile needs (nasm, xorriso, mtools, QEMU, ...), provides the
# i686-elf cross compiler (Homebrew formula when available, otherwise a build
# from GNU sources) and builds grub-mkrescue from source, which Homebrew does
# not ship. With all three in place `make` and `make iso` work; `make run`
# additionally needs --patch-makefile or a manual audio backend change.
#
# Differences from the Linux script (install_pkg_for_linux.sh):
#   * Never run with sudo. Homebrew refuses to run as root and the cross
#     toolchain is installed under $HOME, so no root access is needed at all.
#   * POSIX sh only (macOS ships bash 3.2); no bash arrays or bashisms.
#   * QEMU on macOS has no PulseAudio backend. `make run` uses '-audiodev pa';
#     pass --patch-makefile to switch it to coreaudio.
#   * grub-mkrescue is not packaged; it is compiled from source against the
#     i686-elf toolchain (the same route the OSDev wiki documents).
#
# Usage:
#   ./install_pkg_for_macos.sh [options]
#
# Options:
#   --skip-update      Do not run 'brew update' before installing
#   --upgrade          Also run 'brew upgrade' for the installed packages
#   --skip-brew-cross  Never try the Homebrew i686-elf formula
#   --skip-cross       Do not build the i686-elf cross compiler ('make' fails)
#   --skip-grub        Do not build grub-mkrescue ('make iso' fails)
#   --patch-makefile   Rewrite the audio backend in the Makefile for macOS
#                      (creates Makefile.bak once; requires the file in $PWD)
#   --verify-only      Print the tool checklist only; installs nothing
#   -h, --help         Show this help and exit
#
# Environment variables:
#   OPENKERNEL_GCC_VERSION          GCC version to build      (default: 14.2.0)
#   OPENKERNEL_BINUTILS_VERSION     binutils version to build (default: 2.43)
#   OPENKERNEL_GRUB_VERSION         GRUB version to build     (default: 2.12)
#   OPENKERNEL_CROSS_PREFIX         Install prefix
#                                   (default: $HOME/.local/openkernel-cross)
#   OPENKERNEL_CROSS_BUILD_DIR      Build directory
#                                   (default: $HOME/Library/Caches/openkernel-cross)
#   OPENKERNEL_BUILD_JOBS           Parallel jobs (default: number of CPUs)

set -eu
umask 022

# ---------------------------------------------------------------------------
# Options and configuration
# ---------------------------------------------------------------------------
SKIP_UPDATE=0
UPGRADE=0
SKIP_BREW_CROSS=0
SKIP_CROSS=0
SKIP_GRUB=0
PATCH_MAKEFILE=0
VERIFY_ONLY=0

GCC_VERSION="${OPENKERNEL_GCC_VERSION:-14.2.0}"
BINUTILS_VERSION="${OPENKERNEL_BINUTILS_VERSION:-2.43}"
GRUB_VERSION="${OPENKERNEL_GRUB_VERSION:-2.12}"
CROSS_PREFIX="${OPENKERNEL_CROSS_PREFIX:-$HOME/.local/openkernel-cross}"
WORK_DIR="${OPENKERNEL_CROSS_BUILD_DIR:-$HOME/Library/Caches/openkernel-cross}"
JOBS="${OPENKERNEL_BUILD_JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}"
# GNU make is 'make' on macOS (the BSD scripts need 'gmake' instead).
MAKE_BIN="${MAKE_BIN:-make}"

# SHA-256 of the official GNU release tarballs, checked before every build.
# Pinned only for the default versions: overriding a version turns the check
# off because the pinned hash would not match anymore.
GCC_SHA256=""
BINUTILS_SHA256=""
if [ "$GCC_VERSION" = "14.2.0" ];   then GCC_SHA256="a7b39bc69cbf9e25826c5a60ab26477001f7c08d85cec04bc0e29cabed6f3cc9"; fi
if [ "$BINUTILS_VERSION" = "2.43" ]; then BINUTILS_SHA256="b53606f443ac8f01d1d5fc9c39497f2af322d99e14cea5c0b4b124d630379365"; fi

# Keep the caller's PATH: add_to_profile compares against it, not against
# the PATH this script extends below.
ORIGINAL_PATH="${PATH:-}"

# Homebrew is the package manager here. Resolve its prefix before building
# PATH so the script also works when brew is not in the caller's PATH yet.
BREW_PREFIX=""
if command -v brew >/dev/null 2>&1; then
    BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
elif [ -x /opt/homebrew/bin/brew ]; then
    BREW_PREFIX=/opt/homebrew
elif [ -x /usr/local/bin/brew ]; then
    BREW_PREFIX=/usr/local
fi
export PATH="$CROSS_PREFIX/bin:${BREW_PREFIX:+$BREW_PREFIX/bin:}${BREW_PREFIX:+$BREW_PREFIX/sbin:}/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"

REQUIRED_TOOLS="nasm make i686-elf-gcc i686-elf-ld qemu-system-i386 qemu-img grub-mkrescue xorriso"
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
OpenKernel development environment setup (macOS)

Usage:
  ./install_pkg_for_macos.sh [options]

Options:
  --skip-update      Do not run 'brew update' before installing
  --upgrade          Also run 'brew upgrade' for the installed packages
  --skip-brew-cross  Never try the Homebrew i686-elf formula
  --skip-cross       Do not build the i686-elf cross compiler ('make' fails)
  --skip-grub        Do not build grub-mkrescue ('make iso' fails)
  --patch-makefile   Rewrite the audio backend in the Makefile for macOS
                     (creates Makefile.bak once; requires the file in $PWD)
  --verify-only      Print the tool checklist only; installs nothing
  -h, --help         Show this help and exit

Notes:
  The i686-elf toolchain is installed under OPENKERNEL_CROSS_PREFIX and that
  directory is added to your shell profile so a new terminal can find it.
  Disk space needed for a source build: ~6 GB in OPENKERNEL_CROSS_BUILD_DIR.

Environment variables:
  OPENKERNEL_GCC_VERSION        GCC version to build      (default: 14.2.0)
  OPENKERNEL_BINUTILS_VERSION   binutils version to build (default: 2.43)
  OPENKERNEL_GRUB_VERSION       GRUB version to build     (default: 2.12)
  OPENKERNEL_CROSS_PREFIX       Install prefix
                                (default: $HOME/.local/openkernel-cross)
  OPENKERNEL_CROSS_BUILD_DIR    Build directory
                                (default: $HOME/Library/Caches/openkernel-cross)
  OPENKERNEL_BUILD_JOBS         Parallel jobs (default: number of CPUs)
EOF
}

# ---------------------------------------------------------------------------
# Small portable helpers (macOS has no sha256sum, no df --output, no pipefail)
# ---------------------------------------------------------------------------

sha256_of() {
    if command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    elif command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | awk '{print $NF}'
    else
        die "No SHA-256 tool found (shasum, sha256sum or openssl)."
    fi
}

# Prints the free space of a directory in KB; empty when it cannot be found.
free_kb() {
    df -k "$1" 2>/dev/null | awk 'NR==2 {print $4}'
}

# ---------------------------------------------------------------------------
# Options
# ---------------------------------------------------------------------------
while [ $# -gt 0 ]; do
    case "$1" in
        --skip-update)     SKIP_UPDATE=1 ;;
        --upgrade)         UPGRADE=1 ;;
        --skip-brew-cross) SKIP_BREW_CROSS=1 ;;
        --skip-cross)      SKIP_CROSS=1 ;;
        --skip-grub)       SKIP_GRUB=1 ;;
        --patch-makefile)  PATCH_MAKEFILE=1 ;;
        --verify-only)     VERIFY_ONLY=1 ;;
        -h|--help)         usage; exit 0 ;;
        *)                 die "Unknown option: $1 (use --help)" ;;
    esac
    shift
done

if [ "$SKIP_UPDATE" = 1 ] && [ "$UPGRADE" = 1 ]; then
    die "--skip-update and --upgrade cannot be combined."
fi

if [ "$VERIFY_ONLY" = 0 ] && [ "$(id -u)" -eq 0 ]; then
    die "Do not run this script as root or with sudo. Homebrew refuses to run as root; run it as your normal user."
fi

printf '%s\n' "======================================" \
    "  OpenKernel Dev Setup (macOS)" \
    "======================================" ""

# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

# Fails early when the Xcode Command Line Tools (clang, make, headers) are
# missing: GCC and GRUB cannot be built without a working host toolchain.
check_xcode_clt() {
    if ! xcode-select -p >/dev/null 2>&1; then
        die "Xcode Command Line Tools are missing. Run 'xcode-select --install', finish the installer and run this script again."
    fi
    if ! command -v cc >/dev/null 2>&1; then
        die "No host C compiler found. Install the Xcode Command Line Tools and try again."
    fi
    if ! command -v c++ >/dev/null 2>&1; then
        die "No host C++ compiler found. GCC is written in C++ and cannot be built without one; install the Xcode Command Line Tools and try again."
    fi
    success "Xcode Command Line Tools present ($(xcode-select -p))"
}

check_homebrew() {
    if [ -z "$BREW_PREFIX" ]; then
        die "Homebrew is not installed. Install it from https://brew.sh and run this script again."
    fi
    success "Homebrew detected ($BREW_PREFIX)"
}

install_brew_packages() {
    if [ "$SKIP_UPDATE" = 0 ]; then
        info "Refreshing Homebrew metadata..."
        HOMEBREW_NO_AUTO_UPDATE=1 brew update
        success "Homebrew metadata refreshed"
    fi

    if [ "$UPGRADE" = 1 ]; then
        info "Upgrading installed Homebrew packages..."
        HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade || warn "Some packages could not be upgraded; continuing."
    fi

    info "Installing Homebrew packages..."
    # gmp/mpfr/libmpc/texinfo are build dependencies of the cross compiler,
    # python3/flex/bison/pkg-config/gettext of GRUB.
    HOMEBREW_NO_AUTO_UPDATE=1 brew install \
        nasm xorriso mtools qemu \
        gmp mpfr libmpc texinfo \
        python3 flex bison pkg-config gettext \
        curl xz git ||
        die "Homebrew could not install the required packages."
    success "Homebrew packages installed"
}

# macOS ships no PulseAudio backend in QEMU; warn when the Makefile asks for it.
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
        if perl -pi -e 's/-audiodev pa,id=snd0/-audiodev coreaudio,id=snd0/' Makefile; then
            success "Makefile patched: QEMU audio backend is now coreaudio (backup: Makefile.bak)"
        else
            die "Could not patch the Makefile audio backend."
        fi
    else
        warn "'make run' uses -audiodev pa, which QEMU on macOS does not provide."
        warn "Fix it with: ./install_pkg_for_macos.sh --patch-makefile"
        warn "or edit the run rule yourself: -audiodev coreaudio,id=snd0"
    fi
}

# Tries the Homebrew i686-elf formula first: it is much faster than a source
# build and is what most macOS OSDev setups use.
try_brew_cross() {
    [ "$SKIP_BREW_CROSS" = 1 ] && return 1
    cross_compiler_works && return 0

    info "Trying the Homebrew i686-elf toolchain formula..."
    if HOMEBREW_NO_AUTO_UPDATE=1 brew install i686-elf-gcc >/dev/null 2>&1 && cross_compiler_works; then
        success "i686-elf cross compiler installed from Homebrew ($(i686-elf-gcc --version | head -n1))"
        return 0
    fi
    warn "The Homebrew i686-elf formula is unavailable or incomplete; building from source instead."
    return 1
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

# Configures, builds and installs one component. Arguments: label, source dir,
# build dir, log, make build goals, make install goals, then configure flags.
# The Makefile goals are passed word-split on purpose (binutils has no build
# goal), and a status file replaces the pipefail that POSIX sh lacks.
build_component() {
    local label="$1" srcdir="$2" builddir="$3" log="$4" build_tgt="$5" install_tgt="$6"
    shift 6

    info "Building $label (log: $log)..."
    rm -f "$builddir/.status"
    (
        if cd "$builddir" &&
            "$srcdir/configure" --target=i686-elf --prefix="$CROSS_PREFIX" "$@" &&
            $MAKE_BIN -j"$JOBS" $build_tgt &&
            $MAKE_BIN $install_tgt; then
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

# Builds and installs the i686-elf cross compiler (binutils + GCC).
ensure_cross_compiler() {
    if [ "$SKIP_CROSS" = 1 ]; then
        if cross_compiler_works; then
            success "i686-elf cross compiler already installed ($(i686-elf-gcc --version | head -n1))"
        else
            warn "--skip-cross given: i686-elf-gcc/i686-elf-ld were NOT installed, 'make' will fail."
        fi
        return 0
    fi

    if cross_compiler_works; then
        success "i686-elf cross compiler already installed ($(i686-elf-gcc --version | head -n1))"
        return 0
    fi

    if command -v i686-elf-gcc >/dev/null 2>&1; then
        warn "i686-elf-gcc is installed but failed the smoke test; rebuilding it."
    fi

    if try_brew_cross; then
        return 0
    fi

    info "Building binutils $BINUTILS_VERSION + GCC $GCC_VERSION for i686-elf."
    warn "The first run takes roughly 15-40 minutes; later runs skip this step."

    local t
    for t in cc c++ make tar curl xz; do
        command -v "$t" >/dev/null 2>&1 ||
            die "Host tool '$t' is missing; install it and run the script again."
    done

    mkdir -p "$WORK_DIR"

    local avail_kb
    avail_kb="$(free_kb "$WORK_DIR")"
    case "$avail_kb" in
        ''|*[!0-9]*) warn "Could not determine free disk space in $WORK_DIR; continuing anyway." ;;
        *)
            if [ "$avail_kb" -lt 6291456 ]; then
                die "Not enough free disk space in $WORK_DIR (need ~6 GB, found $((avail_kb / 1024)) MB). Set OPENKERNEL_CROSS_BUILD_DIR to a larger filesystem."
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

    # The macOS host compiler is clang; GCC needs the Homebrew copies of its
    # arithmetic libraries, which are not in the default search path.
    local gmp mpfr mpc
    gmp="$(brew --prefix gmp 2>/dev/null || true)"
    mpfr="$(brew --prefix mpfr 2>/dev/null || true)"
    mpc="$(brew --prefix libmpc 2>/dev/null || true)"

    build_component GCC "$extract/gcc-$GCC_VERSION" \
        "$WORK_DIR/build-gcc" "$WORK_DIR/build-gcc.log" \
        "all-gcc all-target-libgcc" "install-gcc install-target-libgcc" \
        --enable-languages=c --without-headers --disable-multilib --disable-nls \
        --disable-werror --disable-threads --disable-libssp --disable-libgomp \
        --disable-libquadmath \
        ${gmp:+--with-gmp="$gmp"} ${mpfr:+--with-mpfr="$mpfr"} ${mpc:+--with-mpc="$mpc"}

    info "Smoke-testing the new toolchain..."
    cross_compiler_works || die "The cross compiler was built but failed to compile a test file (see $WORK_DIR/build-gcc.log)."
    success "i686-elf cross compiler installed ($(i686-elf-gcc --version | head -n1))"

    rm -rf "$WORK_DIR/build-binutils" "$WORK_DIR/build-gcc" "$extract"
}

# Homebrew has no host grub-mkrescue formula; only an already reachable one
# (for example from a tap) is accepted, everything else is built from source.
find_grub() {
    command -v grub-mkrescue >/dev/null 2>&1
}

# Locates the i386-pc GRUB modules for grub-mkrescue.
grub_modules_dir() {
    local d
    for d in "$CROSS_PREFIX/lib/grub/i386-pc" \
             "$BREW_PREFIX/lib/grub/i386-pc" \
             "$BREW_PREFIX"/opt/*/lib/grub/i386-pc \
             /usr/local/lib/grub/i386-pc; do
        [ -d "$d" ] && { printf '%s\n' "$d"; return 0; }
    done
    return 1
}

# Builds GRUB from source; grub-mkrescue is a wrapper around grub-mkimage and
# xorriso, so the PC platform modules are all that is needed.
ensure_grub_mkrescue() {
    find_grub && { success "grub-mkrescue available"; return 0; }

    if [ "$SKIP_GRUB" = 1 ]; then
        warn "--skip-grub given: grub-mkrescue was NOT installed, 'make iso' will fail."
        return 0
    fi

    if ! cross_compiler_works; then
        warn "grub-mkrescue needs the i686-elf toolchain, which is missing. Build it first, then run this script again."
        return 0
    fi

    info "Building GRUB $GRUB_VERSION (grub-mkrescue is not packaged for macOS)."
    warn "This takes a few minutes and is the most fragile step of this script."

    local src="$WORK_DIR/src"
    local extract="$WORK_DIR/extract"
    local build="$WORK_DIR/build-grub"
    mkdir -p "$src" "$extract" "$build"

    download_file "https://ftp.gnu.org/gnu/grub/grub-$GRUB_VERSION.tar.xz" \
        "$src/grub-$GRUB_VERSION.tar.xz" "${OPENKERNEL_GRUB_SHA256:-}"
    extract_once "$src/grub-$GRUB_VERSION.tar.xz" "$extract" "grub-$GRUB_VERSION"

    local log="$WORK_DIR/build-grub.log"
    rm -f "$build/.status"
    (
        if cd "$build" &&
            TARGET_CC=i686-elf-gcc \
            TARGET_OBJCOPY=i686-elf-objcopy \
            TARGET_STRIP=i686-elf-strip \
            TARGET_NM=i686-elf-nm \
            TARGET_RANLIB=i686-elf-ranlib \
            "$extract/grub-$GRUB_VERSION/configure" --target=i386 --with-platform=pc \
                --prefix="$CROSS_PREFIX" --disable-werror --disable-nls &&
            $MAKE_BIN -j"$JOBS" &&
            $MAKE_BIN install; then
            echo 0 > "$build/.status"
        else
            echo 1 > "$build/.status"
        fi
    ) 2>&1 | tee "$log"

    if [ "$(cat "$build/.status" 2>/dev/null || echo 1)" != 0 ] ||
        ! command -v grub-mkrescue >/dev/null 2>&1; then
        tail -n 30 "$log" >&2 || true
        warn "GRUB could not be built (log: $log). 'make' and 'make run' still work, but 'make iso' will fail."
        warn "Alternatives: create the ISO in a Linux container/VM (Docker, colima, Lima), or use a prebuilt i386 GRUB toolchain."
        return 1
    fi
    success "grub-mkrescue built and installed ($(grub-mkrescue --version 2>/dev/null | head -n1))"
}

# Returns 0 when QEMU offers the CoreAudio backend.
qemu_coreaudio() {
    command -v qemu-system-i386 >/dev/null 2>&1 || return 1
    qemu-system-i386 -audiodev help 2>&1 | grep -q coreaudio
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
        if qemu_coreaudio; then
            row_ok "qemu audio backend" "coreaudio available"
        else
            row_warn "qemu audio backend" "no coreaudio support, \"make run\" audio may fail"
        fi
    fi

    if [ "$missing" -gt 0 ]; then
        echo ""
        warn "$missing required tool(s) missing. Run './install_pkg_for_macos.sh' to install them."
        return 1
    fi
    return 0
}

# Makes the cross toolchain persistent. A PATH is only exported for this run
# and for child processes, so a fresh terminal would otherwise not find
# grub-mkrescue; a small env snippet is sourced from the user's shell profile.
add_to_profile() {
    local snippet rc
    snippet="$CROSS_PREFIX/env.sh"

    mkdir -p "$CROSS_PREFIX" 2>/dev/null || {
        warn "Could not create $CROSS_PREFIX; add $CROSS_PREFIX/bin to PATH manually."
        return 0
    }
    printf 'export PATH="%s/bin:$PATH"\n' "$CROSS_PREFIX" > "$snippet" || {
        warn "Could not write $snippet; add $CROSS_PREFIX/bin to PATH manually."
        return 0
    }

    case ":${ORIGINAL_PATH}:" in
        *":$CROSS_PREFIX/bin:"*)
            success "Cross toolchain is already on PATH"
            return 0
            ;;
    esac

    # macOS uses zsh by default; bash users get .bash_profile.
    case "${SHELL:-}" in
        */zsh)  rc="$HOME/.zshrc" ;;
        */bash) rc="$HOME/.bash_profile" ;;
        *)      rc="$HOME/.profile" ;;
    esac

    if [ -f "$rc" ] && grep -qF 'OpenKernel cross toolchain' "$rc" 2>/dev/null; then
        success "Cross toolchain already sourced from $rc"
        return 0
    fi

    if {
        printf '\n# >>> OpenKernel cross toolchain >>>\n'
        printf '. "%s"\n' "$snippet"
        printf '# <<< OpenKernel cross toolchain <<<\n'
    } >> "$rc" 2>/dev/null; then
        success "Cross toolchain added to PATH for new shells ($rc)"
    else
        warn "Could not update $rc. Add this line to your shell profile:"
        printf '    . "%s"\n' "$snippet"
    fi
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

check_xcode_clt
check_homebrew
install_brew_packages
check_makefile_audio
ensure_cross_compiler
# A failed GRUB build is reported as a warning; the checklist below still runs
# and shows exactly what is missing, so don't abort here.
ensure_grub_mkrescue || true

if verify_tools; then
    echo ""
    success "OpenKernel development environment is ready!"
    info "Next steps: make && make iso && make run"
    add_to_profile
else
    add_to_profile
    exit 1
fi
