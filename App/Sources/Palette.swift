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
    /// 12 from the start, 20 more since 0.2. Never teal, never grey.
    static let groupColours = ["violet", "blue", "pink", "green", "amber", "red", "indigo", "coral", "olive", "brown", "sky", "magenta",
                               "crimson", "raspberry", "rose", "plum", "purple", "orchid", "lavender", "grape", "navy", "cobalt",
                               "cornflower", "denim", "emerald", "forest", "lime", "moss", "lemon", "rust", "mocha", "sand"]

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
        case "crimson": return dynamic(day: 0xB3123A, night: 0xFF6680)
        case "raspberry": return dynamic(day: 0xB0285F, night: 0xFF7AAE)
        case "rose": return dynamic(day: 0xD9577F, night: 0xFFA3BF)
        case "plum": return dynamic(day: 0x8E3A80, night: 0xE08AD2)
        case "purple": return dynamic(day: 0x9B30C8, night: 0xD58CFF)
        case "orchid": return dynamic(day: 0xB04FC0, night: 0xEBA3F3)
        case "lavender": return dynamic(day: 0x7A6BD1, night: 0xB9AEFF)
        case "grape": return dynamic(day: 0x5E2E91, night: 0xA987E6)
        case "navy": return dynamic(day: 0x23408E, night: 0x8CA6F0)
        case "cobalt": return dynamic(day: 0x0047AB, night: 0x6E9BFF)
        case "cornflower": return dynamic(day: 0x4F7BD9, night: 0x9DBBFF)
        case "denim": return dynamic(day: 0x3E5F8A, night: 0x93B4DE)
        case "emerald": return dynamic(day: 0x1E8A4C, night: 0x5ED68E)
        case "forest": return dynamic(day: 0x2F6B32, night: 0x82C98A)
        case "lime": return dynamic(day: 0x5C9A0A, night: 0xA8E05A)
        case "moss": return dynamic(day: 0x5E6B3A, night: 0xB4C27E)
        case "lemon": return dynamic(day: 0x8F8200, night: 0xF2E25A)
        case "rust": return dynamic(day: 0xA8461C, night: 0xF08F63)
        case "mocha": return dynamic(day: 0x6B4A3A, night: 0xC9A08E)
        case "sand": return dynamic(day: 0x9C7B4E, night: 0xDDC08F)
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
    /// The Open button of a link: full green (his pick).
    static let open = colour(named: "green")
    // 0.3
    static let filter = colour(named: "plum")
    static let view = colour(named: "denim")
    static let inbox = colour(named: "cobalt")
    static let rules = colour(named: "olive")
    static let due = colour(named: "grape")
    static let pinned = colour(named: "orchid")
    static let paragon = colour(named: "lavender")
    // 0.4
    static let calendar = colour(named: "crimson")
    static let jump = colour(named: "cornflower")
    static let empty = colour(named: "sand")
    static let putBack = colour(named: "emerald")
    static let tagSets = colour(named: "coral")
    static let templates = colour(named: "mocha")
    static let lookAlike = colour(named: "rust")
    static let favourite = colour(named: "lemon")
    static let screenshots = colour(named: "navy")

    /// The colour of a tag everywhere in the app: its Finder colour; a tag with no colour in Finder gets a
    /// colour of the palette picked by its name (always the same one for the same name). Never grey, never teal.
    static func tag(name: String, colour: TagColour) -> Color {
        if colour != .none { return tag(colour) }
        return Palette.colour(named: groupColours[Picks.stableIndex(of: name, count: groupColours.count)])
    }

    /// The colour Finder shows for a tag.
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

/// The key of a button, shown small and grey inside it.
struct KeyHint: View {
    let key: String
    var body: some View {
        Text(key).font(.caption).opacity(0.7).accessibilityHidden(true)
    }
}

/// A button's words with its key in grey after them: "Rename ⌘E".
struct KeyLabel: View {
    let title: String
    var symbol: String? = nil
    let key: String
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(title)
            KeyHint(key: key)
        }
    }
}

/// A key for a button whose key also means something while typing (⌘⌫ deletes the line, ⌘↑ goes to the start).
/// While a text box is being typed in, the key does the text box's own thing (or nothing), never the button's —
/// so ⌘⌫ in the search box can never ask to remove the selected files or take them out of a group.
struct TypingSafeKey: ViewModifier {
    let key: KeyEquivalent
    let modifiers: EventModifiers
    let whileTyping: Selector?
    let action: () -> Void

    func body(content: Content) -> some View {
        content.background(
            Button("") {
                if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable {
                    if let whileTyping { editor.doCommand(by: whileTyping) }
                } else {
                    action()
                }
            }
            .keyboardShortcut(key, modifiers: modifiers).opacity(0).accessibilityHidden(true)
        )
    }
}

extension View {
    func typingSafeKey(_ key: KeyEquivalent, modifiers: EventModifiers, whileTyping: Selector? = nil, action: @escaping () -> Void) -> some View {
        modifier(TypingSafeKey(key: key, modifiers: modifiers, whileTyping: whileTyping, action: action))
    }
}
