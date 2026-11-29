import ArcKit
import SwiftUI

/// The Download screen: every way of downloading goes through it, so it reads the same for a
/// whole show, a season, one episode or a film.
///
/// A show lists its seasons, each opening to its episodes, with a tick on each, and quick
/// choices for all of it, what's unwatched, or none. Episodes already on the device show how far
/// they've got and aren't chosen again; episodes not on disk are shown dimmed. It opens with
/// what was asked for chosen: the unwatched episodes (a show's page), a season (its ⋯) or one
/// episode (Download in its menu).
///
/// When the server converts downloads, a Quality choice comes first: Original, or a smaller copy
/// (1080p, 720p, 480p) with about how big it'll be. The last choice is offered first next time.
struct MobileDownloadSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    @Environment(DownloadManager.self) private var downloads
    @Environment(\.dismiss) private var dismiss
    let request: DownloadRequest

    @State private var seasons: [Season] = []
    /// A film (or an episode with no show), read in full for its size.
    @State private var single: Item?
    @State private var chosen: Set<String> = []
    @State private var open: Set<Int> = []
    @State private var loading = true
    @State private var failed = false
    /// nil: the original.
    @State private var quality: String?

    private var isShow: Bool { request.item.isSeries }

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                } else if failed {
                    Section {
                        Text(L("downloads.load_failed")).foregroundStyle(ArcColor.muted)
                        Button(L("common.retry")) { Task { await load() } }
                    }
                    .listRowBackground(ArcColor.surface2)
                } else if let single {
                    qualitySection
                    singleSection(single)
                } else {
                    qualitySection
                    Section {
                        HStack(spacing: 10) {
                            quick(L("downloads.choose_all"), "choose-all") { choose { _ in true } }
                            quick(L("downloads.choose_unwatched"), "choose-unwatched") { choose { !$0.watched } }
                            quick(L("downloads.choose_none"), "choose-none") { chosen = [] }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                    ForEach(seasons) { s in
                        seasonSection(s)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(ArcColor.background)
            .navigationTitle(isShow ? request.item.title : L("downloads.download"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isShow && chosen.count > 1 ? L("downloads.download_count", chosen.count) : L("downloads.download")) { start() }
                        .disabled(chosen.isEmpty || loading)
                        .accessibilityIdentifier("download-sheet.start")
                }
            }
        }
        .task { await load() }
    }

    // MARK: A film

    private func singleSection(_ item: Item) -> some View {
        let held = downloads.title(for: item.id)
        let size = DownloadAction.file(item)?.size
        return Section {
            HStack(spacing: 14) {
                Color.clear
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .frame(width: 54)
                    .overlay { ArtworkImage(path: item.images?.primary) }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.isEpisode ? (item.seriesTitle ?? item.title) : item.title)
                        .font(.body.weight(.semibold)).lineLimit(2)
                    if let line = item.isEpisode ? Optional(item.episodeLine) : item.yearAndEdition {
                        Text(line).font(.subheadline).foregroundStyle(ArcColor.muted).lineLimit(1)
                    }
                    if let held {
                        Text(OfflineText.status(held)).font(.footnote).foregroundStyle(ArcColor.muted)
                    } else if let size, size > 0 {
                        Text(OfflineText.size(size)).font(.footnote).foregroundStyle(ArcColor.muted)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .listRowBackground(ArcColor.surface2)
    }

    // MARK: Quality

    /// Original or a smaller copy, when the server converts downloads (Plex's Download Quality).
    /// Original or a smaller copy, when the server converts downloads (Plex's Download Quality).
    /// When it has them but can't make them now, the row shows Original and says why.
    @ViewBuilder private var qualitySection: some View {
        if !downloads.qualities.isEmpty {
            Section {
                Picker(L("downloads.quality"), selection: $quality) {
                    Text(qualityLabel(nil)).tag(String?.none)
                    ForEach(presets) { q in
                        Text(qualityLabel(q)).tag(Optional(q.id))
                    }
                }
                .pickerStyle(.menu)
                .tint(ArcColor.muted)
                .accessibilityIdentifier("download-sheet.quality")
            } footer: {
                Text(quality == nil ? L("downloads.quality_original_footer") : L("downloads.quality_converted_footer"))
            }
            .listRowBackground(ArcColor.surface2)
        } else if downloads.smaller == .unavailable {
            // The server has smaller copies but can't make them now: say so, for whoever looks
            // after it. A server without them just downloads originals, with no Quality row.
            Section {
                LabeledContent(L("downloads.quality"), value: qualityLabel(nil))
                    .accessibilityIdentifier("download-sheet.quality")
            } footer: {
                Text(L("downloads.quality_only_unavailable"))
            }
            .listRowBackground(ArcColor.surface2)
        }
    }

    /// The presets for this title: none taller than a film's picture.
    private var presets: [DownloadQuality] {
        let height = single.flatMap { DownloadAction.file($0) }?.streams.first { $0.kind == "video" }?.height
        return DownloadQuality.offered(downloads.qualities, sourceHeight: height)
    }

    /// How long what's chosen runs, for the size estimates.
    private var chosenDurationMs: Int64 {
        if let single { return single.durationMs }
        return seasons.flatMap(\.episodes).filter { chosen.contains($0.id) }.reduce(0) { $0 + $1.durationMs }
    }

    /// "Original · 2.1 GB" (a film's size is known; a show's episodes' aren't), or
    /// "720p · About 1.2 GB".
    private func qualityLabel(_ q: DownloadQuality?) -> String {
        guard let q else {
            if let size = single.flatMap({ DownloadAction.file($0) })?.size, size > 0 {
                return L("downloads.quality_original_size", OfflineText.size(size))
            }
            return L("downloads.quality_original")
        }
        let bytes = q.estimatedBytes(durationMs: chosenDurationMs)
        return bytes > 0 ? L("downloads.quality_preset_size", q.id, OfflineText.size(bytes)) : q.id
    }

    // MARK: A show's seasons and episodes

    private func seasonSection(_ s: Season) -> some View {
        let choosable = s.episodes.filter(canChoose)
        let picked = choosable.filter { chosen.contains($0.id) }.count
        return Section {
            DisclosureGroup(isExpanded: Binding(get: { open.contains(s.id) }, set: { on in
                if on { open.insert(s.id) } else { open.remove(s.id) }
            })) {
                ForEach(s.episodes) { ep in episodeRow(ep, unplaced: s.isUnplaced) }
            } label: {
                HStack(spacing: 12) {
                    Button {
                        let all = picked == choosable.count
                        for ep in choosable { if all { chosen.remove(ep.id) } else { chosen.insert(ep.id) } }
                    } label: {
                        tick(picked == 0 ? .none : (picked == choosable.count ? .all : .some))
                            .opacity(choosable.isEmpty ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(choosable.isEmpty)
                    .accessibilityLabel(Text(seasonName(s)))
                    .accessibilityAddTraits(picked > 0 && picked == choosable.count ? .isSelected : [])
                    .accessibilityIdentifier("download-sheet.season")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(seasonName(s)).font(.body.weight(.semibold)).foregroundStyle(ArcColor.foreground)
                        Text(seasonLine(s, picked: picked)).font(.caption).foregroundStyle(ArcColor.muted)
                    }
                }
            }
            .tint(ArcColor.foreground)
        }
        .listRowBackground(ArcColor.surface2)
    }

    private func episodeRow(_ ep: Item, unplaced: Bool) -> some View {
        let held = downloads.title(for: ep.id)
        let can = canChoose(ep)
        return Button {
            guard can else { return }
            if chosen.contains(ep.id) { chosen.remove(ep.id) } else { chosen.insert(ep.id) }
        } label: {
            HStack(spacing: 12) {
                if let held {
                    Image(systemName: held.phase == .available ? "checkmark.circle.fill" : "arrow.down.circle.dotted")
                        .font(.system(size: 22))
                        .foregroundStyle(ArcColor.muted)
                        .frame(width: 26)
                } else {
                    tick(chosen.contains(ep.id) ? .all : .none).opacity(can ? 1 : 0.35)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(unplaced ? ep.title : ep.episodeLine).font(.subheadline).foregroundStyle(ArcColor.foreground).lineLimit(2)
                    let detail = episodeDetail(ep, held: held)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(ArcColor.muted) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .opacity(ep.available ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen.contains(ep.id) ? .isSelected : [])
        .accessibilityIdentifier("download-sheet.episode")
    }

    private enum Tick { case none, some, all }

    private func tick(_ state: Tick) -> some View {
        Image(systemName: state == .all ? "checkmark.circle.fill" : (state == .some ? "minus.circle.fill" : "circle"))
            .font(.system(size: 22))
            .foregroundStyle(state == .none ? ArcColor.subtle : ArcColor.foreground)
            .frame(width: 26)
    }

    private func quick(_ title: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).lineLimit(1).frame(maxWidth: .infinity) }
            .arcGlassButton()
            .accessibilityIdentifier("download-sheet.\(id)")
    }

    /// On disk, playable, out already, and not on this device yet.
    private func canChoose(_ ep: Item) -> Bool {
        ep.available && ep.playable && ep.upcomingRelease() == nil && downloads.title(for: ep.id) == nil
    }

    private func choose(_ keep: (Item) -> Bool) {
        chosen = Set(seasons.flatMap(\.episodes).filter { canChoose($0) && keep($0) }.map(\.id))
    }

    private func seasonName(_ s: Season) -> String {
        s.name.isEmpty ? L("details.season", s.seasonNumber) : s.name
    }

    /// "3 of 10 chosen", and how many are already downloaded.
    private func seasonLine(_ s: Season, picked: Int) -> String {
        let held = s.episodes.filter { downloads.title(for: $0.id) != nil }.count
        let line = L("downloads.season_chosen", picked, s.episodes.count)
        return held > 0 ? L("downloads.season_with_held", line, held) : line
    }

    private func episodeDetail(_ ep: Item, held: OfflineTitle?) -> String {
        if let held { return OfflineText.status(held) }
        if let release = ep.upcomingRelease() { return L("details.releases", Item.releaseDay(release)) }
        if !ep.available { return L("details.not_on_disk") }
        var parts: [String] = []
        if let m = ep.runtimeMin, m > 0 { parts.append(runtimeText(m)) }
        if ep.watched { parts.append(L("downloads.watched")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Loading and starting

    private func load() async {
        guard let api = app.api else { return }
        loading = true
        failed = false
        defer { loading = false }
        // What the server offers now (it may have been updated since the profile was chosen).
        await downloads.refreshCapabilities()
        quality = downloads.preferredQuality
        do {
            guard isShow else {
                let item = request.item.files.isEmpty ? try await api.item(request.item.id) : request.item
                single = item
                if let q = quality, !presets.contains(where: { $0.id == q }) { quality = nil }
                chosen = DownloadAction.file(item) != nil && downloads.title(for: item.id) == nil ? [item.id] : []
                return
            }
            seasons = try await api.seasons(seriesId: request.item.id).tabs(unplacedName: L("details.not_in_order"))
            if let id = request.episodeId {
                // One episode: just it, with its season open.
                chosen = seasons.flatMap(\.episodes).contains { $0.id == id && canChoose($0) } ? [id] : []
                open = Set(seasons.filter { $0.episodes.contains { $0.id == id } }.map(\.id))
            } else if let season = request.season, let s = seasons.first(where: { $0.seasonNumber == season }) {
                chosen = Set(s.episodes.filter(canChoose).map(\.id))
                open = [s.id]
            } else {
                // The whole show: what's unwatched (Plex's Download Unwatched), with the first
                // season that has any opened.
                choose { !$0.watched }
                let first = seasons.first { $0.episodes.contains { chosen.contains($0.id) } } ?? seasons.first
                open = first.map { [$0.id] } ?? []
            }
        } catch let error as APIError where error.status == 401 {
            app.tokenRefused()
        } catch {
            ArcLogApp.warn("download screen: the titles couldn't be read (\(type(of: error)))")
            failed = true
        }
    }

    /// Adds what's chosen to Downloads in the show's order, one download at a time. Lists leave
    /// out the files, so each episode's are read first.
    private func start() {
        guard let api = app.api else { return }
        let chosenQuality = self.quality
        if !downloads.qualities.isEmpty { downloads.preferredQuality = chosenQuality }
        if let single {
            if let file = DownloadAction.file(single) {
                downloads.start(single, file: file, quality: chosenQuality)
                browse.note(L("downloads.started", single.title))
            }
            dismiss()
            return
        }
        let picked = seasons.flatMap(\.episodes).filter { chosen.contains($0.id) }
        let downloads = downloads, browse = browse
        dismiss()
        if picked.count > 1 { ArcLogApp.info("download screen: \(picked.count) episodes chosen") }
        Task {
            var added = 0
            for ep in picked where downloads.title(for: ep.id) == nil {
                guard let full = try? await api.item(ep.id), let file = DownloadAction.file(full) else { continue }
                downloads.start(full, file: file, quality: chosenQuality)
                added += 1
            }
            if added < picked.count {
                ArcLogApp.warn("download screen: \(picked.count - added) of \(picked.count) episodes couldn't be added")
            }
            if picked.count == 1, added == 1 {
                browse.note(L("downloads.started", picked[0].title))
            } else if added == picked.count {
                browse.note(L("downloads.started_count", added))
            } else if added == 0 {
                browse.note(L("downloads.failed_none"))
            } else {
                browse.note(L("downloads.started_some", added, picked.count))
            }
        }
    }
}
