import MapLibre
import SwiftUI

/// What the map has to show at any given moment.
struct MapScene: Equatable {
    struct Mark: Equatable { var place: Place; var isDone: Bool; var color: String }
    struct Zone: Equatable { var id: String; var centerPanel: MapPoint; var radius: Double }
    /// Goes up when marks and areas are rebuilt: comparing thousands of places on every frame would be expensive.
    var stamp = 0
    var marks: [Mark] = []
    var areas: [Zone] = []
    var selected: MapPoint?
    var selectedPin: String?
    var destination: MapPoint?
    var stops: [MapPoint] = []
    var route: [MapPoint] = []
    var ownMarkers: [CustomMarker] = []
    var me: MapPoint?

    static func == (a: Self, b: Self) -> Bool {
        a.stamp == b.stamp && a.selected == b.selected && a.selectedPin == b.selectedPin && a.destination == b.destination && a.stops == b.stops && a.route == b.route && a.ownMarkers == b.ownMarkers && a.me == b.me
    }
}

enum MapCommand: Equatable {
    case go(MapPoint, zoom: Double)
    case fit([MapPoint])
}

/// The map is driven with a fixed reticle in the centre, as in the game: you drag the map and it snaps to the icon underneath.
struct LeonidaMap: UIViewRepresentable {
    var day: Bool
    var is3D: Bool
    var scene: MapScene
    var order: MapCommand?
    var commandStamp: Int
    var margin: UIEdgeInsets
    var onMapTap: (MapTap) -> Void
    /// The place the reticle has snapped to, or nil if there is none underneath.
    var onSnap: (String?) -> Void
    var onCameraMove: (MapPoint, Double) -> Void

    enum MapTap { case place(String), own(UUID), area(String), destination, emptyState(MapPoint), length(MapPoint) }

    static let limits = (o: MapPoint(x: 120, y: 860), n: MapPoint(x: 880, y: 120))
    static let start = MapPoint(x: 470, y: 480)
    /// From here on, dots turn into icons and the reticle snaps.
    static let iconZoom = 7.2

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MapCanvas {
        let m = MapCanvas(frame: .zero, styleURL: MapStyleFile.url(day: day))
        m.delegate = context.coordinator
        m.automaticallyAdjustsContentInset = false
        m.logoView.isHidden = true
        m.attributionButton.isHidden = true
        // The compass only shows when the map is rotated; tapping it straightens the map.
        m.compassViewPosition = .topRight
        m.compassViewMargins = CGPoint(x: 16, y: 12)
        m.minimumZoomLevel = 3.4
        m.maximumZoomLevel = 10.9
        m.maximumPitch = 60
        // The tilt comes from the 3D button, which also raises the buildings.
        m.isPitchEnabled = false
        // In 2D, north is always up, as in the game. In 3D the map can be rotated to see between the buildings.
        m.isRotateEnabled = is3D
        m.preferredFramesPerSecond = .maximum
        m.backgroundColor = UIColor(day ? Color(hex: "1a78a8") : Color(hex: "09182c"))
        m.maximumScreenBounds = MLNCoordinateBounds(sw: Self.limits.o.coordinate, ne: Self.limits.n.coordinate)
        m.setCenter(Self.start.coordinate, zoomLevel: 4.6, animated: false)
        let t = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        for g in m.gestureRecognizers ?? [] { if let g = g as? UITapGestureRecognizer, g.numberOfTapsRequired == 2 { t.require(toFail: g) } }
        m.addGestureRecognizer(t)
        let l = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.length))
        l.minimumPressDuration = 0.45
        m.addGestureRecognizer(l)
        m.accessibilityLabel = loc("Map of Leonida")
        return m
    }

    func updateUIView(_ m: MapCanvas, context: Context) {
        let c = context.coordinator, before = c.parent
        c.parent = self
        if before.day != day {
            c.list = false
            m.backgroundColor = UIColor(day ? Color(hex: "1a78a8") : Color(hex: "09182c"))
            m.styleURL = MapStyleFile.url(day: day)
        }
        if m.contentInset != margin { m.setContentInset(margin, animated: false, completionHandler: nil); m.setNeedsLayout() }
        if c.list, before.scene != scene || !c.painted { c.paint(m) }
        if before.is3D != is3D { m.isRotateEnabled = is3D }
        if c.list, before.is3D != is3D { c.tilt(m) }
        c.fulfil(m)
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var parent: LeonidaMap
        var list = false
        var painted = false
        var handledStamp = 0
        private var last: MapScene?
        private var loadedImages: Set<String> = []
        private var grid = PointGrid()
        private var snapped: String?
        /// Goes up with every movement: a centring requested before another movement no longer applies.
        private var magnet = 0
        private var notifiedAt = Date.distantPast
        private let haptics = UISelectionFeedbackGenerator()

        init(_ p: LeonidaMap) { parent = p; handledStamp = p.order == nil ? p.commandStamp : p.commandStamp - 1 }

        func mapView(_ m: MLNMapView, didFinishLoading s: MLNStyle) {
            list = true
            painted = false
            last = nil
            loadedImages = []
            s.setImage(MapImages.seen, forName: "seen")
            s.setImage(MapImages.me, forName: "me")
            s.setImage(MapImages.destination, forName: "destination")
            s.layer(withIdentifier: "buildings")?.isVisible = parent.is3D
            addLabels(s)
            paint(m)
            if parent.is3D { tilt(m) }
            fulfil(m)
        }

        /// Carries out the last command. Moving the map does nothing until it is loaded and has a size, so the command stays pending.
        func fulfil(_ m: MLNMapView) {
            guard list, m.bounds.width > 0, handledStamp != parent.commandStamp, let o = parent.order else { return }
            handledStamp = parent.commandStamp
            perform(o, m)
        }

        /// A missing pin is drawn as a landmark instead of leaving a gap.
        func mapView(_ m: MLNMapView, didFailToLoadImage n: String) -> UIImage? { Pins.imagen(n) ?? Pins.imagen("landmark") }

        // MARK: reticle

        func mapView(_ m: MLNMapView, regionIsChangingWith r: MLNCameraChangeReason) {
            checkUnderReticle(m)
            guard Date.now.timeIntervalSince(notifiedAt) > 0.16 else { return }
            notify(m)
        }

        func mapView(_ m: MLNMapView, regionDidChangeWith r: MLNCameraChangeReason, animated: Bool) {
            checkUnderReticle(m)
            notify(m)
            // When you let go, the snapped icon ends up exactly in the centre, the same as with the controller.
            // Never from right here: if this is called because a finger cut the glide short, moving the map triggers the same call forever and the app closes.
            guard !r.contains(.transitionCancelled), !r.isDisjoint(with: [.gesturePan, .gesturePinch, .gestureOneFingerZoom]), snapped != nil else { return }
            magnet += 1
            let turn = magnet
            DispatchQueue.main.async { [weak self, weak m] in
                guard let self, let m, turn == self.magnet else { return }
                self.centre(m)
            }
        }

        func mapView(_ m: MLNMapView, regionWillChangeWith r: MLNCameraChangeReason, animated: Bool) { magnet += 1 }

        /// Brings the snapped icon to the centre, if nobody is touching the map.
        private func centre(_ m: MLNMapView) {
            let touching = (m.gestureRecognizers ?? []).contains { ($0 is UIPanGestureRecognizer || $0 is UIPinchGestureRecognizer) && ($0.state == .began || $0.state == .changed) }
            guard !touching, let i = snapped, let l = last?.marks.first(where: { $0.place.id == i })?.place else { return }
            let a = m.convert(l.coordinate, toPointTo: m), b = (m as? MapCanvas)?.visibleCenter ?? a
            if hypot(a.x - b.x, a.y - b.y) > 1.5 { m.setCenter(l.coordinate, animated: true) }
        }

        private func notify(_ m: MLNMapView) {
            notifiedAt = .now
            let p = MapPoint(m.centerCoordinate), z = m.zoomLevel, f = parent.onCameraMove
            // This can arrive while SwiftUI is drawing: the change is left for later.
            Task { f(p, z) }
        }

        private func checkUnderReticle(_ m: MLNMapView) {
            var i: String?
            if m.zoomLevel >= LeonidaMap.iconZoom, let marks = last?.marks {
                // 20 screen points, converted to map units.
                i = grid.nearest(to: MapPoint(m.centerCoordinate), radius: 20 * 16 / pow(2, m.zoomLevel)).map { marks[$0.index].place.id }
            }
            guard i != snapped else { return }
            snapped = i
            (m as? MapCanvas)?.reticle.snap(i != nil)
            if i != nil { haptics.selectionChanged() }
            let f = parent.onSnap
            Task { f(i) }
        }

        // MARK: painting

        func paint(_ m: MLNMapView) {
            guard let s = m.style else { return }
            let e = parent.scene
            func source(_ id: String) -> MLNShapeSource? { s.source(withIdentifier: id) as? MLNShapeSource }
            func point(_ p: MapPoint, _ a: [String: Any]) -> MLNPointFeature { let f = MLNPointFeature(); f.coordinate = p.coordinate; f.attributes = a; return f }
            if last?.stamp != e.stamp {
                if last?.marks.map(\.place) == e.marks.map(\.place), let f = source("places") {
                    for (a, b) in zip(last?.marks ?? [], e.marks) where a.isDone != b.isDone { f.setFeatureState(featureID: b.place.id, state: ["done": b.isDone]) }
                } else {
                    for p in Set(e.marks.map { Pins.name($0.place) }).subtracting(loadedImages) { if let i = Pins.imagen(p) { s.setImage(i, forName: p); loadedImages.insert(p) } }
                    source("places")?.shape = MLNShapeCollectionFeature(shapes: e.marks.map { x in
                        let f = MLNPointFeature()
                        f.identifier = x.place.id
                        f.coordinate = x.place.coordinate
                        f.attributes = ["id": x.place.id, "pin": Pins.name(x.place), "color": x.color, "order": x.place.y]
                        return f
                    })
                    source("places")?.resetFeatureStates()
                    for x in e.marks where x.isDone { source("places")?.setFeatureState(featureID: x.place.id, state: ["done": true]) }
                    grid = PointGrid(e.marks.map(\.place.point))
                }
                if last?.areas != e.areas {
                    source("areas")?.shape = MLNShapeCollectionFeature(shapes: e.areas.map { z in
                        var c = (0...40).map { i in let a = Double(i) / 40 * 2 * .pi; return MapPoint(x: z.centerPanel.x + cos(a) * z.radius, y: z.centerPanel.y + sin(a) * z.radius).coordinate }
                        let f = MLNPolygonFeature(coordinates: &c, count: UInt(c.count))
                        f.attributes = ["id": z.id]
                        return f
                    })
                }
            }
            if last?.route != e.route {
                var c = e.route.map(\.coordinate)
                source("route")?.shape = c.count > 1 ? MLNPolylineFeature(coordinates: &c, count: UInt(c.count)) : nil
            }
            if last?.selected != e.selected || last?.selectedPin != e.selectedPin {
                source("selected")?.shape = e.selected.map { p in
                    let n = e.selectedPin ?? "landmark"
                    // Setting an image that is already there forces every tile that uses it to be rebuilt.
                    if !loadedImages.contains(n), let i = Pins.imagen(n) { s.setImage(i, forName: n); loadedImages.insert(n) }
                    return point(p, ["pin": n])
                }
            }
            if last?.stops != e.stops {
                source("stops")?.shape = MLNShapeCollectionFeature(shapes: e.stops.enumerated().map { i, p in
                    s.setImage(MapImages.number(i + 1), forName: "stop-\(i + 1)")
                    return point(p, ["image": "stop-\(i + 1)"])
                })
            }
            if last?.ownMarkers != e.ownMarkers {
                source("markers")?.shape = MLNShapeCollectionFeature(shapes: e.ownMarkers.map { p in
                    s.setImage(MapImages.own(p.color), forName: "marker-" + p.color)
                    return point(p.point, ["id": p.id.uuidString, "image": "marker-" + p.color])
                })
            }
            if last?.destination != e.destination { source("destination")?.shape = e.destination.map { point($0, [:]) } }
            if last?.me != e.me { source("me")?.shape = e.me.map { point($0, [:]) } }
            last = e
            painted = true
            checkUnderReticle(m)
        }

        private func addLabels(_ s: MLNStyle) {
            guard let u = Bundle.main.url(forResource: "labels", withExtension: "geojson", subdirectory: "map"), let d = try? Data(contentsOf: u), let c = try? MLNShape(data: d, encoding: String.Encoding.utf8.rawValue) as? MLNShapeCollectionFeature else { return }
            for f in c.shapes {
                guard let n = f.attribute(forKey: "name") as? String, let k = f.attribute(forKey: "variant") as? String else { continue }
                let z = (f.attribute(forKey: "zoom") as? NSNumber)?.doubleValue ?? 0, imagen = "r-\(k)-\(n)"
                let (img, order, from) = MapImages.label(n, variant: k, kind: f.attribute(forKey: "kind") as? String, zoom: z, day: parent.day)
                s.setImage(img, forName: imagen)
                f.attributes = ["image": imagen, "order": order, "zoom": from]
            }
            (s.source(withIdentifier: "labels") as? MLNShapeSource)?.shape = c
        }

        // MARK: camera

        private func camera(_ m: MLNMapView, at p: CLLocationCoordinate2D, zoom z: Double, pitch: CGFloat) -> MLNMapCamera {
            MLNMapCamera(lookingAtCenter: p, altitude: MLNAltitudeForZoomLevel(z, pitch, p.latitude, m.bounds.size), pitch: pitch, heading: m.direction)
        }

        /// The 3D view raises the buildings whose height is known. From far away nothing would be visible, so it also moves closer.
        func tilt(_ m: MLNMapView) {
            if parent.is3D { m.style?.layer(withIdentifier: "buildings")?.isVisible = true }
            let c = camera(m, at: m.centerCoordinate, zoom: parent.is3D ? max(8.6, m.zoomLevel) : m.zoomLevel, pitch: parent.is3D ? 55 : 0)
            if !parent.is3D { c.heading = 0 }
            m.setCamera(c, withDuration: 0.7, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut)) { [weak self, weak m] in
                guard let self, let m, !self.parent.is3D else { return }
                m.style?.layer(withIdentifier: "buildings")?.isVisible = false
            }
        }

        func perform(_ o: MapCommand, _ m: MLNMapView) {
            switch o {
            case .go(let p, let z):
                let near = MapPoint(m.centerCoordinate).meters(to: p) <= 6000, c = camera(m, at: p.coordinate, zoom: near ? max(z, m.zoomLevel) : z, pitch: parent.is3D ? 55 : 0)
                if near { m.setCamera(c, withDuration: 0.4, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut), completionHandler: nil) } else { m.fly(to: c, withDuration: 1.1, completionHandler: nil) }
            case .fit(let l):
                guard let a = l.first else { return }
                var x0 = a.x, x1 = a.x, y0 = a.y, y1 = a.y
                for p in l { x0 = min(x0, p.x); x1 = max(x1, p.x); y0 = min(y0, p.y); y1 = max(y1, p.y) }
                let e = max(4, max(x1 - x0, y1 - y0) * 0.08)
                m.setVisibleCoordinateBounds(MLNCoordinateBounds(sw: MapPoint(x: x0 - e, y: y1 + e).coordinate, ne: MapPoint(x: x1 + e, y: y0 - e).coordinate), edgePadding: UIEdgeInsets(top: 20, left: 64, bottom: 20, right: 64), animated: true, completionHandler: nil)
            }
        }

        // MARK: taps

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let m = g.view as? MLNMapView else { return }
            let p = g.location(in: m), box = CGRect(x: p.x - 14, y: p.y - 8, width: 28, height: 34)
            func firstHit(_ layers: Set<String>) -> String? {
                m.visibleFeatures(in: box, styleLayerIdentifiers: layers).min { a, b in
                    let x = m.convert(a.coordinate, toPointTo: m), y = m.convert(b.coordinate, toPointTo: m)
                    return hypot(x.x - p.x, x.y - 14 - p.y) < hypot(y.x - p.x, y.y - 14 - p.y)
                }?.attribute(forKey: "id") as? String
            }
            let t: MapTap = if let i = firstHit(["markers"]).flatMap({ UUID(uuidString: $0) }) { .own(i) } else if let i = firstHit(["pins", "dots"]) { .place(i) } else if !m.visibleFeatures(in: box, styleLayerIdentifiers: ["destination"]).isEmpty { .destination } else if let i = m.visibleFeatures(at: p, styleLayerIdentifiers: ["areas"]).first?.attribute(forKey: "id") as? String { .area(i) } else { .emptyState(MapPoint(m.convert(p, toCoordinateFrom: m))) }
            parent.onMapTap(t)
        }

        @objc func length(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let m = g.view as? MLNMapView else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            parent.onMapTap(.length(MapPoint(m.convert(g.location(in: m), toCoordinateFrom: m))))
        }
    }
}

/// The map with the reticle on top, always in the centre of the part the controls do not cover.
final class MapCanvas: MLNMapView {
    let reticle = Reticle(frame: CGRect(x: 0, y: 0, width: 46, height: 46))

    var visibleCenter: CGPoint {
        let i = contentInset
        return CGPoint(x: i.left + (bounds.width - i.left - i.right) / 2, y: i.top + (bounds.height - i.top - i.bottom) / 2)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if reticle.superview == nil { addSubview(reticle) }
        bringSubviewToFront(reticle)
        reticle.center = visibleCenter
    }
}

/// A ring split into four, like the game's. When it snaps to an icon it closes and takes on color.
final class Reticle: UIView {
    private let shadowLayer = CAShapeLayer(), ring = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        for (c, color, width) in [(shadowLayer, UIColor.black.withAlphaComponent(0.55), 5.5), (ring, UIColor.white, 2.8)] as [(CAShapeLayer, UIColor, CGFloat)] {
            c.frame = bounds
            c.fillColor = nil
            c.strokeColor = color.cgColor
            c.lineWidth = width
            c.lineCap = .round
            layer.addSublayer(c)
        }
        snap(false)
    }
    required init?(coder: NSCoder) { nil }

    func snap(_ on: Bool) {
        // The pin rests on the exact point: when snapping, the ring moves up to surround the drawing.
        let p = UIBezierPath(), c = CGPoint(x: bounds.midX, y: bounds.midY - (on ? 25 : 0)), r: CGFloat = on ? 28 : 18, half: CGFloat = on ? .pi / 5.2 : .pi / 6.4
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2 + .pi / 4
            p.move(to: CGPoint(x: c.x + cos(a - half) * r, y: c.y + sin(a - half) * r))
            p.addArc(withCenter: c, radius: r, startAngle: a - half, endAngle: a + half, clockwise: true)
        }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.16)
        for k in [shadowLayer, ring] {
            let m = CABasicAnimation(keyPath: "path")
            m.fromValue = k.presentation()?.path ?? k.path
            m.toValue = p.cgPath
            m.duration = 0.16
            k.add(m, forKey: "shape")
            k.path = p.cgPath
        }
        ring.strokeColor = (on ? UIColor(Palette.coral) : .white).cgColor
        CATransaction.commit()
    }
}

/// Images the map needs that are not pins: labels in the app's typeface, stop numbers and your position.
enum MapImages {
    static let seen = paint(CGSize(width: 18, height: 18)) { r in
        UIColor(Palette.turquoise).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
        UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .black))?.withTintColor(UIColor(Palette.backdrop)).draw(in: r.insetBy(dx: 4.5, dy: 5))
    }
    /// You: the white arrow in a black circle from the game's map.
    static let me = paint(CGSize(width: 30, height: 30)) { r in
        UIColor.white.setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
        UIColor(Palette.backdrop).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 3, dy: 3)).fill()
        UIImage(systemName: "location.north.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))?.withTintColor(.white).draw(in: r.insetBy(dx: 9, dy: 8.5))
    }
    /// The destination, in the same turquoise as the route.
    static let destination = paint(CGSize(width: 34, height: 44)) { r in
        let p = UIBezierPath()
        p.addArc(withCenter: CGPoint(x: 17, y: 17), radius: 14, startAngle: .pi * 0.8, endAngle: .pi * 0.2, clockwise: true)
        p.addLine(to: CGPoint(x: 17, y: 42)); p.close()
        UIColor(Palette.backdrop).setStroke(); p.lineWidth = 4; p.lineJoinStyle = .round; p.stroke()
        UIColor(Palette.route).setFill(); p.fill()
        UIImage(systemName: "flag.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .bold))?.withTintColor(UIColor(Palette.backdrop)).draw(in: CGRect(x: 10, y: 10, width: 14, height: 14))
    }
    static func number(_ n: Int) -> UIImage {
        paint(CGSize(width: 30, height: 30)) { r in
            UIColor(Palette.backdrop).setFill(); UIBezierPath(ovalIn: r).fill()
            UIColor(Palette.route).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 2.5, dy: 2.5)).fill()
            centre("\(n)", UIFont.systemFont(ofSize: 14, weight: .black), UIColor(Palette.backdrop), r)
        }
    }
    static func own(_ color: String) -> UIImage {
        paint(CGSize(width: 30, height: 36)) { r in
            let p = UIBezierPath()
            p.addArc(withCenter: CGPoint(x: 15, y: 14), radius: 12, startAngle: .pi * 0.8, endAngle: .pi * 0.2, clockwise: true)
            p.addLine(to: CGPoint(x: 15, y: 35)); p.close()
            UIColor(Palette.backdrop).setStroke(); p.lineWidth = 3; p.stroke()
            UIColor(Color(hex: color)).setFill(); p.fill()
            UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: 10, y: 9, width: 10, height: 10)).fill()
        }
    }

    static func label(_ n: String, variant: String, kind: String?, zoom: Double, day: Bool) -> (UIImage, Double, Double) {
        if variant == "shield" {
            let f = UIFont.systemFont(ofSize: 9, weight: .heavy), t = NSAttributedString(string: n, attributes: [.font: f]).size(), s = CGSize(width: t.width + 9, height: 15)
            let c: UIColor = switch kind { case "interstate": UIColor(Color(hex: "2F57A4")); case "toll": UIColor(Color(hex: "4E7D45")); default: UIColor(Color(hex: "39424F")) }
            return (paint(s) { r in
                UIColor.white.setFill(); UIBezierPath(roundedRect: r, cornerRadius: 4).fill()
                c.setFill(); UIBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: 3).fill()
                centre(n, f, .white, r)
            }, 60, 5.4)
        }
        let water = ["water", "ocean", "major water"].contains(variant)
        let (size, order, from): (CGFloat, Double, Double) = switch variant {
        case "district": (17, 0, 0)
        case "ocean": (15, 5, 0)
        case "county": (13, 8, 4.4)
        case "major water", "major natural": (13, 10, 4.6)
        case "municipality", "locality": (13, 12, 5)
        case "area", "natural", "neighborhood": (12, 20, max(5.6, zoom + 4))
        default: (11, 30, max(6.4, zoom + 4.4))
        }
        let weight: UIFont.Weight = variant == "district" ? .black : .bold
        let f = water ? UIFont.italicSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size, weight: weight, width: .expanded)
        let ink: UIColor = water ? UIColor(Color(hex: day ? "D9F3F7" : "7FA6C4")) : day ? UIColor(Color(hex: "22334A")) : .white
        let edge: UIColor = water ? .clear : day ? UIColor.white.withAlphaComponent(0.85) : UIColor(Palette.backdrop).withAlphaComponent(0.85)
        let text = variant == "district" ? n.uppercased() : n
        let a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: ink], b: [NSAttributedString.Key: Any] = [.font: f, .strokeColor: edge, .strokeWidth: 26, .foregroundColor: edge]
        let s = NSAttributedString(string: text, attributes: a).size()
        return (paint(CGSize(width: ceil(s.width) + 8, height: ceil(s.height) + 4)) { _ in
            NSAttributedString(string: text, attributes: b).draw(at: CGPoint(x: 4, y: 2))
            NSAttributedString(string: text, attributes: a).draw(at: CGPoint(x: 4, y: 2))
        }, order, from)
    }

    private static func paint(_ s: CGSize, _ f: (CGRect) -> Void) -> UIImage { UIGraphicsImageRenderer(size: s).image { _ in f(CGRect(origin: .zero, size: s)) } }
    private static func centre(_ t: String, _ f: UIFont, _ c: UIColor, _ r: CGRect) {
        let a = NSAttributedString(string: t, attributes: [.font: f, .foregroundColor: c]), s = a.size()
        a.draw(at: CGPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2))
    }
}
