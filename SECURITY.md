# Güvenlik politikası

Uykusuz deneysel bir yazılımdır ve güvenlik bildirimleri için bir yanıt süresi
taahhüdü (SLA) yoktur. Bir güvenlik açığından şüpheleniyorsanız onu `main`
dalının güncel hâline karşı; etkilenen commit'i ve en küçük, zarar vermeyen
bir yeniden üretme adımını ekleyerek bildirin.

## Bildirme

Parolaları, Anahtar Zinciri verilerini, kişisel günlükleri ya da silaha
dönüştürülmüş istismar ayrıntılarını bir issue'ya yazmayın. GitHub bu
deponun Security sayfasında **Report a vulnerability** düğmesini
gösteriyorsa o özel kanalı kullanın. Göstermiyorsa hassas ayrıntıları
yazmadan yalnızca özel bir güvenlik iletişimi isteyen bir issue açın ve
bakımcının bir kanal ayarlamasını bekleyin.

## Güvenlik modeli

**Yetki.** Kurulum betiği, kullanıcı hesabına README'de listelenen dört
`pmset` komutunu parolasız çalıştırma izni verir. Bu izin Uykusuz'a özel
değildir: aynı kullanıcıyla çalışan diğer süreçler de bu komutları
çalıştırabilir. Bu dört komut dışında root olarak çalışan bir şey yoktur.

**Ağ.** Uykusuz güncelleme denetlemez, kullanım verisi ya da çökme raporu
göndermez. Ağ istekleri yalnızca isteğe bağlı "Sen yokken" özeti, iPhone'a
giden mesaj ve defterdir (aşağıdaki "Defter"). Bunların dışındaki tek ağ
bağlantısı, ağ kesintisinden duran bir Claude oturumu beklenirken yapılan
denetimdir (aşağıdaki "Claude entegrasyonu"): üzerinden veri gönderilmeyen bir
TCP bağlantısı. DeepSeek bakiyesi için ayrıca `https://api.deepseek.com/user/balance`
adresine istek gider (aşağıdaki "DeepSeek Harness"). `https://api.anthropic.com/v1/messages` adresine yalnızca
kullanıcı Ayarlar'da bir Claude API anahtarı kaydettiyse gidilir: kapak
açıldığında ya da Ayarlar'daki düğmeyle özet için, kullanıcı uzaktayken bir
Claude oturumu onu beklemeye başlayınca ya da işini bitirince de iPhone'a gidecek
mesaj için (o oturumun son turuyla, aşağıdaki "iPhone'a iMessage"), kullanıcı
⌃⌥D penceresindeki Özet düğmesine basınca da o sohbetin son turunun özeti için
(aşağıdaki "Claude'un yanıtını dinleme") birer HTTPS isteği gönderilir. İstekte oturum başlıkları, araç sayıları,
düzenlenen dosyaların adları, Claude'un komut açıklamaları ve son mesajlarının
sonu bulunur; dosya içerikleri, komut satırları ve komut çıktıları bulunmaz.
Anahtar giriş Anahtar Zinciri'nde tutulur; config.json'a ve günlüğe yazılmaz.
Anahtar ve hotspot parolası terminalden de girilebilir (`Uykusuz
--set-api-key`, `--set-hotspot-password`, 0.22.0): değer yankısız olarak
yalnızca denetleyen terminalden okunur, argüman ya da standart girdi kabul
edilmez ve kaydı Ayarlar'la aynı uygulama programı yazar.
Anahtar kayıtlı değilse özet ve mesaj yerelde yazılır ve hiçbir istek
yapılmaz. iPhone'a giden anımsatıcıyı iCloud Anımsatıcılar, iMessage'ı Mac'teki
Mesajlar uygulaması taşır; Uykusuz kendisi ağa çıkmaz (aşağıdaki "iPhone'a
iMessage").
`NWPathMonitor` yalnızca Wi-Fi bağlantısının durumunu izler.

**Yerel veriler.** Uygulama korumalı alanda (sandbox) çalışmaz; yerel
günlükler Wi-Fi adlarını, süreç bilgilerini ve tmux hedef adlarını
içerebilir. Uygulamanın `uykusuz.log` dosyasına yazdığı satırlar birleşik
günlüğe (unified log) de gider, ama gövdeleri özel olarak işaretlenir:
Mac'te özel veri günlüğü açılmadıkça `log show` okuyan programlar bu adlar
yerine `<private>` görür. Uykusuz'un oluşturduğu dosyalar (günlükler, kayıt
defteri, oturum, yapılandırma, kurtarma kilidi) 0600, klasörleri 0700
izinlidir; kurtarma betiği `umask 077` ile çalışır. Uykusuz yalnızca bu
izinleri ayarlar ve bu dosyalardaki erişim denetim listelerine (ACL)
dokunmaz; bu yüzden birinin eklediği bir ACL başka bir hesaba yine erişim
verebilir. Günlükler 1 MiB ile sınırlıdır ve bir eski kopyası tutulur.
Kullanıcının bir sembolik bağlantıyla değiştirdiği günlük döndürülmez
(rotate): işaret ettiği dosyayı yönetmek kullanıcıya kalır.

**Konum izni.** Konum Servisleri izni yalnızca bir hotspot kaydedildiğinde ya
da hotspot ayarlıyken bir oturum başladığında istenir. Wi-Fi ağ adlarını
okumak için kullanılır; uygulama hiçbir zaman konum güncellemesi istemez.

**Diğer uygulamalar.** App Nap ayarı açıkken (varsayılan olarak kapalı)
uygulama, ajan listesindeki her uygulamanın tercihlerine
`NSAppSleepDisabled` yazar; önce önceki değeri kayıt defterine kaydeder ve
oturum sonunda geri koyar. Dondurma, kapak kapalıyken uygulamaların
süreçlerine `SIGSTOP` gönderir; Uykusuz yalnızca kendi dondurduğunu
doğrulayabildiği süreçleri `SIGCONT` ile çözer ve her süreci başlangıç zamanı
ve önyükleme oturumuyla doğrular. Apple uygulamaları, ajan uygulamaları ve
parola yöneticileri hiçbir zaman otomatik olarak dondurulmaz. Docker kuralı
açıksa (varsayılan olarak kapalıdır) Docker Desktop da boştayken böyle
duraklatılır. Boşta olup olmadığını anlamak için Uykusuz kapak kapanınca iki
kez Docker Desktop'ın kendi soketi üzerinden `docker ps -q` çalıştırır, süreç
tablosuna bakar ve kullanıcının `docker`, `docker-buildx` ve `docker-compose`
süreçlerinin argümanlarını okur. Argümanlar saklanmaz; günlüğe yalnızca
`docker build` gibi komutun adı yazılır. Süreç tablosu ya da bir docker
sürecinin argümanları okunamazsa Docker duraklatılmaz.

**ChatGPT (Codex).** Otomatik oturum için süreç tablosunda `codex` adlı bir
süreç arar ve onun süreç ağacının işlemci süresini ölçer. Böyle bir süreç
varsa `~/.codex/sessions` altındaki `.jsonl` dosyalarının yalnızca değişme
zamanına bakar, hiçbir şey yazmaz. Turun sürüp sürmediğini ve yanıt beklenip
beklenmediğini anlamak için bu dosyalarda yalnızca tur başlangıcı, tur bitişi
ve araç çağrısı satırlarının türünü, çağrı kimliğini ve zamanını okur;
konuşmanın, komutların ve çıktıların içeriğini okumaz ve hiçbirini saklamaz.
ChatGPT kota halkası (0.30.0) için her turun sonundaki `token_count`
satırlarından yalnızca `rate_limits` nesnesinin sayılarını (kullanılan yüzde,
sınırın süresi, yenilenme zamanı, sınıra ulaşıldı mı) okur ve yalnızca bellekte
tutar; ağ isteği yapmaz, `~/.codex/auth.json` dosyasını okumaz.

**DeepSeek Harness.** Otomatik oturum için süreç tablosuna bakar; adı DeepSeek
Harness, `node` ya da `dsh` olan süreçlerin argümanlarını bir kez okur ve ajan
süreçlerinin işlemci süresini ölçer. Böyle bir süreç varsa `~/.dsh/sessions`
altındaki dosyaların yalnızca değişme zamanına bakar; içeriklerini okumaz,
hiçbir şey yazmaz ve saklamaz. Hangi ajanın çalıştığını ayırt etmek için ajan
sürecinin açık tuttuğu dosyaların yollarını da okur; açık her oturumun durum
dosyasından (`~/.dsh/storages/session_projcache`) yalnızca turun açık olup
olmadığını ve yanıtsız araç çağrılarının zamanını alır. DeepSeek Harness kurulu değilse bu klasöre hiç
bakılmaz.

**DeepSeek bakiyesi (0.25.0).** Ayarlar'da açıksa (varsayılan) ve bir DeepSeek
Harness ajanı komut satırında çalışırken (ajan sürecinin argümanlarında
`dsh-desktop-host/lib/cli.js` geçer) Uykusuz, Harness'ın kendi anahtar dosyasını
(`~/.dsh/deepseek-api-key`) okur ve `https://api.deepseek.com/user/balance`
adresine çerezsiz, önbelleksiz bir HTTPS GET isteği gönderir: çalışma sürerken 5
dakikada bir, bakiye bittiyse yüklenene kadar 15 dakikada bir. İstekte yalnızca
`Authorization` başlığındaki anahtar bulunur; anahtar bellekte tutulmaz,
Uykusuz'un dosyalarına ve günlüğe yazılmaz. Yanıttan para birimi, toplam bakiye
ve hesabın kullanılabilir olup olmadığı okunur; halkanın ölçeği için son yüklenen
tutar (Ayarlar'da yazılan ya da bakiyenin artışından çıkarılan), son okunan ve en
yüksek bakiye ve verilen uyarılar uygulama destek klasöründeki 0600 izinli
`deepseek-bakiye.json` dosyasına yazılır. Anahtar reddedilirse (401/403) altı
saat boyunca yeniden istenmez. Anahtar dosyası yoksa hiçbir şey okunmaz ve
gönderilmez.

**Claude entegrasyonu.** Otomatik oturum, güç kilitlerini IOKit üzerinden
yalnızca okur (`IOPMCopyAssertionsByProcess`). Claude Code hook'ları
isteğe bağlıdır ve Ayarlar'dan kurulur: `~/.claude/settings.json` dosyasına
hiçbir çıktı vermeyen ve hep başarılı dönen bir komut ekler, dosyanın eski
hâlini yedekler. Komut, uygulama destek klasörüne oturum başına 0600 izinli
bir işaret dosyası yazar ya da onu siler; Claude bir onay ya da yanıt
beklerken dosyaya bekleme zamanını yazar. Komut hiçbir çıktı vermediği için
bir izin isteğine yanıt vermez ve bir aracı değiştirmez. İki istisna vardır.
Birincisini kullanıcı açar: "Claude'un izin isteklerini otomatik onayla" açıkken
onay penceresi olayının hook'u bir soru ya da plan onayı olmayan her izin
isteğine "onay" yazar. Bu, bypass moduna yakın bir güvenlik düzeyidir; Claude
Code'un deny kuralları yine uygulanır. Ayar her istekte config.json'dan okunur;
okunamazsa kapalı sayılır. İkincisi varsayılan olarak açıktır ve Ayarlar'dan
kapatılır: "Ağ kesintisinden duran Claude oturumunu kendiliğinden sürdür"
açıkken API hatasıyla biten tur olayının (`StopFailure`) hook'u arka planda
çalışır (`asyncRewake`). Yalnızca Claude Code'un sunucu hatası saydığı ve API
sunucusuna ulaşılamayan bir turda bekler; kullanım ya da harcama sınırı,
faturalama, oturum açma ve geçersiz istek hatalarında hemen çıkar. Ağ gelince
stderr'e sabit bir Türkçe not yazıp 2 koduyla çıkar ve Claude Code oturumu o
notla uyandırır. Notun içine oturumdan, ağdan ya da başka bir yerden gelen
hiçbir metin girmez; hook bir izne yanıt vermez. Ağ denetimi beş saniyede bir
`api.anthropic.com:443` adresine (oturumun `ANTHROPIC_BASE_URL` değeri başka
bir makineyi gösteriyorsa oraya) açılan ve üzerinden veri gönderilmeyen bir TCP
bağlantısıdır. Hook, Claude Code'un verdiği kayıt dosyasının yalnızca sonunu
okur ve oradan yalnızca son denemenin ağ durumunu alır; uygulama destek
klasörüne oturum başına 0600 izinli küçük bir bekleme dosyası yazar. Bir oturum
art arda en çok üç kez sürdürülür ve hook en çok altı saat bekler. Claude'un başlattığı
komutları ve iş yapıp yapmadıklarını algılamak için yalnızca kullanıcının
kendi süreçlerinin adları, argümanları ve işlemci süreleri okunur. "Sen yokken" özeti `~/.claude/projects` altındaki Claude
Code kayıtlarını yalnızca okur ve bunlardan yalnızca yukarıda sayılan alanları
alır.

**Claude'un yanıtını dinleme.** Yalnızca kullanıcı ⌃⌥D kısayoluna ya da
menüdeki öğeye basınca çalışır. `~/Library/Application Support/Claude/claude-code-sessions`
altındaki Claude uygulaması kayıtlarından yalnızca `lastFocusedAt` ve `cliSessionId`
alanları, o oturumun `~/.claude/projects` altındaki kaydından da başlık, klasör
adı ve son mesaj alınır. Claude bir planın onayını bekliyorsa son mesajın yerine
plan alınır: planın `~/.claude/plans` klasöründeki en çok 1 MB'lık `.md` dosyası
okunur, dosya orada değilse kayıttaki plan metni kullanılır; başka bir dosya
açılmaz. Yan sohbetleri açıldıkları sohbete bağlamak için kayıtlardan ayrıca
`sessionId` ve `spawnedFrom` alanları alınır. Odaktaki sohbet bir yan sohbetse,
ekranda olup olmadığını anlamak için ekranın tek bir görüntüsüne bakılır (ekran
kaydı izni varsa; görüntü bellekte kalır). Bu dosyalar yalnızca okunur. Metin diske ve günlüğe
yazılmaz, ağa gitmez; okuma bu Mac'te yapılır (aşağıdaki "Doğal Türkçe ses").
Kısayol `RegisterEventHotKey` ile
kaydedilir: sistem uygulamaya yalnızca bu tuş birleşimi basılınca haber verir,
Uykusuz başka tuş görmez ve bunun için izin istemez.

**Yanıtın özeti (0.27.0).** Okuma penceresindeki Özet düğmesi yalnızca Anahtar
Zinciri'nde bir Claude API anahtarı okunabiliyorsa basılabilir ve yalnızca
kullanıcı basınca `https://api.anthropic.com/v1/messages` adresine tek bir HTTPS
isteği gönderir (Ayarlar'da seçilen model ve efor, varsayılan `claude-opus-5-5`
ve `max`; 0.28.0'dan beri seçilebilir; çerezsiz ve önbelleksiz oturum). Bunun için o oturumun `~/.claude/projects` kaydının son 8 MB'ı yeniden
okunur ve son turdan yalnızca şunlar alınır: kullanıcının son mesajı
(`<system-reminder>` blokları çıkarılır, en çok 4.000 karakter), Claude'un metin
blokları, `Bash` çağrılarının `description` alanı, değiştirilen ya da yazılan
dosyaların yalnızca adı, `AskUserQuestion` soru ve seçenekleri, `ExitPlanMode`
plan metni (en çok 8.000 karakter), alt ajanların açıklaması ve diğer araçların
yalnızca adı. Komut satırları, araç sonuçları, dosya içerikleri, düşünme blokları
ve alt ajan kayıtları alınmaz; istek en çok 60.000 karakterdir. Chat sekmesinden
okunan yanıtta yalnızca okunan mesaj gönderilir. Yanıt ve özet diske yazılmaz;
günlüğe yalnızca istek yapıldığı ve maddelerin sayısı yazılır. Son beş özet yalnızca
bellekte tutulur. Yeni izin ya da kalıcı bileşen yoktur.

**Chat sekmesini dinleme.** Claude uygulamasının Chat sekmesindeki sohbetler bu
Mac'te bir dosyaya yazılmaz; ⌃⌥D onları macOS Erişilebilirlik arayüzüyle Claude
penceresinden okur. Bunun için Erişilebilirlik izni gerekir ve yalnızca kullanıcı
Ayarlar'daki düğmeye basınca istenir; izin yoksa bu yol hiç çalışmaz. Bu izin
macOS'te geniş kapsamlıdır (ekrandaki öğeleri okuma ve denetleme), Uykusuz onu
yalnızca okumak için kullanır: kısayola basılınca `com.anthropic.claudefordesktop`
uygulamasının ana penceresinde Chromium'un erişilebilirlik ağacını ister
(`AXManualAccessibility`), açık sekmeyi sayfa başlığından, sohbetin adını ve
"Claude responded" başlıklı son mesajın metnini alır, ardından ağacı bırakır.
Başka bir uygulamaya ya da pencereye bakılmaz; hiçbir öğeye tıklanmaz, tuş ya da
olay gönderilmez. Metin diske ve günlüğe yazılmaz (günlüğe yalnızca karakter
sayısı yazılır), ağa gitmez. İzin de imzaya bağlı olduğundan yeni bir kurulumun
ilk açılışında `tccutil reset Accessibility com.mustafaghn.uykusuz` ile yalnızca
Uykusuz'un kendi eski kaydı silinir.

**Seçilen alanı dinleme.** Yalnızca kullanıcı ⌃⌥S kısayoluna ya da menüdeki öğeye
basıp fareyle bir alan çizince çalışır. macOS'un ekran kaydı iznini ister; izin
verilmezse yalnızca bu özellik çalışmaz. macOS izni uygulamanın imzasına bağlar ve
her kurulum yeni bir imza olduğu için eski izin geçersiz kalır: yeni bir kurulumun ilk
açılışında Uykusuz `tccutil reset ScreenCapture com.mustafaghn.uykusuz` ile yalnızca
kendi eski kaydını siler, başka bir uygulamanın iznine dokunmaz. İzin varken de Uykusuz ekrana kendiliğinden
bakmaz: çizilen alanın `SCScreenshotManager` ile tek bir görüntüsü alınır, Uykusuz'un
kendi pencereleri bu görüntüye girmez. Görüntü yalnızca bellekte tutulur, yazı
macOS'un Vision çerçevesiyle bu Mac'te tanınır. Görüntü ve yazı diske ve günlüğe
yazılmaz (günlüğe yalnızca karakter sayısı yazılır), ağa gitmez. Kısayol ⌃⌥D gibi
`RegisterEventHotKey` ile kaydedilir.

**Okunan kelimeyi ekranda işaretleme.** Ayarlar'dan kapatılır. Yalnızca kullanıcının
başlattığı bir yanıt ya da alan okuması için, okuma penceresi açıkken çalışır ve
ekran kaydı iznini kullanır; izin yoksa hiçbir şey yapmaz. Okuma başlayınca, okuma
sürerken iki saniyede bir ve kullanıcı kaydırınca ya da tıklayınca o ekranın tek bir
görüntüsü alınır (`SCScreenshotManager`); sürekli bir yakalama akışı açılmaz ve
Uykusuz'un kendi pencereleri görüntüye girmez. Kelimeler ve yerleri Vision ile bu
Mac'te bulunur ve okunan metinle eşleştirilir. Görüntü ve bulunan kelimeler bellekte
kalır, diske ve günlüğe yazılmaz, ağa gitmez; pencere kapanınca ekrana bakılmaz.
Başka uygulamaların penceresine dokunulmaz: işaret, tıklama almayan ayrı bir saydam
penceredir ve tuş ya da olay gönderilmez. Kaydırmayı ve tıklamayı anlamak için
okuma penceresi açıkken `NSEvent.addGlobalMonitorForEvents` ile yalnızca kaydırma ve
sol düğmeyi bırakma olayları dinlenir; olayların yalnızca olduğu kullanılır, tuşlar
görülmez.

**Doğal Türkçe ses.** Uyarıları, özeti, Claude'un yanıtını ve seçilen alanı
uygulama paketindeki `Contents/Resources/Voice` klasöründen yüklenen konuşma
modeli okur; paket imzasının mührü bu dosyaları da kapsar. Model Core ML ile
yalnızca işlemcide çalışır. Sayı ve
tarih kuralları aynı klasördeki `trnorm.js` dosyasıdır ve sistemin JavaScriptCore
çerçevesinde çalışır: bu bağlamda dosya ya da ağ erişimi yoktur ve kurallara
yalnızca okunacak cümle verilir. Ses hiçbir şey indirmez, ağ isteği yapmaz, izin
istemez ve mikrofona dokunmaz (`AVAudioEngine` yalnızca çıkış için kullanılır).
Okunan metin ve üretilen ses diske ya da günlüğe yazılmaz. Arka planda çalışan bir
bileşen yoktur: model okuma başlayınca yüklenir, okuma bittikten 30 saniye sonra
bellekten çıkar. Ayarlar'dan kapatılabilir. Bileşenlerin kaynakları ve lisansları
`Resources/Voice/NOTICE.md` dosyasındadır.

**Ekran ve girdi.** Boşta siyah ekran yalnızca son girdiden geçen süreyi
okur (`CGEventSource.secondsSinceLastEventType`); bunun için tuş vuruşlarını
okumaz, sahte tuş ya da olay göndermez. Bir videonun ekranı açık tuttuğunu
görmek için diğer uygulamaların güç kilitlerini yalnızca okur
(`IOPMCopyAssertionsByProcess`). Süre kutuları açıkken menü çubuğu, dışarı
tıklanınca kutuları kapatmak için yalnızca fare tıklamalarını dinler. Ekran
ve klavye parlaklığı için macOS'in özel DisplayServices ve CoreBrightness,
hotspot katılma ayarını okumak için CoreWiFi, kapalı duran hotspot'u telefondan
açtırmak için Sharing, kararmış ekranı kilitlemek için
login, okurken arka plandaki videoyu ya da müziği duraklatıp yeniden başlatmak
için MediaRemote (0.33.0) çerçeveleri sabit sistem yollarından `dlopen` ile
yüklenir; bunların
dışında dışarıdan kod yüklenmez. Kilitleme, Denetim Merkezi'ndeki Ekranı Kilitle
ile aynı çağrıdır (`SACLockScreenImmediate`) ve yalnızca ekran karardıktan sonra
Ayarlar'daki süre (varsayılan 15 dakika) boyunca girdi olmazsa yapılır. Doğal ses
kapalıysa ya da çalışamazsa uyarılar `/usr/bin/say` ile söylenir, özet ve yanıt
`AVSpeechSynthesizer` ile okunur; metin `say` komutuna tek bir argüman olarak, `--`
ayıracından sonra verilir. Bu durumda ses, Mac'te kurulu sesler arasından seçilen
en iyi Türkçe sestir; listesi sistemden (`AVSpeechSynthesisVoice`) yalnızca okunur.
Okuma başlarken başka bir uygulamanın ses çalıp çalmadığı CoreAudio'nun süreç
listesinden (`kAudioHardwarePropertyProcessObjectList`) okunur: yalnızca
çıkışının çalışıp çalışmadığı ve paket kimliği; ses verisi okunmaz. Duraklatma
ve yeniden başlatma MediaRemote'un oynat ve duraklat komutlarıdır (geçiş değil);
macOS'in o an medya oynatan saydığı uygulamaya gider; oynat komutu yalnızca
duraklatılan uygulamanın sesi gerçekten kesildiyse gönderilir, başka hiçbir şeye
dokunmaz ve hiçbir şey saklanmaz.

## Defter

Ayarlar > Defter açıksa (varsayılan olarak açıktır, ama API anahtarı kayıtlı
değilse hiçbir şey yapılmaz) Uykusuz, kullanıcı Mac'in başındayken iki saatte bir
`api.anthropic.com`'a bir istek gönderir; kullanıcı deftere ya da bildirime yanıt
yazınca da birer istek gider. İstekte açık simülatörlerin adı, sürümü ve UDID'si;
çalışan Docker kapsayıcılarının adı, imajı, kimliği, durumu ve kullanımı; en çok
bellek ve işlemci kullanan uygulamaların adı, bundle kimliği, kullanımı ve en son
ne zaman öne geldiği; bellek, takas, pil, ısı ve disk durumu; defterin son
kayıtları ve Claude'un notları bulunur. Pencere başlıkları, dosya adları, klasör
yolları, komut satırları ve dosya içerikleri bulunmaz. Bir simülatörü kullanan
olup olmadığını anlamak için son altı saatte yazılmış Claude Code kayıtlarının son
2 MB'ında ve süreçlerin argümanlarında (`KERN_PROCARGS2`) simülatörün UDID'si aranır;
istekte yalnızca "bir oturum bununla çalışıyor" ve bağlı süreç sayısı bulunur,
kayıtlardan ve argümanlardan başka bir şey alınmaz. Süreçler bu kullanıcının
kendi süreçleridir ve `proc_pid_rusage` ile yalnızca okunur; simülatörler
`xcrun simctl list`, kapsayıcılar Docker Desktop'ın kendi soketinde `docker ps` ve
`docker stats --no-stream` ile okunur. Defter `defter.json` dosyasında, sahibine
özel izinlerle tutulur.

Uykusuz yalnızca önerdiği işi ve yalnızca kullanıcı onaylayınca yapar: bir
simülatörü kapatmak (`xcrun simctl shutdown`), bir uygulamaya çıkma isteği
göndermek (`NSRunningApplication.terminate`; uygulama kaydetmeyi sorabilir) ya da
bir kapsayıcıyı durdurmak (`docker stop`). Hedef, Claude'un yanıtından değil o anki
okumadan alınır ve biçimi yeniden denetlenir; listede olmayan bir hedef,
terminaller, Claude, Codex ve kod düzenleyicileri gibi ajanların çalıştığı
uygulamalar ve Uykusuz önerilemez. Bunun dışında Claude'un
yanıtı hiçbir komut çalıştırmaz.

## iPhone'a iMessage

"Claude sizi beklerken iPhone'a haber ver" açıksa Uykusuz, kullanıcı Mac'ten
uzaktayken bir Claude oturumu onay ya da yanıt beklemeye başlayınca veya işini
bitirince telefona haber verir. 0.32.0'dan beri varsayılan yol Anımsatıcılar'dır:
EventKit ile Anımsatıcılar'daki "Uykusuz" listesine (yoksa varsayılan listenin
hesabında açılır) bir dakika sonra çalan bir anımsatıcı eklenir ve iCloud onu
iPhone'a taşır. macOS ilk bildirimde Anımsatıcılar'a tam erişim iznini sorar;
Uykusuz bu izinle yalnızca o listeyi okur. Eklediği anımsatıcılar
`uykusuz://alert` adresiyle işaretlenir ve bir günü geçince silinir; bu işareti
taşımayan anımsatıcılara dokunulmaz. iMessage seçiliyse mesaj Ayarlar'da
yazılan alıcıya Mesajlar üzerinden gider. iMessage
`osascript` ile Mesajlar'ın kendi `send` komutuyla gider; metin ve alıcı betiğe
gömülmez, argüman olarak verilir. Uykusuz ekranı ya da klavyeyi denetlemez ve
Erişilebilirlik izni istemez; macOS ilk gönderimde Mesajlar'ı denetleme iznini
sorar. Mesajda oturumun adı ve Claude'un ne yaptığına dair bir iki cümle bulunur;
API anahtarı kayıtlıysa bu cümleleri Claude yazar (yukarıdaki "Ağ").
0.29.0'dan beri istekte o oturumun son turu gider (`ClaudeTurn`, yanıt özetiyle
aynı alanlar: kullanıcının son mesajı, Claude'un metinleri, komut açıklamaları,
dosya adları, soru ve plan metinleri); komut satırları, araç sonuçları ve dosya
içerikleri gönderilmez. Claude'un yanıtı üç alanlı bir JSON şemasıyla alınır
(gönderilsin mi, ne tür, metin); yanıt yalnızca mesajın gidip gitmeyeceğine ve
metnine karar verir, başka bir eylem yaptırmaz. Arka planda süren işi anlamak
için aynı kaydın son 8 MB'ı yalnızca okunur: arka planda başlatılan araç
çağrıları ve onları bitiren `<task-notification>` kayıtları sayılır.

"Docker kullanılırken de haber ver" açıksa (varsayılan olarak açıktır, ama
iMessage kapalıyken hiçbir şey yapılmaz) Uykusuz 30 saniyede bir süreç tablosuna
bakar ve kullanıcının `docker`, `docker-buildx` ve `docker-compose` süreçlerinin
argümanlarını okur. Argümanlar saklanmaz; mesaja yalnızca `docker build` gibi
komutun adı yazılır. Docker'ın sanal makinesi çalışıyorsa Docker Desktop'ın kendi
soketi üzerinden `docker stats --no-stream` çalıştırır; bu komut yalnızca okur ve
kapsayıcılara dokunmaz. Docker Desktop kapalıysa, Resource Saver'daysa ya da
Uykusuz onu duraklattıysa bu komut çalıştırılmaz. Mesajda kapsayıcıların adı ve
işin süresi bulunur; bu mesajlar yerelde yazılır ve API'ye gitmez.

## Telefondan yanıt

"Telefondan yanıt" açılınca Uykusuz, `~/.claude/settings.json` dosyasının `env`
bölümüne `CLAUDE_CLIENT_PRESENCE_FILE` satırını ekler (dosyanın eski hâli ilk
değişiklikte `settings.json.uykusuz-yedek` olarak saklanır; başka bir dosyayı
gösteren bir satır varsa dokunulmaz) ve uygulama destek klasöründe 0600 izinli,
boş bir dosyayı kullanıcı Mac'in başındayken tutar. Claude Code bu dosya
dururken telefon bildirimi göndermez. Kapatınca satır silinir; Uykusuz kapanınca
dosya da silinir. Bunun için ağ isteği yapılmaz. Telefondan yanıtlar Claude'un
Remote Control özelliğiyle doğrudan oturuma gider; Uykusuz onları okumaz ya da
aktarmaz.

## Bilinen Wi-Fi ağına geri dönüş

Oturum sürerken Mac hotspot'tayken Uykusuz Wi-Fi'yi tarar ve macOS'un bilinen ağ
listesinden yalnızca ağ adlarını ve parolalı olup olmadıklarını okur; Wi-Fi
parolalarını okumaz. Yalnızca bilinen ve parolalı bir ağ çevredeyken (ve
bilinen parolasız bir ağ yokken) hotspot bağlantısını keser; hangi ağa
katılacağına macOS karar verir. Mac parolasız bir ağa geçerse Uykusuz oradan
ayrılır ve hotspot'a döner.

## Hotspot'u telefondan açtırma

Bir Wi-Fi kesintisinde, hotspot ayarlıyken ve Ayarlar'daki **Hotspot'u
telefondan açtır** açıkken (varsayılan) Uykusuz, Wi-Fi menüsünün kullandığı
özel Sharing çerçevesiyle (`SFRemoteHotspotSession`) yakındaki, aynı Apple
hesabındaki cihazları sorar ve yalnızca adı Ayarlar'daki hotspot adıyla aynı
olan cihazdan hotspot'unu açmasını ister. Başka bir cihaza istek gitmez.
Cihazın verdiği ağ adı ve parola yalnızca o katılma denemesi için bellekte
tutulur; diske, Anahtar Zinciri'ne ya da günlüğe yazılmaz ve Mac'ten çıkmaz.
Yakındaki cihazları aramayı ve Bluetooth'u macOS'in kendi `sharingd` süreci
yapar; Uykusuz Bluetooth izni istemez. Çağrı yalnızca denendiği macOS
sürümünde (26) yapılır; sınıf ya da seçicilerden biri yoksa hiçbir çağrı
yapılmaz. Belgelenmemiş bir arayüz olduğundan bir macOS güncellemesiyle
çalışmaz hâle gelebilir; o zaman Uykusuz aşağıdaki kayıtlı parolayla tarar.

## Hotspot parolası

Hotspot parolası giriş Anahtar Zinciri'nde genel bir parola kaydıdır
(servis `uykusuz-hotspot`). Kaydı Ayarlar, `--set-hotspot-password` ya da
(0.23.0'dan beri) uyandırılan telefonun verdiği parolayla yapılan başarılı
bir katılma yazar. Erişim listesi yalnızca onu kaydeden Uykusuz
derlemesini adlandırır; bu yüzden onu isteyen başka bir program, reddedebileceğiniz
sistem Anahtar Zinciri istemini alır. Uykusuz kaydı istemler kapalıyken
okur: okuyamadığı bir kayıt, istem gösterilmeden ya da sessizce yok
sayılmadan menüde ve Ayarlar'da bildirilir. İki sınır kalır. Ad-hoc imza her
kuruluma yeni bir kod kimliği verir; bu yüzden erişim listesi tek bir
derlemeyi sabitler ve parola yeniden kurulumdan sonra tekrar girilmelidir
(kararlı bir imza kimliği, yani Developer ID, erişim listesinin onunla
imzalanmış her derlemeyi adlandırmasını sağlardı). Ayrıca kayıt, veri
koruma erişilebilirlik sınıflarını (yalnızca bu aygıt, kilit açıkken) yok
sayan dosya tabanlı giriş Anahtar Zinciri'nde durur; diğer Anahtar
Zinciri'ni kullanmak bir erişim grubu yetkisi (entitlement) ve dolayısıyla
bir takım kimliği gerektirir. Uykusuz ad-hoc imzalandığı için iki sınır da
geçerlidir.

## Kurtarma ajanı ve kod imzası

Kurtarma LaunchAgent'ı yalnızca imzalı uygulama paketinin içine mühürlenmiş
`backstop.sh` betiğini çalıştırır; bunu da plist dosyasında sabitlenen kod
gereksinimine (ad-hoc bir imza için derlemenin cdhash değeri) karşı
`codesign --verify --strict` geçtikten sonra yapar. Düzenlenmiş bir paket ya
da betik reddedilir ve günlüğe yazılır. Uygulama, çalıştırdığı kodu sabitler
(diskteki paketin hâlâ o kod olduğunu ve ajanın denetiminden geçtiğini
doğruladıktan sonra kendi belirlenmiş gereksinimini); bu yüzden çalışan
uygulamanın altında düzenlenen ya da yeniden imzalanan bir paket yeniden
sabitlenmez, reddedilir. plist dosyası ise `~/Library/LaunchAgents` içinde
durur ve her kullanıcıya özel LaunchAgent gibi, o kullanıcıyla çalışan
herhangi bir program tarafından düzenlenebilir. Ad-hoc imzalarla bu
denetimler kazalara ve uygulamanın kurcalanmış bir paketi ajana aktarmasına
karşı bütünlük sağlar; aynı kullanıcıyla çalışan bir sürece karşı bir sınır
değildir: böyle bir süreç plist dosyasını düzenleyebilir, kendi ajanını
yükleyebilir, uygulamayı kapatıp yerine başkasını başlatabilir ve dört `pmset`
komutunu doğrudan çalıştırabilir.

## Derlemeler

Uykusuz hazır derlenmiş bir paket olarak yayımlanmaz; kurulum betiği
uygulamayı kaynak koddan ad-hoc imzalı olarak derler. Depodaki Release iş
akışıyla bir sürüm yayımlanırsa zip dosyası bir `SHA256SUMS` dosyası ve bir
GitHub derleme kanıtı (attestation) ile yayımlanır; doğrulama adımlarını
[docs/releasing.md](docs/releasing.md) anlatır. `install.sh --app`, parola
istemeden önce paketin özel bir kopyasının imzasını, tanımlayıcısını ve
sürümünü denetler, o kopyayı kurar ve bir paketin nereden geldiğini
doğrulayamadığı için `--allow-unverified-origin` verilmedikçe kurmayı
reddeder. Derleme kanıtı, baytları hangi iş akışı çalıştırmasının ürettiğini
gösterir; kodun kusursuz olduğunu göstermez. Paketler Apple'ın onay sürecinden
(notarization) geçmediği için macOS indirilen bir kopyanın ilk açılışını
engeller.

Otomatik denetimlerin ya da bir gizli bilgi taramasının geçmesi açık
olmadığını kanıtlamaz. Kurtarmayı başkasının süreçlerini, güç ayarlarını,
ağını ya da verilerini bozarak denemeyin.

Uygulamanın ayrıntılı incelemesi için:
[GUVENLIK-INCELEMESI.md](GUVENLIK-INCELEMESI.md).
