import AppKit
import CoreAudio
import Foundation

/// Other apps' sound, paused while Uykusuz reads aloud (fork addition).
protocol BackgroundMediaControlling: Sendable {
    /// The app making sound now, other than Uykusuz; nil when none is.
    func playingApp() -> String?
    func pause()
    func play()
}

/// Who is making sound comes from CoreAudio's process list (public since
/// macOS 14.2): a process whose output runs counts when it is an app the
/// user runs, or a helper of one (Chrome plays from
/// `com.google.Chrome.helper`), so system daemons and a short alert sound
/// from one do not count. Pausing and playing go to the app macOS holds as
/// playing media, through MediaRemote's play and pause commands. They are
/// not a toggle, so a pause sent when nothing plays starts nothing.
/// MediaRemote is private: if a macOS update takes it away, nothing is
/// paused and reading goes on as before.
struct SystemBackgroundMedia: BackgroundMediaControlling {
    static let pauseCommand: UInt32 = 1
    static let playCommand: UInt32 = 0

    func playingApp() -> String? {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
        let own = ProcessInfo.processInfo.processIdentifier
        for process in Self.processes() where process.pid != own && process.isOutputting {
            if let id = process.bundleID, let app = Self.app(for: id, among: apps), app != Bundle.main.bundleIdentifier {
                return app
            }
        }
        return nil
    }

    func pause() { Self.send(Self.pauseCommand) }
    func play() { Self.send(Self.playCommand) }

    /// The running app a sound process belongs to: the app itself, or the
    /// app whose identifier its own begins with (a helper).
    static func app(for bundleID: String, among apps: [String]) -> String? {
        apps.filter { bundleID == $0 || bundleID.hasPrefix($0 + ".") }.max { $0.count < $1.count }
    }

    private struct AudioProcess {
        var pid: pid_t
        var bundleID: String?
        var isOutputting: Bool
    }

    private static func processes() -> [AudioProcess] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.map { id in
            let running: UInt32 = value(id, kAudioProcessPropertyIsRunningOutput, 0) ?? 0
            let pid: pid_t = value(id, kAudioProcessPropertyPID, -1) ?? -1
            var bundleID: String?
            var address = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            if AudioObjectGetPropertyData(id, &address, 0, nil, &nameSize, &name) == noErr, let name {
                bundleID = name.takeRetainedValue() as String
            }
            return AudioProcess(pid: pid, bundleID: bundleID, isOutputting: running != 0)
        }
    }

    private static func value<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var result = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result) == noErr ? result : nil
    }

    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool

    private static func send(_ command: UInt32) {
        guard let framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
              let symbol = dlsym(framework, "MRMediaRemoteSendCommand") else {
            Log.error("media: MediaRemote is not available")
            return
        }
        _ = unsafeBitCast(symbol, to: SendCommand.self)(command, nil)
    }
}

/// When a reading starts, pauses the app making sound; when the window
/// closes, plays it again, but only what Uykusuz paused and only if nothing
/// else has started making sound since. Pausing the reading itself
/// (Durdur) leaves the other app paused: the user may go on listening.
@MainActor
final class ReadingMediaPause {
    private let media: any BackgroundMediaControlling
    private let enabled: @MainActor () -> Bool
    /// The app Uykusuz paused, until it is played again.
    private(set) var paused: String?

    init(media: any BackgroundMediaControlling = SystemBackgroundMedia(), enabled: @escaping @MainActor () -> Bool) {
        self.media = media
        self.enabled = enabled
    }

    /// A reading is starting, or going on after Durdur: an app the user
    /// played again meanwhile is paused again.
    func readingStarts() {
        guard enabled(), let app = media.playingApp() else { return }
        media.pause()
        if paused == nil { paused = app }
        Log.info("media: paused \(app) for the reading")
    }

    /// The window is going. `resume` false: it goes because the user left
    /// (the lid closed, the screen locked), so nothing is played.
    func windowCloses(resume: Bool) {
        guard let app = paused else { return }
        paused = nil
        guard resume else {
            Log.info("media: \(app) stays paused, the user left")
            return
        }
        if let other = media.playingApp() {
            Log.info("media: \(app) stays paused, \(other) is playing now")
            return
        }
        media.play()
        Log.info("media: played \(app) again")
    }
}
