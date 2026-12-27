import SwiftUI

extension Text {
    /// A guide text with its controller buttons drawn as the ones on the user's console.
    init(guide s: String) {
        let c = AppContext.console
        self = GuideText.parts(s).reduce(Text(verbatim: "")) { r, p in
            switch p {
            case .text(let t): Text("\(r)\(Text(verbatim: t))")
            case .button(let b):
                if let i = b.symbol(c) { Text("\(r)\(Text(Image(systemName: i)).foregroundStyle(b.color(c).map { Color(hex: $0) } ?? Color.white).accessibilityLabel(Text(verbatim: b.name(c))))") } else { Text("\(r)\(Text(verbatim: b.name(c)).bold())") }
            }
        }
    }
}
