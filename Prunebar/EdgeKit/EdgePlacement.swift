import CoreGraphics
import Foundation

/// One of the four screen corners.
enum EdgeCorner: String, Codable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    var sides: Set<EdgeSide> {
        switch self {
        case .topLeft: [.top, .left]
        case .topRight: [.top, .right]
        case .bottomLeft: [.bottom, .left]
        case .bottomRight: [.bottom, .right]
        }
    }
}

/// A side of the screen (also used for the Dock position).
enum EdgeSide: String, Codable, CaseIterable, Sendable {
    case top, left, right, bottom
}

/// What the open shape looks like: the app lays its content out per kind.
enum EdgeShapeKind: Hashable, Sendable {
    /// Drop-down panel hanging from the top edge, centred.
    case notch
    /// Quarter circle in a screen corner.
    case corner(EdgeCorner)
    /// Drawer pulled out of the left, right or bottom edge.
    case drawer(EdgeSide)
}

/// Where the app lives. Edge placements carry a position along the edge:
/// 0…1 from the top (left/right edges) or from the left (bottom edge).
enum EdgePlacement: Equatable, Sendable, Codable {
    case notch
    case topLeft, topRight, bottomLeft, bottomRight
    case left(position: Double)
    case right(position: Double)
    case bottom(position: Double)

    static let defaultPosition = 0.5

    var shapeKind: EdgeShapeKind {
        switch self {
        case .notch: .notch
        case .topLeft: .corner(.topLeft)
        case .topRight: .corner(.topRight)
        case .bottomLeft: .corner(.bottomLeft)
        case .bottomRight: .corner(.bottomRight)
        case .left: .drawer(.left)
        case .right: .drawer(.right)
        case .bottom: .drawer(.bottom)
        }
    }

    /// Screen sides the open shape touches (what the Dock or a menu could collide with).
    var touchedSides: Set<EdgeSide> {
        switch self {
        case .notch: [.top]
        case .topLeft: EdgeCorner.topLeft.sides
        case .topRight: EdgeCorner.topRight.sides
        case .bottomLeft: EdgeCorner.bottomLeft.sides
        case .bottomRight: EdgeCorner.bottomRight.sides
        case .left: [.left]
        case .right: [.right]
        case .bottom: [.bottom]
        }
    }

    var corner: EdgeCorner? {
        if case .corner(let c) = shapeKind { return c }
        return nil
    }

    /// Position along the edge, clamped to 0…1; nil for notch and corners.
    var position: Double? {
        switch self {
        case .left(let p), .right(let p), .bottom(let p): min(1, max(0, p))
        default: nil
        }
    }

    /// The same edge with a new position (no-op for notch and corners).
    func withPosition(_ p: Double) -> EdgePlacement {
        let clamped = min(1, max(0, p))
        switch self {
        case .left: return .left(position: clamped)
        case .right: return .right(position: clamped)
        case .bottom: return .bottom(position: clamped)
        default: return self
        }
    }

    /// Every spot the picker offers, edges at their centre.
    static let pickerSpots: [EdgePlacement] = [
        .notch, .topLeft, .topRight, .bottomLeft, .bottomRight,
        .left(position: defaultPosition), .right(position: defaultPosition), .bottom(position: defaultPosition),
    ]

    /// Same spot regardless of the edge position.
    func sameSpot(as other: EdgePlacement) -> Bool { shapeKind == other.shapeKind }

    // MARK: Codable — {"kind": "left", "position": 0.5}

    private enum CodingKeys: String, CodingKey { case kind, position }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        let p = try c.decodeIfPresent(Double.self, forKey: .position) ?? Self.defaultPosition
        switch kind {
        case "notch": self = .notch
        case "topLeft": self = .topLeft
        case "topRight": self = .topRight
        case "bottomLeft": self = .bottomLeft
        case "bottomRight": self = .bottomRight
        case "left": self = .left(position: min(1, max(0, p)))
        case "right": self = .right(position: min(1, max(0, p)))
        case "bottom": self = .bottom(position: min(1, max(0, p)))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "unknown placement \(kind)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .notch: try c.encode("notch", forKey: .kind)
        case .topLeft: try c.encode("topLeft", forKey: .kind)
        case .topRight: try c.encode("topRight", forKey: .kind)
        case .bottomLeft: try c.encode("bottomLeft", forKey: .kind)
        case .bottomRight: try c.encode("bottomRight", forKey: .kind)
        case .left(let p): try c.encode("left", forKey: .kind); try c.encode(p, forKey: .position)
        case .right(let p): try c.encode("right", forKey: .kind); try c.encode(p, forKey: .position)
        case .bottom(let p): try c.encode("bottom", forKey: .kind); try c.encode(p, forKey: .position)
        }
    }
}

/// S / M / L: scales the open shape.
enum EdgeSize: String, Codable, CaseIterable, Sendable {
    case small, medium, large

    var notch: CGSize {
        switch self {
        case .small: CGSize(width: 340, height: 130)
        case .medium: CGSize(width: 380, height: 150)
        case .large: CGSize(width: 440, height: 175)
        }
    }

    /// Corner: the quarter circle's bounding square.
    var cornerRadius: CGFloat {
        switch self {
        case .small: 200
        case .medium: 240
        case .large: 290
        }
    }

    /// Drawer: width = how far it comes out of the edge, height = its length along the edge.
    var drawer: CGSize {
        switch self {
        case .small: CGSize(width: 220, height: 260)
        case .medium: CGSize(width: 250, height: 300)
        case .large: CGSize(width: 290, height: 350)
        }
    }
}

/// Which display hosts the shape.
enum EdgeDisplayChoice: Hashable, Sendable, Codable {
    /// The screen with the menu bar (the primary display).
    case menuBar
    /// Whichever screen the pointer is on.
    case pointer
    /// A specific display by its localized name.
    case named(String)

    private enum CodingKeys: String, CodingKey { case kind, name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "pointer": self = .pointer
        case "named": self = .named(try c.decodeIfPresent(String.self, forKey: .name) ?? "")
        default: self = .menuBar
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .menuBar: try c.encode("menuBar", forKey: .kind)
        case .pointer: try c.encode("pointer", forKey: .kind)
        case .named(let n): try c.encode("named", forKey: .kind); try c.encode(n, forKey: .name)
        }
    }
}
