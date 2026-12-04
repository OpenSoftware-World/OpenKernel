# 09 - Proje Durumu

[← Çekirdek API](08-kernel-api.md) | [Belge Dizini](README.md) | [Sonraki: Katkıda Bulunma →](10-contributing.md)

---

Bu belge, kod tabanının depoda bugünkü hali hakkındaki dürüst bir değerlendirmesidir. Varlığı, sizin bu sorunları birer birer derleme hatası şeklinde keşfetmemeniz içindir.

Aşağıdaki her şey kaynak ağacına karşı doğrulanmıştır. Bir iddia çalıştırmaya değil statik okumaya dayanıyorsa, bu belirtilmiştir.

## 1. Derleme doğrulama sonuçları

Test ortamı: `i686-elf-gcc` 14.2.0, `nasm` 2.16.01, `i686-elf-ld` (binutils) 2.42, bayraklar `-m32 -ffreestanding -O2 -Wall -Wextra -I ..`; 40 `.c` dosyasının tamamı üzerinde çalıştırıldı.

| Sonuç | Adet |
|---|---:|
| Sözdizimi denetiminden geçer (`-fsyntax-only`) | 40 |
| Sözdizimi denetiminden geçemez | 0 |
| Tam derlemeden geçer (`-c`) | 40 |
| Hâlâ uyarı üreten dosyalar | 0 |

Geçen: depodaki her `.c` dosyası.

**Sürüm paketi düzenindeki** bağlama sonucu (`package/`, kaynak ağacı `package/OpenKernel/` altında): `i686-elf-ld -m elf_i386 -T link.ld <objects>` **0** ile çıkar ve 87.712 baytlık bir imaj üretir. Tek tanısal mesaj `warning: cannot find entry symbol _start` uyarısıdır (aşağıdaki engelleyiciye bkz.). Bu düzende `make` **0** ile çıkar ve `build/os.bin` dosyasını üretir.

**Git deposunun kökü** mevcut `Makefile` ile derlenmez: `make` hemen `No rule to make target 'build/OpenKernel/SystemLib/Memory/mem.lib'` hatasıyla durur. `ASM_SRC` ve `C_SRC` hâlâ depo kökünde bulunmayan bir `OpenKernel/` öneki taşır ve `CFLAGS` `-I .` kullanırken başlıklar `<OpenKernel/...>` biçiminde dahil edilir. 40 dosyanın tamamı doğrudan `-I ..` ile temiz derlenir; yani hata bozuk kaynakta değil, `Makefile`'daki düzen varsayımındadır.

Include kökü üzerine not: Her dosya başlıkları `<OpenKernel/...>` biçiminde dahil eder ve depo kökü *kendisi* üst dizininin `OpenKernel` dizinidir; bu yüzden depo kökünden doğrudan derleme `-I ..` kullanmak zorundadır. Sürüm paketi düzeni `-I .` kullanır çünkü orada `Makefile` `OpenKernel/` klasörünün bir üst seviyesinde durur.

## 2. Derleme durumu

Bu belgenin önceki sürümleri beş engelleyici listeliyordu. Dördü düzeltildi. Kalan önce listeleniyor.

### Kalan engelleyici - giriş noktası yok

`link.ld` `ENTRY(_start)` bildirimini yapar, ancak depoda hiçbir yerde `_start`, `kernel_main` veya multiboot başlığı yoktur. `isr.asm` yalnızca kesme stub'larını sağlar.

Sonuçlar, onlarla karşılaşma sıranıza göre:

1. Bağlama `warning: cannot find entry symbol _start; defaulting to 00100000` uyarısıyla tamamlanır. İmajın tanımlı bir giriş noktası yoktur, bu nedenle önyüklenemez.
2. `Boot/` dizini yoktur; bu nedenle bağlama başarılı olsa bile `make iso`, `cp Boot/grub/grub.cfg /boot/grub/` adımında başarısız olur.
3. Depoda hiçbir zaman `vga_init()`, `pit_init()`, `pci_init()`, `heap_init()` veya `ofs_init()` çağıran bir şey yoktur. Önyüklenebilir bir imaj bile hiçbir başlatma yürütmez.

Depo ile çalışabilir bir sistem arasında duran tek şey budur.

### Güncel Makefile sınırlaması - depo kökü derlemesi başarısız

`Makefile` git deposu kökü için değil, sürüm paketi düzeni için yazılmıştır:

1. Her `ASM_SRC` / `C_SRC` kaydı `OpenKernel/` öneki taşır, ancak depo kökünde kaynaklar doğrudan `Drivers/`, `SystemLib/`, `FS/` vb. altında bulunur. Orada `OpenKernel/Drivers/...` yoktur.
2. `CFLAGS` `-I .` geçirirken başlıklar `<OpenKernel/...>` biçiminde dahil edilir. Depo kökünde include kökünün `-I ..` olması gerekir.

Sonuç olarak depo kökünden `make` hiçbir şey derlemeden başarısız olur:

```text
make: *** No rule to make target 'build/OpenKernel/SystemLib/Memory/mem.lib', needed by 'build/os.bin'.  Stop.
```

Sürüm paketi düzeni (`package/Makefile` yanında `package/OpenKernel/`) `Makefile` ile eşleşir ve baştan sona derlenir; yalnızca eksik `_start` uyarısıyla 87.712 baytlık bir `build/os.bin` üretir. Bir çalışma kopyasında önceki bir derlemeden kalan `build/os.bin`, mevcut ağacın depo kökünden derlendiğini kanıtlamaz.

### Düzeltildi - derlenmeyen dosyalar

Önceki 11 dosyalık hata listesi çözüldü. Nedenlere göre gruplandırılmıştır:

| Neden | Dosyalar | Düzeltme |
|---|---|---|
| `ata_read_sector()` yoktur | `fat16.c`, `fat32.c` | `ata_sys_disk_read()` çağrılır |
| `pci_device_t` / `pci_device_count` ad uyuşmazlıkları | `pci.c` | `pci_dev_t` / `pci_dev_count` kullanır |
| Yinelenen `serial_read_char()` tanımı, `COMR_MCR` yazım hatası | `serial.c` | Bir tanım tutuldu, yazım hatası düzeltildi |
| Void olmayan işlevlerde `return;` | `keyboard.c` | Uygun değeri döndürür; aynı anda bir ring buffer eklendi |
| Hiçbir tip başlığı içeri alınmamış | `vfs.h` | `Std/types.h` dosyasını içerir |
| `fat12_list_root()` hiç bildirilmemiş | `fat12.h` | Bildirim eklendi |
| `extern ... vgabuffer = ...` bir tanımdır | `mouse.c` | Salt bir `extern` bildirimine indirildi |

`type_conv.c`, bu sürüm yazıldığında zaten geçiyordu; iki sözdizimi hatası hakkındaki daha eski iddia eskimişti.

### Düzeltildi - bağlama anı hataları

1. **`multiple definition of 'vgabuffer'`** - `mouse.c` artık sembolü tanımlamıyor.
2. **`undefined reference to 'ata_read_sector'`** - yukarıdaki yeniden adlandırma ile gitti.
3. **`undefined reference to 'vfs_list'`, `'fat32_list_dir'`, `'fat12_list_root'`, `'get_char'`, `'pci_*'`** - tümü çözüldü; bağlama, `_start` dışında temizdir.

## 3. Özellik bazında durum

Gösterge: **Çalışır** = başlatıldıktan sonra yalın olarak işlevseldir. **Kısmen** bazı koşullarla kullanılabilir. **Stub** = yazıldığı gibi işlev göremez. **Hiç yok** = hiç mevcut değil.

Bu bölümün çoğu yalnızca derlemeyle doğrulanmış ve mantık açısından incelenmiştir. Bir satır **QEMU'da doğrulandı** diyorsa, bu ağaca karşı oluşturulmuş geçici bir multiboot test imajında çalıştırılmıştır (bkz. 7. bölüm); geri kalan her şey çalıştırılmamıştır.

### Çalışır

| Özellik | Kanıt |
|---|---|
| VGA metin çıktısı | `vga.c` temiz derlenir, eksiksiz işlev seti |
| CPU kontrolü (`cli`, `sti`, `hlt`, CPUID) | `cpu.c` temiz derlenir; `cpuinfo_data()` `uint32_t` döndürür |
| ATA PIO tek sektör okuma/yazma | `ata.c` temiz derlenir; LBA28, sınırlı bekleme, ERR/DF işleme |
| Dize işlevleri | `std.c` derlenir, standart anlamlar |
| Port giriş/çıkışı yardımcıları | `io.h`, yalnızca başlık dosyası, doğru satır içi montaj |
| Heap tahsis edici | `mem.c` derlenir; first-fit, adres sıralı serbest liste ve birleştiren `kfree()`. **QEMU'da doğrulandı**: serbest bırakma sonrası blok yeniden kullanımı, komşu birleştirme, çift serbest bırakma ve `NULL` yok sayılır. Hâlâ bir önyükleme yolunun `heap_init()` çağırması gerekir |
| RTC zaman okuma | `time.c` derlenir, CMOS erişimi doğru |
| Kilitlemeli işlev kayıt listesi | `kernel_func.c` temiz derlenir |
| Kapatma / yeniden başlatma | `sysmng.c` derlenir; syscall sarmalayıcıları artık `"shutdown"` / `"reboot"` geçirdiğinden dal erişilebilir durumda |
| 4 GiB sanal adres alanı, isteğe bağlı sayfalama ve swap | `vmem.c` derlenir; **QEMU'da doğrulandı**: demand-zero, MMIO eşleme, swap-out/in bütünlüğü, yeniden init, eski `paging_init()` |
| OFS oluşturma/okuma/yazma/silme/listeleme | `ofs.c` derlenir; işaretçi aritmetiği, superblock giriş/çıkışı ve tablo kalıcılığı düzeltildi |
| Kesme stub'ları ve dağıtım | `isr.asm` nasm ile derlenir, `gdt.c` / `interrupt.c` / `pic.c` derlenir. **QEMU'da doğrulandı**: GDT yükleme, IDT yükleme, PIC yeniden eşleme, `#DE` ve gerçek `#GP` çerçeveleri, PIT tik/EOI ve yazılım `int` dağıtımı doğru |
| Panik işleyicisi | `panic.c` derlenir. **QEMU'da doğrulandı**: bu sürümde eklenen `cli()` sayesinde görev bağlamından gelen bir panik artık sistemi gerçekten dondurur (zamanlayıcı kaynaklı başka etkinlik olmaz) |
| SB16 doğrudan DAC oynatma | `sb16.c` derlenir, DMA veya IRQ yok |
| KernelAPI sarmalayıcıları | Her iki `.c` dosyası da derlenir, ancak derlemede değildir |

### Kısmen

| Özellik | Eksik veya hatalı olan |
|---|---|
| Klavye sürücüsü | Artık IRQ1 tarafından sürülür (ring buffer işleyici tarafından yazılır, `get_char()` `hlt()` içinde uyur ve IF temizken asılı kalmak yerine 0 döndürür - **QEMU'da doğrulandı**), ancak hâlâ Shift/Alt/Ctrl yok ve `kbd_init()` depoda hiç çağrılmaz |
| Fare sürücüsü | Artık IRQ12 tarafından sürülür; bağlamayı bozan yinelenen `vgabuffer` gitti. Tıklama işleme yok |
| AHCI sürücüsü | Yapı assert'leri ve sınırlı zaman aşımıyla temiz derlenir; donanımda test edilmemiştir. `ahci_init()` çağıran bir şey yoktur ve bilinçli olarak anlık sorgulama (polling) modunda kalır (bkz. [06 - Sürücüler](06-drivers.md) 8. bölüm) |
| Seri port sürücüsü | Temiz derlenir, TX/RX ring'leri ve anlık sorgulama yedeğiyle IRQ4 tarafından sürülür. 16550 mantığı doğrudur ve `make run` zaten `-serial stdio` geçirir, ancak hiç çalıştırılmamıştır |
| Güvenlik denetleyicisi | Temiz derlenir, yedi denetimin tümü gerçek; hiç çağrılmamış, çalışma zamanında test edilmemiş |
| VFS | Beş arka uç (OFS, tFS, FAT12/16/32) üzerinde altı işlev (`init`, `list`, `read`, `create`/`write`/`delete`), tek bir genel dosya sistemi, yol veya tutamaç yok; derleniyor ancak `boot_lba` `0`'a sabit kodlanmış |
| FAT12 / FAT16 / FAT32 | Paylaşılan `FATLib/fatlib.c` çekirdeği üzerinden kök dizin dosyalarının okunması **ve** yazılması, yalnızca 8.3 adlar; dört dosyanın tümü derlenir, geometri doğrulanır, aktarımlar sınırlıdır. Hiç çalıştırılmamıştır |
| Görev yöneticisi | Gerçek bir `context_switch()`, `yield()`, `sleep()`, `block()`/`unblock()` ve `task_exit()` içeren round-robin öncelikli zamanlayıcı; QEMU'da doğrulandı (bkz. 7. bölüm). Baş düğüm kaldırma kusurluydu ve artık düzeltildi. |
| KernelAPI | Argüman kuralı, dönüş değerleri ve eksik `sys_next_status` sarmalayıcısı düzeltildi (bkz. [08 - Çekirdek API](08-kernel-api.md) 5. bölüm); hâlâ varsayılan derlemede değil |
| Bellek yönetimi | Gerçek bir `kfree()` içeren serbest liste tahsis edici (first-fit, adres sıralı, birleştiren) - **QEMU'da doğrulandı** (5. bölüm). `heap_init()` depoda hâlâ hiç çağrılmaz, bu nedenle bir önyükleme yolu bağlayana kadar `kmalloc()` NULL döndürür |
| PCI veriyolu | Derler, tarar, BAR'ları çözümler ve komut bitlerini etkinleştirir; hiç çalıştırılmamış, dolayısıyla hiçbir BAR değeri gözlenmemiştir |
| e1000 / RTL8139 | BAR keşfi, cihaz kimliği denetimleri, NULL korumaları (guard) ve etkinleştirilmiş bir PCI kesmesi (IMS/IMR + işleyici) yerinde; MAC okuma yok, bağlantı kurulumu yok, hiç çalıştırılmamış |
| Zaman kütüphanesi | `sleep()` artık `pit_sleep_ms()`'e devreder; PIT çalışmıyorsa veya IF temizse hemen döner |

### Stub veya yer tutucu

| Öğe | Kanıt |
|---|---|
| Ethernet katmanı | 23 satırlık mantık, kaynak MAC `0xAA`'ya sabit kodlanmış ve altı kez tekrarlanıyor, `ethernet_init()` bildirilmiş ancak hiç tanımlanmamış, gönderim her zaman cihaz listesinin başına gidiyor |
| `ata_sys_disk_init()` | Boş bir gövdeydi; şimdi IRQ14'e bağlanır ve nIEN'i temizler, ancak depoda bunu henüz çağıran bir şey yok |
| `schedule()` / `yield()` | `context_switch()` montaj kodu mevcuttur ve başlatıldığında çalışır; `task_create()` başlangıç çerçevesini kurar ve `task_start()` önyükleme bağlamını idle görevi olarak yerleştirir. Depoda `task_start()` çağıran bir şey yoktur, bu nedenle zamanlayıcı varsayılan olarak hiç çalışmaz. |
| `qemu_io.h` | Hiçbir dosya tarafından hiç içerilmemiş |
| `openkernel_drivers_desc.h`, `openkernel_systemlib_desc.h` | Dosya kapsamında geçersiz C (işlev dışında atamalar), hiç içerilmemiş, yazım hataları içeriyor |
| `heap_init()` | Tanımlanmış ancak hiç çağrılmamış; `link.ld` zaten `_heap_start` / `_heap_end` ile 1 MiB'lik `.heap` bölümünü ayırıyor |

### Tamamen yok

- Önyükleyici, `_start`, multiboot başlığı, `kernel_main`, `Boot/` dizini
- APIC programlama (düz GDT, IDT, 8259A PIC yeniden eşlemesi ve istisna/IRQ dağıtımı `Kernel/Components/InterruptServices/` içinde yer alır)
- Çekirdek başına zamanlayıcı; IRQ0 PIT tarafından sürülen, APIC yoktur
- Kullanıcı alanı syscall kapısı (`int 0x80`, `sysenter`, ring geçişleri)
- `printf` veya herhangi bir varargs biçimlendirme
- Süreç izolasyonu, ring 3 adres alanları ve SMP kilitleri (sanal bellek katmanı tek CPU içindir)
- OFS'te dizin desteği, FAT12/FAT16'da alt dizin okumaları ve FAT sürücüleri üzerinden alt dizin oluşturma
- FAT biçimlendirme - FAT sürücüleri mevcut bir birimi bağlar ve yazar, ancak projede önyükleme sektörünü yazan bir şey yok
- Bağlama tablosu veya gerçek bir VFS soyutlaması
- Gerçek donanıma ulaşan herhangi bir ağ gönderme veya alma yolu
- Herhangi bir otomatik test paketi veya CI derleme işlemi

## 4. README iddiaları ile gerçeklik

Proje README'si bir özellik kontrol listesi sunar. Kodla karşılaştırması şöyle:

| README iddiası | Hüküm |
|---|---|
| VGA metin modu çıktı sistemi | Doğru |
| Temel CPU kontrolü (CLI, HLT vb.) | Doğru |
| Çekirdek hizmet altyapısı | Kısmen - kod derleniyor ancak hizmetleri çağıran bir şey yok |
| Bellek yönetimi | Kısmen - artık çalışan bir `kfree()` içeren serbest liste tahsis edici var (QEMU'da doğrulandı), ancak `heap_init()` depoda hiç çağrılmaz |
| Kesme işleme (IDT) | Doğru - `Kernel/Components/InterruptServices/` IDT'yi, PIC yeniden eşlemesini ve dağıtımı sağlar; işleyici kayıt listesi zincirlidir ve PIT, Klavye, Seri port, ATA, Fare ile her iki ağ sürücüsü bir işleyici kaydeder |
| Klavye sürücüsü | Kısmen - ring buffer ile IRQ1 tarafından sürülen, ancak değiştirme tuşları yok ve `kbd_init()` hiç çağrılmaz |
| Dosya sistemi (OFS) | Kısmen - OFS derleniyor ve tablosunu artık kalıcı tutuyor; hâlâ dizinleri yok ve okumada tampon uzunluğu parametresi yok |
| Proje yapısı bir `Boot/` klasörü listeliyor | Yanlış - depoda `Boot/` dizini yok |
| `make` ardından `make run` | Kısmen - `make` yalnızca sürüm paketi düzeninde çalışır; depo kökünden `OpenKernel/` önekli yollarda başarısız olur. `make iso` ayrıca var olmayan bir `Boot/grub/grub.cfg`'ye ihtiyaç duyar ve `make run` önce o imaja ihtiyaç duyar |

## 5. Önce düzeltilmeye değer bilinen hatalar

Diğer çalışmaları ne kadar engellediklerine göre kabaca sıralanmıştır.

1. **Hata kodlu bir vektöre yazılım `int`'i çerçeveyi yanlış hizalar** - düzeltildi. `isr.asm`, 8, 10-14, 17, 21, 29 ve 30 numaralı vektörler için CPU'nun bir hata kodu ittiğini varsayar, ancak yazılım `INT n` hiçbir zaman itmez; bu yüzden çerçeve bir dword aşağıda kalıyordu: `isr_common` içindeki `add esp, 8` canlı bir yuvayı düşürüyor, `iret` çöp bir CS yüklüyor ve CPU sonsuza kadar `iret`'in kendisinde `#GP` yükseltiyordu (**doğrulandı**: QEMU altında 8 saniyede 83.439 satır özdeş döküm, hepsi `eip` `iret` üzerinde). `interrupt_dispatch()` artık kısa çerçeveyi kimse okumadan önce algılar - gerçek bir CS her zaman 0x08 veya 0x18'dir, oysa o yuva EFLAGS tutar ve asla bu değerlerden biri olamaz (EFLAGS bit 1 ayrılmıştır ve her zaman 1 okunur) - ve yuvaları bir dword yukarı kaydırır; bu, çerçeveyi hem işleyici hem de `iret` yolu için onarır. **Düzeltmeden sonra QEMU'da doğrulandı**: `int $0x0D` tam olarak onarılmış bir çerçeve teslim eder (`error_code=0`, `cs=8`, `eflags=0x246`) ve bir sonraki komuta döner - günlüğün son test satırı 83.439 yerine 42'dir (idle kalp atışları dahil toplam 114 satır). Gerçek istisnalar hâlâ kendi gerçek hata kodlarıyla gelir (`#DE` ve gerçek `#GP` testi ikisi de geçmeye devam eder).
2. **Giriş noktası yok** - multiboot başlıklı ve `_start` içeren `Boot/boot.asm` dosyasını yazın, ayrıca `Boot/grub/grub.cfg`. Bu olmadan başka hiçbir şey doğrulanamaz.
3. **`heap_init()` hiç çağrılmaz** - `link.ld` zaten `_heap_start` / `_heap_end` ayırıyor. Bağlanana kadar `kmalloc()` her talep için NULL döndürür; bu artık güvenlidir (e1000 sürücüsü NULL işaret etmek yerine geri çekilir) ancak hiçbir dinamik tahsisin çalışmadığı anlamına gelir.
4. **`kfree()` gereksiz işlem (no-op)** - düzeltildi: bump işaretçisi, first-fit ve adres sıralı bir serbest liste ile değiştirildi; `kfree()` bir bloğu iki komşusuyla birleştirir ve çift serbest bırakma, `NULL` ve aralık dışı işaretçiler listeyi bozmak yerine yok sayılır. **QEMU'da doğrulandı** (kanıt aşağıdaki tablodadır).
5. **KernelAPI skaler argüman kuralı** - düzeltildi. `syscall_handler()` artık `arg`'ı dönüştürmek yerine çözümlüyor; sarmalayıcıların birleşik `syscall(id, &arg)` kuralıyla eşleşiyor ve değer döndüren çağrılar sonuçlarını iletiyor. Bu ayrıca `syscall.c` içindeki kalan dört derleyici uyarısını da kaldırdı. Dağıtım yolu QEMU altında çalıştırıldı (bkz. 7. bölüm).
6. **OFS `ofs_read_file()` tampon uzunluğu almıyor** - sektör sayısı yalnızca `size_bytes`'den gelir; bu nedenle çağıran, tamponun yeterince büyük olduğunu garanti etmek zorundadır. Güvenli olması için bir `size` parametresi gerekir.
7. **OFS disk biçimi değişti** - ayrılmış dosya tablosu alanı 8 sektörden (4.096 bayt; 128 x 44 baytlık girişler için çok küçük) türetilmiş 11 sektöre (5.632 bayt) çıktı. `ofs_init()`, `data_start >= file_table_start + 11` koşulunu doğrular ve uymayan bir imajı yeniden biçimlendirir; bu nedenle önceki kodla yazılmış bir disk ilk bağlamada içeriğini kaybeder. Bu kasıtlıdır; tabloyu veri alanıyla sessizce çakıştırmaktan daha iyidir.
8. **`e1000_send_packet()` `TDT = tx_index` yazar** - kuyruk tanımlayıcı yazmacı, sürücünün doldurduğu son tanımlayıcının *ilerisini* işaret eder; bu nedenle NIC, az önce kuyruğa alınan paketi hiçbir zaman göndermez. Bu turda değiştirilmedi; doğrulamak için bir donanım testi gerekir.
9. **RTL8139 alma tamponu hizalaması** - NIC, 8 KiB'lik RX tamponunun 256 baytlık sınırda olmasını ister. `rx_buffer`, hizalama özniteliği olmayan sıradan bir statik dizidir.
10. **`ethernet_init()`** - bildirilmiş, hiç tanımlanmamış. Bugün zararsızdır çünkü hiçbir şey çağırmaz, ancak oluşmayı bekleyen bir bağlama hatasıdır. (`openkernel_nonuniversal_api_sys_next_status()` aynı soruna sahipti ve artık `SYSCALL_SYS_NEXT_STATUS`, 43 üzerinde uygulanmıştır.)
11. **GDT yok** - düzeltildi: `Kernel/Components/InterruptServices/gdt.c`, düz beş tanımlayıcılı bir GDT (null, ring-0 kod/veri, ring-3 kod/veri) kurar ve `interrupt_init()` onu IDT'den *önce* yükler; böylece sabit kodlanmış `0x08`/`0x10` seçicileri artık önyükleyicinin bıraktığı şey yerine bu çekirdeğin kendi tablosunu tanımlar. **QEMU'da doğrulandı**: `sgdt`, gerçek bir `#GP` öncesinde *ve* sonrasında çekirdeğin tablosunu bildirir (limit 39) ve istisnalar ile IRQ'lar onun üzerinde çalışır.
12. **Önyükleme yolu yok, depo içi test yok, CI yok** - hâlâ `_start` ve depoda test paketi yoktur (bu sürümü doğrulamak için kullanılan harici test aracı için bkz. 7. bölüm).
13. **Depo kökünde `make` bozuk** - `Makefile` hâlâ sürüm paketi düzenini bekler. Ya sürüm ZIP'ini derleyin ya da `OpenKernel/` öneklerini ve include kökünü değiştirerek git çalışma kopyasının yerinde derlenmesini sağlayın (2. bölüm).

### Bu sürümde düzeltildi

Sekizinin tümü değişiklikten sonra QEMU'da doğrulandı:

| Hata | Gittiğinin kanıtı |
|---|---|
| `task_remove()` kaldırılan bir **baş** düğümü daire üzerinden erişilebilir bırakıyordu, bu yüzden zamanlayıcı yok edilmiş bir görevi çalıştırmaya devam ediyordu | `removed task reachable` sonucu `1`'den `0`'a düştü ve kaldırılan görevin çalışma sayacı `1`'den `0`'a indi; baş dışı bir düğümü kaldırma hâlâ çalışır (kontrol durumu) |
| `kernel_panic()` `cli()` çağırmıyordu, bu yüzden sistem panikten sonra IRQ'lara hizmet etmeye ve görev değiştirmeye devam ediyordu | panik çağrısından sonra zamanlayıcı kaynaklı çıktı 112 satırdan **0**'a düştü |
| `interrupt_init()` ondan önce kaydedilen her işleyiciyi siliyor, maskelenmemiş bir IRQ'yu sessizce dinleyicisiz bırakıyordu | init öncesi kayıt artık düşürülmek yerine çalışıyor |
| `TASK_MIN_STACK_SIZE` 64 bayttı, tek başına ~64 baytlık kesme çerçevesinin altındaydı | 1024'e yükseltildi |
| Hata kodlu bir vektöre yazılım `int`'i `iret`'te sonsuza kadar `#GP` döngüsüne giriyordu | günlük **83.439** satır tekrarlanan dökümden son test satırı **42** olan bir çalışmaya indi (idle kalp atışlarıyla 114), doğru onarılmış bir çerçeveyle (`error_code=0`, `cs=8`) bitti ve kontrol `int`'ten sonraki komuta döndü |
| `kfree()` hiçbir şey yapmıyordu, bu yüzden heap tüketilebilir bir kaynaktı | serbest bırakılan blok bir sonraki `kmalloc()` tarafından tekrar verilir; serbest bırakılan iki komşu, ikisinin de tek başına sığmadığı 512 baytlık bir isteği karşılar; çift serbest bırakma ve `NULL` yok sayılır ve bir sonraki tahsis yine başarılı olur |
| Kendi GDT'miz yoktu - IDT'nin sabit kodlanmış seçicileri yalnızca önyükleyicinin tablosu aynı segmentleri tanımladığı sürece çalışıyordu | `sgdt` artık çekirdeğin kendi tablosunu bildirir (limit 39, taban `gdt.c`'nin statik dizisi içinde) ve istisnalar ile IRQ'lar onun üzerinde çalışır |
| `get_char()` kesmeler kapalıyken ve tampon boşken sonsuza kadar dönüyordu | çağıranı askıya almak yerine hemen **0** döndürür |

Ayrıca düzeltildi: 21, 29 ve 30 numaralı vektörler için eksik hata kodu stub'ları (`isr21` artık yalnızca vektörü iter, disassembly ile doğrulanmıştır), `pit_sleep_ms()` içindeki bayat yorum ve bu belgenin 1, 3 ve 4. bölümlerindeki bayat satırlar. 2. bölümde açıklanan depo kökü `Makefile` düzen sorunu hâlâ açıktır.

## 6. Önerilen başlangıç noktası

Amacınız mümkün olduğunca çabuk önyüklenebilir bir imaj elde etmekse:

1. Multiboot başlıklı ve `_start` içeren `Boot/boot.asm` dosyasını yazın, ayrıca `Boot/grub/grub.cfg`. Bu, kalan tek bağlama anı engelleyicisidir.
2. `vga_init()`, `pit_init(1000)`, `sti()` çağıran ve bir şeyler yazdıran bir `kernel_main()` yazın.
3. `kernel_main()` içinde tahsis yapan her şeyden önce `heap_init((uint32_t)_heap_start, _heap_end - _heap_start)` çağrısını bağlayın.
4. Yeni BAR keşfi yolunu denemek için önce `pci_init()` ardından `pci_dev_init()` çağırın.
5. Sürüm paketi düzeninden `make` ile derleyin, ardından `make iso` ve `make run` çalıştırın. Depo kökünden `make` şu anda başarısız olur (2. bölüm).
6. Alt sistemleri kademeli olarak ekleyin ve her birinden sonra derlemeyi kontrol edin.

40 kaynağın tamamı tek geçişte derlenir ve sürüm paketi düzeni bağlanır; git çalışma kopyasından hâlâ `Makefile` düzen sorununu hesaba katmanız gerekir.

## 7. Güven notları

- **Derleyici çalıştırılarak doğrulandı:** 40/0 sözdizimi ayrımı, 40/0 nesne derlemesi, uyarı üreten sıfır dosya, sürüm paketi düzeninde temiz bağlama, depo kökündeki `make` hatası, sürüm paketi düzenindeki `make` başarısı ve `_start` / `kernel_main` / `Boot/`'un yokluğu.
- **Çalıştırılarak doğrulandı (QEMU, bu sürüm):** Bu ağaca karşı bağlanmış geçici bir multiboot imajı (kendi `_start`'ı, test edilen koda bağımlı olmaması için port 0xE9 üzerinden raporlama) kesme ve zamanlayıcı bileşenlerini doğrudan denedi. Geçenler: IDT yükleme (`sidt`), çekirdeğin kendi GDT'si (`sgdt` limit 39), `interrupt_init()` öncesi *ve* sonrası yazılım `int` dağıtımı, PIT tik ve EOI sürekliliği (100 ms bekleme → 100 ms ölçüm; 300 ms uyku → tam 300 ms), `#DE` ve gerçek `#GP` çerçeveleri (hatalı `eip` ve `error_code` ikisi de doğru), heap tahsis edici (blok yeniden kullanımı, komşu birleştirme, çift serbest bırakma ve `NULL` yok sayılır), kesmeler kapalıyken `get_char()`, `yield()`/`task_sleep()` round-robin ve seri TX. Düzeltmelerden önce başarısız olup sonra geçenler: baş düğümün `task_remove()`'u, `kernel_panic()`'in sistemi dondurması, init öncesi işleyici kaydı, hata kodlu bir vektöre `int` (83.439 döküm satırı → son test satırı 42, çerçeve onarıldı ve kontrol geri döndü) ve `get_char()` askıda kalması - her birinin kanıtı 5. bölümdedir.
- **Çalıştırılarak doğrulandı (daha önce):** KernelAPI dağıtım yolu, sahte (stub) çekirdek işlevleriyle kullanılan geçici bir multiboot test imajı altında `qemu-system-i386` üzerinde çalıştırıldı. 38 denetimin tümü geçti: her sarmalayıcı argümanlarını değişmeden eşleşen stub'a iletti, dönüş değerleri (`kmalloc`, `memset`, `memcpy`, `memcmp`, `strcmp`, `strncmp`, `strlen`, FAT okumaları, `get_char`) iletildi ve geçersiz syscall kimlikleri hâlâ `-1` döndürüyor.
- **Kaynak okunarak doğrulandı:** OFS işaretçi aritmetiği ve tablo kalıcılığı kusurları, FAT önyükleme sektörü taşmaları, `0xDEADBEEF` ve `0xF0000000` sabitleri (şimdi BAR keşfiyle değiştirildi), `0x0E` sürücü seçim sözcüğü, `task_sleep()` birim uyuşmazlığı ve syscall argüman uyuşmazlığı.
- **Doğrulanmadı:** gerçek donanımda çalışma zamanı davranışı. PCI, ağ, ATA, FAT ve OFS değişiklikleri hiç donanıma dokunmamıştır; bu nedenle BAR değerleri, zaman aşımları ve disk biçimleri doğrulanmamıştır. QEMU test aracı bu deponun dışında yaşar, bu yüzden buradaki hiçbir şey henüz `make test` ile tekrarlanabilir değildir.

---

[← Çekirdek API](08-kernel-api.md) | [Belge Dizini](README.md) | [Sonraki: Katkıda Bulunma →](10-contributing.md)
