// SPDX-License-Identifier: GPL-3.0-only
import ActivityKit
import AppIntents
import BandjeKit
import Foundation
import UIKit
import WidgetKit

/// What the intents (Siri, Shortcuts, Action button, Control, Live Activity buttons) and the
/// record screen do. Runs in the app.
@MainActor
enum RecordingCommands {
    /// UserDefaults key: the one-time notice before the first recording was shown (SPEC 9).
    static let consentKey = "consentShown"

    static var consentShown: Bool {
        get { UserDefaults.standard.bool(forKey: consentKey) }
        set { UserDefaults.standard.set(newValue, forKey: consentKey) }
    }

    /// Starts a recording unless one is running. The first recording must start in the app,
    /// after the notice about informing participants.
    /// `folder`: only from the app's record button, with that folder open (folders.md 10.4).
    static func start(folder: String? = nil, color: FolderColor = .none) async throws {
        let recorder = Recorder.shared
        guard !recorder.isActive else { return }
        guard consentShown else {
            throw RecorderError(message: String(localized: "Open Bandje to make your first recording."))
        }
        // Live text on its own gives its microphone to the recording and reads the recording's
        // copy once it runs (spec live-transcription 6.3, 13.2).
        let live = LiveTranscription.shared
        live.recordingWillStart()
        defer { live.recordingDidStart() }
        #if DEBUG
        try await recorder.start(source: Selftest.uiFakeMic(), folder: folder, color: color)
        #else
        try await recorder.start(folder: folder, color: color)
        #endif
    }

    /// Start for the intents (Action button, Control, Shortcuts, Siri). iOS ends the app when an
    /// `AudioRecordingIntent` leaves the microphone running without a Live Activity
    /// ("AudioRecordingIntent was performed with an active audio session but without a Live
    /// Activity"), so: no Live Activities, no start; one that could not be shown, no recording.
    /// Both throw a message the intent shows instead.
    static func startFromIntent() async throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw RecorderError.liveActivitiesOff }
        let recorder = Recorder.shared
        let wasRecording = recorder.isActive
        do {
            try await start()
        } catch let error as RecorderError {
            throw error
        } catch {
            // The audio session refused (seen on iOS 27.2: "Session activation failed"): add the
            // code and what Bandje saw, so a screenshot says why. No user data in it.
            let ns = error as NSError
            let app = UIApplication.shared.applicationState
            let activity = LiveRecording.shared.beganWithActivity ? "yes" : LiveRecording.shared.problem
            throw RecorderError(message: "\(ns.localizedDescription)\n\n(\(ns.domain) \(ns.code), app \(app.rawValue), live activity: \(activity), session: \(MicSource.activation))")
        }
        guard recorder.isActive else { return }
        LiveRecording.shared.sync(recorder)  // already recording: brings back a dismissed activity
        // Only the recording this intent just started is thrown away, never one already running.
        guard LiveRecording.shared.hasActivity || wasRecording else {
            // What iOS said, after the message: a screenshot of it tells us why (no user data in it).
            let detail = LiveRecording.shared.problem
            await recorder.discard()
            throw RecorderError(message: RecorderError.liveActivityFailed.message + "\n\n(\(detail))")
        }
    }

    /// Stops and saves the recording, then transcribes it if that setting is on. Returns its folder.
    @discardableResult
    static func stop() async -> URL? {
        let recorder = Recorder.shared
        guard recorder.isActive else { return nil }
        // Stop ends everything (spec live-transcription 6.2a): the live text too, before the
        // conversion, so the transcription after it finds Voz free.
        LiveTranscription.shared.recordingStopping()
        await CloudSync.shared.resolveFolder()  // launched in the background for this: not set yet
        guard let folder = await recorder.stop() else { return nil }
        let library = Library.shared
        await library.refresh()
        library.justRecorded = folder
        // Stopped from the Lock Screen or Siri with Bandje in the background: transcribing waits
        // until it is in front, as for Watch recordings (iOS would stop it in the background).
        library.transcribeAutomatically(library.recordings.filter { $0.folder == folder })
        return folder
    }

    static func togglePause() {
        let recorder = Recorder.shared
        recorder.state == .paused ? recorder.resume() : recorder.pause()
    }
}

/// Keeps the Live Activity and the Control in step with the recorder.
@MainActor
final class LiveRecording {
    static let shared = LiveRecording()

    /// Only the id is kept: `Activity` is not Sendable, so each update finds it again off the
    /// main actor.
    private var activityID: String?
    /// Why the last request gave no activity (shown with the intent's error message).
    private var lastProblem: String?
    /// Whether the activity was there when `begin` returned (before the microphone).
    private(set) var beganWithActivity = false
    #if DEBUG
    /// What happened, for the selftests.
    private(set) var events: [String] = []
    #endif

    /// Call after every recorder state change.
    func sync(_ recorder: Recorder) {
        let state = RecordingAttributes.ContentState(elapsed: recorder.elapsed, isPaused: recorder.state == .paused,
                                                     updatedAt: Date())
        if RecordingControl.isRecording != recorder.isActive {
            RecordingControl.isRecording = recorder.isActive
            ControlCenter.shared.reloadControls(ofKind: RecordingControl.kind)
        }
        if recorder.isActive {
            // Gone meanwhile (ended by the system or dismissed): ask for a new one.
            if activityID != nil, !hasActivity { activityID = nil; log("lost") }
            if let id = activityID {
                Task.detached {
                    for activity in Activity<RecordingAttributes>.activities where activity.id == id {
                        await activity.update(ActivityContent(state: state, staleDate: nil))
                    }
                }
                log(state.isPaused ? "update-paused" : "update-recording")
            } else {
                request(title: recorder.title, state: state)
            }
        } else if let id = activityID {
            activityID = nil
            Self.end(where: { $0 == id }, state: state)
            log("ended")
        }
    }

    /// Asks for the Live Activity of a recording that is about to start, before the microphone:
    /// started from the background (an intent), iOS only lets Bandje activate the audio session
    /// once the activity is there ("Session activation failed" otherwise).
    func begin(title: String) {
        if activityID != nil, hasActivity { return }
        activityID = nil
        request(title: title, state: .init(elapsed: 0, isPaused: false, updatedAt: Date()))
        beganWithActivity = hasActivity
    }

    /// The recording `begin` was for did not start: its activity goes.
    func cancelBegin() {
        guard let id = activityID else { return }
        activityID = nil
        Self.end(where: { $0 == id }, state: nil)
        log("cancelled")
    }

    private func request(title: String, state: RecordingAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { lastProblem = "disabled"; log("disabled"); return }
        do {
            activityID = try Activity.request(attributes: RecordingAttributes(title: title),
                                              content: ActivityContent(state: state, staleDate: nil)).id
            lastProblem = nil
            log("requested")
        } catch {
            lastProblem = String(describing: error)
            log("request-failed: \(Diagnostics.code(error))")
        }
    }

    /// Why there is no activity: the request's error, or the states iOS reports.
    var problem: String {
        if let lastProblem { return lastProblem }
        let states = Activity<RecordingAttributes>.activities.map { "\($0.activityState)" }
        return "no error; activities: [\(states.joined(separator: ", "))]"
    }

    /// Whether the current recording's Live Activity is there (not ended or dismissed).
    var hasActivity: Bool {
        guard let id = activityID else { return false }
        return Activity<RecordingAttributes>.activities.contains {
            $0.id == id && $0.activityState != .ended && $0.activityState != .dismissed
        }
    }

    /// Ends activities left over from a previous run (crash, forced quit) and resets the Control.
    func cleanUpAfterLaunch() {
        guard !Recorder.shared.isActive else { return }
        // Chosen now, not when the detached task runs: an intent may start a recording meanwhile,
        // and its new activity must stay.
        let stale = Set(Activity<RecordingAttributes>.activities.map(\.id)).subtracting([activityID].compactMap { $0 })
        Self.end(where: { stale.contains($0) }, state: nil)
        if RecordingControl.isRecording {
            RecordingControl.isRecording = false
            ControlCenter.shared.reloadControls(ofKind: RecordingControl.kind)
        }
    }

    private nonisolated static func end(where matches: @escaping @Sendable (String) -> Bool,
                                        state: RecordingAttributes.ContentState?) {
        Task.detached {
            for activity in Activity<RecordingAttributes>.activities where matches(activity.id) {
                await activity.end(state.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: .immediate)
            }
        }
    }

    #if DEBUG
    /// The app's activities as the system reports them (selftest).
    nonisolated static func currentActivities() -> [[String: Any]] {
        Activity<RecordingAttributes>.activities.map {
            ["id": $0.id, "title": $0.attributes.title, "state": "\($0.activityState)",
             "isPaused": $0.content.state.isPaused, "elapsed": $0.content.state.elapsed]
        }
    }
    #endif

    private func log(_ event: String) {
        Diagnostics.log("live activity: \(event)")
        #if DEBUG
        events.append(event)
        #endif
    }
}

struct BandjeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartRecordingIntent(),
                    phrases: ["Start a recording in \(.applicationName)", "Record with \(.applicationName)"],
                    shortTitle: "Start Recording", systemImageName: "record.circle")
        AppShortcut(intent: StopRecordingIntent(),
                    phrases: ["Stop the recording in \(.applicationName)", "Stop \(.applicationName)"],
                    shortTitle: "Stop Recording", systemImageName: "stop.circle")
        AppShortcut(intent: LiveTranscribeIntent(),
                    phrases: ["Live transcribe in \(.applicationName)", "Show live text in \(.applicationName)"],
                    shortTitle: "Live Transcribe", systemImageName: "captions.bubble")
    }
}
