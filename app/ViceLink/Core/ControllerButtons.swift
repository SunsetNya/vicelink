import Foundation

/// The guides write controller buttons as {square} or {L2}, with their PlayStation name. Here they become the ones on the user's controller.
nonisolated enum ControllerButton: String, CaseIterable, Sendable {
    case square, triangle, circle, cross
    case l1 = "L1", r1 = "R1", l2 = "L2", r2 = "R2", l3 = "L3", r3 = "R3"
    case dpad, dpadUp = "dpad-up", dpadDown = "dpad-down", dpadLeft = "dpad-left", dpadRight = "dpad-right"
    case leftStick = "left-stick", rightStick = "right-stick", touchpad, options

    /// Apple's drawing of the button, or nil when its name reads better.
    func symbol(_ c: Console) -> String? {
        let ps = c == .playstation
        return switch self {
        case .square: ps ? "square.circle.fill" : "x.circle.fill"
        case .triangle: ps ? "triangle.circle.fill" : "y.circle.fill"
        case .circle: ps ? "circle.circle.fill" : "b.circle.fill"
        case .cross: ps ? "xmark.circle.fill" : "a.circle.fill"
        case .l1: ps ? "l1.button.roundedbottom.horizontal.fill" : "lb.button.roundedbottom.horizontal.fill"
        case .r1: ps ? "r1.button.roundedbottom.horizontal.fill" : "rb.button.roundedbottom.horizontal.fill"
        case .l2: ps ? "l2.button.roundedtop.horizontal.fill" : "lt.button.roundedtop.horizontal.fill"
        case .r2: ps ? "r2.button.roundedtop.horizontal.fill" : "rt.button.roundedtop.horizontal.fill"
        case .l3: "l.joystick.press.down.fill"
        case .r3: "r.joystick.press.down.fill"
        case .dpad: "dpad.fill"
        case .dpadUp: "dpad.up.filled"
        case .dpadDown: "dpad.down.filled"
        case .dpadLeft: "dpad.left.filled"
        case .dpadRight: "dpad.right.filled"
        case .leftStick: "l.joystick.fill"
        case .rightStick: "r.joystick.fill"
        case .touchpad, .options: nil
        }
    }

    /// The colors of each controller's face buttons.
    func color(_ c: Console) -> String? {
        let ps = c == .playstation
        return switch self {
        case .square: ps ? "F29AC8" : "6FB2FF"
        case .triangle: ps ? "5FD6B4" : "FFD15C"
        case .circle: ps ? "FF7C84" : "FF7C84"
        case .cross: ps ? "8FB8FF" : "7FD67A"
        default: nil
        }
    }

    /// For the places that only take plain text: the Lock Screen, search and VoiceOver.
    func name(_ c: Console) -> String {
        let ps = c == .playstation
        return switch self {
        case .square: ps ? "□" : "X"
        case .triangle: ps ? "△" : "Y"
        case .circle: ps ? "○" : "B"
        case .cross: ps ? "✕" : "A"
        case .l1: ps ? "L1" : "LB"
        case .r1: ps ? "R1" : "RB"
        case .l2: ps ? "L2" : "LT"
        case .r2: ps ? "R2" : "RT"
        case .l3: ps ? "L3" : "LS"
        case .r3: ps ? "R3" : "RS"
        case .dpad: loc("the D-pad")
        case .dpadUp: loc("D-pad ↑")
        case .dpadDown: loc("D-pad ↓")
        case .dpadLeft: loc("D-pad ←")
        case .dpadRight: loc("D-pad →")
        case .leftStick: loc("left stick")
        case .rightStick: loc("right stick")
        case .touchpad: ps ? loc("touchpad") : loc("View button")
        case .options: ps ? "Options" : "Menu"
        }
    }
}

nonisolated enum GuideText {
    enum Part: Equatable { case text(String), button(ControllerButton) }

    /// Splits a guide text into words and buttons.
    static func parts(_ s: String) -> [Part] {
        var r: [Part] = [], rest = Substring(Wording.forConsole(s))
        while let m = rest.firstMatch(of: /\{([A-Za-z0-9-]+)\}/) {
            guard let b = ControllerButton(rawValue: String(m.1)) else { r.append(.text(String(rest[..<m.range.upperBound]))); rest = rest[m.range.upperBound...]; continue }
            if m.range.lowerBound > rest.startIndex { r.append(.text(String(rest[..<m.range.lowerBound]))) }
            r.append(.button(b))
            rest = rest[m.range.upperBound...]
        }
        if !rest.isEmpty { r.append(.text(String(rest))) }
        return r
    }

    static func plain(_ s: String) -> String {
        let c = AppContext.console
        return parts(s).map { p in switch p { case .text(let t): t; case .button(let b): b.name(c) } }.joined()
    }
}
