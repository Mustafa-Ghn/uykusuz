# Sürüm notları

Uykusuz'un sürümleri, en yenisi en üstte. Sürüm numarası
`Resources/Info.plist` dosyasından gelir; kurulu sürüm Ayarlar > Uygulama'da
görünür.

## 0.34.0 — 2026-12-10

### Değişenler

- **macOS 15'te de çalışır.** Uykusuz artık macOS 15 ya da üstü bir Apple Silicon Mac'e kurulabilir. macOS 15'te hotspot'u telefondan açtırma, hotspot katılma ayarını okuma ve ekran parlaklığını kısma kapalı kalır: dayandıkları belgelenmemiş macOS arayüzleri yalnızca macOS 26'da ölçüldü.
- **⌃⌥S macOS 15'te de okur.** macOS 15'te alandaki yazı satır satır tanınır ve aralıklarına göre paragraflara ayrılır; sütunlar ve tablolar macOS 26'daki kadar düzgün ayrılmaz.

## 0.33.1 — 2026-12-10

### Düzeltilenler

- **Video yokken Müzik uygulaması açılmaz.** Sesi açık kalan ama bir şey çalmayan bir sekme video sanılıyordu; okuma bitince giden "oynat" komutunu alacak bir şey olmadığı için macOS Müzik uygulamasını açıyordu. Artık yalnızca sesi 15 saniye içinde gerçekten kesilen uygulama yeniden başlatılır.

## 0.33.0 — 2026-12-07

### Eklenenler

- **Okurken arka plandaki video ya da müzik duraklar.** ⌃⌥D, seçilen alanı dinleme ya da özet okumaya başlarken başka bir uygulama ses çalıyorsa (tarayıcıda bir video, müzik) duraklatılır ve okuma penceresi kapanınca yeniden başlar. Penceredeki Durdur videoyu yeniden başlatmaz; kapak kapanır ya da ekran kilitlenirse de yeniden başlamaz. Ayarlar > Claude'un yanıtını dinle'den kapatılabilir.

## 0.32.0 — 2026-12-06

### Eklenenler

- **iPhone'a Anımsatıcılar'la haber.** Claude sizi beklerken ya da işini bitirince Uykusuz, Anımsatıcılar'daki "Uykusuz" listesine bir dakika sonra çalan bir anımsatıcı ekler; iCloud Anımsatıcılar açıksa iPhone bunu bildirim olarak gösterir. Uykusuz'un eklediği anımsatıcılar bir gün sonra silinir; ilk bildirimde macOS Anımsatıcılar izni ister.

### Değişenler

- **Varsayılan yol Anımsatıcılar.** Kendi numaranıza giden iMessage telefonda bildirim göstermediği için iPhone'a haber artık Anımsatıcılar'la gider; Ayarlar'daki "Nasıl" seçeneğiyle iMessage'a dönülebilir, kayıtlı alıcı korunur. Düğmenin adı "Deneme bildirimi gönder" oldu.

## 0.31.2 — 2026-12-06

### Değişenler

- **MIT lisans metni uygulamanın içinde gelir.** `LICENSE` dosyası uygulama paketine (`Uykusuz.app/Contents/Resources/LICENSE`) konur; lisansın istediği gibi her kopyada bulunur.

## 0.31.1 — 2026-12-06

### Düzeltilenler

- **⌃⌥D, sohbetin başlattığı oturumun bekleyen sorusunu okur.** Bir oturumun başlattığı oturum soru ya da plan için yanıt beklerken ("Request from …" kartı), ⌃⌥D sohbetin üstteki son mesajını okuyordu; artık o soruyu ya da planı seçenekleriyle okur.

## 0.31.0 — 2026-12-06

### Değişenler

- **DeepSeek bakiye halkası son yüklenen tutara göre dolar.** 10 USD yüklediyseniz ve 3,50 USD kaldıysa halkanın %35'i doludur; sağ tık menüsü "DeepSeek bakiyesi: 3,50 USD (%35; son yükleme 10,00 USD)" yazar. Bakiye yükselince artış son yükleme sayılır; tutarı Ayarlar > Kota halkaları > Son yüklenen tutar alanına da yazabilirsiniz. Turuncu uyarı son yüklemenin %20'sinde gelir.

## 0.30.0 — 2026-12-06

### Eklenenler

- **ChatGPT kota halkası.** ChatGPT çalışırken menü çubuğunda adının solunda kotanın ne kadarının kaldığını gösteren bir halka belirir; sınırın adı ve yenilenme zamanı sağ tık menüsünde yazar. Kotanın %20'si kalınca halka turuncu olur ve bildirim gelir, kota dolunca kırmızı olur, bildirim gelir ve kapak kapalıysa sesle söylenir. Kota ChatGPT'nin bu Mac'teki oturum dosyalarından okunur; ağ isteği yapılmaz. Ayarlar > Kota halkaları'ndan kapatılır.

### Değişenler

- **DeepSeek bakiye halkası DeepSeek adının solunda.** Menü çubuğunda ajanların adı yazarken halka en sağda değil, "Claude ve ◯ DeepSeek" gibi kendi ajanının adının solunda durur. Ayarlar'daki bölümün adı "Kota halkaları" oldu.

## 0.29.1 — 2026-12-06

### Düzeltilenler

- **⌃⌥D başka bir oturumun başlattığı oturumda doğru sohbeti okur.** Kenar çubuğunda bir oturumun altında görünen, ondan başlatılmış oturumlar yan sohbet sanılıyordu; ekran kaydı izni yokken ya da ekranda tanınamayınca ekrandaki sohbet yerine onu başlatan oturumun yanıtı okunuyordu. Artık yalnızca sohbetin yanındaki panelde açılan yan sohbet için ekrana bakılır.

## 0.29.0 — 2026-12-06

### Düzeltilenler

- **Claude işini bitirmeden iPhone'a "bitti" mesajı gitmez.** Claude arka planda başlattığı bir komutun, testin, commit kancasının, alt ajanın ya da iş akışının sonucunu beklerken turunu bitirdiğinde mesaj gidiyordu; son iki günün kayıtlarında turu biten 248 anın 153'ü böyleydi. Artık arka planda süren iş varken iş bitmiş sayılmaz.
- **Mac'in başındayken giden mesajlar kesildi.** Uzun bir yanıtı okurken 2 dakika dokunmamak "uzakta" sayılıyordu ve o sırada birikmiş birkaç mesaj birden gidiyordu. iPhone mesajı için uzakta sayılmak artık 10 dakika ister (kapak kapalı ya da ekran kilitliyse hemen). Bir bekleme ya da bitişten sonra 2 dakikadan uzun süre Mac'i kullandıysanız onu gördünüz sayılır ve mesaj gitmez.

### Değişenler

- **Mesaj yalnızca sizin yapacağınız bir şey varsa gider.** API anahtarı kayıtlıysa Claude oturumun son turunu okur ve soru, onay, biten iş ya da hatayla duran iş yoksa mesaj göndermez. Açık bir izin ya da soru penceresi her zaman bildirilir.
- **Mesajlar ne gerektiğiyle başlar ve kısadır.** "Soru:", "Onay bekliyor:", "Bitti:" ya da "Durdu:" ile başlar; soru varsa sorunun kendisi ve seçenekleri, iş bittiyse tek cümlelik sonuç yazılır. Claude'dan iki kısa cümle ve 200 karakter civarında kalması istenir ama gerekirse aşabilir; yalnızca 1.000 karakteri geçen bir yanıt kesilir. Commit kimliği, dal adı, dosya yolu, komut ve bağlantı gibi teknik ayrıntılar yazılmaz. Anahtar yoksa sorunun kendisi ya da Claude'un son mesajının son paragrafı gider.
- **Efor adları Claude Code'daki gibi İngilizce:** Low, Medium, High, Extra high, Max.
- **Sürüm etiketi yanlış commit'e konamaz.** Yeni `scripts/release.sh` etiketi ve GitHub sürümünü yalnızca commit'in sürümü ve sürüm notları tutuyorsa yayımlar; `.githooks/pre-push` kancası da sürümü tutmayan bir etiketin push'unu reddeder.

## 0.28.0 — 2026-12-06

### Eklenenler

- **Yanıt özetinin modeli ve eforu Ayarlar'dan seçilir.** Ayarlar > Claude'un yanıtını dinle bölümüne "Yanıt özetini yazan model" (Opus 5.5, Sonnet 5.5, Haiku 5.5) ve "Yanıt özetinin eforu" (Düşük, Orta, Yüksek, Çok yüksek, En yüksek) eklendi. Varsayılan Claude Opus 5.5 ve En yüksek; seçim Sen yokken özetininkinden ayrıdır.
- **Sen yokken özetinin eforu da seçilir.** "Özetin eforu" ayarı Düşük'te başlar; aynı model ve efor iPhone'a giden mesajda ve Defter'de de kullanılır. Efor yükseldikçe yanıt daha özenli olur ama daha geç gelir ve daha çok kredi harcar; Uykusuz yüksek eforda isteğe daha çok süre ve yer tanır.

### Değişenler

- **Aynı yanıtın özeti yalnızca aynı model ve eforla yeniden istenince saklanandan okunur.** Model ya da efor değişince yeni özet istenir.

## 0.27.0 — 2026-12-06

### Eklenenler

- **⌃⌥D penceresinde Özet düğmesi.** Sağ üstteki pencerenin başlığındaki Özet düğmesi sohbetin son turunu Claude Opus 5.5'e en yüksek eforla özetletir: önce ne olduğu, sonra yanıtlamanız gereken sorular ve onaylar numarayla, en sonda da Claude'un size sormadan verdiği kararlar (bir varsayılanı seçmek, bir adımı atlamak, commit ya da push gibi) okunur. Özet gelince yanıtın yerine okunur, "Yanıtın tamamı" düğmesiyle geri dönülür.
- **Düğme yalnızca Claude API anahtarı kayıtlıyken basılabilir.** Anahtar yoksa ya da bu sürüm okuyamıyorsa düğme soluk durur ve üzerine gelince nedenini söyler. Özet bir iki dakika sürebilir; bu sırada yanıt okunmaya devam eder, hata olursa pencere nedenini yazar ve düğme "Yeniden dene" olur.
- **Özete yalnızca turun ana hatları gider.** Sohbetin adı, son isteğiniz, Claude'un bu turdaki mesajları, komut açıklamaları, değiştirilen dosyaların adları, sorduğu soru ve sunduğu plan gönderilir; komut satırları, çıktılar ve dosya içerikleri gönderilmez. Aynı yanıtın özeti yeniden istenince yeni istek gitmez.

## 0.26.1 — 2026-12-06

### Düzeltilenler

- **Başka bir uygulamadan ya da masaüstünden Claude'a dönünce okunan kelimenin işareti hemen yazının üzerine gelir.** Önceden sağ üstteki pencere daralıyor ama mavi işaret ayrılınan masaüstünde kaldığı için görünmüyordu ve ancak bir kez kaydırınca düzeliyordu. Masaüstü değişince işaret kalkar ve kayma bitince ekrana yeniden bakılır.

## 0.26.0 — 2026-12-06

### Eklenenler

- **⌃⌥D Claude'un Chat sekmesini de okur.** Claude uygulamasında Chat sekmesi açıksa son mesaj oradan okunur; mesajın kullandığı araçlar, saat, kaynak etiketleri ve düğmeler okunmaz. Bunun için Ayarlar > Claude'un yanıtını dinle'deki "Erişilebilirlik iznini ver" düğmesiyle izin verilir; izin yoksa ya da Code sekmesi açıksa Claude Code okunur. Uykusuz yalnızca kısayola basınca ve yalnızca Claude'un penceresine bakar, hiçbir şeye tıklamaz.

### Değişenler

- **Yeni kurulumda Erişilebilirlik izni de sıfırlanır.** Kurulum uygulamayı yeniden imzaladığı için eski izin geçersiz kalır; ilk açılışta Ekran Kaydı izniyle birlikte Uykusuz'un eski Erişilebilirlik kaydı da silinir ve izin Ayarlar'dan yeniden verilir.

## 0.25.0 — 2026-12-06

### Eklenenler

- **DeepSeek bakiye halkası.** DeepSeek Harness masaüstü uygulamasında değil de komut satırında (örneğin Claude Code'un başlattığı bir alt ajan olarak) çalışırken menü çubuğunda gözün yanında kalan bakiyeyi gösteren bir halka belirir; bakiyenin tamamı sağ tık menüsünde yazar.
- **DeepSeek bakiye uyarıları.** Bakiye son yüklemeden bu yana görülen en yüksek değerin %20'sine ya da 1 USD (7 CNY) altına inince halka turuncu olur ve bildirim gelir; bakiye bitince halka kırmızı olur, bildirim gelir ve kapak kapalıysa sesle söylenir.
- **Yeni ayar: DeepSeek bakiyesi.** Bakiye, Harness'ın kendi anahtarıyla yalnızca api.deepseek.com'dan okunur; Ayarlar'daki "Arka planda DeepSeek çalışırken bakiyeyi göster" ile kapatılır.

## 0.24.1 — 2026-12-06

### Değişenler

- **Çalışan ajanların hepsi yazar.** Menü çubuğunda ve sağ tık menüsünde artık yalnızca ilk ajan değil, çalışanların hepsi görünür: Claude'un arka planda başlattığı bir DeepSeek alt ajanı sürerken "Claude ve DeepSeek" yazar. Ad değişince günlüğe de yazılır.

### Düzeltilenler

- **Sırada bekleyen komut artık iş sayılır.** DeepSeek Harness ya da ChatGPT ajanının başlattığı bir komut hiçbir şey yazmadan ve işlemci kullanmadan bekliyorsa (başka bir derlemenin bitmesini bekleyen derleme gibi) ajan 10 dakika sonra boşta ya da 90 saniye sonra "sizi bekliyor" sayılıyordu; komut çalıştığı sürece iki saate kadar çalışıyor sayılır, otomatik oturum açık kalır.
- **Commit kimlikleri sesli okunmaz.** "e40862c8e, 428b4411c" gibi commit kimlikleri ve UUID'ler okunan metinden çıkarılır; yalnızca bunlardan oluşan parantez de atlanır. Sayılar, sözcükler, dosya adları ve adresler etkilenmez.

## 0.24.0 — 2026-12-04

### Eklenenler

- **⌃⌥D yanıt bekleyen soruyu okur.** Claude size seçenekli bir soru sorup yanıtınızı bekliyorsa son mesajın yerine soru ve seçenekleri (her seçeneğin adı ve açıklaması) okunur; pencerenin başlığında sohbetin adından önce "Soru" yazar. Soruyu yanıtlayınca yine son mesaj okunur.

## 0.23.0 — 2026-12-03

### Eklenenler

- **Hotspot parolası ilk bağlanmada yakalanır.** Hotspot parolasını girmediyseniz, Uykusuz hotspot'u telefondan açtırıp telefonun verdiği parolayla ilk kez başarıyla katıldığında bu parolayı Anahtar Zinciri'ne kaydeder. Telefon sonra uyandırılamazsa (kapalı Bluetooth, onu desteklemeyen bir macOS) hotspot'a kayıtlı parolayla katılır. Telefonda parola değişirse kayıt bir sonraki katılmada güncellenir; katılma başarısız olursa hiçbir şey kaydedilmez.

## 0.22.0 — 2026-12-03

### Eklenenler

- **Parolaları terminalden gizlice girme.** `Uykusuz --set-api-key` Claude API anahtarını, `Uykusuz --set-hotspot-password` hotspot parolasını sorar; yazdıklarınız ekranda görünmez, komut satırına ve günlüğe girmez ve Ayarlar'ın kullandığı Anahtar Zinciri kaydına yazılır. Hotspot ağ adı girilmemişse komut onu da sorar. Komut yalnızca gerçek bir terminal penceresinde çalışır, bu yüzden bir kodlama ajanı anahtarı ya da parolayı göremez.
- **README'de kurulumu ajana yaptırma.** Kodlama ajanına yapıştırılacak bir istem, gereken izinlerin tablosu ve kurulumdan ilk kullanıma giden bir çizim eklendi. Ajan parolaları sohbette istemez, terminal komutlarını size verir.

## 0.21.0 — 2026-12-03

### Eklenenler

- **ChatGPT ve DeepSeek Harness'ın yanıt beklediği anlaşılır.** Ajan bir komut için onay ya da bir soruya yanıt beklerken çalışıyor sayılmaz: Claude'daki bekleme süresi işler ve kapak kapalıysa Uykusuz "DeepSeek sizi bekliyor" ya da "ChatGPT sizi bekliyor" diye sesle söyler. Uyarı, bekleme başladıktan yaklaşık bir buçuk dakika sonra gelir.
- **Tur sürdükçe oturum açık kalır.** Uykusuz artık ajanın kendi oturum kaydından turun sürüp sürmediğini okur: model uzun süre sessizce düşünürken ya da uzun bir komut koşarken oturum bitmez, tur bitince bitiş süresi hemen işlemeye başlar. Kayıt okunamazsa önceki yöntem (dosya zamanı ve işlemci kullanımı) kullanılır.

### Değişenler

- Oturum bitiş bildirimleri ve sesli uyarılar çalışan ya da bekleyen ajanın adını söyler ("DeepSeek çalışmayı bıraktı", "ChatGPT hâlâ yanıtınızı bekliyor").
- Menü çubuğunda, hiçbir ajan çalışmıyorken yanıt bekleyen ajanın adı yazar.

## 0.20.1 — 2026-12-03

### Düzeltilenler

- **⌃⌥D yan sohbeti yalnızca ekranda açıkken okur.** Claude uygulamasında bir sohbetin yanında açılan yan sohbet, paneli kapattıktan sonra da odakta sayıldığı için ⌃⌥D onu okuyordu. Artık yan sohbete en son siz baktıysanız Uykusuz ekrana bir kez bakar: yan sohbetin yazısı görünüyorsa onu, görünmüyorsa açıldığı sohbeti okur. Bunun için ekran kaydı izni gerekir; izin yoksa açıldığı sohbet okunur. Odaktaki sohbet yan sohbet değilse ekrana hiç bakılmaz.

## 0.20.0 — 2026-12-03

### Eklenenler

- **Uykusuz sesinin yüksekliği.** Ayarlar > Kapak kapanınca yapılacaklar bölümünde Kısık, Normal ve Yüksek seçilir. Değişiklik bir sonraki okumada geçerli olur; Dinle ile denenir.

### Değişenler

- **Uykusuz sesi varsayılan olarak 5 dB daha kısık.** 0.12.3'teki yükseltme gürültülü yerde iyiydi ama video izledikten sonra okuma birden yüksek geliyordu. Varsayılan artık Normal; eski düzey Yüksek seçeneğidir.

### Düzeltilenler

- **Defter Android Studio gibi uygulamaları önerebilir.** Uygulamanın yolu süreçlerinin yolundan farklı görünüyorsa (sistem kısayolları yüzünden) Uykusuz onu tanıyamıyor, Claude da "kendiniz çıkın" demek zorunda kalıyordu. Artık uygulama kimliğinden de bulunur.
- **Android emülatörü adıyla görünür.** Emülatör artık qemu-system-aarch64 değil "Android emülatörü" olarak listelenir.
- **Defterin notları kalıcı bilgilerden oluşur.** Claude notlara bellek, takas ve pil sayılarıyla ne zaman ne önerdiğini de yazıyordu; bunlar her bakışta yeniden geldiği için artık yalnızca isteklerinizi ve değişmeyen bilgileri not eder.

## 0.19.0 — 2026-12-03

### Eklenenler

- **ChatGPT (Codex) ajanları kendiliğinden algılanır.** ChatGPT uygulamasında ya da `codex` komut satırında bir görev yürüdüğü sürece otomatik oturum açılır ve sürer. Kurulacak bir hook ya da açılacak bir ayar yoktur; uygulamanın yalnızca açık durması oturum açmaz.
- Oturumu yalnızca ChatGPT açık tutuyorsa menü çubuğunda geri sayım yerine "ChatGPT" yazar. Birden fazla ajan çalışıyorsa sıra Claude, ChatGPT, DeepSeek'tir.

### Değişenler

- README'de ChatGPT ve DeepSeek Harness tek bölümde anlatılır; onay sorularının bu ajanlarda ajanın kendi izin kipiyle belirlendiği de orada yazar.

## 0.18.1 — 2026-12-03

### Değişenler

- DeepSeek Harness uygulaması kapak kapanırken yalnızca içinde bir görev yürüyorsa korunur; görev yürümüyorsa "Diğer tüm uygulamaları dondur" açıkken diğer uygulamalar gibi dondurulur ve kapak açılınca kaldığı yerden sürer. 0.18.0 uygulamayı boştayken de dondurmuyordu. Claude'un başlattığı alt ajanlar ayrı süreçlerdir ve dondurulmaz.

## 0.18.0 — 2026-12-03

### Eklenenler

- **DeepSeek Harness ajanları kendiliğinden algılanır.** DeepSeek ajanı çalıştığı sürece otomatik oturum açılır ve sürer: hem Claude Code'un alt ajan olarak başlattığı komut satırı çalıştırmalarında hem de DeepSeek Harness uygulamasında yürüyen görevlerde. Kurulacak bir hook ya da açılacak bir ayar yoktur; uygulamanın yalnızca açık durması oturum açmaz.
- **Menü çubuğu kimin çalıştığını yazar.** Oturumu yalnızca DeepSeek açık tutuyorsa geri sayım yerine "DeepSeek", Claude da çalışıyorsa "Claude" yazar; sağ tık menüsündeki satır da aynı adı kullanır.

### Düzeltilenler

- Kapak kapanınca DeepSeek Harness artık dondurulmaz: "Diğer tüm uygulamaları dondur" açıkken uygulama donduruluyor, içinde yürüyen görev kapak açılana kadar duruyordu. Defter de DeepSeek Harness'ı kapatmayı önermez.

## 0.17.0 — 2026-11-13

### Eklenenler

- **Kapalı duran hotspot'u telefondan açtırır.** Kimseye bağlı olmayan bir iPhone ya da iPad hotspot'unu yayınlamadığı için Wi-Fi kopunca yapılan tarama onu bulamıyordu. Uykusuz artık, Wi-Fi menüsünün yaptığı gibi, Ayarlar'daki adı taşıyan ve Mac'le aynı Apple hesabındaki cihazdan Bluetooth üzerinden hotspot'unu açmasını ister, sonra o ağa katılır. macOS 26'da denendi; başka sürümlerde eski yol izlenir.
- **Parola yazmak gerekmez.** Ağ adını ve parolayı cihaz verir; parola yalnızca o katılma için kullanılır, kaydedilmez. Kayıtlı parola artık yalnızca yanıt vermeyen cihazlar (başka marka bir telefon gibi) için kullanılır.
- **Ayarlar > Ağ yedekleme'ye "Hotspot'u telefondan açtır" eklendi.** Varsayılan olarak açıktır.

### Düzeltilenler

- Hotspot adındaki kesme işaretinin biçimi artık fark etmez: klavyeden yazılan ' ile iOS'un cihaz adına koyduğu ’ aynı sayılır. Ad böyle yazıldığında hotspot hiç bulunamıyor, bilinen Wi-Fi ağına geri dönüş de hotspot'u tanımıyordu.
- Cihaz yanıt vermediğinde ve kayıtlı parola da olmadığında "parola kayıtlı değil" uyarısı yerine cihazın hotspot'unu açmadığı bildirilir; menüde parola uyarısı çıkmaz.

### Değişenler

- README'deki güncelleme adımlarına uygulamayı yeniden açan komut ve eski sürümün elle silinmesinin gerekmediği notu eklendi.

## 0.16.0 — 2026-11-12

### Eklenenler

- **Ağ kesintisinden duran Claude oturumu kendiliğinden sürer.** İnternet kesilince Claude Code yaklaşık üç dakika dener, sonra turu hatayla bitirir ve ağ geri gelse de siz "Try again" düğmesine basana kadar bekler. Artık Uykusuz ağın geri gelmesini bekler ve oturumu uyandırır; Claude yarım kalan işi kaldığı yerden sürdürür. Ayarlar > Claude, kod modu ve ekran bölümündeki "Ağ kesintisinden duran Claude oturumunu kendiliğinden sürdür" ile kapatılır.
- **Yalnızca ağ kesintisinde.** Kullanım ya da harcama sınırı, biten kredi, oturum açma sorunu, reddedilen bir istek ya da güvenlik nedeniyle gelen bir kısıtlama yüzünden duran oturuma dokunulmaz; onu yeniden denemek size kalır.
- **Beklerken Mac uyanık kalır.** Ağ beklenirken oturum bir saate kadar çalışıyor sayılır; böylece kapak kapalıyken Mac uyumaz ve hotspot'a geçiş denenmeye devam eder. Sonra Mac uyuyabilir; ağ altı saat içinde gelirse oturum yine sürdürülür. Bir oturum art arda en çok üç kez kendiliğinden sürdürülür; beklerken o oturuma siz yazarsanız Uykusuz hiçbir şey eklemez.

### Değişenler

- **Claude Code hook'u yenilenir.** Uykusuz açılışta kurulu `StopFailure` hook'unu arka planda çalışan yenisiyle değiştirir; yeni açılan Claude oturumlarında geçerli olur.
- **Yeni ağ bağlantısı.** Ağ kesintisinden duran bir oturum beklenirken beş saniyede bir Claude'un API sunucusuna (`api.anthropic.com`) bağlanmak denenir; bağlantı üzerinden hiçbir veri gönderilmez.

## 0.15.3 — 2026-11-06

### Düzeltilenler

- **Defter kullanımdaki simülatörü kapatmayı önermez.** Simulator uygulaması kapalıyken açık duran simülatörler boşta sanılıyordu; oysa bu simülatörleri çoğu zaman başka Claude Code oturumları kullanıyor. Artık Uykusuz, bir oturumun son altı saatte bir simülatörle çalıştığını kayıtlarından, ona bağlı bir süreç olduğunu da süreç listesinden anlar ve böyle bir simülatörü önermez; Claude da hangisinde hangi uygulamanın açık olduğunu görür.

## 0.15.2 — 2026-11-06

### Düzeltilenler

- **Tek bir başarısız pil okumasına yine 30 saniye tanınır.** Pil okunamadığında Uykusuz düzeyi 30 saniye sonra yeniden okur. Arada menüyü açtığınızda pil okunabildiyse bu yeniden okuma artık iptal edilir; önceden eski zamanında yine yapılıyordu ve menü o arada pili yine okuyamadıysa ikinci başarısız okuma 30 saniye beklenmeden sayılıp pil gücündeki oturum bitebiliyordu.

## 0.15.1 — 2026-11-06

### Düzeltilenler

- **Defter her yazdığınıza yanıt verir.** Deftere bir soru yazınca Claude bazen boş yanıt veriyor ve hiçbir şey görünmüyordu. Artık sorunuzu durum dökümüne bakarak yanıtlar; yine boş dönerse defter bunu söyler.
- **Docker Desktop ve tarayıcılar önerilebilir.** "Docker Desktop'tan çıkmamı ister misiniz?" gibi mesajların altında düğme yoktu: Ayarlar'daki ajan listesindeki uygulamaların hiçbiri önerilemiyordu. Artık yalnızca terminaller, Claude, Codex ve kod düzenleyicileri gibi ajanların çalıştığı uygulamalar ve Uykusuz korunur; Claude da hangilerinden çıkılamayacağını bilir.
- **"Evet" son mesaja gider.** Yeni bir öneri gelince yanıtlanmamış eskisi kapanır; böylece onayınız önünüzdeki mesaj yerine eski bir öneriyi çalıştırmaz.

## 0.15.0 — 2026-11-05

### Eklenenler

- **Defter.** Claude API anahtarı kayıtlıysa Uykusuz, siz Mac'in başındayken iki saatte bir Mac'e bakar ve Claude'a boşuna kaynak harcayan bir şey olup olmadığını sorar: kimsenin kullanmadığı bir simülatör, hiç kapsayıcı yokken bellek tutan Docker Desktop, takası dolduran bir uygulama gibi. Söylenecek bir şey varsa menüdeki Defter'e yazar, yoksa hiçbir şey yazmaz.
- **Az bildirim, yanıt yazılabilir.** Bildirim en fazla dört saatte bir gelir ve aynı öneri tekrarlanmaz. Bildirimdeki Yanıtla alanına ya da Defter penceresine yazarsınız; Claude yanıt verir ve "bu simülatör açık kalsın" gibi isteklerinizi sonraki bakışlar için not eder.
- **Yalnızca onayla.** Uykusuz yalnızca önerdiği tek işi siz onaylarsanız yapar: bir simülatörü kapatmak, bir uygulamadan çıkmak ya da bir Docker kapsayıcısını durdurmak. Terminal ve ajan uygulamalarından hiçbir zaman çıkılmaz.
- **`Uykusuz --mac-snapshot`** Claude'a gidecek dökümü hiçbir şey göndermeden yazdırır.

### Değişenler

- **Yeni ağ isteği.** Defter açıkken ve API anahtarı kayıtlıyken iki saatte bir, siz yanıt yazınca da `api.anthropic.com`'a birer istek gider. İstekte uygulama, simülatör ve kapsayıcı adlarıyla kullanım sayıları bulunur; pencere başlıkları, dosya adları ve komut satırları bulunmaz. Ayarlar > Defter'den kapatılır.

## 0.14.1 — 2026-11-05

### Düzeltilenler

- **⌃⌥S yeni bir kurulumdan sonra da çalışır.** macOS ekran kaydı iznini uygulamanın imzasına bağlar ve Uykusuz her kurulumda yeniden imzalanır; eski izin Sistem Ayarları'nda açık görünse de geçmiyor, kapatıp açmak da onu yenilemiyordu. Artık yeni bir kurulumun ilk açılışında Uykusuz kendi eski izin kaydını siler; ilk ⌃⌥S'de Sistem Ayarları açılır, orada Uykusuz'u açmanız yeter.
- **İzin uyarısı doğru yolu gösterir.** Pencere artık "kapatıp yeniden açın" demiyor: Uykusuz'u açmanızı, açık göründüğü hâlde çalışmıyorsa – düğmesiyle kaldırıp ⌃⌥S'ye yeniden basmanızı söyler. İlk basışta Sistem Ayarları doğrudan açılır.

## 0.14.0 — 2026-11-05

### Eklenenler

- **⌃⌥D onay bekleyen planı okur.** Claude bir plan sunup onayınızı bekliyorsa ⌃⌥D ve Son yanıtı dinle son mesajın yerine planı okur; pencerenin başlığında sohbetin adından önce "Plan" yazar. Plan, `~/.claude/plans` altındaki dosyasından okunur, böylece dosyada sonradan değiştirdikleriniz de okunur; dosya orada değilse Claude'un onaya sunduğu metin okunur.
- **Yalnızca onay aşamasında.** Planı onaylayınca ya da geri çevirince ⌃⌥D yine son mesajı okur; üzerinde çalışılan bir plan her basışta yeniden okunmaz. Claude planı düzeltip yeniden sunarsa yeni plan okunur.

## 0.13.0 — 2026-11-01

### Eklenenler

- **Okunan kelime ekrandaki yazının üzerinde işaretlenir.** Claude'un yanıtını ya da seçilen alanı dinlerken yazı ekranda görünüyorsa kelime yazının kendisinde saydam bir işaretle gösterilir, sağ üstteki pencerede yalnızca başlık, düğmeler ve çubuk kalır. Sohbetin yazısı değişmez, işaret tıklamaları engellemez ve okuma aynı kalır: aynı ses, aynı Türkçe okunuş.
- **Okunan yer ekranda değilse yazı pencerede görünür.** Pencere hangi yöne kaydırmanız gerektiğini de söyler; kaydırınca işaret yeniden yazının üzerine geçer. Uykusuz sohbeti kendisi kaydırmaz.
- **Ayarlar > Claude'un yanıtını dinle** bölümündeki yeni seçenek bunu kapatır; kapalıyken yazı eskisi gibi pencerede izlenir.

### Değişenler

- **Ekran kaydı izni artık ⌃⌥D'de de kullanılır.** Bir uygulama başka bir uygulamanın penceresine yazamadığı için Uykusuz kelimenin yerini ekrandan okuyarak bulur: okuma sürerken iki saniyede bir ve siz kaydırınca ya da tıklayınca ekrana bakar. Görüntü bellekte kalır, hiçbir şey diske yazılmaz ya da gönderilmez. İzin yoksa pencere bunu söyler ve yazı orada izlenir. Uygulama her kurulumda yeniden imzalandığı için izni bu kurulumdan sonra yenilemek gerekir.

## 0.12.4 — 2026-11-01

### Düzeltilenler

- **Testler menü çubuğunda göz yakıp söndürmez.** Uygulamanın testleri çalışırken menü çubuğuna gerçek bir Uykusuz simgesi koyuyordu; testler art arda çalışınca göz iki saniyede bir belirip kaybolduğu için uygulama açılıp kapanıyor gibi görünüyordu. Test sürecinde simge artık gizlidir; uygulamanın kendisinde bir şey değişmedi.

## 0.12.3 — 2026-11-01

### Değişenler

- **Uykusuz sesi daha yüksek.** Okuma ve uyarılar yaklaşık 10 dB, yani kulağa iki kat kadar yüksek duyulur: doğal ses müzik ve videoların, 0.11.0'a kadar kullanılan Mac sesinin de altında kalıyordu. En çok ünsüzler ve kelime sonları yükselir, bu yüzden gürültülü yerde daha iyi anlaşılır; tepe noktaları sınırlandığı için ses patlamaz. Sessiz bir yerde fazla gelirse Mac'in sesini kısın.

## 0.12.2 — 2026-11-01

### Düzeltilenler

- **Sen yokken özeti bütün oturumları sayar.** Özet yalnızca en yeni dört oturumu gördüğü için daha fazlası çalışırken "dört oturum" diyordu. Artık çalışan ve sizi bekleyen oturumların tamamı sayılır; uzun bir komutu bekleyen ya da siz gitmeden soru sormuş oturumlar da buna dahildir ve aynı oturum iki kez sayılmaz.
- **Sizi bekleyen oturum özetin dışında kalmaz.** Daha yeni oturumlar varken onayınızı bekleyen bir oturum özette hiç geçmeyebiliyor, özet "onay bekleyen yok" diyebiliyordu. Artık ayrıntısına önce sizi bekleyen oturumlar için bakılır; ayrıntısına bakılan oturum sayısı dörtten sekize çıktı, kalanlar adı ve durumuyla özete girer.
- **Kapanmış oturum çalışıyor görünmez.** Süreci biten bir oturum özette "hâlâ çalışıyor" diye geçmez.

## 0.12.1 — 2026-11-01

### Düzeltilenler

- **Şarj aleti takılınca otomatik oturum geri gelir.** Oturum pil alt sınırında bittikten sonra Claude çalışmayı hiç bırakmıyorsa otomatik oturum, Mac şarja takılsa bile yeniden açılmıyor ve menü çubuğundaki göz kapalı kalıyordu; birkaç Claude oturumu aynı anda çalışırken bu saatlerce sürebiliyordu. Artık şarj aleti takılınca ya da pil eşiğin 5 puan üstüne çıkınca oturum kendiliğinden açılır. Elle bitirdiğiniz ya da kritik ısı veya okunamayan pil yüzünden biten oturum, önceki gibi Claude bir kez durup yeniden başlayana kadar açılmaz.
- **Testler klavye odağını almaz.** Uygulamanın testleri süre kutularını açarken klavye odağını alıyor, o anlarda başka bir uygulamaya yazılanlar oraya ulaşmıyordu. Test sürecinde görünmez panel artık odak almaz; uygulamanın kendisinde süre kutuları eskisi gibi çalışır.

## 0.12.0 — 2026-11-01

### Eklenenler

- **Seçilen alanı dinleme.** ⌃⌥S kısayoluna ya da göze sağ tıklayınca açılan menüdeki Alan seçip dinle öğesine basınca ekran kararır; fareyle çizdiğiniz alandaki yazı, ekranın sağ üstündeki küçük pencerede okunur. Okunan kelime vurgulanır, ❚❚ durdurur, çubuk ve ileri geri düğmeleri çalışır. Tarayıcıda, PDF'te, terminalde ya da bir resimde aynı şekilde çalışır; sütunlar, liste maddeleri ve tablo hücreleri sırayla, ayrı ayrı okunur.
- **Ayarlar > Seçilen alanı dinle.** Kısayolu açıp kapatır; başka bir uygulama ⌃⌥S kısayolunu kendine ayırmışsa bunu söyler.

### Değişenler

- **Yeni izin: ekran kaydı.** Yalnızca bu özellik için gerekir ve ilk basışta sorulur. Uykusuz ekrana yalnızca siz alan çizdikten sonra bir kez bakar, kendi pencereleri görüntüye girmez; görüntü bellekte kalır, yazı bu Mac'te tanınır, hiçbir şey diske yazılmaz ya da gönderilmez. Uygulama her kurulumda yeniden imzalandığı için izni yeni bir kurulumdan sonra yenilemek gerekir.

## 0.11.0 — 2026-11-01

### Eklenenler

- **Doğal Türkçe ses.** Uyarıları, özeti ve Claude'un yanıtını artık Uykusuz'la gelen yapay zekâ sesi okur. Ses bu Mac'te çalışır, ağa çıkmaz, hiçbir şey indirmez ve yalnızca okurken yüklenir; okuma bittikten 30 saniye sonra bellekten çıkar.
- **Teknik metin düzgün okunur.** `README`, `commit`, `API` ya da `Keychain` gibi kelimeler Türkçe okunuşuyla söylenir ve ekleri okunuşa uyar; sayılar, tarihler ve saatler ekleriyle okunur, `SummaryPlayer` gibi adlar parçalarına ayrılır, parantez içindeki kod adları ve `>` gibi işaretler okunmaz.
- **`Uykusuz --voice-check`** sesin çalışıp çalışmadığını ses çıkarmadan söyler.

### Değişenler

- **Varsayılan ses değişti.** Ayarlar > Kapak kapanınca yapılacaklar bölümündeki Doğal Türkçe ses seçeneği varsayılan olarak açıktır; kapatınca Mac'in Türkçe sesi okur. Ses yüklenemez ya da ses çıkışı açılamazsa okumayı yine Mac'in sesi sürdürür.
- **Uygulama büyüdü.** Ses dosyaları uygulamaya yaklaşık 33 MB ekler.

## 0.10.4 — 2026-11-01

### Düzeltilenler

- **Kısayol çakışması bildirilir.** Başka bir uygulama ⌃⌥D kısayolunu kendine ayırmışsa Ayarlar > Claude'un yanıtını dinle bölümü artık bunu söyler; önceki sürümde bu uyarı hiç çıkmıyordu. macOS diğer durumları bildirmez; o uygulama da aynı kısayolu kullanıyorsa ikisi de tepki verebilir.

## 0.10.3 — 2026-11-01

### Düzeltilenler

- **Docker kuralı, kapsayıcısını bekleyen işi dondurmaz.** "Çalışan kapsayıcı yokken Docker Desktop'ı duraklat" açıkken, imajını indirdiği için kapsayıcısını henüz açmamış bir `docker run` ya da `docker compose up` sürerken kapak kapanırsa Docker duraklatılıyor ve iş kapak açılana kadar asılı kalıyordu. Artık iki denetim de `docker ps -q` boş döndüğünde bu komutlara bakar; biri sürüyorsa Docker çalışır durumda kalır.
- **Kapsayıcı olarak görünmeyen diğer uzun işler.** `docker create`, `start`, `restart`, `load`, `import`, `save`, `export`, `commit`, `cp`, `prune`, `rm`, `rmi` ile `docker compose scale`, `watch` ve `down` sürerken de Docker duraklatılmaz. iPhone'a giden Docker mesajları değişmedi: yine yalnızca `build`, `pull` ve `push` komutlarını iş sayar, günlerce açık kalan bir `docker compose up` için mesaj gitmez.

## 0.10.2 — 2026-11-01

### Düzeltilenler

- **Kapalı kapağın altında yanık kalan ekran.** Uykusuz'un ekranı karartamadığı durumlarda (henüz ölçülmemiş bir macOS sürümü ya da okunamayan parlaklık) klavye ışığı da zaten kapalıysa (macOS onu gün ışığında kapatır) ekrandan uyuması istenmiyor ve ekran kapak kapalıyken yanık kalıyordu; 0.7.1'den beri böyleydi. Artık Uykusuz ekranın uyumasını ister ve kapak açılınca uyandırır, klavye ışığına yine dokunmaz. Ekranı açık tutan bir uygulama varken macOS bu isteği yok sayar.

## 0.10.1 — 2026-11-01

### Düzeltilenler

- **Sen yokken özeti süreleri karıştırmaz.** Özet, uzakta kaldığınız süreyi Claude'un çalışma süresi gibi gösteriyor, kapak hiç kapanmamış olsa bile "Kapak kapalıyken" diyordu. Artık "9 saat 4 dakika uzaktaydınız. Bu sürede Claude ... üzerinde çalıştı." der ve Claude'un en son çalıştığı saati yazar. Özeti Claude yazıyorsa ona da bu sürenin çalışma süresi olmadığı söylenir.
- **Uyanışta gereksiz oturum açılmaz.** Açık bırakılmış bir komut (örneğin bir veritabanı bağlantı aracı) Mac uykudan uyanırken birkaç an işlemci kullanınca Claude çalışıyor sayılıyor, kapak kapalıyken bile otomatik oturum açılabiliyordu. Artık Mac uyandıktan sonraki ilk 2 dakikada böyle bir komutun işlemci kullanımı sayılmaz; yeni başlayan komutlar ve Claude'un yürüttüğü görevler bundan etkilenmez.

## 0.10.0 — 2026-11-01

### Değişenler

- **Claude'un yanıtı artık siz isteyince okunur.** Claude bir işi bitirince kendiliğinden okumak yerine, Claude uygulamasında baktığınız sohbetin son mesajı Control+Option+D (⌃⌥D) kısayoluna ya da göze sağ tıklayınca açılan menüdeki "Son yanıtı dinle" öğesine basınca okunur. Aynı sohbette okuma sürerken yeniden basınca durur; başka bir sohbete geçip basınca o sohbetin yanıtı okunur.
- **Kendiliğinden okuma kaldırıldı.** "Claude'un yanıtını sesli oku" ayarı yok; Claude'un yanıtı artık diske de yazılmaz. Kısayol Ayarlar > Claude'un yanıtını dinle bölümünden kapatılır.

## 0.9.4 — 2026-11-01

### Değişenler

- **Uzun süreler.** Sen yokken özetinde, Docker mesajında ve sesli uyarıda süre yalnızca dakikayla yazılıyordu ("544 dakika"). Artık gün, saat ve dakikayla yazılır: "9 saat 4 dakika", "1 gün 2 saat 5 dakika". Özeti Claude yazıyorsa ona verilen süre de böyledir.

## 0.9.3 — 2026-11-01

### Düzeltilenler

- **Docker kuralı süren işi dondurmaz.** "Çalışan kapsayıcı yokken Docker Desktop'ı duraklat" açıkken, kapsayıcı olarak görünmeyen bir `docker build`, `docker pull` ya da `docker push` sürerken kapak kapanırsa Docker duraklatılıyor ve iş kapak açılana kadar asılı kalıyordu. Artık iki denetim de bu komutlara bakar; biri sürüyorsa ya da süreç tablosu okunamıyorsa Docker çalışır durumda kalır.

## 0.9.2 — 2026-11-01

### Düzeltilenler

- **Kayıtlı klavye ışığı düzeyi.** Geri yüklemesi daha önce reddedilmiş bir klavye ışığı düzeyi kayıtlıyken kapak, ışık kapalıyken kapanırsa düzey artık kapak açılınca geri yüklenir. 0.7.1'den beri macOS'in uyanırken geri getirdiği düzey elle ayarlanmış sanılabiliyor ve kayıtlı düzey silinebiliyordu.

## 0.9.1 — 2026-11-01

### Düzeltilenler

- **Kurulumdaki derleme uyarıları.** Kurulum sırasında görünen iki derleme uyarısı giderildi; uygulamanın davranışı değişmedi.

## 0.9.0 — 2026-10-31

### Eklenenler

- **Docker kullanılırken iPhone'a haber.** iMessage açıkken ve Mac'in başında değilken Docker Desktop'ta bir iş sürüyorsa (yeni açılan ya da yoğun çalışan bir kapsayıcı, `docker build`, `pull` ya da `push`) bir mesaj, iş bitince bir mesaj daha gelir; mesajda kapsayıcıların adı ve işin süresi yazar. Boşta açık duran kapsayıcılar için mesaj gitmez. Ayarlar > Claude sizi beklerken iPhone'a haber ver > Docker kullanılırken de haber ver ile kapatılır.

### Düzeltilenler

- **Mesaj hangi oturumu söylüyor.** Aynı anda çok sayıda Claude oturumu çalışırken iMessage "Uykusuz: Claude işini bitirdi ve yeni isteğinizi bekliyor." diye, oturumun adı ve son mesajı olmadan geliyordu. Artık her mesaj ilgili oturumun adıyla başlar. Oturuma ad verilmemişse Claude'un ürettiği ad, o da yoksa klasörün adı yazılır.

## 0.8.0 — 2026-10-31

### Eklenenler

- **Claude'un yanıtını dinleme.** Claude bir işi bitirince yalnızca size yazdığı son mesaj, ekranın sağ üstündeki küçük pencerede sesli okunur; önceki adımlar okunmaz. Kod blokları atlanır, bağlantı adresleri okunmaz, dosya yollarının yalnızca adı söylenir. Varsayılan olarak kapalıdır; göze sağ tıklayınca açılan menüdeki "Claude'un yanıtını sesli oku" ya da Ayarlar > Claude'un yanıtını dinle ile açılır. Claude Code hook'larının kurulu olması gerekir.
- **Son yanıtı dinle.** Kapak kapalıyken ya da ekran kilitliyken okunmayan son yanıtı, göze sağ tıklayınca açılan menüden sonradan dinlersiniz.

### Değişenler

- **Okuma penceresi uzun metni kaydırır.** Pencereye sığmayan bir metin kaydırılır ve okunan paragrafı izler; kısa özetlerin görünümü aynı kalır.

## 0.7.5 — 2026-10-27

### Düzeltilenler

- **Video izlerken ekran kararmaz.** Bir video oynarken (tarayıcı ya da oynatıcı ekranı açık tutarken) boşta siyah ekran ekranı karartmaz ve oturumu kilitlemez. Karanlıkken bir video başlarsa ekran geri açılır; süreler video bitince yeniden başlar, böylece video biter bitmez ekran kararmaz.

## 0.7.4 — 2026-10-22

### Eklenenler

- **Kilit açılınca özet.** "Sen yokken" özeti artık kilit açılınca da gelir: ekran en az 3 dakika kilitli kaldıysa, ister Ctrl+Cmd+Q ile ister boşta siyah ekranın kilidiyle, döndüğünüzde Claude'un o sırada yaptıkları gösterilir. Boşta siyah ekranın kilidinde süre, Mac'e son dokunduğunuz andan sayılır.

### Değişenler

- **Özet kilit ekranının arkasında kalmaz.** Kapağı kilit ekranında açarsanız özet, kilidi açtığınızda gelir; kapak ve kilit aynı yokluk sayılır ve özet bir kez gösterilir.

## 0.7.3 — 2026-10-22

### Eklenenler

- **Kararmış ekranı kilitleme.** Oturum sürerken kapak açıkken ekran karardıktan sonra 15 dakika dönmezseniz Uykusuz oturumu kilitler. Ekran koruyucu açılmaz ve ekran karanlık kalır; döndüğünüzde kilit ekranı gelir. Claude ve oturum çalışmayı sürdürür. Süre Ayarlar > Claude, kod modu ve ekran bölümündeki "Karardıktan sonra kilitle" ile değişir; 0 kilitlemeyi kapatır.

## 0.7.2 — 2026-10-21

### Eklenenler

- **İzin isteklerini otomatik onaylama.** Ayarlar > Claude, kod modu ve ekran bölümündeki "Claude'un izin isteklerini otomatik onayla" açıkken Uykusuz, Claude'un komut çalıştırma, dosya düzenleme ve araç kullanma izinlerini sizin yerinize hemen onaylar; plan ya da auto modunda da onay penceresi sizi bekletmez. Claude'un soruları ve plan onayları size kalır, Claude ayarlarınızdaki deny kuralları yine geçerlidir. Varsayılan olarak kapalıdır ve yeni açılan oturumlarda geçerli olur.

### Değişenler

- **Onay penceresi hook'u.** Uykusuz açılışta, daha önce kurduğunuz Claude Code hook'larından onay penceresi olayınınkini, karar yazabilen yeni komutla yeniler; ayar kapalıyken bu hook da önceki gibi hiçbir şey yazmaz.

## 0.7.1 — 2026-10-21

### Düzeltilenler

- **Akşam klavye ışığı.** Kapak kapanırken klavye ışığı zaten kapalıysa (macOS onu gün ışığında kendisi kapatır) Uykusuz artık ona dokunmaz ve kapak açılınca kapalı düzeyi geri yazmaz. Önceden bu, ışığı kapalıya sabitliyordu ve akşam klavyeyi kullanmaya başlayınca ışık yanmıyordu.
- **Kilidi anında algılama.** Telefondan yanıt açıkken Uykusuz, ekranı kilitlediğiniz, kapağı kapattığınız ya da ekranlar karardığı anda Claude'un telefon bildirimlerini açar; döndüğünüzde de hemen susturur. Önceden bu 5 saniyeyi bulabiliyordu ve kilitler kilitlemez gelen bir soru telefona düşmeyebiliyordu.

## 0.7.0 — 2026-10-21

### Eklenenler

- **Telefondan yanıt.** Claude uygulamasının Remote Control'ü açıkken oturumlar iPhone'daki Claude uygulamasında kendi adlarıyla görünür; yanıt ya da onay doğrudan ilgili oturuma gider. Ayarlar > Telefondan yanıt açıkken Claude'un telefon bildirimleri yalnızca siz uzaktayken (kapak kapalı, ekran kilitli ya da 2 dakikadır dokunulmamış) gelir.
- **Yanıt için uyanık kalma.** Telefondan yanıt açıkken otomatik oturum, Claude durduktan ya da beklemeye başladıktan sonra seçilen süre (varsayılan 30 dakika) kadar sürer; böylece telefondan verilen yanıt Mac'i uyanık bulur.
- **Claude sizi beklerken iPhone'a haber.** Kapak kapalıyken, ekran kilitliyken ya da 2 dakikadır Mac'e dokunulmadıysa, bir Claude Code oturumu onay ya da yanıt beklemeye başlayınca veya işini bitirip yeni isteğinizi bekleyince Uykusuz, Ayarlar'da yazdığınız telefon numarasına ya da Apple ID e-postasına Mac'teki Mesajlar üzerinden bir iMessage gönderir. Varsayılan olarak kapalıdır; Ayarlar > Claude sizi beklerken iPhone'a haber ver bölümünden açılır.
- **Mesajı Claude yazar.** Her mesaj Claude'un kenar çubuğundaki oturum adıyla başlar. Claude API anahtarı kayıtlıysa gerisi Claude'un ne yaptığını ve sizden ne beklediğini en çok iki cümleyle anlatır; anahtar yoksa ya da istek başarısız olursa Claude'un son mesajının sonu gider.
- **Gereksiz mesaj yok.** Bekleme ya da bitiş 45 saniye sürmeden, Mac'in başındayken ya da aynı oturum için 10 dakika dolmadan mesaj gitmez; durdurulan bir tur, kapatılan bir oturum ve yanıtlanmadan kalan bir bekleme bitiş sayılmaz. Siz başındayken başlayan bir bekleme, 10 dakika içinde Mac'ten uzaklaşırsanız yine bildirilir.
- **Deneme mesajı.** Ayarlar'daki düğme bir deneme mesajı gönderir; macOS'un Mesajlar izni sorusu da ilk gönderimde çıkar.

## 0.6.0 — 2026-10-21

### Eklenenler

- **Bilinen Wi-Fi ağına geri dönüş.** Oturum sürerken hotspot'tayken Uykusuz 2 dakikada bir çevreyi tarar; daha önce bağlandığınız ve parolası olan bir ağ yeterince güçlüyse hotspot'tan ayrılır ve macOS o ağa kendi kayıtlı parolasıyla bağlanır. Uykusuz ağ seçmez, Wi-Fi parolalarını görmez ve daha önce bağlanmadığınız bir ağa yönelmez.
- **Parolasız ağa düşmeme.** Çevrede bilinen parolasız bir ağ varsa hotspot'tan ayrılmaz; macOS yine de parolasız bir ağa bağlanırsa Uykusuz oradan ayrılıp hotspot'a döner. Başarısız bir denemeden sonra 10 dakika bekler. Ayarlar > Ağ yedekleme'deki "Bilinen Wi-Fi ağına geri dön" ile kapatılır.

## 0.5.1 — 2026-10-21

### Eklenenler

- **Hotspot katılma ayarı denetimi.** Hotspot ayarlıyken Ayarlar > Ağ yedekleme, macOS'taki "Erişim noktalarına katılmak için sor" seçeneğinin Otomatik olup olmadığını gösterir; Otomatik değilse turuncu bir uyarı ve Wi-Fi ayarlarını açan bir düğme çıkar. Denetim hotspot parolası kaydedilince ve Uykusuz'a geri dönülünce yinelenir; oturum başlarken de günlüğe yazılır.

## 0.5.0 — 2026-10-21

### Değişenler

- **Özet artık kendiliğinden okunmaz.** Kapak açılınca "Sen yokken" özeti bildirim ve sesli okuma yerine ekranın sağ üstünde küçük bir pencerede görünür; siz ▶ düğmesine basmadan ses çıkmaz. Pencere öndeki uygulamanın odağını almaz; kapak yeniden kapanınca okuma durur ve pencere kapanır.

### Eklenenler

- **Özet oynatıcısı.** Okurken okunan kelime metinde vurgulanır; ❚❚ durdurur, ◀◀ ve ▶▶ beşer kelime geri ve ileri gider, çubuğu sürükleyince okuma o kelimeden sürer.
- **Son özeti göster.** Göze sağ tıklayınca açılan menüden son özet yeniden açılır.

## 0.4.0 — 2026-10-21

### Eklenenler

- **En iyi Türkçe ses.** Sesli uyarılar ve "Sen yokken" özeti artık Mac'te kurulu en iyi Türkçe sesle söylenir: Premium, yoksa Gelişmiş, yoksa macOS ile gelen basit Yelda. Sistem Ayarları > Erişilebilirlik > Seslendirilen İçerik bölümünden "Yelda (Gelişmiş)" indirilince Uykusuz onu yeniden başlatmadan kullanmaya başlar.
- **Ses satırı ve Dinle.** Ayarlar > Kapak kapanınca yapılacaklar bölümünde kullanılan ses görünür; Dinle düğmesi örnek bir cümleyi o sesle çalar. Yalnızca basit ses kuruluysa Gelişmiş sesin nereden indirileceği yazar.

## 0.3.2 — 2026-10-21

### Düzeltilenler

- **Özetin süresi.** Ayarlar'daki "Son 2 saati şimdi özetle" düğmesi ve --away-digest önizlemesi, kapak kapanmamışken de özete "Kapak kapalıyken" diye başlıyordu; artık "Son 120 dakikada" gibi başlar. Kapak açılışındaki özet değişmedi.

## 0.3.1 — 2026-10-21

### Düzeltilenler

- **Gece boyu uyanık kalma.** Claude'un arka planda başlatıp açık bıraktığı bir komut (örneğin günlerdir çalışan bir veritabanı bağlantı aracı) Claude çalışıyor sayılıyor ve otomatik oturumu hiç bitirmiyordu; Mac bu yüzden bütün gece uyanık kalabiliyordu. Arka plandaki bir komut artık yalnızca yeni başladıysa ya da son 5 dakikada işlemci kullandıysa sayılır; derleme ve test gibi işler sayılmaya devam eder.

## 0.3.0 — 2026-10-21

### Eklenenler

- **Claude yanıt beklerken.** Claude bir komut için onay, bir soru için yanıt ya da bir plan için onay beklerken çalışıyor sayılmaz; bekleme süresi (varsayılan 5 dakika) içinde yanıt gelmezse otomatik oturum biter ve Mac uyur, yanıt verince yeniden başlar. Kapak kapalıysa Uykusuz bunu sesle söyler. Ayarlar > Claude, kod modu ve ekran bölümünden kapatılır ya da süresi değiştirilir.
- **Sen yokken özeti.** Kapak en az 3 dakika kapalı kaldıysa, açılınca Claude'un o sırada yaptıkları bir bildirimde bir iki cümleyle anlatılır ve sesli okunur. Anahtar kayıtlı değilse özet bu Mac'te sayılarla yazılır ve hiçbir yere gönderilmez. Ayarlar > Sen yokken özeti bölümündeki düğme son 2 saati hemen özetler.
- **Claude API anahtarıyla özet.** Ayarlar'da bir Claude API anahtarı kaydederseniz özeti Claude yazar (varsayılan Claude Opus 5.5). Uygulamanın tek ağ isteği budur: yalnızca api.anthropic.com'a gider ve yalnızca oturum başlıklarını, araç sayılarını, düzenlenen dosyaların adlarını, komut açıklamalarını ve Claude'un son mesajlarının sonunu içerir; dosya içerikleri, komut satırları ve çıktıları gönderilmez. Anahtar giriş Anahtar Zinciri'nde saklanır.

### Değişenler

- **Daha fazla Claude Code hook'u.** Hook'lar artık onay penceresini, soruyu, plan onayını, reddedilen izni, onaydan sonra hata veren aracı ve API hatasıyla biten turu da bildirir. Uykusuz açılışta, daha eski bir sürümün kurduğu hook'lara eksik olayları kendiliğinden ekler.

### Düzeltilenler

- **Tek kopya.** Uykusuz zaten çalışırken ikinci bir kopyası açılmaz; bu sürümün tanımadığı bir seçenekle (örneğin --away-digest yazım hatasıyla) yapılan çalıştırma da uygulamayı açmaz. Programı doğrudan çalıştırmak ikinci bir kopya açabiliyordu ve iki kopya aynı oturum dosyalarını paylaşıp birbirinin işine karışıyordu.

## 0.2.0 — 2026-10-21

Sürüm notlarının başladığı sürüm. Öne çıkanlar:

- **Claude ile otomatik oturum.** Claude Code bir görev yürüttüğü sürece oturum kendiliğinden açılır, arka planda 2 saatlik dilimlerle uzar ve Claude 5 dakika çalışmayınca biter. Menü çubuğunda geri sayım yerine "Claude" yazar; yazıya tıklayıp süre girince oturum sizin olur.
- **Otomatik oturumu duraklatma.** Otomatik oturumu basılı tutarak bitirince ya da sağ tık menüsündeki "Otomatik oturumu duraklat" ile otomatik oturum 15 dakika, 1 saat, 3 saat ya da seçilen bir saate kadar duraklatılır. Duraklatma sürerken menü çubuğunda kapalı gözün yanında bir duraklatma işareti görünür.
- **Claude Code hook'larıyla görev algılama.** Kuruluyken Claude yalnızca bir görev yürütürken çalışıyor sayılır.
- **Kod modu.** Oturum sürerken kapak açıksa ve Claude çalışıyorsa Düşük Güç Modu açılır.
- **Boşta siyah ekran.** Oturum sürerken kapak açıkken ekran koruyucu ve ekran uykusu çalışmaz; 60 sn girdi olmazsa ekran kararır, 30 sn olmazsa klavye ışığı söner.
- **Türkçe sesli uyarılar.** Kapak kapalıyken pil, ısı ve oturum sonu uyarıları sesli söylenir.
- **Varsayılanlar.** Pil eşikleri %30 (Düşük Güç Modu) ve %20 (oturum sonu); "diğer tüm uygulamaları dondur" açık; dondurma listesinde WhatsApp, Word, Excel ve ParaView var.
- **Giriş öğesi.** Kurtarma ajanı Sistem Ayarları > Genel > Giriş Öğeleri ve Uzantılar'da Uykusuz adıyla görünür.
- **Ağ isteği yok.** Uykusuz hiçbir ağ isteği yapmaz.
- **Belgeler.** Türkçe README, kurulum, kapak ve kurtarma belgeleri ile yeniden çizilen görseller.
