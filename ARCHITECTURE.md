# OpenKernel Architecture

This document summarizes OpenKernel's overall architecture, relationships between layers, workflows, and structural rules that must be followed during development. For everyday usage, detailed API descriptions, and known gaps, see the documents under `docs/tr/`.

## 1. Architectural Position

OpenKernel is a freestanding kernel library (not requiring the standard C library or operating system services) written in C and NASM for the 32-bit x86 architecture. Its goal is to provide ready-made subsystems to the person developing their own operating system; it is not a standalone bootable operating system.

The architectural consequences of this are as follows:

- The repository contains no bootloader, multiboot header, `_start`, or `kernel_main`. `link.ld` expects `_start` as the entry point; the derived system provides the boot code and initialization order.
- Subsystems do not start on their own. Until the `*_init()` function is called, most functions are ineffective or unsafe.
- Some subsystems are still only partially operational or exist only as skeletons. For their current list, see `docs/tr/09-project-status.md`.
- `Makefile` uses the `OpenKernel/` prefix in source paths and passes `-I .` in `CFLAGS`. Therefore the build expects the `Makefile` layout that sits next to the `OpenKernel/` folder in the release package. When `make` is run directly from the Git repository root, the source paths cannot be found. For details, see `docs/tr/03-architecture.md` and `docs/tr/02-getting-started.md`.

## 2. Directory Structure and Layers

```
OpenKernel/
├── Kernel/                  Core kernel: interrupt infrastructure, error management, services
│   ├── Components/
│   │   └── InterruptServices/   GDT, IDT, PIC, ISR entry points and dispatch
│   ├── ErrorHandler/            Panic handler
│   └── KernelServices/
│       ├── LogService/          Colored log output
│       ├── SecurityChecker/     Runtime self-checks
│       ├── SystemManagement/    Shutdown, restart, exit
│       └── VirtualMem/          Paging, demand paging, swap, MMIO
├── SystemLib/               Reusable library used on the kernel side
│   ├── Memory/                  memset/memcpy/memcmp, heap_init/kmalloc/kfree
│   ├── Std/                     Basic types and string functions
│   ├── SystemIO/                Port I/O helpers
│   ├── TimeMng/                 RTC reading, sleep, uptime
│   ├── TaskMng/                 Priority round-robin task scheduler
│   ├── TypeConversion/          Number base and BCD conversions
│   ├── KernelFunc/              Named kernel function registry
│   └── SysCalls/                Internal syscall dispatcher and argument structures
├── Drivers/                 Hardware drivers
│   ├── Vga/                     Text mode (80x25)
│   ├── Framebuffer/             Linear framebuffer and VGA mode 13h
│   ├── Cpu/                     CPUID, cli/sti/hlt
│   ├── PIT/                     8253/8254 timer (IRQ0)
│   ├── Keyboard/                PS/2 keyboard (IRQ1)
│   ├── Mouse/                   PS/2 mouse (IRQ12)
│   ├── Serial/                  COM1 16550
│   ├── Sound/sb16/              Sound Blaster 16
│   ├── Ata/                     PIO disk access
│   ├── Ahci/                    SATA controller
│   ├── PCIBus/                  PCI configuration space
│   └── Network/                 Ethernet layer, e1000 and RTL8139
├── FS/                      File systems
│   ├── OFS/                     Disk-based file system with a flat file table
│   ├── tFS/                     RAM-based temporary file system
│   └── FATfs/
│       ├── FATLib/              Shared FAT core
│       └── FAT12/ FAT16/ FAT32/ FAT variants
├── VFS/                     Upper layer that selects a single active file system
├── KernelAPI/               API exposed to derived systems and static library
│   ├── OpenKernelUniversalAPI/  Always-accessible wrappers
│   ├── nonuniversal_api_defs.*  Subsystem-specific wrappers
│   ├── OpenKernelEnvironment/   Types and syscall declarations
│   ├── Information/             API version information
│   └── Makefile                 libopenkernel_api.a target
├── docs/                    English (docs/en) and Turkish (docs/tr) documentation
├── Makefile                 Build rules
├── link.ld                  Linker script
├── install_pkg_for_*.sh/.ps1  Platform installation scripts
├── notes.txt                Starter notes for developers
└── version.txt              Version number
```

### Responsibilities of the layers

| Area | Responsibility | Main entry points |
|---|---|---|
| `Kernel/Components/InterruptServices/` | Sets up the GDT and IDT, remaps the PIC, handles CPU exceptions and IRQs, and dispatches to registered handlers. | `interrupt_init()`, `interrupt_register_handler()`, `interrupt_dispatch()`, `gdt_init()`, `pic_init()` |
| `Kernel/ErrorHandler/` | On a fatal error, disables interrupts, displays an error message via VGA, and halts the system. | `kernel_panic()` |
| `Kernel/KernelServices/LogService/` | Produces formatted log output by level via VGA. | `log_message()` |
| `Kernel/KernelServices/SecurityChecker/` | Checks tasks, stack overflow, heap integrity, syscall boundaries, memory safety, driver status, and kernel structures. | `securchk_init()`, `securchk_run()` |
| `Kernel/KernelServices/SystemManagement/` | Carries out shutdown and restart requests via port I/O; manages program exit. | `sys_next_status()`, `exit_program()` |
| `Kernel/KernelServices/VirtualMem/` | Provides a 32-bit virtual address space, demand paging, a frame allocator, swap, and MMIO mapping. | `vmem_init()`, `vmem_alloc()`, `vmem_free()`, `vmem_map_mmio()`; legacy interface `paging_init()` |
| `SystemLib/Memory/` | Provides memory copy/compare functions and manages a first-fit allocator on the linker-allocated heap. | `heap_init()`, `kmalloc()`, `kfree()` |
| `SystemLib/Std/` | Provides basic types such as `uint*_t`, macros, and string functions. | `types.h`, `std.h` |
| `SystemLib/SystemIO/` | Provides x86 port I/O and flag helpers as inline functions. | `inb/outb/...` in `io.h` |
| `SystemLib/TimeMng/` | Reads the time from the RTC; provides millisecond-based sleep via PIT. | `get_time()`, `sleep()`, `uptime()` |
| `SystemLib/TaskMng/` | Performs priority round-robin task scheduling and context switching via IRQ0. | `taskmng_init()`, `task_create()`, `task_start()`, `schedule()`, `yield()` |
| `SystemLib/KernelFunc/` | Maintains a fixed-size registry for functions callable by name. | `kernel_func_init()`, `register_func()`, `exec_func()` |
| `SystemLib/SysCalls/` | Routes numeric syscall IDs to subsystem functions; defines argument structures. | `syscall()`, `syscall_handler()`, `Structs/structs.h` |
| `Drivers/` | Performs hardware-specific initialization, interrupt handler registration, and I/O operations. | Each driver's `*_init()` function |
| `FS/` | Implements file system-specific disk or memory structures and file operations. | `ofs_*`, `tfs_*`, `fat12_*`, `fat16_*`, `fat32_*` |
| `VFS/` | Initializes the selected file system and routes file operations to the active file system through a single generic interface. | `vfs_init()`, `vfs_read_file()`, `vfs_write_file()`, `vfs_delete_file()` |
| `KernelAPI/` | Provides the `openkernel_*` wrappers for derived systems to use; all calls go through `syscall()`. | `universal_api_defs.h`, `nonuniversal_api_defs.h` |

### Dependency direction

The logical flow is as follows:

```
Derived system / application code
        │
        ▼
KernelAPI/ (openkernel_* wrappers)
        │  syscall(id, arg)
        ▼
SystemLib/SysCalls/ (syscall_handler dispatcher)
        │
        ├── Drivers/                 (VGA, PIT, keyboard, mouse, ATA, PCI, network ...)
        ├── FS/ + VFS/               (OFS, tFS, FAT12/16/32)
        ├── Kernel/                  (interrupt services, log, security, power, virtual memory)
        └── SystemLib/               (memory, strings, time, tasks, conversion, port I/O)
```

This diagram shows the logical direction; the layers are not isolated from each other by separate build targets or mandatory interfaces. For example, `Kernel/KernelServices/LogService` and `SecurityChecker` depend directly on the `Drivers/Vga/` driver, `SystemLib/Memory` directly on `Drivers/Cpu` and `SystemLib/SystemIO`, and `SystemLib/SysCalls` on almost all subsystems. When adding new code, avoid creating circular dependencies and keep dependencies as low-level as possible.

`VFS/` is not a fully layered virtual file system: it holds the selected file system in a single global variable named `current_fs` and forwards operations to the relevant backend with a `switch`. It does not support mounting multiple file systems simultaneously, paths, or file descriptors. Disk-based OFS and FAT drivers depend on the ATA driver.

### Differences between file systems

- **OFS:** Uses a flat file table and data area on disk; there is no directory hierarchy.
- **tFS:** Lives in a fixed memory pool, does not write to disk, and loses its data on restart.
- **FAT12/16/32:** Uses the shared core under `FATLib/`; each variant only creates its own boot sector/geometry context. Sector I/O is performed through the ATA driver; 8.3 file names are supported.

## 3. Workflows

### 3.1 Initialization and integration

A system using OpenKernel must provide its own boot code and an entry function such as `kernel_main`. `link.ld` requires `_start` as the entry symbol; the boot code must define this symbol and be added to the `ASM_SRC` list in the `Makefile`. The derived system's C files are also added to the `C_SRC` list.

Because of the mandatory dependencies between subsystems, the recommended initialization order is:

```
_start (your boot code)
  └─ kernel_main (your code)
       ├─ vga_init()                         screen output; required for log and panic
       ├─ heap_init(_heap_start,             for kmalloc/kfree and task stacks
       │            _heap_end - _heap_start)
       ├─ interrupt_init()                   GDT + IDT + PIC remapping; IRQs masked
       ├─ pit_init(1000)                     IRQ0 registration; interrupts still disabled
       ├─ hardware init calls                e.g. kbd_init(), pci_init(), ata_sys_disk_init()
       ├─ vmem_init(&cfg)                    installs the page fault handler if IDT is ready
       ├─ vfs_init(FS)                       initializes the selected file system
       ├─ taskmng_init() + task_create(...)  requires heap and PIT
       └─ task_start()                       adds the idle task, executes sti(), and does not return
```

This order is a guideline; the `*_init()` function of every module used must be called. In particular:

- Without calling `heap_init()`, `kmalloc()` cannot return usable memory. The `.heap` section allocated by the linker is not enabled automatically.
- `interrupt_init()` calls `gdt_init()` internally and masks all IRQ lines through the PIC. A driver must unmask its own IRQ line with `pic_clear_mask()`.
- The interrupt infrastructure must be ready before `pit_init()` and `task_start()`. `task_start()` does not return after it is called; application tasks must be created before that.
- ATA access must be available for the disk-based `OFS` and `FAT` file systems.

### 3.2 Interrupt path

`isr.asm` generates entry stubs for CPU exceptions (vectors 0-31) and PIC IRQs (vectors 32-47). The stubs call the common `interrupt_dispatch()` function. This function runs the handlers registered for the relevant vector in registration order and sends EOI at the end of the IRQ.

Drivers register interrupt handlers with `interrupt_register_handler(vector, function)`. Multiple handlers can be registered for the same vector; the handler pool is fixed-size and no memory allocation is performed in interrupt context. The page fault handler is also registered for vector 14 by `VirtualMem`.

### 3.3 Syscall and KernelAPI boundary

The `openkernel_*` functions under `KernelAPI/` do not call subsystems directly; they call `syscall(id, arg)`. `syscall()` is currently an ordinary C function call; there is no `int 0x80` gate switching to ring 3 or a user-space syscall interface. `syscall_handler()` resolves the numeric ID with a `switch` and routes it to the relevant driver, file system, or kernel service.

Argument rule:

- Scalar argument: a pointer to the value itself (`&deger`).
- Pointer argument: a pointer to the pointer itself (`&ptr`).
- Multi-field call: a pointer to the argument structure in `SystemLib/SysCalls/Structs/structs.h`.
- Call without arguments: `NULL`.

Invalid or unrecognized syscall IDs return `-1`. Syscall IDs are defined in `SystemLib/SysCalls/syscall.h`; when adding a new syscall, `syscall.c`, `Structs/structs.h` if needed, the `SecurityChecker` boundary constants, and the relevant `KernelAPI` wrapper must be updated together.

`KernelAPI` is divided into two groups: core functions in `OpenKernelUniversalAPI/` and more subsystem-specific functions in `nonuniversal_api_defs.*`. The API is not fully stable at this stage and is not built by the root `Makefile`; it is produced as a separate static library (`libopenkernel_api.a`) via `KernelAPI/Makefile`.

## 4. Memory Layout and Linking

`link.ld` links the kernel starting at the physical **1 MiB** (`0x100000`) address and expects the `_start` symbol as the entry point. Sections are aligned to 4 KiB:

| Section | Content |
|---|---|
| `.multiboot` | Multiboot header (preserved with `KEEP`) |
| `.text` | Machine code |
| `.rodata` | Read-only data (`__ro_start` - `__ro_end`) |
| `.data` | Initialized data |
| `.bss` | Zero-initialized data (`_bss_start` - `_bss_end`) |
| `.stack` | 16 KiB stack (`_stack_start` - `_stack_end`), `NOLOAD` |
| `.heap` | 1 MiB heap (`_heap_start` - `_heap_end`), `NOLOAD` |

The heap area is allocated by the linker but is not automatically made available; the startup code must call `heap_init((uint32_t)_heap_start, _heap_end - _heap_start)`. `kmalloc()`/`kfree()` operate on this area. `VirtualMem`, on the other hand, is a separate memory management layer: `vmem_init()` sets up the physical frame allocator and the virtual address space, manages page tables, and provides demand paging and swap. The existing `paging_init()` interface is the legacy path that directly maps the first 4 MiB.

## 5. Build and Package Structure

The root `Makefile` uses the following tools:

```make
AS = nasm
CC = i686-elf-gcc
LD = i686-elf-ld
```

The `CFLAGS` variable is `-m32 -ffreestanding -O2 -Wall -Wextra -I .` and must not be changed, as required by `PRINCIPLES.md`. Source files are listed explicitly in the `ASM_SRC` and `C_SRC` lists; when a new file is added, it must also be added to the relevant list.

Object files mirror the source tree under `build/`. Output extensions differ by directory, but at the linking stage they are all ordinary object files:

| Source directory | Object extension |
|---|---|
| `SystemLib/` | `.lib` |
| `Drivers/` | `.driver` |
| `FS/`, `VFS/` | `.fs` |
| `Kernel/Components/` | `.components` |
| `Kernel/KernelServices/` | `.service` |
| Others | `.o` |

The `make` or `make all` target links all objects and produces `build/os.bin`. `make kernel_api` separately runs `KernelAPI/Makefile`. The `make iso` and `make run` targets require the `Boot/grub/grub.cfg` file; because this file is not present in the repository, they do not work as-is. `.github/workflows/release.yml` only produces the release package and does not build; the CodeQL workflow also uses build-less analysis.

### Include convention

Most source files include headers in the following form:

```c
#include <OpenKernel/SystemLib/Std/types.h>
```

This path assumes the compiler is invoked from a parent directory containing the `OpenKernel/` folder. A few files (`vga.c`, `ata.c`, `pci.c`, etc.) also use the relative `../../SystemLib/...` form; both conventions coexist. In new files, prefer the existing dominant convention, i.e., the `<OpenKernel/...>` form; when moving files, check both forms.

## 6. Coding and Extension Rules

- **No standard C library.** Do not use host headers such as `stdlib.h` or `string.h`; use `SystemLib/Std/types.h` for basic types, and `SystemLib/Std/std.h` and `SystemLib/Memory/mem.h` for string and memory functions.
- **Naming:** Functions and variables use `lower_snake_case`, type names `*_t`, and constants `UPPER_SNAKE_CASE`. File and directory names should be short and descriptive of what they do.
- **Header files:** Source/header pairs are kept in the same folder, header guard macros are derived from the file name, and public declarations live in the header.
- **Initialization contract:** Subsystems are explicitly initialized with `*_init()` functions. Keep in mind that functions called without their dependencies satisfied may have no effect or may behave incorrectly.
- **Global state:** Most subsystems keep file-scope static global state (`current_fs`, the heap free list, the task list, PIT counters). The design is not object-based; when adding new state, take this pattern and interrupt-safety rules into account.
- **Module metadata:** Macros such as `*_MODULE_NAME`, `*_DRIVER_NAME`, and similar are for informational purposes; they are not used by runtime logic.
- **Mode strings:** Some APIs take `const char* mode` and branch on the first character (e.g. `vga_clear_screen("F")`, `sys_next_status("shutdown", ...)`). For new calls, follow the accepted values in the header comments.
- **Comments:** Source code comments must be written in English. When adding a function, put a short description at its header and preserve the style of neighboring code.
- **Interrupt context:** Dynamic memory allocation and blocking sleep calls must not be made inside interrupt handlers; handlers must use fixed memory.

### When adding a new component

1. Add the component to the relevant folder as `*.c`/`*.h`.
2. Add the source to the `C_SRC` list (or `ASM_SRC` if it is an assembly file) in the root `Makefile`.
3. If needed, document its `*_init()` function and dependencies; if it uses an IRQ, register with `interrupt_register_handler()` and unmask the line with `pic_clear_mask()`.
4. If exposing functionality externally: add an ID to `syscall.h`, implement it in `syscall_handler()`, add a structure to `Structs/structs.h` for multi-field arguments, update the `SecurityChecker` boundary, and write the appropriate wrapper under `KernelAPI/`.
5. Add new file systems to the `fs_t` list in `VFS/vfs.h` and to all `switch` branches in `VFS/vfs.c`.

## 7. Related Documents

- [Documentation index (Turkish)](docs/tr/README.md) / [Documentation index (English)](docs/en/README.md)
- [03 - Architecture](docs/tr/03-architecture.md): build pipeline, linker, and release packaging details
- [04 - Kernel Services](docs/tr/04-kernel-services.md)
- [05 - System Library](docs/tr/05-system-library.md)
- [06 - Drivers](docs/tr/06-drivers.md)
- [07 - File Systems](docs/tr/07-file-systems.md)
- [08 - Kernel API](docs/tr/08-kernel-api.md)
- [09 - Project Status](docs/tr/09-project-status.md): current report of working, partial, and missing features
- [PRINCIPLES.md](PRINCIPLES.md): fundamental principles to follow when contributing to the project
