# 02 - Getting Started

[← Introduction](01-introduction.md) | [Documentation Index](README.md) | [Next: Architecture →](03-architecture.md)

---

This document explains what you need installed, how to set up a Linux host, and the exact steps to turn OpenKernel into a bootable image of *your own* operating system.

## 1. Requirements

### Required tools

| Tool | Why it is needed |
|---|---|
| `i686-elf-gcc` | Cross compiler for 32-bit freestanding x86. Produces the kernel objects. |
| `i686-elf-ld` | Linker that applies `link.ld`. Usually installed with the cross compiler. |
| `nasm` | Assembles your boot code into `elf32` objects. |
| `make` | Drives the build. |
| `qemu-system-i386` | Emulator used by `make run`. |
| `grub-mkrescue` | Builds the bootable ISO. |
| `xorriso` | Used by `grub-mkrescue` under the hood. |
| `grub-pc-bin` (Debian) / `grub2-pc-modules` (Fedora) / `grub` (Arch) | Provides the 32-bit GRUB modules for `grub-mkrescue`. |

### Optional tools

| Tool | Why |
|---|---|
| `git` | Version control and the release changelog. |
| PulseAudio client library | The `make run` command attaches a Sound Blaster 16 device through `-audiodev pa`. Without a working audio backend QEMU may warn or fail on that device. |

### Platform

`install_pkg.sh` supports **Linux only** (apt, dnf, pacman). On Windows or macOS you must install the tools manually.

## 2. Setting up the host environment

```bash
chmod +x install_pkg.sh
sudo ./install_pkg.sh
```

The script does the following:

1. Detects the package manager (`apt`, `dnf`, or `pacman`).
2. Refreshes the package lists. On Arch Linux a full upgrade always runs, because partial upgrades are unsupported there; on apt and dnf a full system upgrade only runs when you pass `--upgrade`.
3. Installs everything the `Makefile` needs: `nasm`, `make`, `xorriso`, `grub-mkrescue` together with the 32-bit GRUB modules, `qemu-system-i386`, `qemu-img`, `git` and the PulseAudio client library used by QEMU's `-audiodev pa`.
4. Builds the `i686-elf` cross compiler (`i686-elf-gcc` + `i686-elf-ld`) from GNU sources when it is not already installed. This step downloads binutils and GCC and compiles them into `/usr/local`; it is by far the slowest part, roughly 15-40 minutes on the first run, and later runs skip it. The defaults are GCC 14.2.0 and binutils 2.43, the versions the project is tested with; override them with `OPENKERNEL_GCC_VERSION` and `OPENKERNEL_BINUTILS_VERSION` if needed. The build needs about 4 GB of free disk space in `/var/tmp` (override the location with `OPENKERNEL_CROSS_BUILD_DIR`).
5. Verifies every tool and prints a checklist. The script exits with a non-zero status if a required tool is still missing, so you know `make` will work before you even try it.

Options:

| Option | Effect |
|---|---|
| `--skip-update` | Do not refresh the package lists before installing |
| `--upgrade` | Also perform a full system upgrade before installing |
| `--skip-cross` | Skip the cross compiler build (`make` fails without it) |
| `--verify-only` | Only print the checklist; installs nothing and does not need root |

To re-check the tools at any time without installing anything:

```bash
./install_pkg.sh --verify-only
```

## 3. Understanding the two directory layouts

This is the single most confusing part of the project, so read it carefully. The build works in one layout and fails in the other.

### Layout A - the git repository (what you cloned) - does not build today

```
OpenKernel/          <- repository root, Makefile lives here
├── Makefile
├── link.ld
├── notes.txt
├── install_pkg.sh
├── version.txt
├── Kernel/
├── Drivers/
├── SystemLib/
├── FS/
├── ...
```

The `Makefile` is written for Layout B: `ASM_SRC` and every `C_SRC` entry start with `OpenKernel/`, for example `OpenKernel/Drivers/Vga/vga.c`. Because the repository root *is* the `OpenKernel` folder, that path does not exist here. `CFLAGS` also passes `-I .`, while every header is included as `<OpenKernel/...>`, so the include root does not resolve either.

Running `make` in this layout therefore fails immediately:

```text
make: *** No rule to make target 'build/OpenKernel/SystemLib/Memory/mem.lib', needed by 'build/os.bin'.  Stop.
```

The `build/` directory and `build/os.bin` that may exist in a checkout are leftovers from an earlier build; they are not reproducible with the current `Makefile` from this directory.

### Layout B - the release package - what the Makefile expects

```
project/                     <- you run make here
├── Makefile
├── link.ld
├── notes.txt
├── install_pkg.sh
└── OpenKernel/              <- the kernel source tree
    ├── Kernel/
    ├── Drivers/
    ├── SystemLib/
    ├── FS/
    └── ...
```

`.github/workflows/release.yml` produces exactly this ZIP: it copies the `Makefile` next to an `OpenKernel/` folder. In this layout the prefixed `C_SRC` paths and `-I .` resolve, and `make` builds end to end:

```bash
cd project
make          # produces build/os.bin
```

The only link diagnostic is `warning: cannot find entry symbol _start`, because the repository ships no boot code. The resulting image is about 86 KiB.

**How to get Layout B:** download a release ZIP from the GitHub Releases page, or build it yourself the way `.github/workflows/release.yml` does:

```bash
mkdir -p package/OpenKernel
rsync -av --exclude='.git' --exclude='.github' --exclude='version.txt' \
     --exclude='package' --exclude='install_pkg.sh' --exclude='link.ld' \
     --exclude='Makefile' --exclude='notes.txt' \
     ./ package/OpenKernel/
cp Makefile link.ld notes.txt install_pkg.sh package/
```

Then run `make` from `package/`.

> To make the git repository build in place, the `Makefile` would need the `OpenKernel/` prefixes removed from `ASM_SRC` and `C_SRC` and the include root changed to `-I ..`. That change has not been made; `PRINCIPLES.md` also asks contributors not to modify `CFLAGS` casually.

> Even in Layout B, `make iso` fails because it copies `Boot/grub/grub.cfg`, and the repository has no `Boot/` directory. See [09 - Project Status](09-project-status.md).

## 4. Bootstrapping your own operating system

`notes.txt` describes the intended workflow. The essential idea: **OpenKernel provides no boot code; you write it.**

### Step 1 - Write a bootloader or a multiboot header

Two options:

- Write a raw bootloader in assembly, following the `ENTRY(_start)` symbol declared in `link.ld`.
- Write a GRUB multiboot header so GRUB loads the kernel directly.

A minimal multiboot entry point looks like this (this is a pattern, not code taken from this repository - the repository contains only the interrupt stubs in `isr.asm`, no boot code):

```nasm
; boot.asm
MBALIGN  equ 1 << 0
MEMINFO  equ 1 << 1
FLAGS    equ MBALIGN | MEMINFO
MAGIC    equ 0x1BADB002
CHECKSUM equ -(MAGIC + FLAGS)

section .multiboot
align 4
    dd MAGIC
    dd FLAGS
    dd CHECKSUM

section .bss
align 16
stack_bottom: resb 16384
stack_top:

section .text
global _start
extern kernel_main
_start:
    mov esp, stack_top
    call kernel_main
    cli
.hang:
    hlt
    jmp .hang
```

### Step 2 - Register the assembly file

Add your file to the `ASM_SRC` variable in the `Makefile`:

```make
ASM_SRC = Boot/boot.asm
```

The Makefile assembles it with `nasm -f elf32` into `build/Boot/boot.o`.

### Step 3 - Write your entry point

Implement `kernel_main()` in C. This is where you initialise subsystems, because **nothing inside OpenKernel initialises itself**:

```c
#include <OpenKernel/Drivers/Vga/vga.h>
#include <OpenKernel/SystemLib/Memory/mem.h>
#include <OpenKernel/Drivers/Keyboard/keyboard.h>
#include <OpenKernel/VFS/vfs.h>
#include <OpenKernel/FS/OFS/ofs.h>

void kernel_main(void)
{
    vga_init();                                  /* required before any print */
    heap_init(0x100000, 1024 * 1024);            /* 1 MiB heap */
    kbd_init();
    vfs_init(OFS);
    ofs_init();

    vga_set_color_scheme(0x00, 0x0A);
    vga_print_scr_nw("My OS booted on OpenKernel 5.0");
}
```

Calling order matters. For example, every VGA print function returns immediately if `vga_init()` has not been called, and `kmalloc()` returns `NULL` for every request if `heap_init()` has not been called (it does not hand out invalid addresses - it refuses to allocate).

### Step 4 - Add your own sources

Append your `.c` files to `C_SRC` in the `Makefile`. Keep OpenKernel's own entries as they are.

`notes.txt` asks you not to modify the OpenKernel folder, so that you can drop in a newer release without merging conflicts.

### Step 5 - Provide a GRUB configuration

The `iso` target copies `Boot/grub/grub.cfg` into the ISO. That file is not in the repository, so you must create it:

```
set timeout=0
set default=0

menuentry "My OS" {
    multiboot /boot/os.bin
    boot
}
```

### Step 6 - Build and run

Run these from the release-package layout (see section 3); from the git repository root `make` fails before compiling anything.

```bash
make        # compile and link -> build/os.bin
make iso    # build ISO -> your_os.iso, create disk.img if missing
make run    # boot it in QEMU
```

`make iso` needs `Boot/grub/grub.cfg` from step 5. Without it the `cp` fails before `grub-mkrescue` runs.

`make run` executes:

```bash
qemu-system-i386 \
    -m 512M \
    -smp 4 \
    -cdrom your_os.iso \
    -drive file=disk.img,format=raw,if=ide \
    -audiodev pa,id=snd0 \
    -device sb16,audiodev=snd0 \
    -boot d \
    -serial stdio
```

What each flag gives you:

| Flag | Effect |
|---|---|
| `-m 512M` | 512 MiB of RAM. |
| `-smp 4` | 4 virtual CPUs. OpenKernel has no SMP support, so this only affects timing-sensitive busy loops. |
| `-cdrom your_os.iso` | Boots your ISO. |
| `-drive file=disk.img,...,if=ide` | Attaches a 25 MiB raw IDE disk. ATA and OFS operate on this. |
| `-audiodev pa` / `-device sb16` | Sound Blaster 16 on port `0x220`. |
| `-boot d` | Boot from CD first. |
| `-serial stdio` | Routes COM1 output to your terminal. Useful once the serial driver compiles. |

### Cleaning up

```bash
make clean
```

Removes `build/`, `iso/`, `your_os.iso`, and leaves `disk.img` alone.

## 5. Working with the disk image

`make iso` creates `disk.img` (25 MiB) if it does not exist. To inspect or populate it from the host:

```bash
# list partitions
fdisk -l disk.img

# read the first 64 sectors
xxd -l 32768 disk.img
```

There is no FAT formatter in this project. If you want to test the FAT readers you must create a FAT filesystem on the image with host tools such as `mkfs.fat` and mount it with `mtools` or a loop device.

---

[← Introduction](01-introduction.md) | [Documentation Index](README.md) | [Next: Architecture →](03-architecture.md)
