import SwiftUI

/// A crop of the real map around a place. Used as the header of the guides.
struct MiniMap: View {
    var point: MapPoint
    var zoom = 8.2
    var pin: String?
    var fuzzy = false
    @Environment(\.displayScale) private var scale
    @State private var imagen: UIImage?
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; return c }()

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(hex: "09182c")
                if let i = imagen { Image(uiImage: i).resizable().scaledToFill().transition(.opacity) }
                if imagen != nil {
                    if fuzzy { Circle().fill(Palette.coral.opacity(0.18)).overlay { Circle().strokeBorder(Palette.coral.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) }.frame(width: 110) } else if let p = pin { Pin(name: p, height: 42).offset(y: -20) }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
            .task(id: "\(point.x),\(point.y),\(zoom),\(Int(g.size.width))") { await draw(g.size) }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ t: CGSize) async {
        guard t.width > 20, t.height > 20 else { return }
        let k = "\(point.x.rounded()),\(point.y.rounded()),\(zoom),\(Int(t.width))x\(Int(t.height))" as NSString
        if let i = Self.cache.object(forKey: k) { imagen = i; return }
        guard let i = await TileReader.night?.crop(point, zoom: zoom, meter: t, scale: scale), !Task.isCancelled else { return }
        Self.cache.setObject(i, forKey: k)
        withAnimation(.easeOut(duration: 0.35)) { imagen = i }
    }
}
