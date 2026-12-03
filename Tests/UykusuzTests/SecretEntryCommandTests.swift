import Foundation
import XCTest
@testable import Uykusuz

/// `--set-api-key` and `--set-hotspot-password` against a fake terminal, a
/// fake keychain and a throwaway settings folder.
final class SecretEntryCommandTests: XCTestCase {
    private var root: URL!
    private var store: Store!
    private var keychain: FakeKeychainStore!
    private var said: [String] = []
    private var prompts: [String] = []

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("secret-entry-\(UUID().uuidString)", isDirectory: true)
        store = Store(paths: Paths(root: root))
        keychain = FakeKeychainStore()
        said = []
        prompts = []
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// Answers prompts in order: secrets from `secrets`, plain lines from `lines`.
    private func terminal(secrets: [String?], lines: [String?] = []) -> SecretEntryCommand.Terminal {
        var secrets = secrets
        var lines = lines
        return SecretEntryCommand.Terminal(
            readSecret: { [unowned self] prompt in prompts.append(prompt); return secrets.isEmpty ? nil : secrets.removeFirst() },
            readLine: { [unowned self] prompt in prompts.append(prompt); return lines.isEmpty ? nil : lines.removeFirst() },
            say: { [unowned self] in said.append($0) }
        )
    }

    private func run(_ args: [String], _ terminal: SecretEntryCommand.Terminal, appRunning: Bool = false) -> Int32? {
        SecretEntryCommand.run(args, terminal: terminal, keychain: { _ in self.keychain }, store: store, appRunning: { appRunning })
    }

    func testOtherArgumentsAreNotThisCommand() {
        XCTAssertNil(run([], terminal(secrets: [])))
        XCTAssertNil(run(["--voice-check"], terminal(secrets: [])))
    }

    func testTheSecretIsNeverTakenFromAnArgument() throws {
        XCTAssertEqual(run(["--set-api-key", "sk-ant-api03-abcdefghijkl"], terminal(secrets: [])), 64)
        XCTAssertNil(try keychain.get(service: KeychainAnthropicKeyStore.service, account: KeychainAnthropicKeyStore.account))
    }

    func testTheAPIKeyIsSavedTrimmedWhereSettingsReadsIt() throws {
        XCTAssertEqual(run(["--set-api-key"], terminal(secrets: ["  sk-ant-api03-abcdefghijkl \n"])), 0)
        XCTAssertEqual(try keychain.get(service: KeychainAnthropicKeyStore.service, account: KeychainAnthropicKeyStore.account), "sk-ant-api03-abcdefghijkl")
        XCTAssertFalse(said.joined().contains("abcdefghijkl"), "the key is printed only masked")
    }

    func testNoTerminalSavesNothing() throws {
        XCTAssertEqual(run(["--set-api-key"], terminal(secrets: [nil])), 1)
        XCTAssertEqual(said, [SecretEntryCommand.noTerminal])
        XCTAssertNil(try keychain.get(service: KeychainAnthropicKeyStore.service, account: KeychainAnthropicKeyStore.account))
    }

    func testAnEmptyOrSplitKeyIsRefused() throws {
        XCTAssertEqual(run(["--set-api-key"], terminal(secrets: ["   "])), 1)
        XCTAssertEqual(run(["--set-api-key"], terminal(secrets: ["sk-ant- abc"])), 1)
        XCTAssertNil(try keychain.get(service: KeychainAnthropicKeyStore.service, account: KeychainAnthropicKeyStore.account))
    }

    func testTheHotspotPasswordGoesUnderTheConfiguredName() throws {
        var config = Config()
        config.hotspotSSID = " OrnekAg "
        try store.saveConfig(config)
        XCTAssertEqual(run(["--set-hotspot-password"], terminal(secrets: ["parola123", "parola123"]), appRunning: true), 0)
        XCTAssertEqual(try keychain.get(service: KeychainStore.service, account: "OrnekAg"), "parola123")
        XCTAssertTrue(prompts.first?.hasPrefix("OrnekAg için") ?? false)
    }

    func testMismatchedPasswordsSaveNothing() throws {
        var config = Config()
        config.hotspotSSID = "OrnekAg"
        try store.saveConfig(config)
        XCTAssertEqual(run(["--set-hotspot-password"], terminal(secrets: ["parola123", "parola124"])), 1)
        XCTAssertNil(try keychain.get(service: KeychainStore.service, account: "OrnekAg"))
    }

    func testANameIsAskedForAndSavedWhileTheAppIsClosed() throws {
        XCTAssertEqual(run(["--set-hotspot-password"], terminal(secrets: ["parola123", "parola123"], lines: ["OrnekAg"])), 0)
        XCTAssertEqual(try store.loadConfig()?.hotspotSSID, "OrnekAg")
        XCTAssertEqual(try keychain.get(service: KeychainStore.service, account: "OrnekAg"), "parola123")
    }

    func testNoNameIsWrittenOverTheRunningAppsSettings() throws {
        XCTAssertEqual(run(["--set-hotspot-password"], terminal(secrets: ["parola123", "parola123"], lines: ["OrnekAg"]), appRunning: true), 1)
        XCTAssertNil(try store.loadConfig())
        XCTAssertTrue(prompts.isEmpty, "nothing is asked")
    }

    func testTheNameIsNotSavedWhenThePasswordIsAbandoned() throws {
        XCTAssertEqual(run(["--set-hotspot-password"], terminal(secrets: ["parola123", "baska"], lines: ["OrnekAg"])), 1)
        XCTAssertNil(try store.loadConfig())
    }

    /// LaunchGuard answers after this command: neither flag may start the app.
    func testTheFlagsAreAnsweredBeforeTheLaunchGuard() throws {
        let main = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Uykusuz/main.swift"), encoding: .utf8)
        let command = try XCTUnwrap(main.range(of: "SecretEntryCommand.run("))
        let guardCall = try XCTUnwrap(main.range(of: "LaunchGuard.verdict("))
        XCTAssertLessThan(command.lowerBound, guardCall.lowerBound)
    }
}
