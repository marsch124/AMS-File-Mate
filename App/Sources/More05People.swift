import SwiftUI
import AppKit
import Contacts
import FileMateCore

// 0.5 — pick 14: link a file to a person from Contacts; the People page and one person's files.

/// One card from Contacts, as the picker lists it.
struct ContactCard05: Identifiable, Hashable { let id: String; let name: String }

enum Contacts05 {
    enum Answer { case cards([ContactCard05]), notAllowed, failed(String) }

    /// Asks for Contacts (once; the Mac remembers the answer), then reads every card's name, by name.
    static func load(demo: Bool) async -> Answer {
        if demo {
            return .cards([ContactCard05(id: "demo-anna", name: "Anna Berg"), ContactCard05(id: "demo-jonas", name: "Jonas Lind"),
                           ContactCard05(id: "demo-maria", name: "Maria Sol"), ContactCard05(id: "demo-peter", name: "Peter Holm")])
        }
        let store = CNContactStore()
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .denied, .restricted: return .notAllowed
        case .notDetermined:
            let ok = (try? await store.requestAccess(for: .contacts)) ?? false
            if !ok { return .notAllowed }
        default: break
        }
        return await Task.detached(priority: .userInitiated) { () -> Answer in
            let keys: [CNKeyDescriptor] = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                                           CNContactOrganizationNameKey as CNKeyDescriptor]
            var out: [ContactCard05] = []
            do {
                try CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { c, _ in
                    var name = CNContactFormatter.string(from: c, style: .fullName) ?? ""
                    if name.isEmpty { name = c.organizationName }
                    if !name.isEmpty { out.append(ContactCard05(id: c.identifier, name: name)) }
                }
            } catch {
                return .failed(error.localizedDescription)
            }
            return .cards(out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        }.value
    }

    /// The card's identifier on this Mac: a card's identifier can differ on another Mac, so on a miss the card
    /// is found by its name. Nothing found (or no access): the identifier kept with the link.
    static func cardID(_ id: String, name: String) async -> String {
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return id }
        return await Task.detached(priority: .userInitiated) { () -> String in
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                                           CNContactOrganizationNameKey as CNKeyDescriptor]
            if (try? store.unifiedContact(withIdentifier: id, keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])) != nil { return id }
            let found = (try? store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: name), keysToFetch: keys)) ?? []
            let exact = found.first { c in
                var n = CNContactFormatter.string(from: c, style: .fullName) ?? ""
                if n.isEmpty { n = c.organizationName }
                return n.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
            return (exact ?? found.first)?.identifier ?? id
        }.value
    }
}

/// "+ Person" in the Links part of Details: a searchable list of the cards in Contacts.
struct PersonLinkButton05: View {
    let add: (FileLink) -> Void
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 3) {
                Image(systemName: "plus").fontWeight(.semibold)
                Text("Person")
            }
            .font(.callout)
            .foregroundStyle(Palette.links)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().stroke(Palette.links.opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).focusable(false)
        .help("Links a person from Contacts. Their files are then together on the People page.")
        .accessibilityIdentifier("addPerson")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            PersonPicker05(pick: { card in
                add(FileLink(kind: .person, target: card.id, title: card.name))
                open = false
            }, cancel: { open = false })
        }
    }
}

struct PersonPicker05: View {
    @EnvironmentObject var model: AppModel
    let pick: (ContactCard05) -> Void
    let cancel: () -> Void
    @State private var answer: Contacts05.Answer?
    @State private var typed = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ColourSquare(symbol: "person.crop.circle", colour: Palette.people, size: 22)
                Text("A person from Contacts").font(.headline).foregroundStyle(Palette.people)
            }
            switch answer {
            case nil:
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Reading Contacts…").foregroundStyle(.secondary) }
            case .notAllowed:
                Text("AMS File Mate may not read Contacts. Allow it in System Settings › Privacy & Security › Contacts.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts") { NSWorkspace.shared.open(url) }
                }
            case .failed(let why):
                Text("Contacts did not answer: \(why)").foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
            case .cards(let cards):
                TextField("Find a name", text: $typed).textFieldStyle(.roundedBorder).focused($focused)
                    .accessibilityIdentifier("personSearch")
                    .onSubmit { if let first = shown(cards).first { pick(first) } }
                let list = shown(cards)
                if list.isEmpty {
                    Text(cards.isEmpty ? "Contacts has no cards." : "No card has that name.").foregroundStyle(.secondary).font(.callout)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(list.prefix(300)) { card in
                                Button { pick(card) } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "person.crop.circle").foregroundStyle(Palette.people)
                                        Text(card.name).lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 3).padding(.horizontal, 4).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(height: 220)
                }
                Text("Return links the first name in the list.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
            }
        }
        .padding(12)
        .frame(width: 300)
        .screenID("personPicker")
        .task {
            answer = await Contacts05.load(demo: model.isDemo)
            focused = true
        }
    }

    private func shown(_ cards: [ContactCard05]) -> [ContactCard05] {
        let words = typed.lowercased().split(separator: " ")
        if words.isEmpty { return cards }
        return cards.filter { c in let n = c.name.lowercased(); return words.allSatisfy { n.contains($0) } }
    }
}

// MARK: - People page and one person's files

struct PeoplePage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        _ = model.tick
        let people = model.library.people()
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PageHeading(title: "People", symbol: "person.2.fill", colour: Palette.people,
                            subtitle: "People from Contacts that you linked files to. Click one to see their files.") {
                    Button { model.page = .start } label: { KeyLabel(title: "Back", symbol: "chevron.left", key: "⌘[") }
                        .keyboardShortcut("[", modifiers: .command)
                }
                if people.isEmpty {
                    Text("No person yet. In a file's Details, under Links, press + Person and choose someone from Contacts.")
                        .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(people, id: \.id) { p in PersonTile05(id: p.id, name: p.name, count: p.count) }
                    }
                }
            }
            .padding(12)
        }
        .screenID("peoplePage")
    }
}

struct PersonTile05: View {
    @EnvironmentObject var model: AppModel
    let id: String
    let name: String
    let count: Int

    var body: some View {
        Button { model.page = .person(id) } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill").font(.title3).foregroundStyle(Palette.people)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).lineLimit(1)
                    Text(count == 1 ? "1 file" : "\(count) files").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.people.opacity(0.10)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("person-\(name)")
    }
}

/// People on the start page: one small chip per person, and "All people".
struct PeopleStart05: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let people = model.library.people()
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                PageHeading(title: "People", symbol: "person.2.fill", colour: Palette.people,
                            subtitle: "Files linked to people from Contacts.")
                Flow(spacing: 4) {
                    ForEach(people.prefix(12), id: \.id) { p in
                        Button { model.page = .person(p.id) } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "person.crop.circle")
                                Text(p.name).lineLimit(1)
                                Text("\(p.count)").foregroundStyle(.secondary).monospacedDigit()
                            }
                            .font(.callout).foregroundStyle(Palette.people)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(Palette.people.opacity(0.12))).contentShape(Capsule())
                        }
                        .buttonStyle(.plain).focusable(false)
                        .help(p.count == 1 ? "1 file linked to \(p.name)" : "\(p.count) files linked to \(p.name)")
                    }
                    Button { model.page = .people } label: { Label("All people", systemImage: "chevron.right") }
                        .controlSize(.small).accessibilityIdentifier("allPeople")
                }
            }
            .padding(.top, 6)
            .accessibilityIdentifier("peopleStart")
        }
    }
}

struct PersonPage: View {
    @EnvironmentObject var model: AppModel
    let id: String

    var body: some View {
        _ = model.tick
        let files = model.library.files(ofPerson: id)
        let name = model.library.people().first { $0.id == id }?.name ?? "This person"
        return VStack(alignment: .leading, spacing: 0) {
            PageHeading(title: name, symbol: "person.crop.circle.fill", colour: Palette.people,
                        subtitle: files.count == 1 ? "1 file linked to this person" : "\(files.count) files linked to this person") {
                Button { model.page = .people } label: { KeyLabel(title: "People", symbol: "chevron.left", key: "⌘[") }
                    .keyboardShortcut("[", modifiers: .command)
                if !model.isDemo {
                    Button {
                        Task {
                            let card = await Contacts05.cardID(id, name: name)
                            if let problem = LinkLook.open(FileLink(kind: .person, target: card, title: name), model: model) { model.say(problem, error: true) }
                        }
                    } label: { Label("Open in Contacts", systemImage: "arrow.up.forward.square") }
                        .accessibilityIdentifier("openContact")
                }
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            Divider()
            if files.isEmpty {
                Text("No file is linked to this person any more.").foregroundStyle(.secondary).font(.callout).padding(12)
                Spacer(minLength: 0)
            } else {
                List {
                    ForEach(files) { r in
                        Button { model.detailsPaths = [r.path] } label: {
                            FileRow(entry: model.entry(r.path)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu { FileMenu(paths: [r.path]) }
                    }
                }
                .listStyle(.inset)
                .environment(\.defaultMinListRowHeight, 22)
            }
        }
        .screenID("personPage")
    }
}
