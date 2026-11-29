import ArcKit
import Foundation
import Observation
import SwiftUI

/// What the Apple TV's and the iPhone's Settings share: the profile's preferences (the same ones
/// as Arc's Settings on the web, so they follow the profile to every app), saved one at a time,
/// and Send logs with Detailed logging. Each screen lays them out its own platform's way.
@MainActor
@Observable
final class SettingsModel {
    private(set) var prefs: Prefs?
    /// A preference that didn't load or wasn't saved.
    private(set) var problem: String?
    /// Show Missing Episodes is being saved (it changes what every page shows, so one at a time).
    private(set) var savingMissingEpisodes = false
    private(set) var detailedLogs = DeviceLogs.shared.detailed
    private(set) var sendingLogs = false
    /// What Send logs last did, else nil (the screens show the note about it).
    private(set) var logStatus: String?

    func load(_ app: AppModel) async {
        let (answer, failed) = await loadPage(app, "preferences") { try await $0.prefs() }
        prefs = answer ?? prefs
        problem = failed
    }

    /// A switch that saves the preference `key` when it changes.
    func toggle(_ app: AppModel, _ key: String, _ value: Bool, _ apply: @escaping (inout Prefs, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { [weak self] new in self?.save(app, key, .bool(new)) { apply(&$0, new) } })
    }

    /// Shows the change at once and sends just that preference; puts it back if Arc refuses it.
    func save(_ app: AppModel, _ key: String, _ value: JSONValue, _ apply: (inout Prefs) -> Void) {
        guard var changed = prefs, let api = app.api else { return }
        let changesMissingEpisodes = key == "show_missing_episodes"
        if changesMissingEpisodes {
            guard !savingMissingEpisodes else { return }
            savingMissingEpisodes = true
        }
        let before = prefs
        let profileId = app.profile?.id
        apply(&changed)
        prefs = changed
        problem = nil
        Task {
            defer { if changesMissingEpisodes { savingMissingEpisodes = false } }
            do {
                let saved = try await api.updatePrefs([key: value])
                guard app.api === api, app.profile?.id == profileId else { return }
                prefs = saved
                if changesMissingEpisodes { app.showMissingEpisodes = saved.showMissingEpisodes }
                ArcLogApp.info("preference changed: \(key)")
            } catch let error as APIError where error.status == 401 {
                app.tokenRefused()
            } catch {
                ArcLogApp.warn("saving the preference \(key) failed: \(type(of: error))")
                prefs = before
                problem = L("settings.not_saved")
            }
        }
    }

    /// A choice that saves the preference `key` (a string) when it changes.
    func choice(_ app: AppModel, _ key: String, _ value: String, _ apply: @escaping (inout Prefs, String) -> Void) -> Binding<String> {
        Binding(get: { value }, set: { [weak self] new in self?.save(app, key, .string(new)) { apply(&$0, new) } })
    }

    /// One part of the subtitle style (size, colour, background, position). The whole style is
    /// sent, as the other apps do, with "" for parts left at their default.
    func style(_ app: AppModel, _ part: WritableKeyPath<SubtitleStyle, String>, default fallback: String) -> Binding<String> {
        let current = prefs?.subtitleStyle ?? SubtitleStyle()
        return Binding(get: { current[keyPath: part].isEmpty ? fallback : current[keyPath: part] }, set: { [weak self] new in
            var next = current
            next[keyPath: part] = new
            let body: [String: JSONValue] = ["size": .string(next.size), "color": .string(next.color),
                                             "background": .string(next.background), "position": .string(next.position)]
            self?.save(app, "subtitle_style", .object(body)) { $0.subtitleStyle = next }
        })
    }

    /// The languages offered for audio and subtitles, as the other apps' (ISO 639-2), each named
    /// in this device's language.
    static let languages = ["eng", "fra", "deu", "spa", "ita", "por", "nld", "swe", "nor", "dan", "fin", "pol", "ces",
                            "hun", "ell", "tur", "rus", "ukr", "ara", "heb", "hin", "jpn", "kor", "zho", "tha", "vie"]

    static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code) ?? code
    }

    func setDetailedLogs(_ on: Bool) {
        DeviceLogs.shared.setDetailed(on)
        detailedLogs = on
    }

    /// Detailed logging turns itself off after two hours: read it again while Settings is open.
    func followDetailedLogs() async {
        while !Task.isCancelled {
            detailedLogs = DeviceLogs.shared.detailed
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
        }
    }

    /// Sends the app's recent events to the server's admin (Send logs).
    func sendLogs(_ app: AppModel) {
        guard let api = app.api, !sendingLogs else { return }
        let entries = DeviceLogs.shared.snapshot()
        guard !entries.isEmpty else {
            logStatus = L("diagnostics.empty")
            return
        }
        sendingLogs = true
        logStatus = L("diagnostics.sending")
        Task {
            defer { sendingLogs = false }
            do {
                try await api.sendDeviceLogs(entries)
                logStatus = L("diagnostics.sent")
            } catch let error as APIError where error.status == 404 {
                logStatus = L("diagnostics.unsupported")
            } catch {
                logStatus = L("diagnostics.failed")
            }
        }
    }
}
