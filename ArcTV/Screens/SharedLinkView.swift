import ArcKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct SharedLinkView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var operation = Operation.pair(0)
    @State private var attempt: SharedTVLink.Attempt?
    @State private var offer: SharedTVLink.Offer?
    @State private var qr: UIImage?
    @State private var failure: String?
    @State private var link: SharedTVLink?
    @FocusState private var focus: String?
    let service: URL

    private enum Operation: Equatable {
        case pair(Int), claim
    }

    var body: some View {
        VStack(spacing: 30) {
            ArcWordmark()
            Text(L("shared_link.title")).font(.title.weight(.semibold))
            if let failure {
                Text(failure).foregroundStyle(ArcColor.error)
                Button(L("signin.new_code")) {
                    if case .pair(let attempt) = operation { operation = .pair(attempt + 1) }
                    else { operation = .pair(0) }
                }.arcGlassButton(prominent: true)
            } else if operation == .claim {
                ProgressView(L("server.checking"))
            } else if let offer {
                Text(L("shared_link.destination", offer.server.absoluteString))
                    .foregroundStyle(ArcColor.muted)
                Button(L("shared_link.connect")) { operation = .claim }
                    .arcGlassButton(prominent: true)
                    .focused($focus, equals: "connect")
            } else if let attempt {
                Text(attempt.code).font(.system(size: 72, weight: .semibold, design: .monospaced))
                if let qr {
                    Image(uiImage: qr)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 208, height: 208)
                        .padding(16)
                        .background(Color.white)
                        .accessibilityHidden(true)
                }
                Text(L("shared_link.instructions"))
                    .foregroundStyle(ArcColor.muted)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView(L("shared_link.preparing"))
            }
            Button(L("shared_link.cancel")) { dismiss() }
                .arcGlassButton()
        }
        .frame(width: 1040)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AuthGlow())
        .task(id: operation) {
            switch operation {
            case .pair: await pair()
            case .claim: await claim()
            }
        }
    }

    @MainActor private func pair() async {
        attempt = nil
        offer = nil
        qr = nil
        failure = nil
        let client = SharedTVLink(service: service)
        link = client
        do {
            let current = try await client.start(device: app.deviceName)
            try Task.checkCancellation()
            attempt = current
            qr = Self.makeQR(current.qrText)
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(current.lifetime)
            var interval = current.interval
            while clock.now < deadline {
                try await clock.sleep(until: min(deadline, clock.now + .seconds(interval)))
                if clock.now >= deadline { break }
                switch try await client.poll(current) {
                case .waiting: continue
                case .slowDown: interval = min(interval * 2, 60)
                case .expired: failure = L("shared_link.expired"); return
                case .offered(let destination):
                    try Task.checkCancellation()
                    offer = destination
                    focus = "connect"
                    return
                }
            }
            failure = L("shared_link.expired")
        } catch {
            if !Task.isCancelled { failure = L("shared_link.failure") }
        }
    }

    @MainActor private func claim() async {
        guard let attempt, let offer, let link else { return }
        do {
            let result = try await link.claim(attempt, offer: offer)
            try Task.checkCancellation()
            app.acceptSharedLink(to: offer.server, token: result.token, status: result.status)
            dismiss()
        } catch {
            if !Task.isCancelled { failure = L("shared_link.failure") }
        }
    }

    private static func makeQR(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
