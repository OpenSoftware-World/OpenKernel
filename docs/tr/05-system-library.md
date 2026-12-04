# 05 - Sistem Kütüphanesi

[← Çekirdek Hizmetleri](04-kernel-services.md) | [Belge Dizini](README.md) | [Sonraki: Sürücüler →](06-drivers.md)

---

`SystemLib/`, çekirdeğin her parçasının bağımlı olduğu rutinleri içerir: bellek, dizgeler, port giriş/çıkışı, zaman, görevler, dönüştürme ve dahili işlev ile syscall kayıt tabloları.

## 1. Bellek - `SystemLib/Memory/mem.c`

### İşlevler

```c
void* memset(void* dst, uint8_t val, uint32_t size);
void* memcpy(void* dst, const void* src, uint32_t size);
int   memcmp(const void* a, const void* b, uint32_t size);

void  heap_init(uint32_t start, uint32_t size);
void* kmalloc(uint32_t size);
void  kfree(void* ptr);
```

`memset`, `memcpy` ve `memcmp`, standart C karşılıkları gibi davranır ve ağaç boyunca kullanılır.

### Heap tahsisi

`heap_init()`, çağıranın verdiği bölgeyi tek bir büyük serbest blok olarak hazırlar. Tahsis edilmiş ya da serbest olsun her blok, 8 baytlık bir başlık taşır (`size` ile birlikte ya sihirli bir değer ya da serbest liste bağlantısı). `kmalloc()` **adres sıralı serbest liste üzerinde first-fit (ilk uyan) bir ayırıcıdır**:

1. `0xFFFFFFFC` üzeri boyutları reddeder; bu boyutlar 4 baytlık hizalama yuvarlamasında taşarak sınır kontrolünden geçen küçük bir değere sarılır (wrap).
2. İstenen boyutu yukarı yuvarlayarak 4'ün katına çevirir (en az 4 bayt gövde).
3. Kesmeler kapalıyken serbest listeyi dolaşıp yeterince büyük ilk bloğu alır.
4. Kalan kısım bir başlık ve en az gövde boyutunu tutabiliyorsa bloğu böler; aksi halde bloğun tamamını verir.
5. Bloğu `"HEAP"` sihirli değeriyle işaretler ve başlığın hemen sonrasındaki işaretçiyi döndürür.

`kfree()` gerçektir: işaretçiyi ve sihirli değeri doğrular, bloğu adres sırasına göre yeniden yerleştirir ve üstündeki ve altındaki serbest bloklarla birleştirir. `NULL`, aralık dışı ve zaten serbest olan işaretçiler liste bozulmak yerine yok sayılır.

```c
heap_init(0x100000, 1024 * 1024);   /* 1 MiB heap */

int* a = (int*)kmalloc(4);
int* b = (int*)kmalloc(16);
kfree(a);                           /* serbest listeye geri döner */
```

### Kritik sınırlamalar

- **`heap_init()` depoda hiçbir yerde çağrılmaz.** Çalışmadan önce `free_list` `NULL`'dır; bu yüzden her `kmalloc()` `NULL` döndürür. Bu güvenli bir sonuçtur, ancak bugün hiçbir dinamik tahsisin çalışmaması anlamına gelir: özellikle `e1000_init()` ilk tahsisinde vazgeçer.
- Heap hiç büyümez. `heap_init()`'e verdiğiniz bölgeyle sınırlıdır; bağlama betiğinin 1 MiB'lik `.heap` bölümü otomatik olarak bağlanmaz.
- Gövdeler 4 bayt hizalıdır ve 8 baytlık başlık her gövdenin hemen önünde durur. DMA yetenekli tamponlar (örneğin AHCI sürücüsünün kendi hizalama yardımcısıyla istediği tamponlar) daha güçlü hizalama denetimi gerektirir.
- Ayırıcı tek CPU içindir ve durumunu yalnızca kesmeleri kapatarak korur. SMP kilidi yoktur.

## 2. Dizge işlevleri - `SystemLib/Std/std.c`

```c
int  strcmp(const char *s1, const char *s2);
int  strncmp(const char *s1, const char *s2, unsigned int n);
int  strlen(const char *str);
void strcpy(char *dst, const char *src);
void strncpy(char *dst, const char *src, unsigned int n);
```

Standart anlamlar: `strcmp`/`strncmp` negatif, sıfır veya pozitif döndürür; `strlen` sonlandırıcıyı hariç tutarak uzunluğu döndürür.

**Bu projede hiçbir yerde `printf`, `sprintf` veya `snprintf` yoktur.** Hiçbir varargs desteği yoktur. Biçimli çıktı yazdırmak için çıktıyı kendiniz bir tampona biçimlendirmeli ve ardından VGA işlevlerini çağırmalısınız.

Bunun yerine biçimlendirme yardımcı işlevleri VGA sürücüsünde bulunur:

```c
vga_print_hex(0xB8000);   /* prints hex */
vga_print_dec(-42);       /* prints decimal */
vga_print_bin(0x0F);      /* prints binary */
```

Keyfi biçimlendirmeye ihtiyaç duyan alt sistemler (`security.c`, `ahci.c`, `time.c`) her biri kendi yerel `itoa` tarzı yardımcı işlevini taşır; bu, birleştirmek isteyebileceğiniz yinelenen koddur.

## 3. Port giriş/çıkışı - `SystemLib/SystemIO/io.h`

Yalnızca başlıktır, tamamı `static inline` olduğundan dahil etmek ek bir maliyet getirmez.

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

Bu, projedeki en düşük seviyeli arayüzdür. Sürücüler bunun üzerine inşa edilir.

### `SystemIO/qemu_io.h`

Port `0xE9` üzerindeki QEMU hata ayıklama konsolunu kullanarak `qemu_print_dbg(char)`, `qemu_str_print_dbg(const char*)` ve `qemu_log_message(...)` işlevlerini sağlar. Depoda bunu hiçbir şey dahil etmez. Artık `klog_level_t`'yi doğru çözümler; çünkü typedef'e sahip olan `log.h` dosyasını dahil eder.

## 4. Zaman - `SystemLib/TimeMng/time.c`

```c
systime get_time(void);
void    uptime(void);
void    print_time(void);
void    sleep(uint32_t seconds);
```

### Saati okuma

`get_time()`, CMOS portları `0x70` ve `0x71` üzerinden RTC'yi okur:

| Kayıt | Alan |
|---|---|
| `0x00` | saniye |
| `0x02` | dakika |
| `0x04` | saat |
| `0x07` | gün |
| `0x08` | ay |
| `0x09` | yıl |

Değerler BCD olarak gelir ve `bcd_to_bin()` ile dönüştürülür. Sonuç genel `sys_time` değişkeninde saklanır ve yıl iki haneli bir yıl artı 2000 olarak yorumlanır; bu nedenle tarihler yalnızca 2000-2099 yılları için doğrudur.

`print_time()`, `DD/MM/YYYY HH:MM:SS` biçimini 20 baytlık bir tampona biçimlendirir ve yazdırır.

### Bekleme

`sleep(seconds)` beklemeyi PIT sürücüsüne devreder:

```c
pit_sleep_ms(seconds * 1000);   /* seconds is clamped so the multiply cannot wrap */
```

Bilmeniz gereken sonuçlar:

- Yalnızca `pit_init()` çalışmış **ve** kesme bayrağı ayarlıysa bekler. Aksi halde `pit_sleep_ms()` hemen döner; bu yüzden başlatılmamış bir sistem askıda kalma yerine işlevsiz (no-op) bir gecikme alır.
- Bekleme IRQ0 milisaniye sayıcısı tarafından sürülür; bu nedenle bir tik hassasiyetindedir (varsayılan 1 kHz'de 1 ms) ve CPU hızına veya ana makine yüküne bağlı değildir. Yine de CPU yakar - tikler arasında `hlt` olan bir busy-wait'tir, askıya alınmış bir görev değildir.
- Bir IRQ işleyicisinin içinden çağrılamaz: beklediği tikler, o işleyici çalışırken teslim edilemez.
- Daha önce `seconds * 50000000ULL` yinelemeli bir `nop()` döngüsüydü; bu, tek bir CPU hızına bağlı bir tahmindi.
- `uptime()` yine de PIT yerine CMOS üzerinden RTC'yi okur; bu yüzden bir çalışma süresi sayacı değil, duvar saati okumasıdır.

## 5. Görev yönetimi - `SystemLib/TaskMng/task.c`

```c
typedef struct task {
    uint32_t id, esp, ebp, eip;
    void (*entry)(void);
    void *stack;
    uint32_t stack_size;
    task_state_t state;     /* TASK_READY, TASK_RUNNING, TASK_BLOCKED, TASK_TERMINATED */
    struct task *next;
    uint32_t wake_ms;       /* task_sleep() tarafından kullanılan son tarih, 0 = yok */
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

### Neyin uygulandığı

Bu gerçek bir round-robin görev zamanlayıcısıdır, ancak depo onu hiç başlatmaz:

- `task.c` içinde (depodaki tek diğer assembly olan `isr.asm`'de değil) inline assembly ile yazılmış bir `context_switch()` işlevi, giden yığın işaretçisini kaydeder ve geleni sürdürür. `task_create()` yeni görevin yığını üzerinde başlangıç kayıt çerçevesini kurar; böylece ilk geçiş, `entry()`'yi çağırıp ardından `task_exit()`'e giren küçük bir trampoline'e girer.
- `task_start()`, geçerli önyükleme bağlamını idle görevine dönüştürür, `pit_init()`'in kendi işleyicisinden sonra IRQ0'a bir `scheduler_tick` işleyicisi kaydeder, kesmeleri etkinleştirir ve idle döngüsüne girer. Bundan sonra PIT çalışan görevi önceliklendirebilir (preempt).
- `schedule()` ve `yield()` işbirlikçi (cooperative) yoldur: bir sonraki `TASK_READY` görevi seçip ona geçer. `task_block()` geçerli görevi bloke olarak işaretler; `task_sleep(ms)` bir son tarih belirleyip IRQ0 işleyicisi onu uyandırana kadar bloke eder; `task_exit()` görevi sonlanmış olarak işaretleyip yeniden zamanlar.
- Liste yürüyüşleri `TASK_WALK_LIMIT` ile sınırlıdır; böylece bozuk ya da dairesel olmayan bir bağlantı sonsuza kadar dönemez. `task_remove()` dairesel listenin başını doğru şekilde kaldırır ve çalışan görevi veya idle görevini kaldırmayı reddeder.
- `task_create()`, `NULL` bir giriş noktasını veya `TASK_MIN_STACK_SIZE` (1024 bayt) altındaki bir yığını reddeder ve yığın tahsisi başarısız olduğunda görevi serbest bırakır.
- `task_destroy()`, yığını ve görevi artık belleği gerçekten heap'e geri veren `kfree()` üzerinden serbest bırakır.

### Sınırlamalar

- **Depoda `taskmng_init()`, `task_start()`, `task_create()`, `yield()` veya `schedule()`'ı çağıran hiçbir şey yoktur.** `task_start()` olmadan geçerli bir görev yoktur; bu yüzden `task_sleep()` `pit_sleep_ms()`'e geri döner ve zamanlayıcı uykuda kalır.
- Önceliklendirme yalnızca `task_start()` sonrasında başlar ve IRQ0'ın etkin ve maskelenmemiş olmasına bağlıdır. `cli` bölümlerinde ve `pit_init()` öncesinde zamanlayıcı çalışmaz.
- `eip` alanı bilgilendiricidir: gerçek devam adresi kaydedilmiş yığında bulunur. `context_switch()` tarafından kullanılmaz.
- Yalnızca tek CPU. SMP yakınlığı ya da CPU başına çalışma kuyruğu yoktur ve zamanlayıcı durumu kesmeler kapatılarak korunur.
- Uyandıracak bir olayı olmayan bloke bir görev (`task_sleep` zamanlayıcısı dışında) sonsuza kadar bloke kalır. Öncelik, zaman dilimi muhasebesi ve önyükleme bağlamı dışında idle görev oluşturma yoktur.

`task_start()`'i sınır olarak alın: ondan önce modül bir veri yapıları kümesidir; ondan sonra öncelikli round-robin zamanlama etkindir.

## 6. Tür dönüştürme - `SystemLib/TypeConversion/type_conv.c`

```c
char*    itoa(int val, char* str);                 /* decimal */
char*    htoa(uint32_t val, char* str);            /* hexadecimal */
char*    htoan(uint32_t val, char* str, int width);/* hexadecimal, zero padded to width */
int      atoi(const char* str);                    /* decimal */
uint8_t  bcd_to_bin(uint8_t val);                  /* RTC BCD decoding */
```

`htoan()`, sabit genişlikli kayıt dökümleri için kullanışlıdır:

```c
char buf[9];
htoan(0x000A8000, buf, 8);   /* "000a8000" */
```

`bcd_to_bin()`, `((v / 16) * 10) + (v & 0x0F)` hesaplar ve doğrudur; `time.c` buna bağımlıdır.

**Temiz derlenir.** Bu belgenin eski sürümlerinde bildirilen iki sözdizimi hatası (`itoa()` içinde başıboş bir `str1[1] = '\0';` ve `htoan()` içinde eksik bir noktalı virgül) artık kaynak kodda bulunmuyor.

## 7. Çekirdek işlev kayıt tablosu - `SystemLib/KernelFunc/kernel_func.c`

Bir kabuk komut kayıt tablosuna ruhu benzeyen, adlandırılmış bir işlev tablosu.

```c
typedef void (*kfunc_t)(void);

void register_func(const char *name, kfunc_t func);
void exec_func(const char *func_name);
void exec_command(const char *command_name);   /* alias for exec_func */
```

Tablo en fazla 256 kayıt (`MAX_FUNC 256`) tutar ve `strcmp` ile doğrusal olarak aranır.

### Varsayılan olarak kilitli

`kernel_func_enabled` adlı genel bayrak `false` olarak başlar. Ayarlanmadıkça hem `register_func()` hem `exec_func()` hemen döner:

```c
KernelFunc_O();                       /* enable the registry */
register_func("clear", vga_clear_screen_wrapper);
exec_command("clear");               /* runs it */

KernelFunc_C();                       /* disable again */
```

`KernelFunc_O()` kayıt tablosunu açar, `KernelFunc_C()` kapatır ve `kernel_func_init()` tabloyu temizler.

Dikkat edilecek noktalar:

- `kernel_func_init()`, `kernel_func_enabled` değerini **sıfırlamaz**; bu yüzden açık/kapalı durumu yeniden başlatmada hayatta kalır.
- Kayıtlı işlevler `void` alır. Argüman geçirmenin ve geri dönüş değeri almanın bir yolu yoktur.
- Depoda herhangi bir işlevi kaydeden veya çalıştıran hiçbir şey yoktur; bu yüzden kayıt tablosu varsayılan olarak kullanılmaz.

## 8. Dahili syscall dağıtıcı - `SystemLib/SysCalls/`

```c
int syscall(int id, void* arg);
int syscall_handler(int id, void* arg);
```

### Gerçekte nedir

44 syscall numarasına (0'dan 43'e) sahip bir `switch` ifadesi; her numarayı doğrudan bir C işlevi çağrısına eşler. Bu **dahili bir dağıtım tablosu, gerçek bir syscall mekanizması değildir**:

- `int 0x80` kapısı yok ve `sysenter` yok - IDT'nin kendisi artık mevcuttur (`InterruptServices`), ancak içine hiçbir syscall vektörü kurulmamıştır.
- Ayrıcalık seviyesi geçişi yok; her şey çekirdek modunda çalışır.
- `syscall()`, `syscall_handler()`'e düz bir işlev çağrısıdır.

Yine de bir değeri vardır: `KernelAPI/`'ye tek bir dolaylı geçiş noktası verir; böylece genel API'yi değiştirmeden syscall numaraları yeniden numaralandırılabilir.

### Argüman geçirme

Tek bir kural kullanılır:

1. **Skaler argüman** - `arg` değere işaret eder, örneğin `syscall(SYSCALL_SET_BG_COLOR, &color)`; işleyici bunu `*(uint8_t*)arg` ile çözer.
2. **İşaretçi argümanı** - `arg` işaretçiye işaret eder, örneğin `syscall(SYSCALL_PRINT, &string)`; işleyici `*(const char**)arg` okur.
3. **Çok alanlı çağrı** - `arg`, `SystemLib/SysCalls/Structs/structs.h` içindeki bir sarmalayıcı `struct`'a işaret eder; örneğin `vga_set_cursor_t`, `fat16_read_file_t`, `ofs_read_file_t`, `memset_t`, `strcmp_t`.
4. **Argüman yok** - `arg` `NULL`'dır; argüman gerektiren çağrılar eksikse `-1` döndürür.

### Dönüş değerleri

Değer döndüren çağrılar artık altta yatan sonucu atmayıp iletiyor:

- `SYSCALL_KMALLOC`, `kmalloc()` işaretçisini `int` olarak döndürür (32 bit hedef olduğu için geçerlidir).
- `SYSCALL_STRLEN`, `SYSCALL_STRCMP`, `SYSCALL_STRNCMP`, `SYSCALL_MEMCMP` ve `SYSCALL_GET_CHR` gerçek cevabı döndürür.
- FAT12/16/32 okuma durumları arka ucun sonucunu döndürür.
- Anlamlı sonucu olmayan çağrılar `0` döndürür; bilinmeyen bir kimlik ya da eksik zorunlu argüman `-1` döndürür.

### Derleme durumu

`syscall.c` temiz derlenir. Daha önce başarısız oluyordu; çünkü `syscall_extern.h`, typedef'ini veren başlığı dahil etmeden `klog_level_t` kullanıyordu; `syscall_extern.h` artık typedef'e sahip olan `log.h` dosyasını dahil ediyor.

## 9. Modül üst veri kalıbı

Başlıkların çoğu şöyle bir blokla biter:

```c
#define MEM_MODULE_NAME     "Memory Library"
#define MEM_MODULE_DESC     "Memory Library for OpenKernel"
#define MEM_MODULE_VER      "1.0"
#define MEM_MODULE_AUTHOR   "OpenSoftware-World"
#define MEM_MODULE_FILE_NAME "mem.lib"
#define MEM_MODULE_KRNL_VER "2.0"
```

Bu makrolar koda gömülü belgelerdir. Hiçbir mantık bunları okumaz. Bazılarının geçerli 5.0'dan daha eski bir çekirdek sürümü bildirdiğini unutmayın; bu, işlevsel bir sorundan çok bilgi kaymasıdır.

---

[← Çekirdek Hizmetleri](04-kernel-services.md) | [Belge Dizini](README.md) | [Sonraki: Sürücüler →](06-drivers.md)
