import ArcKit
import SwiftUI

/// The profile's playback and subtitle preferences, as Settings' first sections on the Apple TV
/// and on iPhone and iPad (the same ones as Arc's web and Android TV app, in the same order, so
/// they follow the profile to every app). Each choice opens its own list, as the system's
/// Settings do on both.
struct PreferenceSections: View {
    @Environment(AppModel.self) private var app
    let model: SettingsModel

    var body: some View {
        Section(L("settings.playback")) {
            if let prefs = model.prefs {
                Toggle(L("settings.auto_play"), isOn: model.toggle(app, "auto_play", prefs.autoPlay) { $0.autoPlay = $1 })
                Toggle(L("settings.auto_skip"), isOn: model.toggle(app, "auto_skip", prefs.autoSkip) { $0.autoSkip = $1 })
                Toggle(L("settings.theme_music"), isOn: model.toggle(app, "theme_music", prefs.themeMusic) { $0.themeMusic = $1 })
                Toggle(L("settings.hide_spoilers"), isOn: model.toggle(app, "hide_spoilers", prefs.hideSpoilers) { $0.hideSpoilers = $1 })
                Toggle(L("settings.show_missing_episodes"), isOn: model.toggle(app, "show_missing_episodes", prefs.showMissingEpisodes) { $0.showMissingEpisodes = $1 })
                    .disabled(model.savingMissingEpisodes)
                Picker(L("settings.audio_language"), selection: model.choice(app, "audio_language", prefs.audioLanguage) { $0.audioLanguage = $1 }) {
                    Text(L("settings.file_default")).tag("")
                    languages(current: prefs.audioLanguage)
                }
                .pickerStyle(.navigationLink)
            } else if let problem = model.problem {
                Text(problem).foregroundStyle(ArcColor.error)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        if let prefs = model.prefs {
            Section {
                Picker(L("settings.subtitle_mode"), selection: model.choice(app, "subtitle_mode", prefs.subtitleMode) { $0.subtitleMode = $1 }) {
                    Text(L("settings.subtitles_last")).tag("")
                    Text(L("settings.subtitles_foreign")).tag("foreign")
                    Text(L("settings.subtitles_always")).tag("always")
                    Text(L("settings.subtitles_manual")).tag("manual")
                }
                .pickerStyle(.navigationLink)
                Picker(L("settings.subtitle_language"), selection: model.choice(app, "subtitle_language", prefs.subtitleLanguage) { $0.subtitleLanguage = $1 }) {
                    Text(L("settings.none")).tag("")
                    languages(current: prefs.subtitleLanguage)
                }
                .pickerStyle(.navigationLink)
                Picker(L("settings.subtitle_size"), selection: model.style(app, \.size, default: "medium")) {
                    Text(L("settings.size_small")).tag("small")
                    Text(L("settings.size_medium")).tag("medium")
                    Text(L("settings.size_large")).tag("large")
                    Text(L("settings.size_huge")).tag("huge")
                }
                .pickerStyle(.navigationLink)
                Picker(L("settings.subtitle_color"), selection: model.style(app, \.color, default: "white")) {
                    Text(L("settings.color_white")).tag("white")
                    Text(L("settings.color_yellow")).tag("yellow")
                }
                .pickerStyle(.navigationLink)
                Picker(L("settings.subtitle_background"), selection: model.style(app, \.background, default: "box")) {
                    Text(L("settings.background_box")).tag("box")
                    Text(L("settings.background_solid")).tag("solid")
                    Text(L("settings.background_none")).tag("none")
                }
                .pickerStyle(.navigationLink)
                Picker(L("settings.subtitle_position"), selection: model.style(app, \.position, default: "bottom")) {
                    Text(L("settings.position_bottom")).tag("bottom")
                    Text(L("settings.position_top")).tag("top")
                }
                .pickerStyle(.navigationLink)
            } header: {
                Text(L("settings.subtitles"))
            } footer: {
                // Where a change that didn't save says so; else what these are.
                if let problem = model.problem {
                    Text(problem).foregroundStyle(ArcColor.error)
                } else {
                    Text(L("settings.profile_note"))
                }
            }
        }
    }

    /// The offered languages, and the one chosen if it isn't among them (one chosen in the player).
    @ViewBuilder private func languages(current: String) -> some View {
        ForEach(SettingsModel.languages, id: \.self) { code in
            Text(SettingsModel.languageName(code)).tag(code)
        }
        if !current.isEmpty, !SettingsModel.languages.contains(current) {
            Text(SettingsModel.languageName(current)).tag(current)
        }
    }
}
