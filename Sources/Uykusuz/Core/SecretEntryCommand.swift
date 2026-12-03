import Darwin
import Foundation

/// `Uykusuz --set-api-key` and `Uykusuz --set-hotspot-password`: the two
/// secrets Settings takes, typed in a terminal instead. The input is read
/// with echo off from the controlling terminal (readpassphrase), never from
/// an argument or a pipe, so the secret stays out of shell history, process
/// listings and a coding agent's transcript: an agent's shell has no
/// terminal, and the command refuses to run there. The item is written by
/// the app's own executable, so the app reads it back without a keychain
/// prompt, exactly as if Settings had saved it.
enum SecretEntryCommand {
    static let apiKeyFlag = "--set-api-key"
    static let hotspotFlag = "--set-hotspot-password"

    /// The terminal, injected so tests never touch one.
    struct Terminal {
        /// A line typed with echo off; nil when there is no terminal.
        var readSecret: (String) -> String?
        /// A line typed with echo on; nil when there is no terminal.
        var readLine: (String) -> String?
        var say: (String) -> Void

        static var live: Terminal { Terminal(
            readSecret: { prompt in SecretEntryCommand.readPassphrase(prompt, echo: false) },
            readLine: { prompt in SecretEntryCommand.readPassphrase(prompt, echo: true) },
            say: { print($0) }
        ) }
    }

    static let noTerminal = "Bu komut bir terminal penceresinde çalışmalı: yazdıklarınız görünmeden okunur, bu yüzden bir betikten, borudan ya da bir kodlama ajanının kabuğundan okunmaz."

    static func run(
        _ arguments: [String],
        terminal: Terminal = .live,
        keychain: (String) -> any KeychainStoring = { KeychainStore(descriptor: $0) },
        store: Store = Store(paths: .fromEnvironment()),
        appRunning: () -> Bool = SecretEntryCommand.isAppRunning
    ) -> Int32? {
        guard let flag = arguments.first, flag == apiKeyFlag || flag == hotspotFlag else { return nil }
        guard arguments.count == 1 else {
            terminal.say("\(flag) ek bir değer almaz; değeri komut sorunca yazın.")
            return 64
        }
        if flag == apiKeyFlag {
            return apiKey(terminal: terminal, keychain: keychain(KeychainAnthropicKeyStore.descriptor))
        }
        return hotspot(terminal: terminal, keychain: keychain(KeychainStore.accessDescriptor), store: store, appRunning: appRunning)
    }

    private static func apiKey(terminal: Terminal, keychain: any KeychainStoring) -> Int32 {
        guard let typed = terminal.readSecret("Claude API anahtarı (yazdıklarınız görünmez): ") else {
            terminal.say(noTerminal)
            return 1
        }
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            terminal.say("Boş anahtar kaydedilmedi.")
            return 1
        }
        guard !key.contains(where: \.isWhitespace) else {
            terminal.say("Anahtarda boşluk var; kaydedilmedi. Anahtarı tek parça olarak yapıştırın.")
            return 1
        }
        do {
            try keychain.set(service: KeychainAnthropicKeyStore.service, account: KeychainAnthropicKeyStore.account, value: key)
        } catch {
            terminal.say("Anahtar kaydedilemedi: \(error.localizedDescription)")
            return 1
        }
        terminal.say("Claude API anahtarı Anahtar Zinciri'ne kaydedildi (\(KeychainAnthropicKeyStore.masked(key))).")
        return 0
    }

    private static func hotspot(terminal: Terminal, keychain: any KeychainStoring, store: Store, appRunning: () -> Bool) -> Int32 {
        var config: Config
        do {
            config = try store.loadConfig() ?? Config()
        } catch {
            terminal.say("Ayarlar okunamadı: \(error.localizedDescription)")
            return 1
        }
        var ssid = HotspotSSID.normalized(config.hotspotSSID)
        if ssid.isEmpty {
            // The running app keeps its own copy of the settings and would
            // write over a name saved here.
            guard !appRunning() else {
                terminal.say("Hotspot ağ adı henüz girilmemiş. Uykusuz açıkken ad buradan kaydedilemez: adı Ayarlar'daki hotspot bölümüne girin ya da Uykusuz'dan çıkıp bu komutu yeniden çalıştırın.")
                return 1
            }
            guard let typed = terminal.readLine("Hotspot ağ adı (telefonun hotspot adı, ör. iPhone): ") else {
                terminal.say(noTerminal)
                return 1
            }
            ssid = HotspotSSID.normalized(typed)
            guard !ssid.isEmpty else {
                terminal.say("Ağ adı boş; hiçbir şey kaydedilmedi.")
                return 1
            }
        }
        guard let first = terminal.readSecret("\(ssid) için hotspot parolası (yazdıklarınız görünmez): ") else {
            terminal.say(noTerminal)
            return 1
        }
        guard !first.isEmpty else {
            terminal.say("Boş parola kaydedilmedi.")
            return 1
        }
        guard let second = terminal.readSecret("Parolayı yeniden yazın: ") else {
            terminal.say(noTerminal)
            return 1
        }
        guard first == second else {
            terminal.say("İki parola aynı değil; hiçbir şey kaydedilmedi.")
            return 1
        }
        if HotspotSSID.normalized(config.hotspotSSID) != ssid {
            config.hotspotSSID = ssid
            do {
                try store.saveConfig(config)
            } catch {
                terminal.say("Ağ adı kaydedilemedi: \(error.localizedDescription)")
                return 1
            }
        }
        do {
            try keychain.set(service: KeychainStore.service, account: ssid, value: first)
        } catch {
            terminal.say("Parola kaydedilemedi: \(error.localizedDescription)")
            return 1
        }
        terminal.say("\(ssid) hotspot parolası Anahtar Zinciri'ne kaydedildi.")
        return 0
    }

    /// The menu bar app, not another one-shot command like this one.
    static func isAppRunning() -> Bool {
        LaunchGuard.otherUykusuzProcesses().contains { process in
            !process.argv.dropFirst().contains { $0.hasPrefix("--") }
        }
    }

    /// One line from /dev/tty. `echo: false` hides it; nil when this
    /// process has no controlling terminal. The buffer is wiped after use.
    static func readPassphrase(_ prompt: String, echo: Bool) -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        defer { _ = buffer.withUnsafeMutableBytes { memset_s($0.baseAddress, $0.count, 0, $0.count) } }
        let flags = RPP_REQUIRE_TTY | (echo ? RPP_ECHO_ON : RPP_ECHO_OFF)
        guard readpassphrase(prompt, &buffer, buffer.count, flags) != nil else { return nil }
        let end = buffer.firstIndex(of: 0) ?? buffer.endIndex
        return String(decoding: buffer[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
