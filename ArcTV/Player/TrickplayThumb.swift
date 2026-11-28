import ArcKit
import SwiftUI

/// One timeline thumbnail, cut from its sheet: 360 points wide on the Apple TV, smaller on a
/// phone or tablet.
struct TrickplayThumb: View {
    @Environment(AppModel.self) private var app
    let sheet: String
    let x: Int
    let y: Int
    let info: Trickplay.Info
    let chapter: String?
    var width: CGFloat = 360
    var corner: CGFloat = 14
    @State private var image: UIImage?

    var body: some View {
        let scale = width / CGFloat(max(1, info.width))
        let height = CGFloat(info.height) * scale
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: CGFloat(info.width * info.columns) * scale, height: CGFloat(info.height * info.rows) * scale)
                        .offset(x: -CGFloat(x) * scale, y: -CGFloat(y) * scale)
                } else {
                    ArcColor.surface2
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            if let chapter, !chapter.isEmpty {
                Text(chapter).font(.caption.weight(.semibold)).lineLimit(1).frame(width: width, alignment: .leading)
            }
        }
        .frame(height: height, alignment: .bottom)
        .task(id: sheet) {
            guard let api = app.api, let url = api.absolute(sheet) else { return }
            image = await ArtworkLoader.shared.image(url, headers: api.authorization)
        }
    }
}
