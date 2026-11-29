import ArcKit
import SwiftUI

/// Home: the profile's rows as arranged on the web (Edit Home, Arrange libraries), the same rows
/// as the Apple TV's, each scrolling sideways; Watch Together's rooms under Continue Watching (or
/// the first row) while there are any, as on the Apple TV, and the play queue's row last. Pull
/// down to refresh.
struct MobileHomeScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Browse.self) private var browse
    @State private var model = HomeModel()

    var body: some View {
        Group {
            if model.loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.failed {
                MobileMessage(title: L("home.failed_title"), message: L("common.unreachable")) { Task { await reload() } }
            } else if model.rows.isEmpty {
                MobileMessage(title: L("home.empty_title"), message: L("home.empty_body"))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        let rows = model.rows + queueRow
                        let roomsAfter = (rows.first(where: \.continueRow) ?? rows.first)?.id
                        ForEach(rows) { row in
                            MobileRow(title: row.title, cards: row.cards, style: row.style, seasonPosters: row.seasonPosters,
                                      continueRow: row.continueRow, queueRow: row.queueRow, showsLength: false)
                            if row.id == roomsAfter, !browse.together.rooms.isEmpty { MobileTogetherRow() }
                        }
                    }
                    .padding(.vertical, 12)
                }
                .refreshable { await reload() }
            }
        }
        .navigationTitle(L("tab.home"))
        // Arc's logo in the top bar's free left side, opposite the profile, above the Home title
        // (Android's phone app shows the logo there too).
        .modifier(HomeLogo())
        .background(PageWash())
        // Read again after playing or a change of watch state, so Continue Watching is current.
        .task(id: browse.changes) { await reload() }
        .onChange(of: app.liveHome) { if browse.playing == nil { Task { await reload() } } }
        .onChange(of: app.liveTogether) { if let api = app.api { Task { await browse.together.refreshRooms(api) } } }
    }

    /// The play queue, after everything else (as on Android and Apple TV).
    private var queueRow: [LoadedRow] {
        let entries = browse.queue?.upcoming() ?? []
        guard !entries.isEmpty else { return [] }
        let cards = entries.compactMap { e in e.item.map { MediaCard(item: $0, id: e.id) } }
        return [LoadedRow(id: "queue", title: L("home.queue"), style: .poster, cards: cards, queueRow: true)]
    }

    private func reload() async {
        guard let api = app.api else { return }
        await browse.together.refreshRooms(api)
        await browse.refreshQueue(api)
        await model.load(api) { app.tokenRefused() }
    }
}

/// Arc's white logo at the top bar's left, without the glass bubble iOS 26 gives bar items (it's a
/// mark, not a button).
struct HomeLogo: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { logo }.sharedBackgroundVisibility(.hidden)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) { logo }
            }
        }
    }

    private var logo: some View {
        // fixedSize: the bar offers its items little width, which shrank the logo to a third of
        // its height; this keeps it the size asked for.
        ArcWordmark(height: 24)
            .fixedSize()
            .accessibilityIdentifier("home.logo")
    }
}
