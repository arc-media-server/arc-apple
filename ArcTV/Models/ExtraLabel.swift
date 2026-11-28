import ArcKit
import Foundation

/// The line under a trailer or extra: what it is and how long, as "Trailer · 2:31", on the Apple
/// TV's and the iPhone's title pages alike.
func extraLabel(_ e: Extra) -> String {
    let kinds = ["trailer", "featurette", "behindthescenes", "deleted", "interview", "scene", "short"]
    var parts = [L("extra." + (kinds.contains(e.kind) ? e.kind : "other"))]
    if e.durationMs > 0 {
        let s = Int(e.durationMs / 1000)
        parts.append(String(format: "%d:%02d", s / 60, s % 60))
    }
    return parts.joined(separator: " · ")
}
