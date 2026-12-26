import SwiftUI
import AppKit
import FileMateCore

struct SettingsPage: View {
    enum Tab: String, CaseIterable { case general, guide, news
        var title: String { self == .general ? "General" : self == .guide ? "How it works" : "What's new" }
    }
    @EnvironmentObject var model: AppModel
    @AppStorage("settingsTab") private var tabName = Tab.general.rawValue

    private var tab: Tab { Tab(rawValue: tabName) ?? .general }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeading(title: "Settings", symbol: "gearshape.fill", colour: Palette.settings,
                        subtitle: "AMS File Mate \(Guide.version) (\(Guide.build))") {
                Picker("", selection: $tabName) {
                    ForEach(Tab.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .accessibilityIdentifier("settingsTabs")
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
            Divider()
            ScrollView {
                Group {
                    switch tab {
                    case .general: GeneralSettings()
                    case .guide: GuideView()
                    case .news: NewsView()
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityIdentifier("settingsPage")
    }
}

struct GeneralSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var keyOn = FinderKey.wanted
    @State private var keyWorking = true
    @State private var loginOn = false
    @State private var loginProblem: String?
    @AppStorage("noteInFinder") private var noteInFinder = true
    @State private var tidyOn = Reminders.tidyOn
    @State private var tidyDay = Reminders.tidyDay
    @State private var tidyHour = Reminders.tidyHour
    @State private var inboxDesktop = AppModel.inboxDesktop
    @State private var screenshotsOn = AppModel.screenshotsOn

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            part("keyboard.fill", Palette.groups, "The Finder key") {
                Toggle("\(FinderKey.words) opens a small panel for the files selected in Finder", isOn: $keyOn)
                    .onChange(of: keyOn) { _, on in
                        FinderKey.wanted = on
                        FinderKey.shared.apply()
                        keyWorking = !on || FinderKey.shared.working
                    }
                    .accessibilityIdentifier("finderKeySwitch")
                if !keyWorking {
                    Text("\(FinderKey.words) is taken by another app, so it does not work here.").font(.callout).foregroundStyle(Palette.remove)
                }
                Text("The key works while AMS File Mate is open; its window may be closed. The first time, the Mac asks whether the app may ask Finder: choose Allow.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            part("power", Palette.recent, "Start") {
                Toggle("Open AMS File Mate when the Mac starts", isOn: $loginOn)
                    .onChange(of: loginOn) { _, on in
                        guard on != LoginStart.isOn else { return }
                        loginProblem = LoginStart.set(on)
                        loginOn = LoginStart.isOn
                    }
                    .accessibilityIdentifier("loginSwitch")
                if let loginProblem { Text(loginProblem).font(.callout).foregroundStyle(Palette.remove) }
            }
            part("note.text", Palette.notes, "Notes") {
                Toggle("Put a file's note in Finder's comment too (Get Info › Comments)", isOn: $noteInFinder)
                    .accessibilityIdentifier("noteInFinderSwitch")
                Text("A comment you wrote yourself in Finder is never replaced.").font(.callout).foregroundStyle(.secondary)
            }
            part("bell.fill", Palette.inbox, "Weekly tidy reminder") {
                Toggle("Remind me to tidy, with how many files are waiting", isOn: $tidyOn)
                    .onChange(of: tidyOn) { _, on in Reminders.tidyOn = on; Reminders.shared.planAll(model) }
                    .accessibilityIdentifier("tidySwitch")
                if tidyOn {
                    HStack(spacing: 8) {
                        Picker("Day", selection: $tidyDay) {
                            ForEach(1...7, id: \.self) { d in Text(Calendar.current.weekdaySymbols[d - 1]).tag(d) }
                        }
                        .fixedSize()
                        Picker("Time", selection: $tidyHour) {
                            ForEach(6...22, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
                        }
                        .fixedSize()
                    }
                    .onChange(of: tidyDay) { _, d in Reminders.tidyDay = d; Reminders.shared.planAll(model) }
                    .onChange(of: tidyHour) { _, h in Reminders.tidyHour = h; Reminders.shared.planAll(model) }
                }
                if let problem = model.reminderProblem {
                    Text(problem).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("reminderProblem")
                }
                Text("It counts the new files in Downloads (the Inbox) and the recent files without a tag. Due dates of files remind you at 9 in the morning.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            part("tray.and.arrow.down.fill", Palette.inbox, "Inbox") {
                Toggle("The Desktop is a second Inbox, next to Downloads", isOn: $inboxDesktop)
                    .onChange(of: inboxDesktop) { _, on in AppModel.inboxDesktop = on; model.readInbox() }
                    .accessibilityIdentifier("inboxDesktopSwitch")
                Text("New files that land on the Desktop show in the Inbox too, marked Desktop. Once you have put files away, the Inbox offers the folder that files like a new one went to.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            part("camera.viewfinder", Palette.screenshots, "Screenshots") {
                Toggle("Give new screenshots the date in their name and the tag Screenshot", isOn: $screenshotsOn)
                    .onChange(of: screenshotsOn) { _, on in AppModel.screenshotsOn = on; model.runScreenshots() }
                    .accessibilityIdentifier("screenshotsSwitch")
                if let place = model.screenshotPlace {
                    Text("Such as 2026-12-16 Screenshot 17.30.12.png. Only screenshots taken from now on, in \(placeWords(place)). It happens within a minute while the app is open.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Your screenshots go to \(model.screenshotFolder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")), outside iCloud Drive, so they are left alone. Choose another place in the Screenshot app (⇧⌘5 › Options).")
                        .font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                }
            }
            GroupsSettings05()
            TagsSettings05()
            InboxSettings05()
            MoreSettings05()
            part("square.and.arrow.up", Palette.webLinks, "Safari Share menu") { ShareSettings07() }
            part("doc.text.fill", Palette.templates, "Note templates") {
                Text("Ready text for a note: in Details, Note › Template. Click one to change it.")
                    .font(.callout).foregroundStyle(.secondary)
                Flow(spacing: 4) {
                    ForEach(model.library.liveTemplates) { t in
                        Button { model.templateEdit = t } label: {
                            Label(t.name, systemImage: "doc.text").font(.callout).foregroundStyle(Palette.templates)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(Palette.templates.opacity(0.12))).contentShape(Capsule())
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("template-\(t.name)")
                    }
                    Button { model.templateEdit = NoteTemplate(name: "", text: "") } label: { Label("New template", systemImage: "plus") }
                        .controlSize(.small).accessibilityIdentifier("newTemplate")
                }
            }
            part("tag.fill", Palette.tags, "Tags") {
                Text(model.readingTags ? "Reading the tags of iCloud Drive…"
                     : "\(model.allTags.count) tags on \(Set(model.tagIndex.values.joined()).count) files in iCloud Drive.")
                Button { model.readAllTags() } label: { Label("Read tags again", systemImage: "arrow.clockwise") }
                    .disabled(model.readingTags)
                Text("The app reads the tags when it opens. Press this after you tagged many files in Finder.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            part("icloud.fill", Palette.folders, "Where things are kept") {
                Text("Your files stay where they are in iCloud Drive. The app never copies them.")
                Text("Tags are Apple's own and sit on the files.")
                Text("Groups, notes and links are in one small file: iCloud Drive › AMS File Mate › library.json. It follows to your other devices.")
                    .fixedSize(horizontal: false, vertical: true)
                Text("A safety copy of that file is kept on this Mac each day, the last 14.").foregroundStyle(.secondary).font(.callout)
                Button { NSWorkspace.shared.activateFileViewerSelecting([model.store.fileURL]) } label: { Label("Show the file in Finder", systemImage: "arrow.up.forward.square") }
                    .disabled(!FileManager.default.fileExists(atPath: model.store.fileURL.path))
            }
        }
        .onAppear {
            keyWorking = !FinderKey.wanted || FinderKey.shared.working || model.isDemo
            loginOn = LoginStart.isOn
        }
    }

    private func part<Content: View>(_ symbol: String, _ colour: Color, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(colour)
                content()
            }
        }
    }
}

// MARK: - How it works

struct GuideView: View {
    @State private var big: GuidePart?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("AMS File Mate is a layer on top of your iCloud Drive folders: tags, groups, notes and links. Your files stay where they are.")
                .fixedSize(horizontal: false, vertical: true)
            ForEach(GuideData.parts) { part in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        ColourSquare(symbol: part.symbol, colour: part.colour, size: 26)
                        Text(part.title).font(.headline).foregroundStyle(part.colour)
                    }
                    if let picture = part.picture {
                        Button { big = part } label: {
                            GuidePicture(name: picture, marks: part.marks).frame(maxWidth: 560)
                        }
                        .buttonStyle(.plain).help("Click to see it bigger")
                    }
                    ForEach(part.lines) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if let n = line.number { NumberCircle(number: n, size: 16) } else { Text("•").foregroundStyle(part.colour) }
                            Text(line.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ColourSquare(symbol: "signpost.right.fill", colour: Palette.guide, size: 26)
                    Text("Signs in this app").font(.headline).foregroundStyle(Palette.guide)
                }
                ForEach(GuideData.signs) { sign in
                    HStack(alignment: .center, spacing: 10) {
                        sign.sample.frame(width: 96, alignment: .leading)
                        Text(sign.meaning).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityIdentifier("signs")
        }
        .sheet(item: $big) { part in
            VStack(spacing: 10) {
                if let picture = part.picture { GuidePicture(name: picture, marks: part.marks) }
                Button { big = nil } label: { HStack { Text("Done"); KeyHint(key: "esc") }.frame(width: 160) }
                    .buttonStyle(.borderedProminent).tint(part.colour).keyboardShortcut(.cancelAction).controlSize(.large)
            }
            .padding(14)
            .frame(width: 980)
        }
        .accessibilityIdentifier("guideView")
    }
}

struct NumberCircle: View {
    let number: Int
    var size: CGFloat = 22
    var body: some View {
        Text("\(number)").font(.system(size: size * 0.62, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Circle().fill(Color(red: 0.85, green: 0.16, blue: 0.35)))
    }
}

struct GuidePicture: View {
    @Environment(\.colorScheme) private var scheme
    let name: String
    let marks: [(number: Int, x: Double, y: Double)]

    var body: some View {
        let file = "\(name)-\(scheme == .dark ? "night" : "day")"
        if let image = Bundle.main.image(forResource: file) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                .overlay(GeometryReader { geo in
                    ForEach(marks, id: \.number) { mark in
                        NumberCircle(number: mark.number, size: max(18, geo.size.width * 0.032))
                            .position(x: geo.size.width * mark.x, y: geo.size.height * mark.y)
                    }
                })
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.35)))
        } else {
            Text("The picture \"\(file)\" is missing from the app.").font(.callout).foregroundStyle(Palette.remove)
        }
    }
}

// MARK: - What's new

struct NewsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(GuideData.releases) { release in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Version \(release.version)").font(.headline).foregroundStyle(Palette.news)
                        Text(release.date).font(.callout).foregroundStyle(.secondary)
                    }
                    ForEach(release.sections, id: \.heading) { section in
                        Text(section.heading).font(.subheadline.weight(.semibold))
                        ForEach(section.items, id: \.self) { item in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("•").foregroundStyle(Palette.news)
                                Text(item).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("newsView")
    }
}
