import XCTest
@testable import Uykusuz

@MainActor
final class ReadingMediaPauseTests: XCTestCase {
    final class Media: BackgroundMediaControlling, @unchecked Sendable {
        var playing: String?
        /// Whether a pause stops the sound: false for an app that keeps a
        /// silent output open with no media in it.
        var pauseStopsSound = true
        var calls: [String] = []
        func playingApps() -> [String] { playing.map { [$0] } ?? [] }
        func pause() {
            calls.append("pause")
            if pauseStopsSound { playing = nil }
        }
        func play() { calls.append("play") }
    }

    private let media = Media()
    private var enabled = true

    private func make() -> ReadingMediaPause {
        ReadingMediaPause(media: media, sleep: { _ in await Task.yield() }) { [unowned self] in self.enabled }
    }

    func testAVideoIsPausedForTheReadingAndPlayedWhenTheWindowCloses() async {
        let pause = make()
        media.playing = "com.example.Browser"
        pause.readingStarts()
        await pause.settled()
        XCTAssertEqual(media.calls, ["pause"])
        XCTAssertEqual(pause.paused, "com.example.Browser")
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause", "play"])
        XCTAssertNil(pause.paused)
    }

    func testNothingPlayingNothingIsSent() {
        let pause = make()
        pause.readingStarts()
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, [], "no pause, and no play that would start something the user paused")
    }

    func testStoppingAndGoingOnWithTheReadingDoesNotPlayTheVideo() async {
        let pause = make()
        media.playing = "com.example.Browser"
        pause.readingStarts()
        await pause.settled()
        // Durdur, then Dinle: the window is still up.
        pause.readingStarts()
        XCTAssertEqual(media.calls, ["pause"])
        // The user played it again while the reading was stopped.
        media.playing = "com.example.Browser"
        pause.readingStarts()
        XCTAssertEqual(media.calls, ["pause", "pause"], "paused again when the reading goes on")
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause", "pause", "play"], "played once, when the window goes")
    }

    func testLeavingTheMacPlaysNothing() async {
        let pause = make()
        media.playing = "com.example.Music"
        pause.readingStarts()
        await pause.settled()
        XCTAssertEqual(pause.paused, "com.example.Music")
        pause.windowCloses(resume: false)
        XCTAssertEqual(media.calls, ["pause"])
        XCTAssertNil(pause.paused, "forgotten: a later window does not play it")
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause"])
    }

    func testSomethingTheUserStartedMeanwhileIsLeftAlone() async {
        let pause = make()
        media.playing = "com.example.Browser"
        pause.readingStarts()
        await pause.settled()
        media.playing = "com.example.Music"
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause"], "no play: it would go to whatever is playing now")
    }

    func testASilentOutputWithNoMediaIsNeverPlayed() async {
        let pause = make()
        media.playing = "com.example.Browser"
        media.pauseStopsSound = false
        pause.readingStarts()
        await pause.settled()
        XCTAssertNil(pause.paused, "its sound did not stop: nothing was paused")
        media.playing = nil
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause"], "no play: with no paused media macOS would open the Music app")
    }

    func testAWindowClosedBeforeThePauseIsSeenPlaysNothing() {
        let pause = make()
        media.playing = "com.example.Browser"
        pause.readingStarts()
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, ["pause"])
        XCTAssertNil(pause.paused)
    }

    func testTurnedOff() {
        enabled = false
        let pause = make()
        media.playing = "com.example.Browser"
        pause.readingStarts()
        pause.windowCloses(resume: true)
        XCTAssertEqual(media.calls, [])
    }

    func testASoundProcessBelongsToTheAppItsIdentifierBeginsWith() {
        let apps = ["com.example.Browser", "com.example.Browser.beta", "com.example.Music"]
        XCTAssertEqual(SystemBackgroundMedia.app(for: "com.example.Browser.helper", among: apps), "com.example.Browser")
        XCTAssertEqual(SystemBackgroundMedia.app(for: "com.example.Browser.beta.helper", among: apps), "com.example.Browser.beta", "the closest app")
        XCTAssertEqual(SystemBackgroundMedia.app(for: "com.example.Music", among: apps), "com.example.Music")
        XCTAssertNil(SystemBackgroundMedia.app(for: "com.example.Browserish", among: apps), "not a helper, a different name")
        XCTAssertNil(SystemBackgroundMedia.app(for: "com.example.daemon", among: apps), "not an app the user runs")
    }

    func testPlayAndPauseAreTheNonTogglingCommands() {
        XCTAssertEqual(SystemBackgroundMedia.playCommand, 0)
        XCTAssertEqual(SystemBackgroundMedia.pauseCommand, 1)
    }

    func testATextWithNoWordsPausesNothing() {
        let player = SummaryPlayer(text: " \n ", voiceIdentifier: nil)
        var asked = 0
        player.onPlay = { asked += 1 }
        player.play()
        XCTAssertEqual(asked, 0, "nothing is read, so nothing is paused")
        XCTAssertFalse(player.isPlaying)
    }

    func testAnOldConfigPausesMedia() throws {
        let decoded = try JSONDecoder().decode(Config.self, from: Data("{}".utf8))
        XCTAssertTrue(decoded.pauseMediaWhileReading)
    }
}
