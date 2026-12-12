# 02 - Başlarken

[← Giriş](01-introduction.md) | [Belge Dizini](README.md) | [Sonraki: Mimari →](03-architecture.md)

---

Bu belge, neyin kurulu olması gerektiğini, Linux, macOS, FreeBSD veya Windows üzerinde bir ana makinenin nasıl kurulacağını ve OpenKernel'i *kendi* işletim sisteminizin önyüklenebilir bir görüntüsüne dönüştürmek için gerekli tam adımları açıklar.

## 1. Gereksinimler

### Gerekli araçlar

| Araç | Neden gerekli |
|---|---|
| `i686-elf-gcc` | 32 bit freestanding x86 için çapraz derleyici. Çekirdek nesnelerini üretir. |
| `i686-elf-ld` | `link.ld` uygulayan bağlayıcı. Genellikle çapraz derleyiciyle birlikte kurulur. |
| `nasm` | Önyükleme kodunuzu `elf32` nesnelerine çevirir. |
| `make` | Derleme sürecini yürütür. |
| `qemu-system-i386` | `make run` tarafından kullanılan emülatör. |
| `grub-mkrescue` | Önyüklenebilir ISO'yu oluşturur. |
| `xorriso` | `grub-mkrescue` tarafından altyapıda kullanılır. |
| `grub-pc-bin` (Debian) / `grub2-pc-modules` (Fedora) / `grub` (Arch) / `grub2-pcbsd` (FreeBSD) | `grub-mkrescue` için 32 bit GRUB modüllerini sağlar. macOS GRUB'u kaynaktan derler; MSYS2'de `grub-mkrescue` yoktur. |

### İsteğe bağlı araçlar

| Araç | Neden |
|---|---|
| `git` | Sürüm kontrolü ve sürüm değişiklik günlüğü. |
| PulseAudio istemci kütüphanesi (Linux), OSS desteği (FreeBSD), CoreAudio desteği (macOS) | `make run` komutu, `-audiodev pa` üzerinden bir Sound Blaster 16 cihazı bağlar. Çalışan bir ses arka ucu olmadan QEMU bu cihazda uyarı verebilir veya başarısız olabilir. |

### Platform desteği

Depo kökünde her ana makine platformu için bir kurulum betiği bulunur. Amaçları aynıdır - makineyi Makefile için hazırlamak ve `i686-elf` çapraz derleyicisini sağlamak - ancak uygulama ve otomasyon düzeyi farklıdır.

| Ana makine | Betik | Durum |
|---|---|---|
| Linux (apt, dnf, pacman) | `install_pkg_for_linux.sh` | Tam destek: paket kurulumu, çapraz derleyici, doğrulama |
| macOS (Homebrew) | `install_pkg_for_macos.sh` | Tam destek: Homebrew paketleri, çapraz derleyici, GRUB'u kaynaktan derleme |
| FreeBSD | `install_pkg_for_freebsd.sh` | FreeBSD'de tam destek; OpenBSD ve NetBSD açıklamayla durur |
| Windows | `install_pkg_for_windows.ps1` | Varsayılan WSL2 modu Linux betiğini çalıştırır (tam destek); yerel MSYS2 modu derler ama ISO üretemez |

**Betikler birbirinin aynısı değildir.** Linux betiği root olarak (`sudo` ile) çalıştırılmalıdır; FreeBSD betiği root olarak başlatılmadığında kurulum adımları için `sudo` kullanır; macOS betiği normal kullanıcı olarak çalışır ve root olarak çalıştırılmamalıdır. FreeBSD `make` değil `gmake` kullanır. Windows, MSYS2'de `grub-mkrescue` paketlenmediği için varsayılan olarak WSL2'ye devreder. Bir şey çalıştırmadan önce platformunuzun bölümünü okuyun.

## 2. Ana makine ortamının kurulması

### 2.1 Linux

```bash
chmod +x install_pkg_for_linux.sh
sudo ./install_pkg_for_linux.sh
```

Betik şunları yapar:

1. Paket yöneticisini algılar (`apt`, `dnf` veya `pacman`).
2. Paket listelerini yeniler. Arch Linux'ta kısmi yükseltmeler desteklenmediği için her zaman tam bir yükseltme çalışır; apt ve dnf'de tam sistem yükseltmesi yalnızca `--upgrade` verdiğinizde çalışır.
3. `Makefile`'ın ihtiyaç duyduğu her şeyi kurar: `nasm`, `make`, `xorriso`, 32 bit GRUB modülleriyle birlikte `grub-mkrescue`, `qemu-system-i386`, `qemu-img`, `git` ve QEMU'nun `-audiodev pa` için kullandığı PulseAudio istemci kütüphanesi.
4. Zaten kurulu değilse GNU kaynaklarından `i686-elf` çapraz derleyicisini (`i686-elf-gcc` + `i686-elf-ld`) derler. Bu adım binutils ve GCC'yi indirir ve `/usr/local` içine derler; bugüne kadarki en yavaş kısımdır, ilk çalıştırmada yaklaşık 15-40 dakika sürer ve sonraki çalıştırmalarda atlanır. Varsayılanlar GCC 14.2.0 ve binutils 2.43'tür; proje bu sürümlerle test edilir; gerekirse `OPENKERNEL_GCC_VERSION` ve `OPENKERNEL_BINUTILS_VERSION` ile değiştirebilirsiniz. Derleme, `/var/tmp` içinde yaklaşık 4 GB boş disk alanı gerektirir (konumu `OPENKERNEL_CROSS_BUILD_DIR` ile değiştirebilirsiniz).
5. Her aracı doğrular ve bir kontrol listesi yazdırır. Bir gerekli araç hâlâ eksikse betik sıfırdan farklı bir durumla çıkar; böylece denemeden önce `make`'in çalışacağını bilirsiniz.

Seçenekler:

| Seçenek | Etki |
|---|---|
| `--skip-update` | Kurulumdan önce paket listelerini yenileme |
| `--upgrade` | Kurulumdan önce ayrıca tam sistem yükseltmesi de yapma |
| `--skip-cross` | Çapraz derleyici derlemesini atla (`make` olmadan başarısız olur) |
| `--verify-only` | Yalnızca kontrol listesini yazdırır; hiçbir şey kurmaz ve root gerektirmez |

Herhangi bir şey kurmadan araçları istediğiniz zaman yeniden denetlemek için:

```bash
./install_pkg_for_linux.sh --verify-only
```

### 2.2 macOS

```bash
chmod +x install_pkg_for_macos.sh
./install_pkg_for_macos.sh
```

Bu betiği **`sudo` ile çalıştırmayın**; Homebrew root olarak çalışmayı reddeder ve çapraz araç zinciri ev dizininizin altına kurulur, bu nedenle root erişimine gerek yoktur. Çalıştırmadan önce Xcode Command Line Tools (`xcode-select --install`) ve Homebrew (https://brew.sh) kurun.

Betik:

1. Xcode Command Line Tools ve Homebrew'i denetler.
2. Derlemenin ihtiyaç duyduğu Homebrew paketlerini kurar (`nasm`, `xorriso`, `mtools`, `qemu` ve çapraz derleyici/GRUB derleme bağımlılıkları).
3. `i686-elf` çapraz derleyicisini sağlar: önce Homebrew `i686-elf-gcc` formülünü dener, olmazsa binutils ve GCC'yi `OPENKERNEL_CROSS_PREFIX` (varsayılan `$HOME/.local/openkernel-cross`) altında kaynaktan derler.
4. `grub-mkrescue` aracını GNU GRUB kaynağından (varsayılan 2.12) derler, çünkü Homebrew bunu paketlemez. Bu, betiğin en kırılgan adımıdır.
5. Yeni terminallerin araç zincirini bulabilmesi için kabuk profilinize PATH ekler.
6. Her aracı doğrular ve bir kontrol listesi yazdırır.

Seçenekler:

| Seçenek | Etki |
|---|---|
| `--skip-update` | Kurulumdan önce `brew update` çalıştırma |
| `--upgrade` | Kurulu paketler için ayrıca `brew upgrade` çalıştırma |
| `--skip-brew-cross` | Homebrew `i686-elf` formülünü hiç deneme |
| `--skip-cross` | Çapraz derleyici kurulumunu atla (`make` olmadan başarısız olur) |
| `--skip-grub` | GRUB derlemesini atla (`make iso` olmadan başarısız olur) |
| `--patch-makefile` | Makefile ses arka ucunu `coreaudio` olarak değiştir |
| `--verify-only` | Yalnızca kontrol listesini yazdırır; hiçbir şey kurmaz |

Kaynaktan derleme, `OPENKERNEL_CROSS_BUILD_DIR` (varsayılan `$HOME/Library/Caches/openkernel-cross`) içinde yaklaşık 6 GB boş alan gerektirir. Kurulumdan sonra `make` ve `make iso` çalışır; `make run` için `--patch-makefile` veya `-audiodev coreaudio,id=snd0` biçiminde elle değişiklik gerekir.

### 2.3 FreeBSD

```bash
chmod +x install_pkg_for_freebsd.sh
./install_pkg_for_freebsd.sh
```

Betik `pkg` kullanır ve root olarak başlatılmadığında tek tek kurulum adımlarını `sudo` ile çalıştırır; böylece derlemenin kendisi root olarak çalışmaz. Gerekirse `pkg` önyüklemesini yapar; `nasm`, `xorriso`, `mtools`, QEMU, GNU make ve çapraz derleyici derleme bağımlılıklarını kurar; `i686-elf` çapraz derleyicisini derler ve `grub-mkrescue` için `grub2-pcbsd` kurar.

Proje Makefile'ı GNU make uzantıları kullandığı için GNU make zorunludur; FreeBSD'nin `bmake` aracı bunu derleyemez. `make` değil `gmake` kullanın.

Seçenekler:

| Seçenek | Etki |
|---|---|
| `--skip-update` | Kurulumdan önce `pkg` kataloglarını yenileme |
| `--upgrade` | Kurulu paketler için ayrıca `pkg upgrade` çalıştırma |
| `--skip-cross` | Çapraz derleyiciyi derleme (`make` olmadan başarısız olur) |
| `--patch-makefile` | Makefile ses arka ucunu `oss` olarak değiştir |
| `--verify-only` | Yalnızca kontrol listesini yazdırır; hiçbir şey kurmaz |

Yalnızca **FreeBSD** desteklenir: OpenBSD ve NetBSD'de test edilmiş bir `grub-mkrescue` paketi yoktur ve betik, ISO hedefinin çalışacağını varsaymak yerine açıklamayla durur. Kurulumdan sonra `gmake`, `gmake iso` ve `gmake run` kullanın; stok FreeBSD QEMU'da PulseAudio arka ucu olmadığı için `gmake run` için `--patch-makefile` (veya `-audiodev oss,id=snd0` biçiminde elle değişiklik) gerekir.

### 2.4 Windows

Windows betiği bir PowerShell 5.1 sarmalayıcısıdır ve iki modu vardır:

- **WSL2 (varsayılan, önerilen)** - bir Linux dağıtımı başlatır ve içinde `install_pkg_for_linux.sh` çalıştırır. Her şey çalışır: `make`, `make iso` ve `make run`.
- **MSYS2 (kısmi)** - MSYS2'nin sağladıklarını kurar ve çapraz derleyiciyi derler; böylece `make` bir MSYS2 kabuğunda derler. MSYS2'de `grub-mkrescue` yoktur, bu nedenle `make iso` ve `make run` orada çalışamaz.

```powershell
powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1
```

| Parametre | Etki |
|---|---|
| `-Mode Wsl` | Varsayılan; WSL2 içinde tam Linux kurulumunu çalıştırır |
| `-Mode Msys2` | Kısmi yerel kurulum; yalnızca derleme, ISO yok |
| `-Distro <ad>` | Kullanılacak WSL dağıtımı (varsayılan `Ubuntu`) |
| `-PatchMakefile` | Makefile ses arka ucunu değiştirir (WSL'de `none`, MSYS2'de `dsound`) |
| `-SkipCross` | Çapraz derleyici derlemesini atla |
| `-VerifyOnly` | Yalnızca kontrol listesini yazdırır; hiçbir şey kurmaz |
| `-InstallWsl` | WSL2'yi veya eksik dağıtımı kurar (Yönetici hakları ve genellikle yeniden başlatma gerekir) |

WSL2, Windows 10 2004+ veya Windows 11 ve etkin sanallaştırma gerektirir. QEMU'nun grafik penceresi WSLg (Windows 11) veya bir X sunucusu gerektirir; `-serial stdio` çıktısı ikisi olmadan da çalışır. Betik, WSL modunda yanında `install_pkg_for_linux.sh` dosyasını gerektirir.

## 3. İki dizin düzenini anlamak

Bu, projenin en çok kafa karıştıran bölümüdür, bu yüzden dikkatli okuyun. Derleme bir düzende çalışır, diğerinde başarısız olur.

### Düzen A - git deposu (klonladığınız şey) - bugün derlenmiyor

```
OpenKernel/          <- repository root, Makefile lives here
├── Makefile
├── link.ld
├── notes.txt
├── install_pkg_for_linux.sh
├── install_pkg_for_macos.sh
├── install_pkg_for_freebsd.sh
├── install_pkg_for_windows.ps1
├── version.txt
├── Kernel/
├── Drivers/
├── SystemLib/
├── FS/
├── ...
```

`Makefile` Düzen B için yazılmıştır: `ASM_SRC` ve `C_SRC` içindeki her kayıt `OpenKernel/` ile başlar, örneğin `OpenKernel/Drivers/Vga/vga.c`. Depo kökü *kendisi* `OpenKernel` klasörü olduğu için bu yol burada mevcut değildir. `CFLAGS` ayrıca `-I .` geçirir, oysa her başlık `<OpenKernel/...>` biçiminde include edilir; bu nedenle include kökü de çözümlenmez.

Bu düzende `make` çalıştırmak hemen başarısız olur:

```text
make: *** No rule to make target 'build/OpenKernel/SystemLib/Memory/mem.lib', needed by 'build/os.bin'.  Stop.
```

Bir çalışma kopyasında bulunan `build/` dizini ve `build/os.bin`, önceki bir derlemeden kalan artıklardır; mevcut `Makefile` ile bu dizinden yeniden üretilemezler.

### Düzen B - sürüm paketi - Makefile'ın beklediği düzen

```
project/                     <- you run make here
├── Makefile
├── link.ld
├── notes.txt
├── install_pkg_for_linux.sh
├── install_pkg_for_macos.sh
├── install_pkg_for_freebsd.sh
├── install_pkg_for_windows.ps1
└── OpenKernel/              <- the kernel source tree
    ├── Kernel/
    ├── Drivers/
    ├── SystemLib/
    ├── FS/
    └── ...
```

`.github/workflows/release.yml` tam olarak bu ZIP'i üretir: `Makefile`'ı bir `OpenKernel/` klasörünün yanına kopyalar. Bu düzende önekli `C_SRC` yolları ve `-I .` çözümlenir ve `make` baştan sona derler:

```bash
cd project
make          # build/os.bin üretir
```

Kalan tek bağlantı tanısı `warning: cannot find entry symbol _start` uyarısıdır; çünkü depo önyükleme kodu içermez. Ortaya çıkan görüntü yaklaşık 86 KiB'tir.

**Düzen B'yi elde etme:** GitHub Releases sayfasından bir sürüm ZIP'i indirin veya `.github/workflows/release.yml` yaptığı gibi kendiniz oluşturun:

```bash
mkdir -p package/OpenKernel
rsync -av --exclude='.git' --exclude='.github' --exclude='version.txt' \
     --exclude='package' --exclude='install_pkg_for_linux.sh' \
     --exclude='install_pkg_for_macos.sh' --exclude='install_pkg_for_freebsd.sh' \
     --exclude='install_pkg_for_windows.ps1' --exclude='link.ld' \
     --exclude='Makefile' --exclude='notes.txt' \
     ./ package/OpenKernel/
cp Makefile link.ld notes.txt \
   install_pkg_for_linux.sh install_pkg_for_macos.sh \
   install_pkg_for_freebsd.sh install_pkg_for_windows.ps1 package/
```

Ardından `package/` içinden `make` çalıştırın.

> Git deposunun yerinde derlenmesi için `Makefile` içindeki `ASM_SRC` ve `C_SRC` öneklerinin kaldırılması ve include kökünün `-I ..` yapılması gerekir. Bu değişiklik yapılmamıştır; ayrıca `PRINCIPLES.md`, `CFLAGS` değişkeninin gelişigüzel değiştirilmemesini ister.

> Düzen B'de bile `make iso`, `Boot/grub/grub.cfg` dosyasını kopyalamaya çalıştığı ve depoda `Boot/` dizini bulunmadığı için başarısız olur. Bkz. [09 - Proje Durumu](09-project-status.md).

## 4. Kendi işletim sisteminizi baştan kurma

`notes.txt`, amaçlanan iş akışını tanımlar. Temel fikir: **OpenKernel önyükleme kodu sunmaz; onu siz yazarsınız.**

### Adım 1 - Bir önyükleyici veya multiboot başlığı yazın

İki seçenek:

- `link.ld`'de bildirilen `ENTRY(_start)` sembolünü izleyerek assembly ile ham bir önyükleyici yazın.
- GRUB'un çekirdeği doğrudan yüklemesi için bir GRUB multiboot başlığı yazın.

Asgari bir multiboot giriş noktası şöyledir (bu, bu depodan alınmış bir kod değil, bir kalıptır - depoda yalnızca `isr.asm` içindeki kesme stub'ları vardır, önyükleme kodu yoktur):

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

### Adım 2 - Assembly dosyasını kaydedin

Dosyanızı `Makefile`'daki `ASM_SRC` değişkenine ekleyin:

```make
ASM_SRC = Boot/boot.asm
```

Makefile, bunu `nasm -f elf32` ile `build/Boot/boot.o` dosyasına çevirir.

### Adım 3 - Giriş noktanızı yazın

`kernel_main()`'i C'de uygulayın. Alt sistemleri başlattığınız yer burasıdır; çünkü **OpenKernel içindeki hiçbir şey kendini başlatmaz**:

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

Çağrı sırası önemlidir. Örneğin, `vga_init()` çağrılmadıysa her VGA yazma işlevi hemen döner ve `heap_init()` çağrılmadıysa `kmalloc()` her istek için `NULL` döner (geçersiz adresler vermez - ayırmayı reddeder).

### Adım 4 - Kendi kaynaklarınızı ekleyin

`.c` dosyalarınızı `Makefile`'daki `C_SRC` listesinin sonuna ekleyin. OpenKernel'in kendi girişlerini olduğu gibi bırakın.

`notes.txt`, birleştirme çakışmaları olmadan daha yeni bir sürümü sorunsuzca yerine koyabilmeniz için OpenKernel klasörünü değiştirmemenizi ister.

### Adım 5 - Bir GRUB yapılandırması sağlayın

`iso` hedefi `Boot/grub/grub.cfg` dosyasını ISO'nun içine kopyalar. Bu dosya depoda yoktur; bu yüzden onu oluşturmalısınız:

```
set timeout=0
set default=0

menuentry "My OS" {
    multiboot /boot/os.bin
    boot
}
```

### Adım 6 - Derleyin ve çalıştırın

Bunları sürüm paketi düzeninden çalıştırın (bkz. bölüm 3); git deposunun kökünden `make` hiçbir şey derlemeden başarısız olur.

```bash
make        # compile and link -> build/os.bin
make iso    # build ISO -> your_os.iso, create disk.img if missing
make run    # boot it in QEMU
```

`make iso`, 5. adımdaki `Boot/grub/grub.cfg` dosyasına ihtiyaç duyar. O dosya yoksa `grub-mkrescue` çalışmadan önce `cp` başarısız olur.

`make run` şunu yürütür:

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

Her bayrak size ne verir:

| Bayrak | Etki |
|---|---|
| `-m 512M` | 512 MiB RAM. |
| `-smp 4` | 4 sanal CPU. OpenKernel'in SMP desteği yoktur; bu nedenle yalnızca zamanlamaya duyarlı meşgul döngüleri etkiler. |
| `-cdrom your_os.iso` | ISO'nuzu önyükler. |
| `-drive file=disk.img,...,if=ide` | 25 MiB'lik ham bir IDE diske bağlar. ATA ve OFS bunun üzerinde çalışır. |
| `-audiodev pa` / `-device sb16` | Port `0x220` üzerinde Sound Blaster 16. |
| `-boot d` | Önce CD'den önyükler. |
| `-serial stdio` | COM1 çıktısını terminalinize yönlendirir. Seri sürücü derlendiğinde kullanışlıdır. |

### Temizleme

```bash
make clean
```

`build/`, `iso/`, `your_os.iso` dosyalarını kaldırır ve `disk.img`'e dokunmaz.

## 5. Disk görüntüsüyle çalışmak

`make iso`, yoksa `disk.img` (25 MiB) dosyasını oluşturur. Ana makineden incelemek veya doldurmak için:

```bash
# list partitions
fdisk -l disk.img

# read the first 64 sectors
xxd -l 32768 disk.img
```

Bu projede bir FAT biçimlendirici yoktur. FAT okuyucularını test etmek istiyorsanız görüntü üzerinde `mkfs.fat` gibi ana makine araçlarıyla bir FAT dosya sistemi oluşturmalı ve `mtools` veya bir loop aygıtıyla bağlamalısınız.

---

[← Giriş](01-introduction.md) | [Belge Dizini](README.md) | [Sonraki: Mimari →](03-architecture.md)
