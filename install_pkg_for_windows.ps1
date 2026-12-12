#Requires -Version 5.1
<#
.SYNOPSIS
    OpenKernel development environment setup for Windows.

.DESCRIPTION
    Windows cannot host this toolchain natively with full functionality:
    MSYS2 provides make, nasm, xorriso, mtools and QEMU, but it does not
    package grub-mkrescue, so `make iso` cannot work there. This script
    therefore offers two modes:

      Wsl   (default, recommended) Uses WSL2 with a Linux distribution and
            runs the repository's own install_pkg_for_linux.sh unchanged. Everything
            works: make, make iso, make run.

      Msys2 Partial. Installs what MSYS2 has and builds the i686-elf cross
            compiler inside MSYS2, so `make` works in an MSYS2 shell. It
            cannot create the ISO; use WSL or a Linux machine for that.

    WSL2 needs Windows 10 2004+ / Windows 11 and virtualization enabled.
    Installing a distribution usually needs one reboot. QEMU's graphical
    window needs WSLg (Windows 11) or an X server on Windows 10.

.PARAMETER Mode
    Wsl (default) or Msys2.

.PARAMETER Distro
    WSL distribution to use. Default: Ubuntu.

.PARAMETER PatchMakefile
    Rewrite the QEMU audio backend in the Makefile for the target:
      Wsl   -> none   (QEMU in WSL2 has no PulseAudio server by default)
      Msys2 -> dsound (Windows DirectSound backend)
    A Makefile.bak backup is created once.

.PARAMETER SkipCross
    Passed through to install_pkg_for_linux.sh in WSL mode; in MSYS2 mode it skips the
    cross-compiler build.

.PARAMETER VerifyOnly
    Only print the tool checklist, install nothing.

.PARAMETER InstallWsl
    If no WSL distribution is available, run 'wsl --install -d <Distro>'.
    This needs Administrator rights and normally a reboot.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1 -Mode Msys2 -SkipCross
#>

[CmdletBinding()]
param(
    [ValidateSet('Wsl', 'Msys2')]
    [string]$Mode = 'Wsl',

    [string]$Distro = 'Ubuntu',

    [switch]$PatchMakefile,
    [switch]$SkipCross,
    [switch]$VerifyOnly,
    [switch]$InstallWsl
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$LinuxScript = Join-Path $RepoRoot 'install_pkg_for_linux.sh'
$MakefilePath = Join-Path $RepoRoot 'Makefile'

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------
function Write-Info    { param([string]$Message) Write-Host "i $Message" -ForegroundColor Blue }
function Write-Success { param([string]$Message) Write-Host "+ $Message" -ForegroundColor Green }
function Write-Warn    { param([string]$Message) Write-Host "! $Message" -ForegroundColor Yellow }
function Write-Err     { param([string]$Message) Write-Host "x $Message" -ForegroundColor Red }
function Stop-Script   { param([string]$Message) Write-Err $Message; exit 1 }

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

Write-Host "======================================"
Write-Host "  OpenKernel Dev Setup (Windows)"
Write-Host "======================================"
Write-Host ""

# Replaces the audio backend in the Makefile once, keeping a backup.
function Update-MakefileAudio {
    param([string]$Backend)

    if (-not (Test-Path $MakefilePath)) {
        Write-Warn "No Makefile in $RepoRoot; skipping the audio backend patch."
        return
    }
    $content = Get-Content -Raw -LiteralPath $MakefilePath
    if ($content -notmatch '-audiodev pa,id=snd0') {
        Write-Info "The Makefile does not use '-audiodev pa'; nothing to patch."
        return
    }
    $backup = "$MakefilePath.bak"
    if (-not (Test-Path $backup)) {
        Copy-Item -LiteralPath $MakefilePath -Destination $backup
    }
    $updated = $content -replace '-audiodev pa,id=snd0', "-audiodev $Backend,id=snd0"
    [IO.File]::WriteAllText($MakefilePath, $updated, (New-Object Text.UTF8Encoding($false)))
    Write-Success "Makefile patched: QEMU audio backend is now $Backend (backup: Makefile.bak)"
}

# ---------------------------------------------------------------------------
# WSL mode
# ---------------------------------------------------------------------------
function Get-WslDistros {
    try {
        $raw = & wsl.exe -l -q 2>$null
    } catch {
        return @()
    }
    if (-not $raw) { return @() }
    # wsl.exe writes UTF-16; PowerShell may keep NUL bytes in the strings.
    return @($raw | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
}

function Invoke-Wsl {
    param([string]$Distribution, [string]$Command)

    # Out-Host keeps the child's output on the console instead of mixing it
    # into the function's return value; sudo reads its password from the tty.
    & wsl.exe -d $Distribution -e bash -lc $Command | Out-Host
    return $LASTEXITCODE
}

# Forwards the OPENKERNEL_* knobs to WSL. Without WSLENV a variable set in
# PowerShell is invisible to the Linux process; path-like values also need the
# /u flag so WSL translates their Windows form to a Linux one.
function Set-WslEnv {
    # install_pkg_for_linux.sh only honours OPENKERNEL_CROSS_BUILD_DIR; its
    # install prefix is fixed at /usr/local, so OPENKERNEL_CROSS_PREFIX is
    # deliberately not forwarded.
    $pathVars = @('OPENKERNEL_CROSS_BUILD_DIR')
    $plainVars = @(
        'OPENKERNEL_GCC_VERSION', 'OPENKERNEL_BINUTILS_VERSION',
        'OPENKERNEL_GRUB_VERSION', 'OPENKERNEL_BUILD_JOBS'
    )

    $entries = New-Object System.Collections.Generic.List[string]
    if ($env:WSLENV) { $entries.Add($env:WSLENV) }

    foreach ($name in $plainVars) {
        if ([Environment]::GetEnvironmentVariable($name)) { $entries.Add($name) }
    }
    foreach ($name in $pathVars) {
        if ([Environment]::GetEnvironmentVariable($name)) { $entries.Add("$name/u") }
    }

    if ($entries.Count -gt 0) {
        $env:WSLENV = ($entries -join ':')
        Write-Info "Forwarding OPENKERNEL_* settings to WSL: $(($entries | Where-Object { $_ -match '^OPENKERNEL_' }) -join ', ')"
    }
}

function Install-WithWsl {
    # WSL mode reuses the repository's Linux setup script, MSYS2 mode does not.
    if (-not (Test-Path $LinuxScript)) {
        Stop-Script "install_pkg_for_linux.sh was not found next to this script ($RepoRoot). WSL mode reuses it."
    }

    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        if ($InstallWsl) {
            if (-not (Test-Admin)) {
                Stop-Script "Installing WSL needs Administrator rights. Start PowerShell as Administrator and run this script again."
            }
            Write-Info "Installing WSL2 with $Distro (a reboot is usually required)..."
            & wsl.exe --install -d $Distro
            Write-Warn "If the command asked for a reboot, reboot and run this script again."
            exit 0
        }
        Stop-Script @"
WSL is not installed. Either install it yourself:
    wsl --install -d $Distro
or run this script from an Administrator prompt with -InstallWsl.
A reboot is normally required after the installation.
"@
    }

    $distros = Get-WslDistros
    if ($distros -notcontains $Distro) {
        if ($InstallWsl) {
            if (-not (Test-Admin)) {
                Stop-Script "Installing a WSL distribution needs Administrator rights. Start PowerShell as Administrator and run this script again."
            }
            Write-Info "Installing WSL distribution '$Distro'..."
            & wsl.exe --install -d $Distro
            Write-Warn "Reboot if asked, then run this script again."
            exit 0
        }
        Write-Warn "Installed WSL distributions: $($distros -join ', ')"
        Stop-Script "WSL distribution '$Distro' is not installed. Run 'wsl --install -d $Distro', reboot if asked, and try again (or pass -InstallWsl)."
    }

    Write-Success "Using WSL distribution: $Distro"

    # The repository may live on C:; WSL needs the /mnt/c path.
    $unixPath = ((& wsl.exe -d $Distro -e wslpath -a $RepoRoot) -join "`n").Trim()
    if ($LASTEXITCODE -ne 0 -or -not $unixPath) {
        Stop-Script "Could not translate '$RepoRoot' to a WSL path."
    }
    Write-Info "Repository inside WSL: $unixPath"
    Set-WslEnv

    if ($VerifyOnly) {
        Write-Info "Running install_pkg_for_linux.sh --verify-only inside WSL..."
        $code = Invoke-Wsl $Distro "cd '$unixPath' && bash ./install_pkg_for_linux.sh --verify-only"
        exit $code
    }

    if ($PatchMakefile) {
        Update-MakefileAudio -Backend 'none'
    } else {
        Write-Warn "QEMU inside WSL2 has no PulseAudio server by default, so 'make run' may stop at '-audiodev pa'."
        Write-Warn "Use -PatchMakefile to silence it, or configure a PulseAudio server for WSL."
    }

    $extra = ''
    if ($SkipCross) { $extra = '--skip-cross' }

    Write-Info "Running install_pkg_for_linux.sh inside WSL (sudo may ask for your Linux password)..."
    $code = Invoke-Wsl $Distro "cd '$unixPath' && chmod +x ./install_pkg_for_linux.sh && sudo bash ./install_pkg_for_linux.sh $extra"
    if ($code -ne 0) {
        Stop-Script "install_pkg_for_linux.sh failed inside WSL (exit code $code). See the output above. If your distribution has no 'sudo', run install_pkg_for_linux.sh as root inside it."
    }

    Write-Host ""
    Write-Success "OpenKernel development environment is ready inside WSL."
    & wsl.exe -d $Distro -e test -d /mnt/wslg | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "WSLg was not found. QEMU's graphical window needs WSLg (Windows 11) or an X server; '-serial stdio' output still works."
    }
    Write-Info "Open the repository from an Ubuntu shell:"
    Write-Host "    wsl -d $Distro --cd `"$unixPath`""
    Write-Info "Then run: make && make iso && make run"
}

# ---------------------------------------------------------------------------
# MSYS2 mode
# ---------------------------------------------------------------------------
function Find-Msys2Bash {
    $candidates = @(
        (Join-Path $env:SystemDrive 'msys64\usr\bin\bash.exe'),
        'C:\msys64\usr\bin\bash.exe',
        (Join-Path $env:LOCALAPPDATA 'Programs\msys64\usr\bin\bash.exe')
    )
    if ($env:MSYS2_ROOT) {
        $candidates = @(Join-Path $env:MSYS2_ROOT 'usr\bin\bash.exe') + $candidates
    }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) { return $candidate }
    }
    return $null
}

function Install-WithMsys2 {
    $bash = Find-Msys2Bash
    if (-not $bash) {
        Stop-Script @"
MSYS2 was not found. Install it first:
    winget install MSYS2.MSYS2
or download it from https://www.msys2.org, then run this script again.
Note: MSYS2 cannot build the ISO (no grub-mkrescue). For the full
workflow use -Mode Wsl.
"@
    }
    Write-Success "MSYS2 found: $bash"

    if ($PatchMakefile) {
        Update-MakefileAudio -Backend 'dsound'
    }

    # The setup itself is a POSIX script inside MSYS2; keep it self-contained
    # and free of PowerShell interpolation by using a literal here-string.
    $msysScript = @'
set -eu

repo="$1"
skip_cross="$2"
verify_only="$3"

export PATH="/mingw64/bin:/usr/local/bin:$PATH"

# Same knobs as install_pkg_for_linux.sh; inherited from PowerShell when set there.
GCC_VERSION="${OPENKERNEL_GCC_VERSION:-14.2.0}"
BINUTILS_VERSION="${OPENKERNEL_BINUTILS_VERSION:-2.43}"
GCC_SHA256=""
BINUTILS_SHA256=""
if [ "$GCC_VERSION" = "14.2.0" ]; then GCC_SHA256="a7b39bc69cbf9e25826c5a60ab26477001f7c08d85cec04bc0e29cabed6f3cc9"; fi
if [ "$BINUTILS_VERSION" = "2.43" ]; then BINUTILS_SHA256="b53606f443ac8f01d1d5fc9c39497f2af322d99e14cea5c0b4b124d630379365"; fi

info()  { printf 'i %s\n' "$*"; }
ok()    { printf '+ %s\n' "$*"; }
warn()  { printf '! %s\n' "$*"; }
die()   { printf 'x %s\n' "$*" >&2; exit 1; }

# MSYS2 installs packages with pacman, not pkg/apt.
install_packages() {
    info "Installing MSYS2 packages..."
    pacman -S --needed --noconfirm \
        base-devel nasm xorriso mtools git curl xz python \
        gmp-devel mpfr-devel mpc-devel texinfo bison flex \
        mingw-w64-x86_64-qemu ||
        die "pacman could not install the required packages."
    ok "MSYS2 packages installed"
}

cross_works() {
    command -v i686-elf-gcc >/dev/null 2>&1 || return 1
    command -v i686-elf-ld >/dev/null 2>&1 || return 1
    tmp="$(mktemp -d)" || return 1
    if printf 'void kernel_entry(void) {}\n' > "$tmp/smoke.c" &&
        i686-elf-gcc -m32 -ffreestanding -O2 -c "$tmp/smoke.c" -o "$tmp/smoke.o" 2>/dev/null &&
        i686-elf-ld -m elf_i386 -e kernel_entry "$tmp/smoke.o" -o "$tmp/smoke.elf" 2>/dev/null; then
        rm -rf "$tmp"; return 0
    fi
    rm -rf "$tmp"; return 1
}

# Builds binutils + GCC for i686-elf inside MSYS2. This is the OSDev route;
# MSYS2 has no prebuilt i686-elf compiler.
build_cross() {
    if [ "$skip_cross" = "1" ]; then
        warn "-SkipCross given: i686-elf-gcc was NOT installed, 'make' will fail."
        return 0
    fi
    if cross_works; then
        ok "i686-elf cross compiler already installed ($(i686-elf-gcc --version | head -n1))"
        return 0
    fi
    if command -v i686-elf-gcc >/dev/null 2>&1; then
        warn "i686-elf-gcc is installed but failed the smoke test; rebuilding it."
    fi

    info "Building binutils $BINUTILS_VERSION + GCC $GCC_VERSION for i686-elf (15-40 minutes)..."
    work="/var/tmp/openkernel-cross"
    src="$work/src"
    extract="$work/extract"
    mkdir -p "$src" "$extract" "$work/build-binutils" "$work/build-gcc"

    # Sources, build trees and logs need several GB of disk space.
    avail_kb="$(df -k "$work" 2>/dev/null | awk 'NR==2 {print $4}')"
    case "$avail_kb" in
        ''|*[!0-9]*) warn "Could not determine free disk space in $work; continuing anyway." ;;
        *)
            if [ "$avail_kb" -lt 4194304 ]; then
                die "Not enough free disk space in $work (need ~4 GB, found $((avail_kb / 1024)) MB)."
            fi
            ;;
    esac

    # Finished files are reused; an interrupted download is resumed.
    download() {
        if [ -s "$2" ]; then
            info "Using cached $(basename "$2")"
            return 0
        fi
        info "Downloading $1"
        curl -fL --retry 3 --connect-timeout 30 -C - -o "$2.part" "$1" ||
            { rm -f "$2.part"; curl -fL --retry 3 --connect-timeout 30 -o "$2.part" "$1"; } ||
            return 1
        mv "$2.part" "$2"
    }

    # Verifies a pinned SHA-256 (only set for the default versions); a mismatch
    # deletes the archive so the next run downloads a fresh copy.
    verify_sha() {
        if [ -z "$2" ]; then
            return 0
        fi
        actual="$(sha256sum "$1" 2>/dev/null | awk '{print $1}')"
        if [ "$actual" != "$2" ]; then
            rm -f "$1"
            die "Checksum mismatch for $(basename "$1") — the download may be tampered with or corrupt. It has been deleted; run the script again to re-download it."
        fi
        ok "Checksum verified for $(basename "$1")"
    }

    # A marker file makes a partial extraction safe to redo on the next run.
    extract_once() {
        marker="$extract/.$3-extracted"
        if [ -f "$marker" ] && [ -d "$extract/$3" ]; then
            return 0
        fi
        info "Extracting $3..."
        rm -rf "$extract/$3"
        if ! tar -xf "$1" -C "$extract"; then
            rm -f "$1"
            die "Failed to extract $(basename "$1") — the download may be corrupt. It has been deleted; run the script again."
        fi
        touch "$marker"
    }

    binutils_tar="$src/binutils-$BINUTILS_VERSION.tar.xz"
    gcc_tar="$src/gcc-$GCC_VERSION.tar.xz"
    download "https://ftp.gnu.org/gnu/binutils/binutils-$BINUTILS_VERSION.tar.xz" "$binutils_tar"
    download "https://ftp.gnu.org/gnu/gcc/gcc-$GCC_VERSION/gcc-$GCC_VERSION.tar.xz" "$gcc_tar"
    verify_sha "$binutils_tar" "$BINUTILS_SHA256"
    verify_sha "$gcc_tar" "$GCC_SHA256"
    extract_once "$binutils_tar" "$extract" "binutils-$BINUTILS_VERSION"
    extract_once "$gcc_tar" "$extract" "gcc-$GCC_VERSION"

    jobs="$(nproc 2>/dev/null || echo 2)"
    (
        cd "$work/build-binutils" &&
        "$extract/binutils-$BINUTILS_VERSION/configure" --target=i686-elf --prefix=/usr/local \
            --disable-nls --disable-werror --disable-gprofng &&
        make -j"$jobs" &&
        make install
    ) || die "binutils build failed."
    ok "binutils installed"

    (
        cd "$work/build-gcc" &&
        "$extract/gcc-$GCC_VERSION/configure" --target=i686-elf --prefix=/usr/local \
            --enable-languages=c --without-headers --disable-multilib --disable-nls \
            --disable-werror --disable-threads --disable-libssp --disable-libgomp \
            --disable-libquadmath &&
        make -j"$jobs" all-gcc all-target-libgcc &&
        make install-gcc install-target-libgcc
    ) || die "GCC build failed."
    cross_works || die "The cross compiler failed its smoke test."
    ok "i686-elf cross compiler installed"
    rm -rf "$work/build-binutils" "$work/build-gcc" "$extract"
}

verify() {
    missing=0
    info "Verification (MSYS2 mode):"
    for t in nasm make i686-elf-gcc i686-elf-ld qemu-system-i386 qemu-img xorriso; do
        if path="$(command -v "$t" 2>/dev/null)"; then
            printf '  + %-22s %s\n' "$t" "$path"
        else
            printf '  x %-22s missing\n' "$t"
            missing=$((missing + 1))
        fi
    done
    if command -v i686-elf-gcc >/dev/null 2>&1; then
        cross_works && printf '  + %-22s %s\n' "i686-elf-gcc test" "compiles and links" || {
            printf '  x %-22s %s\n' "i686-elf-gcc test" "failed"; missing=$((missing + 1)); }
    fi
    printf '  ! %-22s %s\n' "grub-mkrescue" "not available in MSYS2 (make iso cannot work)"
    [ "$missing" -eq 0 ] || { warn "$missing required tool(s) missing."; return 1; }
    return 0
}

cd "$(cygpath -u "$1" 2>/dev/null || printf '%s' "$1")" || die "Cannot enter the repository path"

if [ "$verify_only" = "1" ]; then
    verify || exit 1
    ok "All compile-time tools are present (ISO creation still needs WSL or Linux)."
    exit 0
fi

install_packages
build_cross
verify || exit 1

printf '\n'
ok "MSYS2 setup finished."
warn "grub-mkrescue is not packaged for MSYS2, so 'make iso' and 'make run' cannot"
warn "work here. 'make' (compile and link) works; for the full pipeline use:"
warn "    powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1 -Mode Wsl"
'@

    $tempScript = Join-Path ([IO.Path]::GetTempPath()) 'openkernel-msys2-setup.sh'
    $normalized = $msysScript.Replace("`r`n", "`n")
    [IO.File]::WriteAllText($tempScript, $normalized, (New-Object Text.UTF8Encoding($false)))

    $skipCrossFlag = '0'
    if ($SkipCross) { $skipCrossFlag = '1' }
    $verifyFlag = '0'
    if ($VerifyOnly) { $verifyFlag = '1' }

    Write-Info "Running the MSYS2 setup script..."
    & $bash $tempScript $RepoRoot $skipCrossFlag $verifyFlag
    $code = $LASTEXITCODE
    Remove-Item -LiteralPath $tempScript -ErrorAction SilentlyContinue
    if ($code -ne 0) {
        Stop-Script "MSYS2 setup failed (exit code $code)."
    }

    Write-Host ""
    Write-Success "MSYS2 setup finished."
    Write-Info "Open an 'MSYS2 MINGW64' shell, add /usr/local/bin to PATH if needed, then run: make"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
switch ($Mode) {
    'Wsl'   { Install-WithWsl }
    'Msys2' { Install-WithMsys2 }
}
