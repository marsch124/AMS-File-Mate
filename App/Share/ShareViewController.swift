import AppKit
import SwiftUI
import UniformTypeIdentifiers
import FileMateCore

// 0.7 — Safari › Share › AMS File Mate: a small sheet that keeps the open page as a web link.
// This is its own small program. It never touches library.json: Save puts the link as one small file into the
// waiting folder of the app's shared group folder, and the app takes it in (at once when open, else when it opens next).

/// What the sheet is filled with and what it shows.
@MainActor
final class ShareDraft: ObservableObject {
    /// One id for this sheet: pressing Save twice never makes two links.
    let id = UUID()
    @Published var loading = true
    @Published var address = ""
    @Published var title = ""
    @Published var note = ""
    @Published var groups: Set<UUID> = []
    @Published var tags: Set<String> = []
    @Published var typedTags = ""
    @Published var problem: String?
    @Published var choices = ShareChoices()
    @Published var hasChoices = false
    var cancel: () -> Void = {}
    var done: () -> Void = {}

    func save() {
        guard let url = WebLinks.url(from: address) else {
            problem = "This page gave no proper web address, so it cannot be kept."
            return
        }
        if title.count > WebLinks.longestTitle {
            problem = "The title is too long (\(title.count) characters; \(WebLinks.longestTitle) at most). Shorten it, then Save."
            return
        }
        if note.count > WebLinks.longestNote {
            problem = "The note is too long (\(note.count) characters; \(WebLinks.longestNote) at most). Shorten it, then Save."
            return
        }
        guard let inbox = SharePlaces.inbox else {
            problem = "Not saved: AMS File Mate's shared folder cannot be reached on this Mac. Open AMS File Mate once, then share again."
            return
        }
        // The tags in the order shown, then the typed ones.
        let picked = choices.tags.filter { tags.contains($0) } + ShareChoices.typedTags(typedTags)
        let link = SharedLink(id: id, url: url.absoluteString, title: title, note: note, tags: picked,
                              groups: choices.groups.map(\.id).filter { groups.contains($0) })
        do {
            try inbox.add(link)
        } catch {
            problem = "Not saved: the link could not be written (\(error.localizedDescription)). Nothing was added; try Save again."
            return
        }
        // Tells the app, if it is open, to take the link in now.
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(SharePlaces.signal as CFString), nil, nil, true)
        done()
    }
}

final class ShareViewController: NSViewController {
    private let draft = ShareDraft()

    override func loadView() {
        draft.cancel = { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        }
        draft.done = { [weak self] in self?.extensionContext?.completeRequest(returningItems: [], completionHandler: nil) }
        if let file = SharePlaces.choicesFile, let c = ShareChoices.read(file) { draft.choices = c; draft.hasChoices = true }
        let host = NSHostingView(rootView: ShareSheet(draft: draft))
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 500)
        view = host
        preferredContentSize = host.frame.size
        readPage()
    }

    /// Reads the page's address and title from what Safari hands over.
    private func readPage() {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var seen = ""
        for item in items {
            for text in [item.attributedTitle?.string, item.attributedContentText?.string] {
                let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if seen.isEmpty, !t.isEmpty, !t.contains("\n"), WebLinks.url(from: t) == nil { seen = t }
            }
        }
        let providers = items.flatMap { $0.attachments ?? [] }
        if seen.isEmpty, let name = providers.compactMap(\.suggestedName).first(where: { WebLinks.url(from: $0) == nil }) { seen = name }
        let draft = self.draft
        let title = seen
        let finish: @Sendable (String?) -> Void = { found in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard draft.loading else { return }
                    draft.loading = false
                    if let found, let url = WebLinks.url(from: found) {
                        draft.address = url.absoluteString
                        draft.title = String((title.isEmpty ? WebLinks.siteName(url.absoluteString) : title).prefix(WebLinks.longestTitle))
                    } else if let found, found.count > WebLinks.longestURL {
                        draft.problem = "This page's address is too long to keep (\(found.count) characters; \(WebLinks.longestURL) at most). Press Cancel."
                    } else if found == "?" {
                        draft.problem = "Safari did not hand over the page in time. Press Cancel and share again."
                    } else {
                        draft.problem = "This page gave no web address, so there is nothing to keep. Press Cancel."
                    }
                }
            }
        }
        // No answer after a while: say so instead of waiting for ever (a late answer is then ignored).
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { finish("?") }
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }) {
            p.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { value, _ in
                if let u = value as? URL { finish(u.absoluteString) }
                else if let d = value as? Data, let u = URL(dataRepresentation: d, relativeTo: nil) { finish(u.absoluteString) }
                else { finish(value as? String) }
            }
        } else if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            p.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { value, _ in
                if let s = value as? String { finish(s) }
                else if let d = value as? Data { finish(String(data: d, encoding: .utf8)) }
                else { finish(nil) }
            }
        } else {
            finish(nil)
        }
    }
}

// MARK: - The sheet

private func colour(_ hex: String) -> Color {
    let v = UInt32(hex, radix: 16) ?? 0x808080
    return Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct ShareSheet: View {
    @ObservedObject var draft: ShareDraft
    @Environment(\.colorScheme) private var scheme
    @FocusState private var titleFocus: Bool
    /// One flag for each list; while either is open Cancel and Save wait.
    @State private var pickingGroups = false
    @State private var pickingTags = false
    private var picking: Bool { pickingGroups || pickingTags }

    /// The web links' own colour (forest), as in the app.
    private var forest: Color { colour(scheme == .dark ? "82C98A" : "2F6B32") }
    private var tagColour: Color { colour(scheme == .dark ? "FF9F45" : "D9660A") }
    private var red: Color { colour(scheme == .dark ? "FF7A70" : "E0443A") }
    private var ready: Bool { !draft.loading && !draft.address.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "link.circle.fill").font(.system(size: 24, weight: .medium)).foregroundStyle(forest)
                Text("Keep in AMS File Mate").font(.headline).foregroundStyle(forest)
            }
            if draft.loading {
                Text("Reading the page…").font(.callout).foregroundStyle(.secondary)
            } else if !draft.address.isEmpty {
                Text(draft.address).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .accessibilityIdentifier("shareAddress")
            }
            row("Title") {
                TextField("The page's name", text: $draft.title).textFieldStyle(.seen).focused($titleFocus)
                    .accessibilityIdentifier("shareTitle")
            }
            row("Groups") {
                if draft.choices.groups.isEmpty {
                    Text(draft.hasChoices ? "No groups yet. Make one in AMS File Mate." : "Open AMS File Mate once: then your groups and tags show here.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        SearchPickButton(items: draft.choices.groups.map { PickItem(id: $0.id, name: $0.name, symbol: $0.symbol) },
                                         chosen: draft.groups, several: true, label: "Choose groups…", tint: forest,
                                         key: "sharePickGroups", isOpen: $pickingGroups) { id in
                            if draft.groups.contains(id) { draft.groups.remove(id) } else { draft.groups.insert(id) }
                        }
                        .fixedSize()
                        if !draft.groups.isEmpty {
                            ScrollView {
                                ChipFlow(spacing: 4) {
                                    ForEach(draft.choices.groups.filter { draft.groups.contains($0.id) }) { g in
                                        chip(g.name, symbol: g.symbol, colour: colour(scheme == .dark ? g.night : g.day), on: true) { draft.groups.remove(g.id) }
                                            .accessibilityIdentifier("shareGroup-\(g.name)")
                                    }
                                }
                            }
                            .frame(maxHeight: 50)
                        }
                    }
                }
            }
            row("Tags") {
                VStack(alignment: .leading, spacing: 4) {
                    if !draft.choices.tags.isEmpty {
                        SearchPickButton(items: draft.choices.tags.map { PickItem(id: $0, name: $0, symbol: "tag") },
                                         chosen: draft.tags, several: true, label: "Choose tags…", tint: tagColour,
                                         key: "sharePickTags", isOpen: $pickingTags) { t in
                            if draft.tags.contains(t) { draft.tags.remove(t) } else { draft.tags.insert(t) }
                        }
                        .fixedSize()
                        if !draft.tags.isEmpty {
                            ScrollView {
                                ChipFlow(spacing: 4) {
                                    ForEach(draft.choices.tags.filter { draft.tags.contains($0) }, id: \.self) { t in
                                        chip(t, symbol: "tag", colour: tagColour, on: true) { draft.tags.remove(t) }
                                            .accessibilityIdentifier("shareTag-\(t)")
                                    }
                                }
                            }
                            .frame(maxHeight: 50)
                        }
                    }
                    TextField("New tags, with commas between", text: $draft.typedTags).textFieldStyle(.seen)
                        .accessibilityIdentifier("shareNewTags")
                }
            }
            row("Note") {
                TextEditor(text: $draft.note).font(.body).frame(height: 54)
                    .scrollContentBackground(.hidden).modifier(SeenBox())
                    .accessibilityIdentifier("shareNote")
            }
            Text("A chosen group or tag shows as a chip with a tick; click the chip to take it off.").font(.caption).foregroundStyle(.secondary)
            if let problem = draft.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(red)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("shareProblem")
            } else if draft.hasChoices && !draft.choices.canSave {
                Label("AMS File Mate cannot save on this Mac right now (it may need an update). Save keeps the link waiting safely; it is added once saving works.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(red).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("shareWaits")
            } else {
                Text("Save adds the link at once when AMS File Mate is open, otherwise the next time it opens.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button { if picking { pickingGroups = false; pickingTags = false } else { draft.cancel() } } label: { HStack(spacing: 4) { Text("Cancel"); Text("esc").font(.caption).opacity(0.7) }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction).controlSize(.large).accessibilityIdentifier("shareCancel")
                Button { if !picking { draft.save() } } label: { HStack(spacing: 4) { Text("Save"); Text("⌘↩").font(.caption).opacity(0.7) }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.return, modifiers: .command).buttonStyle(.borderedProminent).tint(forest).controlSize(.large)
                    .disabled(!ready).accessibilityIdentifier("shareSave")
            }
        }
        .padding(14)
        .frame(width: 420, height: 500, alignment: .top)
        .onAppear { titleFocus = true }
        .accessibilityIdentifier("shareSheet")
    }

    private func row<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(name).font(.callout).foregroundStyle(.secondary).frame(width: 50, alignment: .leading).padding(.top, 3)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ name: String, symbol: String, colour: Color, on: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 3) {
                Image(systemName: on ? "checkmark" : symbol).font(.system(size: 10, weight: .semibold))
                Text(name).font(.callout).lineLimit(1)
            }
            .foregroundStyle(on ? Color.white : colour)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(on ? colour : colour.opacity(0.13)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityValue(on ? "chosen" : "not chosen")
    }
}

/// Chips side by side, on as many lines as they need.
struct ChipFlow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let fit = place(in: proposal.width ?? 320, subviews).size
        // The whole width, so a short line of chips starts at the left.
        return CGSize(width: proposal.width ?? fit.width, height: fit.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, p) in place(in: bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func place(in width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + line))
    }
}
