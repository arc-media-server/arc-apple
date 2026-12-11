import ArcKit
import SwiftUI

/// Arc for iPhone and iPad: the same server, sign-in, data and player as the Apple TV app, with
/// screens that follow iOS's own conventions (tab bar, navigation stacks, sheets, touch controls)
/// in Arc's dark, colourless look.
@main
struct ArcMobileApp: App {
    @UIApplicationDelegateAdaptor(MobileAppDelegate.self) private var delegate
    @State private var app = AppModel()
    @State private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            MobileRoot()
                .environment(app)
                .environment(downloads)
                .preferredColorScheme(.dark)
                // Arc has no UI colour: chosen and main controls are white (owner, 1 November).
                .tint(ArcColor.foreground)
        }
    }
}

/// One screen at a time, as on Apple TV: the server, signing in, who's watching, then the tabs.
struct MobileRoot: View {
    @Environment(AppModel.self) private var app
    @Environment(DownloadManager.self) private var downloads
    @Environment(\.scenePhase) private var scenePhase

    @State private var friendHandoff: FriendHandoff?
    @State private var tabSession = UUID()

    var body: some View {
        ZStack {
            ArcColor.background.ignoresSafeArea()
            switch app.stage {
            case .launching: ProgressView()
            case .server: MobileServerScreen()
            case .signIn: MobileSignInScreen()
            case .profiles: MobileProfilesScreen()
            case .home: MobileTabs().id(tabSession)
            }
        }
        .task { await app.launch() }
        // Keep the app's recent events (Send logs) when it goes to the background, as the Apple
        // TV does; back in the foreground, carry on with any downloads.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { DeviceLogs.shared.flush() }
            if phase == .active { downloads.resumeWork() }
        }
        // Leaving the profile: its downloads stop showing and fetching. Signed out or another
        // server: they aren't offered for watching offline either (they stay on the device,
        // for that profile, until deleted).
        .onChange(of: app.stage) { _, stage in
            if stage != .home { downloads.detach(forget: stage == .signIn || stage == .server) }
        }
        .sheet(item: $friendHandoff) { invite in
            MobileFriendHandoff(invite: invite) {
                downloads.detach(forget: true)
                tabSession = UUID()
                friendHandoff = nil
            }
        }
        .onOpenURL { url in
            if let invite = FriendHandoff(url: url) {
                if friendHandoff == nil { friendHandoff = invite }
            } else if let link = Shared.link(url) {
                app.pendingLink = link
            }
        }
    }
}
