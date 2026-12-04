# 05 - System Library

[← Kernel Services](04-kernel-services.md) | [Documentation Index](README.md) | [Next: Drivers →](06-drivers.md)

---

`SystemLib/` contains the routines every part of the kernel depends on: memory, strings, port I/O, time, tasks, conversion, and the internal function and syscall registries.

## 1. Memory - `SystemLib/Memory/mem.c`

### Functions

```c
void* memset(void* dst, uint8_t val, uint32_t size);
void* memcpy(void* dst, const void* src, uint32_t size);
int   memcmp(const void* a, const void* b, uint32_t size);

void  heap_init(uint32_t start, uint32_t size);
void* kmalloc(uint32_t size);
void  kfree(void* ptr);
```

`memset`, `memcpy`, and `memcmp` behave like their standard C counterparts and are used throughout the tree.

### Heap allocation

`heap_init()` arms the caller-supplied region as one large free block. Every block, allocated or free, carries an 8-byte header (`size` plus either a magic value or the free-list link). `kmalloc()` is a **first-fit allocator over an address-ordered free list**:

1. Rejects sizes above `0xFFFFFFFC`, which would overflow the 4-byte alignment rounding and wrap to a small value that passes the bound check.
2. Rounds the requested size up to a multiple of 4 (minimum payload 4 bytes).
3. Walks the free list with interrupts disabled and takes the first block large enough.
4. Splits the block when the remainder can still hold a header plus a minimum payload; otherwise it hands out the whole block.
5. Marks the block with the `"HEAP"` magic and returns a pointer past the header.

`kfree()` is real: it validates the pointer and magic, inserts the block back in address order, and merges it with the free block above and below. `NULL`, out-of-range and already-free pointers are ignored instead of corrupting the list.

```c
heap_init(0x100000, 1024 * 1024);   /* 1 MiB heap */

int* a = (int*)kmalloc(4);
int* b = (int*)kmalloc(16);
kfree(a);                           /* returned to the free list */
```

### Critical limitations

- **`heap_init()` is never called anywhere in the repository.** Before it runs, `free_list` is `NULL`, so every `kmalloc()` returns `NULL`. That is the safe outcome, but it means no dynamic allocation works today: `e1000_init()` in particular bails out on its first allocation.
- The heap never grows. It is limited to the region you pass to `heap_init()`; the linker script's 1 MiB `.heap` section is not connected automatically.
- Payloads are 4-byte aligned and the 8-byte header sits directly before each payload. DMA-capable buffers (for example those the AHCI driver requests through its own alignment helper) need stronger alignment checks.
- The allocator is single-CPU and protects its state only by disabling interrupts. There is no SMP lock.

## 2. String functions - `SystemLib/Std/std.c`

```c
int  strcmp(const char *s1, const char *s2);
int  strncmp(const char *s1, const char *s2, unsigned int n);
int  strlen(const char *str);
void strcpy(char *dst, const char *src);
void strncpy(char *dst, const char *src, unsigned int n);
```

Standard semantics: `strcmp`/`strncmp` return negative, zero, or positive; `strlen` returns the length excluding the terminator.

**There is no `printf`, `sprintf`, or `snprintf` anywhere in this project.** There is no varargs support at all. To print formatted output you must format into a buffer yourself and then call the VGA functions.

Formatting helpers exist in the VGA driver instead:

```c
vga_print_hex(0xB8000);   /* prints hex */
vga_print_dec(-42);       /* prints decimal */
vga_print_bin(0x0F);      /* prints binary */
```

The subsystems that need arbitrary formatting (`security.c`, `ahci.c`, `time.c`) each carry their own local `itoa`-style helper, which is duplicated code you may want to consolidate.

## 3. Port I/O - `SystemLib/SystemIO/io.h`

Header-only, all `static inline`, so including it costs nothing extra.

```c
void outb(uint16_t port, uint8_t val);   uint8_t inb(uint16_t port);
void outw(uint16_t port, uint16_t val);  uint16_t inw(uint16_t port);
void outl(uint16_t port, uint32_t val);  uint32_t inl(uint16_t port);

void insb(uint16_t port, void *addr, uint32_t count);
void outsb(uint16_t port, void *addr, uint32_t count);
void insw(uint16_t port, void *addr, uint32_t count);
void outsw(uint16_t port, void *addr, uint32_t count);

void sys_wait(void);      /* writes to port 0x80, a short ISA delay */
void sys_barrier(void);
void mem_fence(void);     /* mfence */
uint32_t eflags_r(void);  /* pushf / pop, reads RFLAGS */
```

This is the lowest-level interface in the project. Drivers build on it.

### `SystemIO/qemu_io.h`

Provides `qemu_print_dbg(char)`, `qemu_str_print_dbg(const char*)`, and `qemu_log_message(...)` using the QEMU debug console at port `0xE9`. Nothing in the repository includes it. It now resolves `klog_level_t` correctly because it includes `log.h`, which owns the typedef.

## 4. Time - `SystemLib/TimeMng/time.c`

```c
systime get_time(void);
void    uptime(void);
void    print_time(void);
void    sleep(uint32_t seconds);
```

### Reading the clock

`get_time()` reads the RTC through CMOS ports `0x70` and `0x71`:

| Register | Field |
|---|---|
| `0x00` | seconds |
| `0x02` | minutes |
| `0x04` | hours |
| `0x07` | day |
| `0x08` | month |
| `0x09` | year |

Values arrive in BCD and are converted with `bcd_to_bin()`. The result is stored in the global `sys_time` and the year is interpreted as a two-digit year plus 2000, so dates are only correct for years 2000-2099.

`print_time()` formats `DD/MM/YYYY HH:MM:SS` into a 20-byte buffer and prints it.

### Sleeping

`sleep(seconds)` hands the wait to the PIT driver:

```c
pit_sleep_ms(seconds * 1000);   /* seconds is clamped so the multiply cannot wrap */
```

Consequences you must know:

- It only waits if `pit_init()` has run **and** the interrupt flag is set. `pit_sleep_ms()` returns immediately otherwise, so an uninitialised system gets a no-op delay rather than a hang.
- The wait is driven by the IRQ0 millisecond counter, so it is accurate to one tick (1 ms at the default 1 kHz) and does not depend on CPU speed or host load. It still burns CPU - it is a busy-wait with `hlt` between ticks, not a suspended task.
- It cannot be called from inside an IRQ handler: the ticks it waits for could not be delivered while that handler runs.
- It used to be a `nop()` loop of `seconds * 50000000ULL` iterations, which was an estimate tied to one CPU speed.
- `uptime()` still reads the RTC through CMOS, not the PIT, so it is a wall-clock reading rather than an uptime counter.

## 5. Task management - `SystemLib/TaskMng/task.c`

```c
typedef struct task {
    uint32_t id, esp, ebp, eip;
    void (*entry)(void);
    void *stack;
    uint32_t stack_size;
    task_state_t state;     /* TASK_READY, TASK_RUNNING, TASK_BLOCKED, TASK_TERMINATED */
    struct task *next;
    uint32_t wake_ms;       /* deadline used by task_sleep(), 0 = none */
} task_t;

void    taskmng_init(void);
task_t* task_create(void (*entry)(void), uint32_t stack_size);
void    task_destroy(task_t *task);
void    task_add(task_t *task);
void    task_remove(task_t *task);
task_t* task_list_head(void);
void    schedule(void);
void    yield(void);
task_t* task_current(void);
void    task_sleep(uint32_t ms);
void    task_block(void);
void    task_unblock(task_t *task);
void    task_start(void);
void    task_exit(void);
```

### What is implemented

This is a real round-robin task scheduler, although the repository never starts it:

- A `context_switch()` function written as inline assembly inside `task.c` (not in `isr.asm`) saves the outgoing stack pointer and resumes the incoming one. `task_create()` builds the initial register frame on the new task's stack, so the first switch enters a small trampoline that calls `entry()` and then `task_exit()`.
- `task_start()` turns the current boot context into the idle task, registers a `scheduler_tick` handler on IRQ0 after `pit_init()`'s own handler, enables interrupts and drops into the idle loop. From then on the PIT can preempt the running task.
- `schedule()` and `yield()` are both the cooperative path: they pick the next `TASK_READY` task and switch to it. `task_block()` marks the current task blocked; `task_sleep(ms)` sets a deadline and blocks until the IRQ0 handler wakes it; `task_exit()` marks it terminated and reschedules.
- List walks are bounded by `TASK_WALK_LIMIT`, so a corrupted or non-circular link cannot spin forever. `task_remove()` handles removing the head of the circular list correctly, and refuses to remove the running task or the idle task.
- `task_create()` rejects a `NULL` entry or a stack smaller than `TASK_MIN_STACK_SIZE` (1024 bytes) and frees the task if the stack allocation fails.
- `task_destroy()` frees the stack and the task through `kfree()`, which now actually returns memory to the heap.

### Limitations

- **Nothing in the repository calls `taskmng_init()`, `task_start()`, `task_create()`, `yield()` or `schedule()`.** Without `task_start()` there is no current task, so `task_sleep()` falls back to `pit_sleep_ms()` and the scheduler stays dormant.
- Preemption starts only after `task_start()`, and it depends on IRQ0 being enabled and not masked. During `cli` sections and before `pit_init()` the scheduler does not run.
- The `eip` field is informational: the actual resume address lives on the saved stack. It is not used by `context_switch()`.
- Single CPU only. There is no SMP affinity or per-CPU run queue, and the scheduler state is protected by disabling interrupts.
- A blocked task with no event to wake it (other than `task_sleep`'s timer) stays blocked forever. There is no priority, no time slice accounting and no idle-task creation beyond the boot context.

Treat `task_start()` as the boundary: before it the module is a set of data structures; after it, preemptive round-robin scheduling is active.

## 6. Type conversion - `SystemLib/TypeConversion/type_conv.c`

```c
char*    itoa(int val, char* str);                 /* decimal */
char*    htoa(uint32_t val, char* str);            /* hexadecimal */
char*    htoan(uint32_t val, char* str, int width);/* hexadecimal, zero padded to width */
int      atoi(const char* str);                    /* decimal */
uint8_t  bcd_to_bin(uint8_t val);                  /* RTC BCD decoding */
```

`htoan()` is useful for fixed-width register dumps:

```c
char buf[9];
htoan(0x000A8000, buf, 8);   /* "000a8000" */
```

`bcd_to_bin()` computes `((v / 16) * 10) + (v & 0x0F)` and is correct; `time.c` depends on it.

**Compiles clean.** Two syntax errors that older revisions of this document reported (a stray `str1[1] = '\0';` in `itoa()` and a missing semicolon in `htoan()`) are no longer present in the source.

## 7. Kernel function registry - `SystemLib/KernelFunc/kernel_func.c`

A named function table, similar in spirit to a shell command registry.

```c
typedef void (*kfunc_t)(void);

void register_func(const char *name, kfunc_t func);
void exec_func(const char *func_name);
void exec_command(const char *command_name);   /* alias for exec_func */
```

The table holds up to 256 entries (`MAX_FUNC 256`), looked up linearly with `strcmp`.

### Lockdown by default

A global flag `kernel_func_enabled` starts as `false`. Both `register_func()` and `exec_func()` return immediately unless it has been set:

```c
KernelFunc_O();                       /* enable the registry */
register_func("clear", vga_clear_screen_wrapper);
exec_command("clear");               /* runs it */

KernelFunc_C();                       /* disable again */
```

`KernelFunc_O()` opens the registry, `KernelFunc_C()` closes it, and `kernel_func_init()` clears the table.

Caveats:

- `kernel_func_init()` does **not** reset `kernel_func_enabled`, so the open/closed state survives a re-init.
- The registered functions take `void`. There is no way to pass arguments, and no way to get a return value back.
- Nothing in the repository registers or executes any function, so the registry is unused by default.

## 8. Internal syscall dispatcher - `SystemLib/SysCalls/`

```c
int syscall(int id, void* arg);
int syscall_handler(int id, void* arg);
```

### What it actually is

A `switch` statement over 44 syscall numbers (0 to 43), mapping each number to a direct C function call. It is **an internal dispatch table, not a real syscall mechanism**:

- No `int 0x80` gate and no `sysenter` - the IDT itself exists now (`InterruptServices`), but no syscall vector is installed in it.
- No privilege level transition; everything runs in kernel mode.
- `syscall()` is a plain function call to `syscall_handler()`.

It still has value: it gives `KernelAPI/` a single indirection point, so syscall numbers can be renumbered without changing the public API.

### Argument passing

One convention is used throughout:

1. **Scalar argument** - `arg` points to the value, for example `syscall(SYSCALL_SET_BG_COLOR, &color)`; the handler dereferences it with `*(uint8_t*)arg`.
2. **Pointer argument** - `arg` points to the pointer, for example `syscall(SYSCALL_PRINT, &string)`; the handler reads `*(const char**)arg`.
3. **Multi-field call** - `arg` points to a wrapper struct from `SystemLib/SysCalls/Structs/structs.h`, for example `vga_set_cursor_t`, `fat16_read_file_t`, `ofs_read_file_t`, `memset_t`, `strcmp_t`.
4. **No argument** - `arg` is `NULL`; calls that require an argument return `-1` when it is missing.

### Return values

Value-returning calls now propagate the underlying result instead of discarding it:

- `SYSCALL_KMALLOC` returns the `kmalloc()` pointer as an `int` (valid because this is a 32-bit target).
- `SYSCALL_STRLEN`, `SYSCALL_STRCMP`, `SYSCALL_STRNCMP`, `SYSCALL_MEMCMP` and `SYSCALL_GET_CHR` return the real answer.
- The FAT12/16/32 read cases return the backend result.
- Calls with no meaningful result return `0`; an unknown id or a missing required argument returns `-1`.

### Compile status

`syscall.c` compiles cleanly. It previously failed because `syscall_extern.h` used `klog_level_t` without including the header that typedefs it; `syscall_extern.h` now includes `log.h`, which owns the typedef.

## 9. Module metadata pattern

Most headers end with a block like this:

```c
#define MEM_MODULE_NAME     "Memory Library"
#define MEM_MODULE_DESC     "Memory Library for OpenKernel"
#define MEM_MODULE_VER      "1.0"
#define MEM_MODULE_AUTHOR   "OpenSoftware-World"
#define MEM_MODULE_FILE_NAME "mem.lib"
#define MEM_MODULE_KRNL_VER "2.0"
```

These macros are documentation embedded in code. No logic reads them. Note that some report a kernel version older than the current 5.0, which is informational drift rather than a functional problem.

---

[← Kernel Services](04-kernel-services.md) | [Documentation Index](README.md) | [Next: Drivers →](06-drivers.md)
