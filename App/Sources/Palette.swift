import SwiftUI
import AppKit
import FileMateCore

/// The colours of the app, each pleasing by day and by night. Never teal.
enum Palette {
    private static func dynamic(day: UInt32, night: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    /// The colours a group can have, by the name kept in the file.
    static let groupColours = ["violet", "blue", "pink", "green", "amber", "red", "indigo", "coral", "olive", "brown", "sky", "magenta"]

    static func colour(named name: String) -> Color {
        switch name {
        case "violet": return dynamic(day: 0x7A3FD1, night: 0xB48CFF)
        case "magenta": return dynamic(day: 0xC2188F, night: 0xFF6FD0)
        case "blue": return dynamic(day: 0x1F6FE0, night: 0x6BB0FF)
        case "orange": return dynamic(day: 0xD9660A, night: 0xFF9F45)
        case "green": return dynamic(day: 0x2E8B2E, night: 0x6FD36F)
        case "red": return dynamic(day: 0xD12F2F, night: 0xFF7B72)
        case "amber": return dynamic(day: 0xA87400, night: 0xFFC83D)
        case "indigo": return dynamic(day: 0x4B4FD6, night: 0x9A9DFF)
        case "pink": return dynamic(day: 0xD63A72, night: 0xFF8DB4)
        case "brown": return dynamic(day: 0x8A5A2B, night: 0xD0A06A)
        case "coral": return dynamic(day: 0xC8553D, night: 0xFF8A70)
        case "olive": return dynamic(day: 0x6E7A0C, night: 0xC6D45A)
        case "graphite": return dynamic(day: 0x555B66, night: 0xB5BAC4)
        case "sky": return dynamic(day: 0x0B7FC2, night: 0x5CC4FF)
        default: return dynamic(day: 0x555B66, night: 0xB5BAC4)
        }
    }

    // Each part of the app has its own colour.
    static let start = colour(named: "indigo")
    static let folders = colour(named: "blue")
    static let tags = colour(named: "orange")
    static let groups = colour(named: "violet")
    static let recent = colour(named: "green")
    static let notes = colour(named: "brown")
    static let links = colour(named: "magenta")
    static let settings = colour(named: "graphite")
    static let guide = colour(named: "amber")
    static let news = colour(named: "pink")
    static let remove = colour(named: "red")
    static let search = colour(named: "sky")

    /// The colour Finder shows for a tag. A tag without a colour is graphite.
    static func tag(_ colour: TagColour) -> Color {
        switch colour {
        case .none: return Palette.colour(named: "graphite")
        case .grey: return dynamic(day: 0x8E8E93, night: 0xA9A9AE)
        case .green: return dynamic(day: 0x34A853, night: 0x5FD27A)
        case .purple: return dynamic(day: 0xA550C8, night: 0xC98AE6)
        case .blue: return dynamic(day: 0x2F7BF0, night: 0x6FAEFF)
        case .yellow: return dynamic(day: 0xC79A00, night: 0xFFD23F)
        case .red: return dynamic(day: 0xE0443A, night: 0xFF7A70)
        case .orange: return dynamic(day: 0xE8820C, night: 0xFFA648)
        }
    }
}

/// A coloured square with a white symbol: the mark in front of a heading or a field.
struct ColourSquare: View {
    let symbol: String
    let colour: Color
    var size: CGFloat = 26

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(colour)
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol).font(.system(size: size * 0.54, weight: .semibold)).foregroundStyle(.white))
    }
}

/// The key of a button, shown small inside it.
struct KeyHint: View {
    let key: String
    var body: some View {
        Text(key).font(.caption).opacity(0.7)
    }
}
