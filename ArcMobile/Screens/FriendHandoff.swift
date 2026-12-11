import ArcKit
import SwiftUI

struct MobileFriendHandoff: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let invite: FriendHandoff
    let onAccepted: () -> Void

    @State private var claiming = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(ServerAddress.display(invite.server))
                    Text(L("mobile.friend_handoff_switch"))
                        .foregroundStyle(.secondary)
                }
                if let problem {
                    Section { Text(problem).foregroundStyle(ArcColor.error) }
                }
                Section {
                    Button(L("mobile.friend_handoff_continue")) {
                        claiming = true
                        Task { await accept() }
                    }
                    .disabled(claiming || problem != nil || app.stage == .launching)
                    if claiming { ProgressView() }
                }
            }
            .navigationTitle(L("mobile.friend_handoff_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.cancel")) { dismiss() }.disabled(claiming)
                }
            }
        }
        .interactiveDismissDisabled(claiming)
    }

    private func accept() async {
        defer { claiming = false }
        do {
            try await app.acceptFriendHandoff(invite)
            onAccepted()
        } catch let error as APIError where error.status == 404 {
            problem = L("mobile.friend_handoff_expired")
        } catch {
            problem = L("mobile.friend_handoff_failed")
        }
    }
}
