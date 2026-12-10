---
name: install-uykusuz
description: Uykusuz'u (bir Mac'i süreli bir oturum boyunca uyanık tutan macOS menü çubuğu uygulaması) Mustafa-Ghn/uykusuz deposunun bir çalışma kopyasından kaynak koddan derleyerek kurar ya da yükseltir. Kullanıcı Uykusuz'u kurmak, güncellemek ya da yeniden kurmak istediğinde kullanın.
---

# Uykusuz'u kurma

Uykusuz hazır derlenmiş bir paket olarak yayımlanmaz;
https://github.com/Mustafa-Ghn/uykusuz deposunun bir çalışma kopyasından
`./scripts/install.sh` ile derlenerek kurulur. Ayrıntılar çalışma
kopyasındaki `docs/install.md` dosyasının "Kaynaktan derleme", "Neler kurulur"
ve "Yükseltmeler" bölümlerindedir. O sayfayı okuyun, ardından bu adımları
izleyin. `sudo` komutunu asla kendiniz çalıştırmayın ve ona asla parola
vermeyin. Bir adım yönetici parolası gerektirdiğinde kullanıcıya Terminal'de
çalıştıracağı komutun tam hâlini verin ve bittiğini söylemesini bekleyin.

1. **Mac'i denetleyin.** Uykusuz macOS 15 ya da üstünü gerektirir
   (`sw_vers -productVersion`). macOS 15'te hotspot'u telefondan açtırma,
   hotspot katılma ayarını okuma ve ekran parlaklığını kısma kapalı kalır;
   kullanıcıya bunu söyleyin. Apple Silicon bir Mac'te
   `sysctl -n hw.optional.arm64` komutu `1` yazdırır. Intel bir Mac'te
   kaynaktan derleme denenmemiştir; kullanıcıya bunu söyleyin. Derleme için
   Swift 6.2 ya da üstünü içeren Xcode gerekir (`swift --version`).
2. **Çalışma kopyasını hazırlayın.** Kullanıcının bu deponun bir çalışma
   kopyası zaten varsa onu kullanın ve `git pull` ile güncelleyin. Yoksa
   klonlayın:

   ```bash
   git clone https://github.com/Mustafa-Ghn/uykusuz.git
   cd uykusuz
   ```

   Klonlama GitHub kimlik doğrulaması isterse bunu kullanıcının
   kendisinin yapmasını isteyin (örneğin `gh auth login`); kimlik bilgilerini
   sormayın ve hiçbir yere girmeyin.
3. **Kurulumu kullanıcıya bırakın.** `./scripts/install.sh` uygulamayı
   derler ve sudoers kuralı için yönetici parolasını sorar; bu yüzden bu komutu
   kullanıcıya verin, kendiniz çalıştırmayın. Kullanıcı çalıştırmadan önce ona
   kurulum betiğinin bir sudoers kuralı eklediğini söyleyin. Bu kural, hesabının
   şu dört `pmset` güç komutunu parolasız çalıştırmasına izin verir (sayfanın
   "Neler kurulur" bölümü de bunları listeler):

   ```text
   /usr/bin/pmset -a disablesleep 1
   /usr/bin/pmset -a disablesleep 0
   /usr/bin/pmset -b lowpowermode 1
   /usr/bin/pmset -b lowpowermode 0
   ```

   Kuralı yalnızca Uykusuz değil, kullanıcının hesabıyla çalışan her program
   kullanabilir; bunu da söyleyin. Kullanıcının çalışma kopyasının kök
   klasöründe çalıştıracağı komut:

   ```bash
   ./scripts/install.sh
   ```

   `--app` ya da `--allow-unverified-origin` önermeyin: Uykusuz kaynaktan
   derlenir ve bu bayraklar yalnızca Release iş akışının ürettiği zip
   paketleri içindir.
4. **İsteğe bağlı parolalar.** Kullanıcıya Claude API anahtarını ve hotspot
   parolasını kaydetmek isteyip istemediğini sorun. Anahtarı ya da parolayı
   asla sohbette istemeyin, okumayın ya da bir dosyaya yazmayın. İstediği her
   biri için, uygulamayı açmadan önce Terminal'de kendisinin çalıştıracağı
   komutu verin (değer görünmeden okunur; komut sizin kabuğunuzda çalışmaz):

   ```bash
   "$HOME/Applications/Uykusuz.app/Contents/MacOS/Uykusuz" --set-api-key
   ```

   ```bash
   "$HOME/Applications/Uykusuz.app/Contents/MacOS/Uykusuz" --set-hotspot-password
   ```

   İstemediklerini sonra Ayarlar'dan girebileceğini söyleyin. Ayrıntılar
   `docs/install.md` sayfasının "Parolaları terminalden girme" bölümündedir.
5. **İlk açılış.** Kullanıcı uygulamayı
   `open "$HOME/Applications/Uykusuz.app"` ile açar. macOS ilk açılışı
   engellerse kullanıcı Sistem Ayarları > Gizlilik ve Güvenlik bölümünden izin
   verir.
6. **Doğrulayın.** Göz simgesi menü çubuğunda görünür ve
   `launchctl print gui/$(id -u)/com.mustafaghn.uykusuz.backstop` kurtarma ajanını bulur.
   `mdfind "kMDItemCFBundleIdentifier == 'com.mustafaghn.uykusuz'"` yalnızca
   `~/Applications/Uykusuz.app` satırını döndürmelidir; başka bir kopya
   çıkarsa onu silmeyin, kullanıcıya söyleyin. Kullanıcıdan ilk oturumdan önce
   Ayarlar'daki "Kapak kapanınca yapılacaklar" seçeneklerini gözden geçirmesini
   isteyin.
7. **İzinleri anlatın.** `docs/install.md` sayfasının "İlk açılış ve izinler"
   bölümündeki tabloyu kullanıcıya sırayla anlatın: her iznin hangi özellik
   için gerektiğini, ne zaman istendiğini ve Sistem Ayarları'nda nereden
   açıldığını. İzinleri kullanıcı kendisi verir; hiçbir izin penceresini ya da
   Sistem Ayarları anahtarını onun yerine onaylamayın ve `tccutil` ile izin
   kaydını değiştirmeyin. Yeniden kurulumdan sonra Ekran ve Sistem Sesi Kaydı
   izninin yeniden isteneceğini ve hotspot parolasının yeniden girileceğini
   söyleyin.

Yükseltme aynı adımlardır: çalışma kopyasında `git pull`, ardından kullanıcının
çalıştıracağı `./scripts/install.sh`. Kurulum betiği çalışan uygulamadan
kapanmasını ister ve geri alınmayı bekleyen bir oturum değişikliği varsa durur.
O zaman nedenini bulmak için maintain-uykusuz becerisini kullanın.
