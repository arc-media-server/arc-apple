import ArcKit
import SwiftUI
import UIKit

/// Downloads: this profile's films and episodes kept on the device, newest first, as Plex's
/// Downloads. Each shows how far it has got; a downloaded one plays from the device, with or
/// without a connection. Swipe to pause, carry on or delete.
struct MobileDownloadsScreen: View {
    @Environment(DownloadManager.self) private var downloads
    /// Watching with no connection (from Who's watching): a button to go back.
    var leave: (() -> Void)? = nil
    @State private var playing: OfflineTitle?
    @State private var deleting: OfflineTitle?
    /// A smaller copy that couldn't be made: try again, or the original instead.
    @State private var retrying: OfflineTitle?

    var body: some View {
        Group {
            if downloads.titles.isEmpty {
                MobileMessage(title: L("downloads.empty_title"), message: L("downloads.empty_body"))
            } else {
                List {
                    Section {
                        ForEach(downloads.titles) { title in
                            row(title)
                        }
                    } footer: {
                        Text(L("downloads.footer"))
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle(L("downloads.title"))
        .toolbar {
            if let leave {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("common.close"), action: leave).accessibilityIdentifier("downloads.leave")
                }
            }
        }
        .fullScreenCover(item: $playing) { title in
            OfflinePlayer(title: title)
        }
        .confirmationDialog(L("downloads.delete_title"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { title in
            Button(L("downloads.delete"), role: .destructive) { downloads.delete(title.id) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { title in
            Text(L("downloads.delete_body", title.title))
        }
        .confirmationDialog(L("downloads.retry_title"), isPresented: Binding(get: { retrying != nil }, set: { if !$0 { retrying = nil } }),
                            presenting: retrying) { title in
            Button(L("downloads.original_instead")) { downloads.downloadOriginal(title.id) }
            Button(L("common.retry")) { downloads.resume(title.id) }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { title in
            Text(OfflineText.problem(title.problem))
        }
    }

    private func row(_ title: OfflineTitle) -> some View {
        Button { open(title) } label: {
            HStack(spacing: 14) {
                OfflinePoster(url: downloads.posterURL(title))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.isEpisode ? (title.seriesTitle ?? title.title) : title.title)
                        .font(.body.weight(.semibold)).lineLimit(1)
                    if let line = OfflineText.line(title) {
                        Text(line).font(.subheadline).foregroundStyle(ArcColor.muted).lineLimit(1)
                    }
                    Text(OfflineText.status(title)).font(.footnote).foregroundStyle(title.phase == .failed ? ArcColor.error : ArcColor.muted)
                    if let converting = title.convertFraction {
                        ProgressView(value: converting).tint(ArcColor.muted)
                    } else if title.phase == .downloading || title.phase == .paused {
                        ProgressView(value: title.fraction).tint(ArcColor.foreground)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(ArcColor.surface2)
        .accessibilityIdentifier("downloads.row")
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { deleting = title } label: { Label(L("downloads.delete"), systemImage: "trash") }
            if title.pending {
                Button { downloads.pause(title.id) } label: { Label(L("downloads.pause"), systemImage: "pause") }
            } else if title.phase == .paused || title.phase == .failed {
                Button { downloads.resume(title.id) } label: { Label(L("downloads.resume"), systemImage: "arrow.down") }
            }
            // A smaller copy the server couldn't make: the original instead.
            if title.phase == .failed, title.quality != nil {
                Button { downloads.downloadOriginal(title.id) } label: { Label(L("downloads.original_instead"), systemImage: "doc") }
            }
        }
    }

    private func open(_ title: OfflineTitle) {
        switch title.phase {
        case .available: if downloads.fileURL(title) != nil { playing = title }
        case .failed where title.quality != nil: retrying = title
        case .paused, .failed: downloads.resume(title.id)
        default: break
        }
    }
}

/// A downloaded film or episode, from the device. Where it was left is kept here (Arc has no
/// offline watch-state sync yet), and it carries on from there next time.
struct OfflinePlayer: View {
    @Environment(DownloadManager.self) private var downloads
    let title: OfflineTitle

    var body: some View {
        let start = title.durationMs > 0 && title.positionMs < title.durationMs - 30_000 ? Double(title.positionMs) / 1000 : 0
        MobileSimplePlayer(title: title.isEpisode ? (title.seriesTitle ?? title.title) : title.title,
                           subtitle: OfflineText.line(title) ?? "", durationMs: title.durationMs, startSeconds: start,
                           engine: EngineChoice.make()) {
            guard let url = downloads.fileURL(title) else { throw UnexpectedAnswer() }
            ArcLogApp.info("playing a download (\(title.kind))")
            return url
        } closed: { seconds in
            downloads.savePosition(title.id, seconds: seconds)
        }
    }
}

/// The poster kept with a download, or a plain tile.
struct OfflinePoster: View {
    let url: URL?

    var body: some View {
        Group {
            if let url, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ArcColor.surface3.overlay { Image(systemName: "film").foregroundStyle(ArcColor.subtle) }
            }
        }
        .frame(width: 54, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

enum OfflineText {
    /// "S1 · E4 · Pilot" for an episode, the year for a film.
    static func line(_ t: OfflineTitle) -> String? {
        if t.isEpisode {
            guard let episode = t.episode else { return t.title }
            let code = (t.season ?? 0) == 0 ? L("episode.special", episode) : L("episode.code", t.season ?? 0, episode)
            return L("episode.with_title", code, t.title)
        }
        return t.year.map(String.init)
    }

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func status(_ t: OfflineTitle) -> String {
        switch t.phase {
        // A converted copy is made first, which can take a while.
        case .preparing:
            guard let quality = t.quality else { return L("downloads.preparing") }
            return t.convertPercent.map { L("downloads.converting_percent", quality, min(99, $0)) } ?? L("downloads.converting", quality)
        case .queued: return L("downloads.waiting")
        case .downloading: return L("downloads.progress", Int(t.fraction * 100), size(t.size))
        case .paused: return L("downloads.paused", Int(t.fraction * 100))
        case .verifying: return L("downloads.checking")
        case .available: return t.quality.map { L("downloads.done_quality", $0, size(t.size)) } ?? L("downloads.done", size(t.size))
        case .failed: return problem(t.problem)
        }
    }

    static func problem(_ reason: String?) -> String {
        switch reason {
        case "no_space": return L("downloads.failed_space")
        case "not_allowed": return L("downloads.failed_not_allowed")
        case "unsupported": return L("downloads.failed_unsupported")
        case "conversion_unavailable": return L("downloads.failed_conversion_unavailable")
        case "conversion_storage_limit": return L("downloads.failed_conversion_storage")
        case "conversion_video_unsupported", "conversion_tone_mapping_unavailable", "conversion_source_unreadable":
            return L("downloads.failed_conversion_title")
        default: return L("downloads.failed")
        }
    }
}

/// Download for a film's or episode's menu (and the film's page): Download (which opens the
/// Download screen), then Cancel Download while it's fetched, or Remove Download once it's on
/// the device.
struct DownloadAction: View {
    @Environment(Browse.self) private var browse
    @Environment(DownloadManager.self) private var downloads
    let item: Item
    var wide = false

    /// The file to download: the title's one file (not a split one, which can't be downloaded).
    static func file(_ item: Item) -> MediaFile? {
        guard item.playable, item.available, !item.files.contains(where: { $0.part > 1 }) else { return nil }
        return item.files.first { !$0.missing }
    }

    var body: some View {
        if let held = downloads.title(for: item.id) {
            Button { downloads.delete(held.id) } label: {
                label(held.phase == .available ? L("downloads.remove") : L("downloads.cancel"),
                      held.phase == .available ? "checkmark.circle" : "xmark.circle")
            }
            .accessibilityIdentifier("details.download")
        // Lists (a season's episodes, Home's rows) carry titles without their files: Download
        // shows for those too, and reads the title's files when tapped.
        } else if Self.offered(item, downloads) {
            Button(action: start) {
                label(L("downloads.download"), "arrow.down.circle")
            }
            .accessibilityIdentifier("details.download")
        }
    }

    /// Opens the Download screen: an episode's show with just it chosen, or the film.
    private func start() { browse.downloading = DownloadRequest(title: item) }

    /// Download is offered for it: the profile may download and it's a film or episode on disk.
    static func offered(_ item: Item, _ downloads: DownloadManager) -> Bool {
        guard downloads.usable, item.playable, item.available else { return false }
        return item.files.isEmpty || file(item) != nil
    }

    @ViewBuilder private func label(_ text: String, _ icon: String) -> some View {
        if wide {
            Label(text, systemImage: icon).frame(maxWidth: .infinity)
        } else {
            Label(text, systemImage: icon)
        }
    }
}

/// An episode row's download mark, as Plex's: a download button, a ring filling while it's
/// fetched, then a tick. The button opens the Download screen with this episode chosen; holding
/// the row gives Cancel or Remove Download.
struct DownloadMark: View {
    @Environment(Browse.self) private var browse
    @Environment(DownloadManager.self) private var downloads
    let item: Item

    var body: some View {
        if let held = downloads.title(for: item.id) {
            Group {
                switch held.phase {
                case .available:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(ArcColor.foreground)
                case .failed:
                    Image(systemName: "exclamationmark.circle").foregroundStyle(ArcColor.muted)
                default:
                    ZStack {
                        Circle().stroke(ArcColor.surface3, lineWidth: 2.5)
                        Circle().trim(from: 0, to: max(0.03, held.convertFraction ?? held.fraction))
                            .stroke(ArcColor.foreground, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 20, height: 20)
                }
            }
            .font(.system(size: 22))
            .frame(width: 44, height: 44)
            .accessibilityElement()
            .accessibilityLabel(Text(OfflineText.status(held)))
        } else if DownloadAction.offered(item, downloads) {
            Button { browse.downloading = DownloadRequest(title: item) } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 22))
                    .foregroundStyle(ArcColor.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("downloads.download")))
            .accessibilityIdentifier("episode.download")
        }
    }
}
