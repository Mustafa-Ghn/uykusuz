# Güvenlik incelemesi

Bu rapor Uykusuz'un ne yaptığını ve neye dokunduğunu inceler: yetkileri,
kalıcı bileşenleri, ağ davranışını, tuttuğu verileri ve diğer uygulamalara
etkisini. Amaç, uygulamanın saldırgan bir davranış içerip içermediğini ve
kullanıcı verisini dışarı aktarıp aktarmadığını görmektir.

- **Tarih:** 2026-10-20
- **İncelenen kaynak:** `main` dalında `e242782` (2026-10-19); sonraki
  değişiklikler [Sonraki değişiklikler](#sonraki-değişiklikler) bölümünde
  ayrıca incelendi.
- **İncelenen derlemeler:** aynı commit'ten Release iş akışıyla üretilen
  gecelik derleme (`nightly-20261019-e24278258445`) ve bu depodan kaynak
  koddan alınan derleme.

## Sonuç

**Kötü amaçlı kod, veri sızdırma, gizli ağ trafiği ya da yapay zekâ ajanlarına
yönelik prompt injection bulunmadı.** Uygulama yalnızca anlattığı işi yapıyor:
uykuyu zamanlı olarak engelliyor, kapak kapalıyken seçilen uygulamaları
donduruyor, ekranı karartıp sesi kapatıyor, Wi-Fi düşerse hotspot'a geçiyor ve
Claude Code çalışırken oturumu kendiliğinden açıp kapatıyor.

## Yöntem

1. **Kaynak kod satır satır okundu.** Swift kaynaklarının tamamı (`Sources/`),
   kurulum, kaldırma ve kurtarma betikleri (`scripts/`), CI iş akışları
   (`.github/`), kodlama ajanlarına yönelik talimatlar (`skills/`) ve testler
   dört ayrı incelemede gözden geçirildi.
2. **Derleme REA ile statik olarak analiz edildi.** REA,
   [morluto/rea](https://github.com/morluto/rea) projesinin `rea-agents` 6.7.0
   npm paketidir; paketin kayıt imzaları ve provenance kaydı doğrulandı.
   Kullanılan komutlar: `inspect-artifact`, `inspect-macho`, `inspect-plist`,
   `inspect-signature`, `list-architectures`, `trace-dylib-resolution`.
3. **Derlemenin kaynağı doğrulandı.** Zip'in SHA-256 özeti tuttu. GitHub
   derleme kanıtı (`gh attestation verify`), zip'in bu commit'ten
   `release.yml` iş akışıyla üretildiğini doğruladı.
4. **Kaynak koddan alınan derleme** REA ile gecelik derlemeyle karşılaştırıldı
   (aşağıda).

## Bulgular

### Ağ

- **Kendiliğinden hiçbir ağ isteği yapılmaz.** İncelenen sürümdeki tek dış
  istek, Ayarlar'daki "Güncellemeleri Denetle" düğmesine basıldığında
  `api.github.com` üzerinden sürüm listesini okuyan iki GET isteğiydi; bu düğme
  ve istekler kaldırıldı. 0.3.0 ile eklenen tek istek isteğe bağlı "Sen yokken"
  özetidir ve yalnızca kullanıcı bir Claude API anahtarı kaydettiyse yapılır
  ([Sonraki değişiklikler](#sonraki-değişiklikler)). Kaynakta `URLSession` ve
  `URLRequest` yalnızca `ClaudeSummaryClient.swift`, defterin
  `MacAdvisor.swift` dosyasında, 0.27.0'dan beri yanıt özetinin
  `ReplySummaryClient.swift`, 0.29.0'dan beri iPhone mesajının
  `AlertWriter.swift` dosyasında kullanılır; tek adres
  `https://api.anthropic.com/v1/messages`'tır. Defter (0.15.0), anahtar kayıtlıysa
  ve Ayarlar'da açıksa kullanıcı Mac'in başındayken iki saatte bir kendiliğinden
  bir istek gönderir. `NWConnection` yalnızca `ClaudeOutageResume.swift`
  dosyasındaki ağ denetiminde kullanılır (0.16.0): Claude'un API sunucusuna
  açılan ve üzerinden veri gönderilmeyen bir TCP bağlantısı. 0.25.0'dan beri
  `DeepSeekBalance.swift` de `URLSession` kullanır: DeepSeek Harness komut
  satırında çalışırken `https://api.deepseek.com/user/balance` adresine
  Harness'ın kendi anahtarıyla bakiye isteği ([Sonraki değişiklikler](#sonraki-değişiklikler)).
- `NWPathMonitor` yalnızca Wi-Fi bağlantısının durumunu izler, ağ trafiği
  oluşturmaz.
- Betiklerde `curl`, `wget`, `nc`, `ssh` ya da indirilen bir içeriği çalıştırma
  yoktur.

### Yetki (`sudo`)

`/etc/sudoers.d/uykusuz` dosyası tam olarak şu dört komuta izin verir, joker
karakter yoktur:

```text
/usr/bin/pmset -a disablesleep 1
/usr/bin/pmset -a disablesleep 0
/usr/bin/pmset -b lowpowermode 1
/usr/bin/pmset -b lowpowermode 0
```

Kural `visudo -cf` ile doğrulanır ve root'a ait, salt okunur olarak kurulur.
Root olarak çalışan başka bir şey yoktur.

### Kalıcılık

- **LaunchAgent:** Kullanıcı düzeyinde tek bir LaunchAgent kurulur
  (`com.mustafaghn.uykusuz.backstop`). Girişte ve her 60 saniyede bir çalışır.
  Önce uygulamanın imzasını sabitlenmiş cdhash'e karşı
  `codesign --verify --strict` ile doğrular, ardından paketin içindeki mühürlü
  `backstop.sh` betiğini çalıştırır.
- **Olmayanlar:** LaunchDaemon, cron, kabuk profili değişikliği ya da
  `/Library` altına yazma yoktur.

### Veri

- **Ayarlar ve kayıtlar:** Ayarlar ve geri alma kayıtları
  `~/Library/Application Support/Uykusuz/` altında tutulur. Dosyalar 0600,
  klasörler 0700 izinlidir.
- **Günlükler:** Günlükler `~/Library/Logs/Uykusuz/` altındadır. Wi-Fi adı
  (SSID), uygulama adları ve aygıt adları burada açık metin olarak durur ama
  bilgisayardan çıkmaz.
- **Hotspot parolası:** Giriş Anahtar Zinciri'nde tek bir kayıt olarak
  saklanır (servis `uykusuz-hotspot`). Hiçbir zaman günlüğe yazılmaz ve komut
  satırına geçirilmez. Uygulama başka Anahtar Zinciri kayıtlarını okumaz.
  `--set-hotspot-password` ve `--set-api-key` (0.22.0) değeri yankısız olarak
  yalnızca `/dev/tty`'den okur; terminali olmayan bir süreçte hiçbir şey
  kaydetmez.
  Telefonun kendisinin verdiği parola (0.17.0) günlüğe yazılmaz. 0.23.0'dan
  beri o parolayla yapılan katılma başarılı olursa parola, Ayarlar'daki
  hotspot ağ adının hesabına, aynı `uykusuz-hotspot` kaydına yazılır; kayıtlı
  parola aynıysa dokunulmaz, farklıysa yenisiyle değiştirilir.
- **Konum izni:** Yalnızca macOS'un Wi-Fi adlarını gösterebilmesi için
  istenir. Konum verisi okunmaz ya da saklanmaz.
- **Ekran kaydı izni (0.12.0):** Yalnızca kullanıcı bir alan çizip dinlemek
  istediğinde ve okunan kelimenin ekranda işaretlenmesi için gerekir. Ekrana yalnızca
  kullanıcının başlattığı bir okuma sırasında bakılır; ayrıntılar aşağıda "Seçilen
  alanı dinleme" ve "Okunan kelimeyi ekranda işaretleme" maddelerindedir. İzin
  imzaya bağlı olduğu için yeni bir kurulumun ilk açılışında uygulama
  `tccutil reset ScreenCapture com.mustafaghn.uykusuz` ile yalnızca kendi eski
  kaydını siler (0.14.1); başka bir uygulamanın iznine dokunmaz.
- **Okunmayan veriler:** Pano, başka uygulamalara yazılanlar, tarayıcı geçmişi
  ya da sekmeleri, SSH anahtarları ve kabuk geçmişi okunmaz. Ekran içeriği yalnızca
  kullanıcının başlattığı bir okuma sırasında okunur ve bellekte kalır (0.12.0, 0.13.0).

### Diğer uygulamalar

- **Dondurma:** `SIGSTOP`/`SIGCONT` sinyalleri yalnızca dondurma listesindeki
  uygulamalara (varsayılan olarak WhatsApp, Word, Excel ve ParaView) ve
  "diğer tüm uygulamaları dondur" açıkken diğer Dock uygulamalarına gönderilir.
  Her süreç, başlangıç zamanı ve önyükleme oturumuyla doğrulanır. Apple
  uygulamaları, ajan uygulamaları, parola yöneticileri ve yerleşik olarak
  korunan uygulamalar hiçbir zaman otomatik olarak dondurulmaz.
- **Docker kuralı:** İsteğe bağlıdır ve varsayılan olarak kapalıdır. Açıkken
  Docker Desktop boştaysa kapak kapanınca `SIGSTOP` ile duraklatılır. Boşta olup
  olmadığını anlamak için iki kez Docker Desktop'ın kendi soketi üzerinden
  `docker ps -q` çalıştırılır, süreç tablosuna bakılır ve kullanıcının `docker`,
  `docker-buildx` ve `docker-compose` süreçlerinin argümanları okunur (0.9.3).
  Argümanlar saklanmaz; günlüğe yalnızca `docker build` gibi komutun adı yazılır.
  Yeni izin, ağ isteği, `sudo` komutu ya da kalıcı bileşen eklemez. Süreç tablosu
  ya da bir docker sürecinin argümanları okunamazsa Docker duraklatılmaz.
- **Ajanlar için App Nap:** İsteğe bağlıdır ve varsayılan olarak kapalıdır.
  Açılırsa ajan uygulamalarının `NSAppSleepDisabled` tercihini yazar, oturum
  sonunda eski değeri geri koyar.
- **tmux dürtmesi:** İsteğe bağlıdır ve varsayılan olarak kapalıdır. Yalnızca
  sizin `@uykusuz-nudge on` ile işaretlediğiniz bölmelere sabit `continue`
  kelimesini yazar.
- **Tarayıcıyı yeniden başlatma:** Yalnızca menüden seçip onay verdiğinizde
  çalışır. Tarayıcının yalnızca komut satırı bayraklarını okur; sekmelerine ya
  da geçmişine bakmaz.
- **Özel Apple API'leri:** Ekran ve klavye parlaklığı için DisplayServices ve
  CoreBrightness, sabit sistem yollarından `dlopen` ile yüklenir. Bunların
  dışında dışarıdan kod yüklenmez.

### REA bulguları (gecelik derleme)

- **İmza:** Ad-hoc imzalıdır (Team ID yok). Entitlement ve hardened runtime
  yoktur.
- **Mimari:** Yalnızca arm64. Minimum sistem macOS 26.0, SDK 26.5.
- **Bağımlılıklar:** 39 dinamik kütüphanenin tamamı `/System/Library` ya da
  `/usr/lib` altındaki Apple kütüphaneleridir. Üçüncü taraf framework ya da
  `@rpath` kütüphanesi yoktur.
- **Ağ ile ilgili importlar:** Yalnızca `NSURLSession` (o zamanki güncelleme
  denetimi) ve `NWPathMonitor` vardır. Soket, `NWConnection` ya da
  `posix_spawn` yoktur.
- **Gömülü adresler:** Yalnızca güncelleme denetiminin kullandığı üç GitHub
  adresi vardı; denetimle birlikte kaldırıldılar.
- **Info.plist:** Kaynaktaki dosyayla aynıdır.
- **Paket içeriği:** Program, `Info.plist`, `Resources/AppIcon.icns` ve
  `Resources/backstop.sh`. Yardımcı araç, XPC hizmeti ya da ayrıcalıklı
  yardımcı yoktur.

### REA karşılaştırması (kaynaktan alınan derleme)

Kaynak `scripts/build-app.sh` ile derlendi ve aynı REA komutlarıyla gecelik
derlemeyle karşılaştırıldı.

- **Hassas importlar birebir aynı.** Süreç ve sinyal (`libSystem`), Anahtar
  Zinciri ve imza (`Security`), güç (`IOKit`), `Network`, Wi-Fi (`CoreWLAN`),
  konum, giriş öğesi, bildirim, ses (`CoreAudio`) ve `AppKit` importlarında
  fark yok.
- **Paket yapısı ve imza türü aynı:** Ad-hoc imza, entitlement yok.
- **`Info.plist` farkı yalnızca yerelleştirme:** `CFBundleDevelopmentRegion = tr`
  ve konum izni metni Türkçe.
- **Diğer farklar derleyiciden kaynaklanıyor:** Yerel SDK `NSURLSession`'ı ayrı
  `CFNetwork` kütüphanesi yerine `Foundation` üzerinden bağlıyor ve birkaç
  SwiftUI sembolü farklı. Yeni bir yetenek ya da kütüphane eklenmedi.

Kurulumda derleme makinenizde yeniden alındığı için cdhash her derlemede
farklı olur.

## Sonraki değişiklikler

İncelenen commit'ten sonra eklenen özellikler, aşağıdaki isteğe bağlı "Sen
yokken" özeti ve iPhone'a iMessage dışında yereldir ve ağ isteği yapmaz. Yeni
bir `sudo` komutu ya da kalıcı bileşen eklenmedi; tek yeni izin, iMessage için
macOS'un sorduğu Otomasyon (Mesajlar) iznidir.

- **Otomatik oturum:** Güç kilitlerini IOKit üzerinden yalnızca okur
  (`IOPMCopyAssertionsByProcess`).
- **Tur ve bekleme algılaması (0.21.0):** ChatGPT oturum dosyalarında (`~/.codex/sessions/**/*.jsonl`) yalnızca tur başlangıcı, tur bitişi ve araç çağrısı satırlarının türünü, çağrı kimliğini ve zamanını okur; DeepSeek Harness'ın açık oturumlarının durum dosyasından (`~/.dsh/storages/session_projcache/sessions/<oturum>.json`) yalnızca turun açık olup olmadığını ve yanıtsız çağrıların zamanını alır. Konuşma, komut ve çıktı içeriği okunmaz; hiçbir şey yazılmaz, saklanmaz ya da günlüğe geçmez. Yeni izin, ağ isteği, `sudo` komutu ya da kalıcı bileşen eklemez.
- **ChatGPT (Codex) algılaması (0.19.0):** Süreç tablosunda `codex` adlı süreci arar ve süreç ağacının işlemci süresini ölçer. Böyle bir süreç varken `~/.codex/sessions` altındaki `.jsonl` dosyalarının yalnızca değişme zamanına bakar; içerik okunmaz, hiçbir şey yazılmaz ya da saklanmaz. Yeni izin, ağ isteği, `sudo` komutu ya da kalıcı bileşen eklemez.
- **ChatGPT kota halkası (0.30.0):** Ayarlar'da açıksa (varsayılan), ChatGPT oturum dosyalarında (`~/.codex/sessions/**/*.jsonl`) zaten okunan satırlar arasında her turun sonundaki `token_count` satırından yalnızca `rate_limits` nesnesinin sayıları (kullanılan yüzde, sınırın süresi, yenilenme zamanı, sınıra ulaşıldı mı) okunur ve yalnızca bellekte tutulur. Ağ isteği yapılmaz, `~/.codex/auth.json` okunmaz, hiçbir şey diske yazılmaz.
- **DeepSeek bakiyesi (0.25.0):** Ayarlar'da açıksa (varsayılan) ve DeepSeek Harness bir komut satırı ajanı olarak çalışırken (ajan sürecinin argümanlarında `dsh-desktop-host/lib/cli.js` geçer), Harness'ın `~/.dsh/deepseek-api-key` dosyasındaki anahtarı okunur ve `https://api.deepseek.com/user/balance` adresine geçici (`ephemeral`) bir oturumla çerezsiz bir HTTPS GET isteği gönderilir: çalışma sürerken 5 dakikada bir, bakiye bittiyse yüklenene kadar 15 dakikada bir. İstekte yalnızca `Authorization` başlığındaki anahtar vardır; anahtar saklanmaz ve günlüğe yazılmaz. Yanıttan yalnızca para birimi, toplam bakiye ve `is_available` okunur. Halkanın ölçeği (son yüklenen tutar, son okunan ve görülen en yüksek bakiye) ve verilen uyarılar uygulama destek klasöründeki 0600 izinli `deepseek-bakiye.json` dosyasına yazılır. 401/403 yanıtından sonra altı saat istek yapılmaz. Anahtar dosyası yoksa hiçbir şey okunmaz ve gönderilmez. Yeni izin, `sudo` komutu ya da kalıcı bileşen eklemez.
- **DeepSeek Harness algılaması (0.18.0):** Süreç tablosuna bakar; adı DeepSeek Harness, `node` ya da `dsh` olan süreçlerin argümanlarını bir kez okur ve ajan süreçlerinin işlemci süresini ölçer. Böyle bir süreç varken `~/.dsh/sessions` altındaki dosyaların yalnızca değişme zamanına bakar; içerik okunmaz, hiçbir şey yazılmaz ya da saklanmaz. 0.18.1'den beri ajan sürecinin açık tuttuğu dosyaların yollarını da okur (`proc_pidinfo`); kapak kapanırken boştaki uygulamayı dondurmak için. Yeni izin, ağ isteği, `sudo` komutu ya da kalıcı bileşen eklemez.
- **Claude Code hook'ları:** İsteğe bağlıdır ve kullanıcı Ayarlar'dan kurar.
  `~/.claude/settings.json` dosyasına hiçbir çıktı vermeyen ve hep başarılı
  dönen bir komut ekler; dosyanın eski hâli yedeklenir. Komut, uygulama destek
  klasörüne oturum başına 0600 izinli bir işaret dosyası yazar ya da onu
  siler. Bash komutlarını ve iş yapıp yapmadıklarını algılamak için yalnızca
  kullanıcının kendi süreçlerinin adları, argümanları ve işlemci süreleri
  okunur.
- **Sesli uyarı:** `/usr/bin/say` ile konuşur; metin tek bir argüman olarak,
  `--` ayıracından sonra verilir. Ses, kurulu sesler arasından seçilen en iyi
  Türkçe sestir (0.4.0); ses listesi yalnızca okunur.
- **Kod modu ve boşta siyah ekran:** Parlaklığı mevcut ekran ve klavye
  arayüzleriyle değiştirir. Yalnızca son girdiden geçen süre okunur
  (`CGEventSource.secondsSinceLastEventType`); bunun için tuş vuruşları
  okunmaz, sahte tuş ya da olay gönderilmez. Video oynarken kararmamak için
  diğer uygulamaların ekranı açık tutan güç kilitleri yalnızca okunur
  (`IOPMCopyAssertionsByProcess`, 0.7.5).
- **Kurtarma ajanının başlangıcı:** Ajan `/bin/sh` yerine uygulamanın kendi
  programıyla başlar (`--backstop-agent`); böylece Sistem Ayarları öğeyi
  Uykusuz olarak gösterir. Program hemen aynı `/bin/sh` doğrulama komutunu
  çalıştırır. Fark, doğrulamadan önce paketin içindeki kodun çalışmasıdır;
  paketi yeniden imzalayabilen biri ajan dosyasını da değiştirebildiği için
  pratik bir koruma kaybı yoktur.
- **Claude yanıt beklerken (0.3.0):** Hook'lara onay penceresi, soru, plan
  onayı, reddedilen izin, hata veren araç ve API hatasıyla biten tur olayları
  eklendi. Komut yine hiçbir çıktı vermez ve hep başarılı döner; bu yüzden bir
  izne yanıt vermez. İşaret dosyasına yalnızca bekleme zamanı eklenir. Uygulama
  açılışta, kullanıcının daha önce kurduğu hook'lara eksik olayları ekler; hiç
  kurulmamışsa dokunmaz.
- **Sen yokken özeti (0.3.0):** Kapak ya da kilit açılınca (0.7.4) `~/.claude/projects` altındaki
  Claude Code kayıtlarını yalnızca okur; oturum başlığı, araç sayıları,
  düzenlenen dosyaların adları, komut açıklamaları ve Claude'un son
  mesajlarının sonu dışında hiçbir şey alınmaz. Anahtar kayıtlı değilse özet
  yerelde yazılır. Anahtar kayıtlıysa bu metin, `URLSession` ile önbelleksiz ve
  çerezsiz tek bir HTTPS isteğiyle `api.anthropic.com`'a gönderilir. Anahtar
  giriş Anahtar Zinciri'nde, okunması istem açmayan bir kayıtta tutulur;
  config.json'a ve günlüğe yazılmaz.
- **Defter (0.15.0):** Anahtar kayıtlıysa ve Ayarlar > Defter açıksa, kullanıcı
  Mac'in başındayken iki saatte bir ve kullanıcı yanıt yazınca
  `api.anthropic.com`'a birer istek gider. İstekte simülatör, kapsayıcı ve
  uygulama adlarıyla bellek, işlemci, takas, pil, ısı ve disk sayıları, defterin
  son kayıtları ve notlar bulunur; pencere başlıkları, dosya adları, yollar ve komut
  satırları bulunmaz. Bir simülatörün kullanımda olup olmadığı, son altı saatte
  yazılmış Claude Code kayıtlarının son 2 MB'ında ve süreç argümanlarında UDID'si
  aranarak anlaşılır (0.15.3); kullanımdaki bir simülatör kapatılmak üzere
  önerilemez. Yanıt yapılandırılmış JSON'dur ve hiçbir komut çalıştırmaz;
  Uykusuz yalnızca kendi önerdiği tek işi kullanıcı onaylayınca yapar
  (`xcrun simctl shutdown`, `NSRunningApplication.terminate`, `docker stop`). Hedef
  o anki okumadan alınır; UDID ve kapsayıcı kimliğinin biçimi denetlenir,
  terminaller, ajanların çalıştığı uygulamalar (Claude, Codex, kod düzenleyicileri)
  ve Uykusuz önerilemez. Defter `defter.json` dosyasında,
  sahibine özel izinlerle tutulur. Yeni izin ya da kalıcı bileşen yoktur.
- **Claude'un yanıtını dinleme (0.8.0; 0.10.0'dan beri yalnızca istek üzerine):**
  Yalnızca kullanıcı ⌃⌥D kısayoluna ya da menüdeki öğeye basınca çalışır.
  Claude uygulamasının `claude-code-sessions` kayıtlarından yalnızca `lastFocusedAt`
  ve `cliSessionId`, o oturumun `~/.claude/projects` kaydının son 8 MB'ından da
  başlık, klasör adı ve son mesaj alınır; dosyalar yalnızca okunur. Metin diske ve
  günlüğe yazılmaz, ağa gitmez ve bu Mac'te okunur (aşağıda "Doğal Türkçe ses"). Kısayol
  `RegisterEventHotKey` ile kaydedilir: sistem yalnızca bu birleşim basılınca haber
  verir, başka tuş görülmez, Erişilebilirlik ya da Girdi İzleme izni gerekmez.
  0.8.0 ile 0.9.x'in `Stop` hook'una eklediği, yanıtı geçici olarak `claude-replies`
  klasörüne yazan yol kaldırıldı; uygulama açılışta bu klasörden kalanı siler. Yeni
  izin, ağ isteği ya da kalıcı bileşen yoktur.
- **Onay bekleyen planı dinleme (0.14.0):** Claude'un son mesajı bir planı onaya
  sunuyorsa (`ExitPlanMode`) ve bu çağrıya henüz yanıt verilmemişse ⌃⌥D son mesaj
  yerine planı okur. Çağrıdaki `planFilePath` `~/.claude/plans` klasöründe en çok
  1 MB'lık bir `.md` dosyasını gösteriyorsa plan o dosyadan, değilse kayıttaki
  plan metninden alınır; başka bir dosya açılmaz. Dosya yalnızca okunur, metin
  diske ve günlüğe yazılmaz (günlüğe yalnızca karakter sayısı yazılır), ağa
  gitmez. Yeni izin, ağ isteği ya da kalıcı bileşen yoktur.
- **Yanıt bekleyen soruyu dinleme (0.24.0):** Claude'un son mesajı bir soru
  soruyorsa (`AskUserQuestion`) ve bu çağrıya henüz yanıt verilmemişse ⌃⌥D son
  mesaj yerine kayıttaki soru ve seçenek metinlerini okur. Hiçbir dosya açılmaz;
  metin diske ve günlüğe yazılmaz, ağa gitmez. Yeni izin, ağ isteği ya da kalıcı
  bileşen yoktur.
- **Başlatılan oturumun sorusunu dinleme (0.31.1):** Öndeki sohbetin
  başlattığı oturumların kaydında (`spawnedFrom`) yanıt bekleyen bir soru ya da
  plan varsa ⌃⌥D onu okur. Yalnızca o oturumların kayıt dosyası okunur; yeni
  izin, ağ isteği ya da kalıcı bileşen yoktur.
- **Okurken arka plandaki sesi duraklatma (0.33.0):** Uykusuz sesli okumaya
  başlarken CoreAudio'nun süreç listesinden yalnızca hangi süreçlerin ses
  çıkışının çalıştığını ve paket kimliklerini okur; bir uygulama ya da onun
  yardımcısı ses çalıyorsa MediaRemote'un (özel çerçeve, `dlopen`) duraklat
  komutunu, okuma penceresi kapanınca oynat komutunu gönderir. Komutlar geçiş
  değildir; macOS'in medya oynatan saydığı uygulamaya gider. Yeni izin, ağ
  isteği, `sudo` komutu ya da kalıcı bileşen yoktur; Ayarlar'dan kapatılabilir.
- **iPhone'a Anımsatıcılar'la haber (0.32.0):** iPhone'a haber vermenin
  varsayılan yolu artık Anımsatıcılar'dır: EventKit ile "Uykusuz" listesine bir
  dakika sonra çalan bir anımsatıcı eklenir, iCloud onu telefona taşır. Yeni izin
  Anımsatıcılar'a tam erişimdir (`NSRemindersFullAccessUsageDescription`), ilk
  bildirimde sorulur; Uykusuz yalnızca kendi listesini okur ve yalnızca
  `uykusuz://alert` işaretli, bir günden eski anımsatıcıları siler. Uykusuz'un
  kendi ağ isteği, `sudo` komutu ya da kalıcı bileşen yoktur; iMessage yolu
  seçilebilir olarak kalır.
- **Chat sekmesini dinleme (0.26.0):** Claude uygulamasında Chat sekmesi açıksa
  ⌃⌥D son mesajı macOS Erişilebilirlik arayüzüyle Claude penceresinden okur. Bu
  sürümle gelen yeni izin budur: Erişilebilirlik, yalnızca kullanıcı Ayarlar'daki
  düğmeye basınca istenir, verilmezse ⌃⌥D eskisi gibi yalnızca Claude Code'u okur.
  Kısayola basılınca yalnızca `com.anthropic.claudefordesktop` uygulamasının ana
  penceresi için `AXManualAccessibility` açılır, ağaç okunur ve iş bitince yeniden
  kapatılır; açık sekme sayfa başlığından (" - Claude Code" / " - Claude"),
  sohbetin adı ve "Claude responded" başlıklı son mesajın paragrafları, listeleri
  ve başlıkları alınır. Araç kartları, saat, kaynak etiketleri ve düğmeler alınmaz.
  Hiçbir öğeye tıklanmaz, değer yazılmaz, olay gönderilmez. Metin diske ve günlüğe
  yazılmaz, ağa gitmez. Yeni kurulumun ilk açılışında Ekran Kaydı izniyle birlikte
  `tccutil reset Accessibility com.mustafaghn.uykusuz` çalışır; yalnızca Uykusuz'un
  kaydı silinir.
- **Yanıtın özeti (0.27.0):** ⌃⌥D penceresindeki Özet düğmesi yalnızca Anahtar
  Zinciri'ndeki Claude API anahtarı okunabiliyorsa basılabilir; basılınca
  `api.anthropic.com/v1/messages`'a Ayarlar'da seçilen model ve eforla
  (varsayılan `claude-opus-5-5` ve `max`, 0.28.0'dan beri seçilebilir) tek bir
  HTTPS isteği gider (`ReplySummaryClient.swift`, çerezsiz `ephemeral` oturum,
  `fallbacks: "default"`). Kendiliğinden istek yapılmaz. İstek, oturumun
  `~/.claude/projects` kaydının son 8 MB'ından son turu alır (`ClaudeTurn.swift`):
  kullanıcının son mesajı (`<system-reminder>` çıkarılmış), Claude'un metin
  blokları, `Bash` açıklamaları, değiştirilen dosyaların yalnızca adı, soru ve
  plan metinleri, diğer araçların adı. Komut satırları, araç sonuçları, dosya
  içerikleri, düşünme blokları ve alt ajan kayıtları gönderilmez; istek en çok
  60.000 karakterdir. Chat sekmesi yanıtında yalnızca o mesaj gider. Dökümdeki
  talimatların uygulanmaması sistem isteminde söylenir ve yanıt yalnızca üç alanlı
  bir JSON şemasıyla alınır; model eylem yapamaz, yalnızca okunacak metin üretir.
  Özet diske yazılmaz, günlüğe yalnızca madde sayıları yazılır. Yeni izin ya da
  kalıcı bileşen yoktur.
- **iPhone mesajının kararı (0.29.0):** iMessage için Claude'a artık son üç saatin
  dökümü değil, o oturumun son turu gönderilir (`ClaudeTurn`, yanıt özetiyle aynı
  alanlar) ve yanıt `send`, `kind`, `text` alanlı bir JSON şemasıyla alınır
  (`AlertWriter.swift`). Model yalnızca mesajın gidip gitmeyeceğine ve metnine
  karar verir. Arka planda süren iş, kaydın son 8 MB'ındaki arka plan araç
  çağrılarından ve `<task-notification>` kayıtlarından sayılır
  (`ClaudeBackgroundWork`); kayıt yalnızca okunur. Uzakta sayılmak için
  dokunulmadan geçmesi gereken süre 2 dakikadan 10 dakikaya çıktı. Yeni izin ya
  da kalıcı bileşen yoktur. Depoya `scripts/release.sh` ve `.githooks/pre-push`
  eklendi: yalnızca geliştiricinin çalışma kopyasında çalışırlar, uygulamaya
  girmezler.
- **Yan sohbet yalnızca ekrandayken (0.20.1):** Odaktaki Claude sohbeti bir yan
  sohbetse (`spawnedFrom.sideSession`) ⌃⌥D basışta ekranın tek bir görüntüsüne
  bakar. Bunun için kayıtlardan ayrıca `sessionId` ve `spawnedFrom` alanları
  okunur; yan sohbetin yazısı ekranda yoksa açıldığı sohbeti okur. Ekran kaydı
  izni yoksa ekrana bakılmaz. Görüntü yalnızca bellekte kalır, yazı bu Mac'te
  tanınır; diske, günlüğe ya da ağa bir şey gitmez. Odaktaki sohbet yan sohbet
  değilse ekrana bakılmaz. Yeni izin, ağ isteği ya da kalıcı bileşen yoktur.
- **Doğal Türkçe ses (0.11.0):** Uyarıları, özeti ve Claude'un yanıtını paketteki
  `Contents/Resources/Voice` klasöründen yüklenen konuşma modeli okur; imzanın mührü
  bu dosyaları da kapsar. Model Core ML ile yalnızca işlemcide çalışır. Sayı ve tarih
  kuralları (`trnorm.js`) JavaScriptCore bağlamında, dosya ve ağ erişimi olmadan
  çalışır; kurallara yalnızca okunacak cümle verilir. `Package.swift` yine dış
  bağımlılık içermez. Model okuma başlayınca yüklenir, okuma bittikten 30 saniye sonra
  bellekten çıkar. `AVAudioEngine` yalnızca çıkış için kullanılır; giriş düğümüne
  dokunulmadığı için mikrofon izni istenmez. Metin ve ses diske ya da günlüğe yazılmaz.
  Çalışamazsa `say` ve `AVSpeechSynthesizer` devreye girer. Yeni izin, ağ isteği,
  `sudo` komutu ya da kalıcı bileşen yoktur. Bileşenlerin lisansları
  `Resources/Voice/NOTICE.md` dosyasındadır.
- **Seçilen alanı dinleme (0.12.0):** Yalnızca kullanıcı ⌃⌥S kısayoluna ya da
  menüdeki öğeye basıp fareyle bir alan çizince çalışır. Yeni izin: macOS ekran kaydı
  (`CGRequestScreenCaptureAccess`); izin yoksa çizim açılmaz. Çizim bitince
  `SCScreenshotManager` ile yalnızca çizilen dikdörtgenin tek bir görüntüsü alınır,
  uygulamanın kendi pencereleri süzgeçle dışarıda bırakılır ve sürekli bir yakalama
  akışı açılmaz. Görüntü bellekte kalır, yazıyı Vision (`RecognizeDocumentsRequest`) bu
  Mac'te tanır. Görüntü ve yazı diske ve günlüğe yazılmaz, ağa gitmez; okuma doğal
  sesle ya da Mac'in sesiyle yerelde yapılır. Kısayol `RegisterEventHotKey` ile
  kaydedilir, başka tuş görülmez; her kısayolun işleyicisi yalnızca kendi kimliğine
  yanıt verir. Yeni ağ isteği, `sudo` komutu ya da kalıcı bileşen yoktur.
- **Okunan kelimeyi ekranda işaretleme (0.13.0):** Varsayılan olarak açıktır, Ayarlar'dan
  kapatılır. Yalnızca kullanıcının başlattığı bir yanıt ya da alan okuması için, okuma
  penceresi açıkken çalışır; izin yoksa ekrana bakılmaz. Okuma başlayınca, okuma
  sürerken iki saniyede bir ve kaydırma ya da tıklamadan sonra `SCScreenshotManager` ile
  ekranın tek bir görüntüsü alınır, uygulamanın kendi pencereleri süzgeçle dışarıda
  bırakılır, sürekli yakalama akışı açılmaz. Kelimeler ve yerleri Vision'ın hızlı metin
  tanımasıyla bu Mac'te bulunur. Görüntü ve kelimeler bellekte kalır, diske ve günlüğe
  yazılmaz, ağa gitmez. İşaret, tıklama almayan ayrı bir saydam penceredir; başka
  uygulamanın penceresine dokunulmaz, tuş ya da olay gönderilmez, Erişilebilirlik izni
  istenmez. Okuma penceresi açıkken `NSEvent.addGlobalMonitorForEvents` yalnızca kaydırma
  ve sol düğmeyi bırakma olaylarını dinler; olayların yalnızca olduğu kullanılır, tuşlar
  görülmez. Yeni izin, ağ isteği, `sudo` komutu ya da kalıcı bileşen yoktur.
- **Bilinen Wi-Fi ağına geri dönüş (0.6.0):** Oturum sürerken hotspot'tayken
  CoreWLAN ile tarar ve bilinen ağ listesinden yalnızca adları ve parolalı olup
  olmadıklarını okur; Wi-Fi parolalarını okumaz ve hiçbir ağa kendisi katılmaz.
  Yalnızca hotspot bağlantısını keser (`disassociate`); parolasız bir ağa
  düşülürse oradan da ayrılıp hotspot'a döner.
- **iPhone'a iMessage (0.7.0):** İsteğe bağlıdır ve varsayılan olarak kapalıdır.
  Kullanıcı uzaktayken bekleyen ya da biten bir Claude oturumu için Mesajlar'a
  `osascript` ile `send` komutu gönderilir; metin ve alıcı argüman olarak verilir,
  betiğe gömülmez. Erişilebilirlik izni ya da tuş taklidi yoktur; macOS ilk
  gönderimde Otomasyon (Mesajlar) iznini sorar. Info.plist'e bunun için
  `NSAppleEventsUsageDescription` eklendi. Anahtar kayıtlıysa mesajı yazmak
  için "Sen yokken" özetindeki alanlar, yalnızca o oturum için, aynı yolla
  `api.anthropic.com`'a gönderilir.
- **Docker mesajları (0.9.0):** Yalnızca iPhone'a iMessage açıkken çalışır ve
  Ayarlar'dan kapatılabilir. 30 saniyede bir süreç tablosuna bakar, kullanıcının
  `docker`, `docker-buildx` ve `docker-compose` süreçlerinin argümanlarını okur
  (saklamaz; mesaja yalnızca `docker build` gibi komutun adı yazılır) ve Docker'ın
  sanal makinesi çalışıyorsa Docker Desktop'ın kendi soketi üzerinden
  `docker stats --no-stream` çalıştırır. Yeni izin, ağ isteği, `sudo` komutu ya da
  kalıcı bileşen eklemez; kapsayıcılara dokunmaz. Mesaj yerelde yazılır, API'ye
  gitmez ve kapsayıcıların adını ve işin süresini içerir.
- **Telefondan yanıt (0.7.0):** İsteğe bağlıdır ve varsayılan olarak kapalıdır.
  Açılınca `~/.claude/settings.json` dosyasının `env` bölümüne Claude Code'un
  `CLAUDE_CLIENT_PRESENCE_FILE` satırı eklenir (dosyanın eski hâli yedeklenir;
  başka bir dosyayı gösteren satıra dokunulmaz) ve kullanıcı Mac'in başındayken
  uygulama destek klasöründe 0600 izinli boş bir dosya tutulur. Kapatınca satır,
  uygulama kapanınca dosya silinir. Ağ isteği yoktur; telefondan gelen yanıtları
  Uykusuz değil Claude'un Remote Control özelliği taşır.
- **Kararmış ekranı kilitleme (0.7.3):** Boşta siyah ekran, ekran karardıktan
  sonra Ayarlar'daki süre boyunca girdi olmazsa oturumu özel login
  çerçevesindeki `SACLockScreenImmediate` ile kilitler; Denetim Merkezi'ndeki
  Ekranı Kilitle de bu çağrıyı kullanır. Çerçeve sabit sistem yolundan `dlopen`
  ile yüklenir; ekran koruyucu başlatılmaz, tuş taklidi yapılmaz.
- **İzin isteklerini otomatik onaylama (0.7.2):** İsteğe bağlıdır ve varsayılan
  olarak kapalıdır. Açıkken `PermissionRequest` hook'u, bir soru
  (`AskUserQuestion`) ya da plan onayı (`ExitPlanMode`) olmayan her izin
  isteğine Claude Code'un okuduğu `"behavior": "allow"` kararını yazar. Bu hook
  bunun için çıktısı atılmadan kurulur (`2>/dev/null || true`); diğer olayların
  hook'ları sessiz kalır. Ayar her istekte config.json'dan okunur; dosya
  okunamazsa ya da Uykusuz yoksa çıktı olmaz ve karar kullanıcıya kalır.
  Claude Code'un deny ve ask kuralları onaylanan bir çağrıya yine uygulanır.
  Etkisi bypass moduna yakındır: Claude'u yönlendiren bir içerik zararlı bir
  komutu onaylatabilir.
- **Hotspot'u telefondan açtırma (0.17.0):** Varsayılan olarak açıktır ve
  Ayarlar'dan kapatılır. Wi-Fi kesintisinde, katılma denemesinden önce özel
  Sharing çerçevesi (`SFRemoteHotspotSession`) sabit sistem yolundan `dlopen`
  ile yüklenir; yakındaki, aynı Apple hesabındaki cihazlar sorulur ve yalnızca
  adı ayardaki hotspot adıyla aynı olan cihazdan hotspot'unu açması istenir
  (adlar kesme işaretinin biçimine bakılmadan karşılaştırılır). Cihazın verdiği
  ağ adı ve parolayla CoreWLAN üzerinden katılınır. Yeni izin, ağ isteği, `sudo`
  komutu ya da kalıcı bileşen yoktur; Bluetooth'u `sharingd` kullanır. Çağrı
  yalnızca macOS 26'da yapılır ve sınıfın dört seçicisi de varsa başlar; yanıt
  bloğunun biçimi (`SFRemoteHotspotInfo`, `NSError`) o sürümde ölçülmüştür.
  Risk: belgelenmemiş bir arayüzdür, bir macOS güncellemesiyle bozulabilir;
  yanlış biçimde gelen bir yanıt uygulamayı çökertebilir, bu yüzden başka
  sürümlerde hiç çağrılmaz. Test çalıştırmaları gerçek cihaz aramaz.
- **Ağ kesintisinden sonra kendiliğinden sürdürme (0.16.0):** Varsayılan olarak
  açıktır ve Ayarlar'dan kapatılır. `StopFailure` hook'u artık arka planda
  çalışır (`asyncRewake`, süre sınırı 24 saat) ve çıkış kodu Claude Code'a
  ulaşır; komut yalnızca Uykusuz 2 ile çıktığında 2, başka her durumda (Uykusuz
  yoksa ya da çökerse de) 0 döndürür. Hook yalnızca Claude Code'un
  `server_error` saydığı ve API sunucusuna ulaşılamayan ya da kayıttaki son
  denemede `isNetworkDown` görülen bir turda bekler; `rate_limit`,
  `billing_error`, `authentication_failed`, `invalid_request` gibi diğer
  hatalarda hemen 0 ile çıkar. Ağ gelince stderr'e sabit bir Türkçe not yazıp 2
  ile çıkar ve Claude Code oturumu o notla uyandırır; nota dışarıdan gelen
  hiçbir metin girmez, hook bir izne yanıt vermez. Ağ denetimi beş saniyede bir
  `api.anthropic.com:443` adresine (oturumun `ANTHROPIC_BASE_URL` değeri bu
  Mac'i göstermiyorsa oraya) açılan ve üzerinden veri gönderilmeyen bir TCP
  bağlantısıdır. Kayıt dosyasının yalnızca `.jsonl` uzantılı olanının son 512
  KB'ı okunur ve oradan yalnızca son denemenin ağ durumu alınır. Bekleme
  sırasında oturumun işaret dosyası bir saat tutulur (Mac uyanık kalır);
  `claude-outages` klasörüne oturum başına 0600 izinli bir bekleme dosyası
  yazılır. Bir oturum art arda en çok üç kez sürdürülür, hook en çok altı saat
  bekler; kullanıcı o oturuma yazarsa ya da Claude kapanırsa hook hiçbir şey
  eklemeden çıkar. Yeni `sudo` komutu ya da kalıcı bileşen yoktur.
- **Güncelleme denetimi:** Kaldırıldı; incelenen sürümün tek ağ isteği buydu.

## Kötü amaçlı olmayan zayıf noktalar

- **Şifresiz `pmset` izni:** Dar kapsamlıdır ama hesabınızda çalışan her süreç
  bu dört komutu şifresiz çalıştırabilir.
- **`$USER` değişkeni:** `install.sh`, sudoers kuralını yazarken `$USER`
  ortam değişkenini kullanır. Betiği `USER` değişkenini değiştirerek
  çalıştırmayın.
- **Debug derlemeleri:** Bu derlemelerde kapak simülasyonu tetikleyicisi
  bulunur. Uygulamayı her zaman `scripts/install.sh` ile kurun; bu betik
  release derlemesi alır.
- **Çökme sonrası donmuş uygulama:** Uygulama bir süreci durdurduktan hemen
  sonra çökerse o süreç donmuş kalabilir. Menü bunu bildirir; elle
  `kill -CONT <pid>` ile çözülür.
- **Ad-hoc imza:** Her yeniden derlemede cdhash değişir. Bu yüzden hotspot
  parolasını ve Claude API anahtarını yeniden kurulumdan sonra tekrar girmek
  gerekir.
- **Claude API anahtarı:** Anahtarı ele geçiren biri o hesabın API kredisini
  harcayabilir. Anahtarı harcama sınırı olan ayrı bir çalışma alanında
  oluşturun; Console kuruluşunda ödeme yöntemi yoksa en çok o ayın kredisi
  harcanır.
- **Boşta siyah ekranda kilit:** Uykusuz'un ekran kilidi, macOS'in ekran
  uykusunda yaptığı kilitlemeyi engeller. Bunun yerine Uykusuz ekran karardıktan
  sonra Ayarlar'daki süre (varsayılan 15 dakika) boyunca girdi olmazsa oturumu
  kilitler; o süre dolmadan Mac kilitsiz kalır. Süre 0 yapılırsa hiç kilitlenmez;
  o zaman Mac'in başından kalkarken Ctrl+Cmd+Q ile kilitleyin.

## Depo ayarları

- **GitHub Actions:** Kapalı. Gecelik Release iş akışı her gün macOS üzerinde
  derleme yapıp Actions dakikası tüketeceği için açılmadı.
- **Dependabot:** `.github/dependabot.yml` kaldırıldı.
