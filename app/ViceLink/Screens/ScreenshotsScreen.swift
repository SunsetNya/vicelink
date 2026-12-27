import AppIntents
import PhotosUI
import SwiftUI

struct ScreenshotsScreen: View {
    @Environment(GameContent.self) private var content
    @Environment(SaveGame.self) private var save
    @State private var chosen: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var reading: Reading?
    @State private var readingNow = false
    @State private var failure: String?
    @State private var removed: Set<String> = []
    @State private var applied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(loc("On the PS5 open Progress > Stats. Once you finish the story, 100% Completion is the best one: four screenshots while scrolling down cover it all. Before that, Jason & Lucia works: it shows your progress and hours.")).foregroundStyle(Palette.muted)
                HStack(spacing: 10) {
                    PhotosPicker(selection: $chosen, maxSelectionCount: 6, matching: .images) { Label(loc("Choose photos"), systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral)
                    if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { camera = true } label: { Label(loc("Camera"), systemImage: "camera").frame(maxWidth: .infinity) }.buttonStyle(.glass) }
                }
                .controlSize(.large)
                .font(.subheadline.weight(.semibold))
                if reading == nil, !readingNow {
                    Block(title: loc("Let them be read automatically"), symbol: "wand.and.sparkles") {
                        BulletList(texts: [loc("In the PlayStation App: Library > Captures > Enable."), loc("On the PS5: Settings > Captures and Broadcasts > Captures > Auto-Upload."), loc("With your account connected here, press Create on the progress screen and it will be recorded within seconds.")], symbol: "checkmark", color: Palette.turquoise)
                        Toggle(loc("Read my PS5 screenshots"), isOn: Bindable(save).data.settings.readCapturesEnabled).tint(Palette.coral)
                        Text(loc("Only GTA VI ones are looked at. The rest are not even downloaded.")).font(.footnote).foregroundStyle(Palette.muted)
                    }
                    Block(title: loc("With an iPhone shortcut"), symbol: "square.stack.3d.up") {
                        Text(loc("In Shortcuts, create an automation: When a screenshot is saved > Get latest screenshots > Read progress from a screenshot.")).foregroundStyle(Palette.muted)
                        ShortcutsLink()
                    }
                }
                if readingNow { ProgressView(loc("Reading the screen…")).frame(maxWidth: .infinity).padding(.top, 30) }
                if let f = failure { Label(f, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.gold) }
                if let l = reading { result(l) }
            }
            .padding(20)
        }
        .backdrop()
        .navigationTitle(loc("Read progress"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: chosen) { _, e in
            guard !e.isEmpty else { return }
            Task { var i: [UIImage] = []; for x in e { if let d = try? await x.loadTransferable(type: Data.self), let u = UIImage(data: d) { i.append(u) } }; chosen = []; await read(i) }
        }
        .fullScreenCover(isPresented: $camera) { CameraPicker { i in camera = false; if let i { Task { await read([i]) } } }.ignoresSafeArea() }
    }

    private func read(_ i: [UIImage]) async {
        guard !i.isEmpty else { failure = loc("Those photos could not be opened."); return }
        readingNow = true
        failure = nil
        reading = nil
        applied = false
        removed = []
        defer { readingNow = false }
        var t = Reading()
        for x in i {
            guard let c = x.rightColumn.cgImage, let l = try? await ProgressReader.read(c, content.completion) else { continue }
            t.merge(l)
        }
        if t.isEmptyReading { failure = loc("The progress screen was not recognised. Try closer, without glare and with the text straight.") } else { reading = t }
    }

    @ViewBuilder private func result(_ l: Reading) -> some View {
        if applied { Label(loc("Progress updated"), systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Palette.turquoise) } else {
            Block(title: loc("This is what I read")) {
                VStack(alignment: .leading, spacing: 0) {
                    if let p = l.percent { row(loc("Game total"), p.formatted(.number.precision(.fractionLength(0...2))) + " %", "total", 1) }
                    ForEach(l.data) { d in if let q = content.completionById[d.line] { row(q.title, loc("\(Format.number(d.value, money: q.isMoney)) of \(Format.number(d.total ?? q.goal, money: q.isMoney))"), d.line, d.confidence) } }
                    if let s = l.seconds { row(loc("Time played"), Format.hours(s), "tiempo", 0.9) }
                    if let h = l.clockTime { row(loc("In-game time"), LeonidaClock.pattern(h), "hora", 0.7) }
                }
            }
            Text(loc("Tap a line if it is wrong and it won't be saved.")).font(.footnote).foregroundStyle(Palette.muted)
            Button { apply(l) } label: { Text(loc("Save to my progress")).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(Palette.coral).controlSize(.large).sensoryFeedback(.success, trigger: applied)
        }
    }

    private func row(_ t: String, _ v: String, _ id: String, _ s: Double) -> some View {
        let no = removed.contains(id)
        return Button { removed.formSymmetricDifference([id]) } label: {
            HStack { Image(systemName: no ? "circle" : s < 0.7 ? "questionmark.circle.fill" : "checkmark.circle.fill").foregroundStyle(no ? Palette.muted : s < 0.7 ? Palette.gold : Palette.turquoise); Text(t).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).strikethrough(no); Spacer(); Text(v).font(.datum).foregroundStyle(Palette.muted) }.padding(.vertical, 11).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(no ? loc("Will not be saved") : loc("Will be saved"))
    }

    private func apply(_ l: Reading) {
        save.apply(l, date: .now, without: removed)
        withAnimation { applied = true }
    }
}

private extension UIImage {
    /// Camera photos come rotated in their metadata; here they are really straightened.
    var rightColumn: UIImage {
        guard imageOrientation != .up else { return self }
        let f = UIGraphicsImageRendererFormat()
        f.scale = scale
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    var onEnd: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onEnd) }
    func makeUIViewController(context: Context) -> UIImagePickerController { let c = UIImagePickerController(); c.sourceType = .camera; c.delegate = context.coordinator; return c }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let f: (UIImage?) -> Void
        init(_ f: @escaping (UIImage?) -> Void) { self.f = f }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) { f(i[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { f(nil) }
    }
}
