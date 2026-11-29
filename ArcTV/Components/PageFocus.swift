import SwiftUI

/// Where a page's focus goes, so it never lands somewhere odd:
/// - **after Back** (a title's page closed over it), on the card or button that opened it, or the
///   nearest one still there when that one has gone (Continue Watching after playing, say);
/// - **when its place is chosen in the sidebar**, on what was last focused there, else its first
///   title (as Plex's pages), rather than an invisible stop at the top left;
/// - with `startsFocused`, **when it first opens** too (Home and Recommended).
///
/// `target` turns the last key focused (nil at first) into the key to focus now, or nil to leave
/// the focus where tvOS puts it.
struct PageFocus<Key: Hashable>: ViewModifier {
    @Environment(Browse.self) private var browse
    /// False on a place hidden behind the one showing.
    @Environment(\.isEnabled) private var enabled
    let focus: FocusState<Key?>.Binding
    var startsFocused = false
    /// False for Search, whose keyboard is where its place starts.
    var takesHandOver = true
    let target: (Key?) -> Key?
    @State private var last: Key?
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .onChange(of: focus.wrappedValue) { _, now in if let now { last = now } }
            .onAppear {
                let returning = appeared
                appeared = true
                if takeHandOver() || returning || (startsFocused && focus.wrappedValue == nil) { claim() }
            }
            .onChange(of: browse.pageFocusPending) { _, pending in
                if pending, takeHandOver() { claim() }
            }
    }

    /// The sidebar has just handed the focus to the page showing: this page takes it.
    private func takeHandOver() -> Bool {
        guard takesHandOver, enabled, browse.pageFocusPending else { return false }
        browse.pageFocusPending = false
        return true
    }

    /// A moment later: tvOS ignores a focus change made while it's moving the focus itself (the
    /// page sliding back in, or the sidebar shutting).
    private func claim() {
        guard let key = target(last) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            focus.wrappedValue = key
        }
    }
}

extension View {
    func pageFocus<Key: Hashable>(_ focus: FocusState<Key?>.Binding, startsFocused: Bool = false, takesHandOver: Bool = true,
                                  target: @escaping (Key?) -> Key?) -> some View {
        modifier(PageFocus(focus: focus, startsFocused: startsFocused, takesHandOver: takesHandOver, target: target))
    }
}
