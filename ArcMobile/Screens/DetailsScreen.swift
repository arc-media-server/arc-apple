import ArcKit
import SwiftUI

/// A title's page, as iOS shows one (Apple's TV app, Plex for iOS): the artwork across the top
/// fading into the page's colours, the logo or name, the details line, a full-width Play, the
/// actions under ⋯ in the bar, the overview; a show's seasons and episodes; then the cast and
/// More Like This.
struct MobileDetailsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    @Environment(DownloadManager.self) private var downloads
    @Environment(\.openRoute) private var openRoute
    @Environment(\.horizontalSizeClass) private var sizeClass
    let itemId: String
    let initial: Item
    /// Opened from an episode's card: the show's page opens on that episode's season.
    var episodeId: String? = nil

    @State private var item: Item?
    @State private var similar: [Item] = []
    @State private var seasons: [Season] = []
    @State private var season = 0
    @State private var keepSeason: Int?
    @State private var landed = false
    @State private var problem: String?
    @State private var wash: [Color]?
    @State private var overviewOpen = false
    /// The trailer or extra playing, over the page.
    @State private var extra: Extra?
    /// The title's theme tune, played once per visit (not again on coming back from the player).
    @State private var theme = ThemeMusic()
    @State private var themePlayed = false
    /// Scrolled past the artwork at the top.
    @State private var pastArtwork = false

    private var shown: Item { item ?? initial }
    private var wide: Bool { sizeClass == .regular }
    private var backdropPath: String? { shown.images?.backdrop ?? shown.images?.seriesBackdrop }
    private var paletteSource: String? {
        shown.images?.backdrop != nil ? shown.id : (shown.images?.seriesBackdrop != nil ? shown.parentId : shown.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 16) {
                    playButtons
                    if let overview = shown.overview(hidingSpoilers: app.hideSpoilers) {
                        Text(overview)
                            .font(.subheadline)
                            .foregroundStyle(ArcColor.foreground.opacity(0.85))
                            .lineLimit(overviewOpen ? nil : 4)
                            .onTapGesture { withAnimation { overviewOpen.toggle() } }
                    }
                    if let problem { Text(problem).font(.footnote).foregroundStyle(ArcColor.error) }
                }
                .padding(.horizontal, Metrics.margin(wide))
                .frame(maxWidth: wide ? 720 : .infinity, alignment: .leading)
                if shown.isSeries && !seasons.isEmpty { episodes.padding(.top, 28) }
                cast.padding(.top, 28)
                if !shown.extras.isEmpty { extras.padding(.top, 28) }
                if !similar.isEmpty {
                    MobileRow(title: L("details.more_like_this"), cards: similar.map { MediaCard(item: $0) }, style: .poster)
                        .padding(.top, 28)
                }
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .top)
        // Past the artwork: the bar's title, and iOS's blur under the bar so its buttons stay
        // clear over the page. Over the artwork, neither (the logo is the title there, and the
        // blur cut the picture off with a band), as Apple's TV app.
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > geo.containerSize.width * (wide ? 9.0 / 21.0 : 0.75) - 60
        } action: { _, past in
            pastArtwork = past
        }
        .barBlur(hidden: !pastArtwork)
        .background(PageWash(colors: wash))
        .navigationTitle(pastArtwork ? shown.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: browse.changes) { await load() }
        .task(id: paletteSource) {
            guard let id = paletteSource, let api = app.api,
                  let colors = try? await api.palette(id).background else { return }
            wash = colors.map(Color.init)
        }
        .onChange(of: app.liveTitle) { if browse.playing == nil { Task { await load() } } }
        // The theme tune, once the title is read; it fades out when the player opens or the page
        // goes.
        .task(id: item?.id) { await startTheme() }
        .onDisappear { theme.stop() }
        .onChange(of: browse.playing) { _, now in if now != nil { theme.stop() } }
        .onChange(of: extra?.id) { _, now in if now != nil { theme.stop() } }
        .fullScreenCover(item: $extra) { MobileExtraPlayer(extra: $0) }
    }

    // MARK: The top

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .aspectRatio(wide ? 21.0 / 9.0 : 4.0 / 3.0, contentMode: .fit)
                .overlay { ArtworkImage(path: backdropPath, placeholder: .clear) }
                .clipped()
                // The artwork fades into the page's colours at the bottom...
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.5),
                                             .init(color: .black.opacity(0.45), location: 0.8),
                                             .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                // ...over a soft, blurred copy that carries on down behind the buttons and fades
                // out gently, so the picture doesn't end on a line.
                .background(alignment: .top) {
                    GeometryReader { g in
                        ArtworkImage(path: backdropPath, placeholder: .clear)
                            .frame(width: g.size.width, height: g.size.height * 1.7)
                            .clipped()
                            .blur(radius: 40, opaque: false)
                            .opacity(0.7)
                            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.45),
                                                         .init(color: .black.opacity(0.35), location: 0.75),
                                                         .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            VStack(alignment: .leading, spacing: 8) {
                TitleLogo(path: shown.isEpisode ? shown.images?.seriesLogo : shown.images?.logo,
                          title: shown.isEpisode ? shown.seriesTitle ?? shown.title : shown.title,
                          maxWidth: wide ? 360 : 240, maxHeight: wide ? 110 : 80, fontSize: wide ? 36 : 28)
                if shown.isEpisode { Text(shown.episodeLine).font(.headline) }
                metaLine
            }
            .padding(.horizontal, Metrics.margin(wide))
            .padding(.bottom, 12)
        }
    }

    /// "2008 · PG-13 · 2h 32m · Action, Crime", as the TV's hero line.
    private var metaLine: some View {
        HStack(spacing: 8) {
            if let year = shown.yearAndEdition { Text(year) }
            if let rating = shown.contentRating, !rating.isEmpty {
                Text(rating)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(ArcColor.foreground.opacity(0.85), lineWidth: 1))
            }
            if let m = shown.runtimeMin, m > 0 { Text(runtimeText(m)) }
            if !shown.genres.isEmpty { Text(shown.genres.prefix(2).joined(separator: ", ")).lineLimit(1) }
        }
        .font(.footnote)
        .foregroundStyle(ArcColor.muted)
    }

    /// Play (or Resume, or a show's next episode), Play from Beginning under it when it's
    /// part-watched, then a row of buttons, as Android's phone page and Plex's: Watched, the
    /// Watchlist, Shuffle (a show), Download, and More for the rest of the title's menu.
    private var playButtons: some View {
        let target: Item? = shown.playable ? shown : nextEpisode
        return VStack(spacing: 6) {
            if let target {
                Button { browse.play(PlayRequest(item: target, startMs: target.resumeMs)) } label: {
                    PlayLabel(item: target, episode: target.isEpisode).frame(maxWidth: .infinity)
                }
                .arcGlassButton(prominent: true)
                .controlSize(.large)
                .accessibilityIdentifier("details.play")
                if target.resumeMs > 0 {
                    Button(L("details.from_beginning")) { browse.play(PlayRequest(item: target, startMs: 0)) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ArcColor.foreground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .accessibilityIdentifier("details.from_beginning")
                }
            }
            actionRow.padding(.top, (target?.resumeMs ?? 0) > 0 ? 0 : 8)
        }
    }

    private var actionRow: some View {
        HStack(alignment: .top, spacing: 4) {
            if shown.playable || shown.isSeries {
                Button {
                    let item = shown
                    browse.act(app, "watched") { try await $0.setPlayed(item.id, !item.watched) }
                } label: {
                    TitleButtonLabel(icon: shown.watched ? "checkmark.circle.fill" : "checkmark.circle",
                                     text: L(shown.watched ? "actions.mark_unwatched" : "actions.mark_watched"))
                }
                .accessibilityIdentifier("details.watched")
            }
            if shown.kind == "movie" || shown.isSeries {
                let on = shown.userData?.watchlisted == true
                Button {
                    let id = shown.id
                    browse.act(app, "watchlist") { try await $0.setWatchlisted(id, !on) }
                } label: {
                    TitleButtonLabel(icon: on ? "bookmark.fill" : "bookmark",
                                     text: L(on ? "actions.watchlist_remove" : "actions.watchlist_add"))
                }
                .accessibilityIdentifier("details.watchlist")
            }
            if shown.isSeries && browse.queuesUsable && shuffleCandidates(nil).count > 1 {
                Button { shuffle(nil) } label: { TitleButtonLabel(icon: "shuffle", text: L("details.shuffle")) }
            }
            // Download, as Plex's: a film's, or a show's (its Download screen).
            if shown.kind == "movie" {
                DownloadAction(item: shown, stacked: true)
            } else if shown.isSeries && downloads.usable {
                Button { browse.downloading = DownloadRequest(show: shown) } label: {
                    TitleButtonLabel(icon: "arrow.down.circle", text: L("downloads.download"))
                }
                .accessibilityIdentifier("details.download_show")
            }
            Menu {
                TitleActions(item: shown, versionItem: nextEpisode, pageMore: true)
            } label: {
                TitleButtonLabel(icon: "ellipsis.circle", text: L("actions.more"))
            }
            .accessibilityIdentifier("details.more")
        }
        .buttonStyle(.plain)
    }

    // MARK: Seasons and episodes

    private var episodes: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if seasons.count > 1 {
                    Menu {
                        Picker("", selection: $season) {
                            ForEach(Array(seasons.enumerated()), id: \.offset) { i, s in
                                Text(seasonName(s)).tag(i)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(seasons.indices.contains(season) ? seasonName(seasons[season]) : "")
                            Image(systemName: "chevron.down").font(.footnote.weight(.semibold))
                        }
                        .font(.title3.weight(.bold))
                        .foregroundStyle(ArcColor.foreground)
                    }
                    .accessibilityIdentifier("details.season")
                } else if let only = seasons.first {
                    Text(seasonName(only)).font(.title3.weight(.bold))
                }
                Spacer()
                if seasons.indices.contains(season), seasons[season].markable {
                    let s = seasons[season]
                    Menu {
                        Button { markSeason(s, watched: !s.watched) } label: {
                            Label(s.watched ? L("actions.mark_unwatched") : L("actions.season_watched"),
                                  systemImage: s.watched ? "eye.slash" : "checkmark.circle")
                        }
                        if browse.queuesUsable && shuffleCandidates(s).count > 1 {
                            Button { shuffle(s) } label: { Label(L("actions.shuffle_season"), systemImage: "shuffle") }
                        }
                        if downloads.usable && !s.isUnplaced {
                            Button { browse.downloading = DownloadRequest(show: shown, season: s.seasonNumber) } label: {
                                Label(L("downloads.season"), systemImage: "arrow.down.circle")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 32, height: 32)
                    }
                    .accessibilityLabel(Text(L("actions.more")))
                }
            }
            .padding(.horizontal, Metrics.margin(wide))
            if seasons.indices.contains(season) {
                let s = seasons[season]
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(s.episodes) { ep in
                        MobileEpisodeRow(episode: ep, unplaced: s.isUnplaced)
                    }
                }
                .padding(.horizontal, Metrics.margin(wide))
            }
        }
    }

    private func seasonName(_ s: Season) -> String {
        s.name.isEmpty ? L("details.season", s.seasonNumber) : s.name
    }

    // MARK: Cast

    @ViewBuilder private var cast: some View {
        let people = shown.credits.filter { $0.role == "actor" || $0.role.isEmpty }
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("details.starring")).font(.title3.weight(.bold)).padding(.horizontal, Metrics.margin(wide))
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(people) { c in
                            MobilePersonButton(name: c.name, detail: c.character, image: c.image) {
                                openRoute(.person(id: c.personId, name: c.name))
                            }
                        }
                    }
                }
                .contentMargins(.horizontal, Metrics.margin(wide), for: .scrollContent)
                .scrollIndicators(.hidden)
            }
        }
    }

    /// Trailers and other extras, as Plex's page and the Apple TV's have them: a wide picture with
    /// a play mark, the name, and what it is and how long. Each plays in a simple player.
    private var extras: some View {
        let width: CGFloat = wide ? 300 : 240
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("details.extras")).font(.title3.weight(.bold)).padding(.horizontal, Metrics.margin(wide))
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(shown.extras) { e in
                        Button { extra = e } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack {
                                    ArtworkImage(path: backdropPath)
                                    Image(systemName: "play.circle.fill")
                                        .font(.system(size: 40))
                                        .foregroundStyle(ArcColor.foreground.opacity(0.9))
                                }
                                .frame(width: width, height: width * 9 / 16)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(e.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(extraLabel(e)).font(.caption).foregroundStyle(ArcColor.muted)
                            }
                            .frame(width: width, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("details.extra")
                    }
                }
            }
            .contentMargins(.horizontal, Metrics.margin(wide), for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Loading and actions

    /// A show's Play: the first episode not yet watched (or part-watched), else the first, in the
    /// show's order (as the TV's page).
    private var nextEpisode: Item? {
        let all = seasons.filter { $0.seasonNumber > 0 }.flatMap(\.episodes) + seasons.filter { $0.seasonNumber == 0 }.flatMap(\.episodes)
        let available = all.filter(\.available)
        return available.first { !$0.watched } ?? available.first
    }

    private func shuffleCandidates(_ s: Season?) -> [Item] {
        if let s { return s.isUnplaced ? [] : s.episodes.filter(\.available) }
        let ordered = seasons.filter { $0.seasonNumber > 0 } + seasons.filter { $0.seasonNumber == 0 }
        return ordered.flatMap(\.episodes).filter(\.available)
    }

    private func shuffle(_ s: Season?) {
        guard let api = app.api else { return }
        let ids = shuffleCandidates(s).map(\.id)
        let browse = browse
        Task {
            let entry = await browse.withQueue { await $0.startShuffled(api, ids) }
            guard let entry, let first = entry.item else {
                ArcLogApp.warn("shuffling \(s == nil ? "a show" : "a season") failed")
                browse.note(L("queue.shuffle_failed"))
                return
            }
            ArcLogApp.debug("shuffled \(ids.count) episodes")
            browse.play(PlayRequest(item: first, startMs: 0, queueEntry: entry.id))
        }
    }

    private func markSeason(_ s: Season, watched: Bool) {
        guard let api = app.api else { return }
        let id = itemId
        Task {
            do {
                try await api.setPlayed(seriesId: id, seasonNumber: s.seasonNumber, watched)
                keepSeason = s.seasonNumber
                ArcLogApp.debug("title action done: season \(watched ? "watched" : "unwatched")")
                browse.changed()
            } catch let error as APIError where error.status == 401 {
                app.tokenRefused()
            } catch {
                ArcLogApp.warn("title action season watched failed: \(type(of: error))")
            }
        }
    }

    /// Plays the theme tune of a film or show (not an episode), as the Apple TV and the web do,
    /// when the profile's Theme Music is on.
    private func startTheme() async {
        guard !themePlayed, let item, !item.isEpisode, let path = item.themeUrl,
              browse.playing == nil, let api = app.api, let url = api.absolute(path) else { return }
        themePlayed = true
        // On unless turned off; if the preferences can't be read, play it as the web would.
        let on = (try? await api.prefs())?.themeMusic ?? true
        guard on, !Task.isCancelled, browse.playing == nil else { return }
        theme.play(url, headers: api.authorization)
    }

    private func load() async {
        guard let api = app.api else { return }
        if seasons.indices.contains(season) && keepSeason == nil { keepSeason = seasons[season].seasonNumber }
        do {
            item = try await api.item(itemId)
            problem = nil
            if !shown.isEpisode {
                similar = (try? await api.similar(itemId)) ?? similar
            }
            if shown.isSeries {
                seasons = try await api.seasons(seriesId: itemId, missing: app.showMissingEpisodes).tabs(unplacedName: L("details.not_in_order"))
                if !landed, let id = episodeId, let at = seasons.firstIndex(where: { $0.episodes.contains { $0.id == id } }) {
                    landed = true
                    keepSeason = nil
                    season = at
                } else if let kept = keepSeason, let at = seasons.firstIndex(where: { $0.seasonNumber == kept }) {
                    keepSeason = nil
                    season = at
                } else if let next = nextEpisode, let at = seasons.firstIndex(where: { $0.seasonNumber == next.seasonNumber }) {
                    season = at
                }
            }
        } catch let error as APIError where error.status == 401 {
            app.tokenRefused()
        } catch is CancellationError {
        } catch {
            ArcLogApp.warn("title page failed to load: \(type(of: error))")
            problem = L("common.unreachable")
        }
    }
}

/// An episode in a season, as iOS lists them (Apple's TV app): its still with how far through,
/// its number and name, its length, and its overview under them. A tap plays it; touching and
/// holding gives its actions. One not out yet is dimmed with the day it releases.
struct MobileEpisodeRow: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    @Environment(\.horizontalSizeClass) private var sizeClass
    let episode: Item
    var unplaced = false

    var body: some View {
        let wide = sizeClass == .regular
        let release = episode.upcomingRelease()
        Button {
            guard episode.available else { return }
            browse.play(PlayRequest(item: episode, startMs: episode.resumeMs))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                let hidden = episode.spoilerHidden(app.hideSpoilers)
                Color.clear
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(width: wide ? 220 : 148)
                    .overlay {
                        ArtworkImage(path: episode.images?.primary)
                            .blur(radius: hidden ? 12 : 0)
                    }
                    .overlay(alignment: .bottom) {
                        if let p = MediaCard(item: episode).progress { MobileProgressBar(fraction: p).padding(6) }
                    }
                    .overlay(alignment: .topTrailing) { MobileWatchBadge(item: episode) }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(unplaced ? episode.title : episode.episodeLine)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ArcColor.foreground)
                        .lineLimit(2)
                    if let release {
                        Text(L("details.releases", Item.releaseDay(release))).font(.caption).foregroundStyle(ArcColor.muted)
                    } else if !episode.available {
                        Text(L("details.not_on_disk")).font(.caption).foregroundStyle(ArcColor.muted)
                    } else if let m = episode.runtimeMin, m > 0 {
                        Text(runtimeText(m)).font(.caption).foregroundStyle(ArcColor.muted)
                    }
                    if let overview = episode.overview(hidingSpoilers: app.hideSpoilers) {
                        Text(overview).font(.caption).foregroundStyle(ArcColor.muted).lineLimit(wide ? 3 : 2)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .opacity(episode.available ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Download is in its menu (holding the row), with the rest of its actions.
        .contextMenu { TitleActions(item: episode) }
    }
}

private extension View {
    /// iOS 26 blurs the page under the navigation bar; over a title's artwork that cut the
    /// picture off with a band.
    @ViewBuilder func barBlur(hidden: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(hidden, for: .top)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// One of the title page's row of buttons: an icon over its name, the row sharing the width
/// evenly (Android's phone page and Plex's).
struct TitleButtonLabel: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .regular))
                .frame(height: 26)
                .foregroundStyle(ArcColor.foreground)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(ArcColor.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
