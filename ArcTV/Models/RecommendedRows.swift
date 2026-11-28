import ArcKit
import Foundation

/// A library's Recommended rows as the apps show them, for the Apple TV and the iPhone alike:
/// each row titled in the viewer's language (`recommendedTitle`, the web's names), in the shared
/// layout's look, else posters, with wide pictures for episodes and what's in progress. Empty rows
/// are left out.
func recommendedRows(_ page: RecommendedPage, library: Library) -> [LoadedRow] {
    page.rows.map { row in
        LoadedRow(id: row.id, title: recommendedRowTitle(row, library: library), style: recommendedRowStyle(row, library: library),
                  cards: row.items.map { MediaCard(item: $0) }, continueRow: row.type == "continue")
    }
    .filter { !$0.cards.isEmpty }
}

private func recommendedRowTitle(_ row: RecommendedRow, library: Library) -> String {
    switch recommendedTitle(row, libraryName: library.name, libraryKind: library.kind) {
    case .key(let key, let name?): return L(key, name)
    case .key(let key, nil): return L(key)
    case .server(let title): return title
    }
}

private func recommendedRowStyle(_ row: RecommendedRow, library: Library) -> CardStyle {
    if let saved = cardStyle(saved: row.style) { return saved }
    return row.type == "continue" || (row.type == "recently_watched" && library.kind == "shows") ? .thumb : .poster
}
