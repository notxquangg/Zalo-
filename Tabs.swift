import SwiftUI
import PhotosUI

// MARK: - People

/// A contact row: picture, name (your nickname if you set one), optional second line and trailing control.
struct PersonRow<Trailing: View>: View {
    let person: Person
    var sub: String? = nil
    let trailing: Trailing
    @ObservedObject var local = Local.shared

    init(person: Person, sub: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.person = person; self.sub = sub; self.trailing = trailing()
    }

    var body: some View {
        let nick = local.nicknames[person.id]?.trimmingCharacters(in: .whitespaces) ?? ""
        HStack(spacing: Theme.Space.iconGap) {
            Portrait(id: person.id, name: person.name, url: person.avatar, size: Theme.Size.avatarRow)
            VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                Text(local.name(person.id, person.name)).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink).lineLimit(1)
                if let sub { Text(sub).font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).lineLimit(2) }
                else if !nick.isEmpty { Text(person.name).font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).lineLimit(1) }
            }
            Spacer(minLength: Theme.Space.valueGap)
            trailing
        }
        .padding(.horizontal, Theme.Space.panelPad)
        .frame(minHeight: Theme.Space.rowTwoLine)
        .contentShape(Rectangle())
    }
}

extension PersonRow where Trailing == EmptyView {
    init(person: Person, sub: String? = nil) { self.init(person: person, sub: sub, trailing: { EmptyView() }) }
}

/// Zalo profile details with optional local-only picture and banner overrides.
struct ProfileHeader: View {
    let person: Person
    var isMe = false
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared

    var gradient: some View {
        LinearGradient(colors: [Theme.Atmosphere.native.top, Theme.Palette.haze], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        let key = isMe ? "me" : person.id
        let info = s.profiles[key]
        let _ = local.rev
        let name = isMe ? (info?.name.isEmpty == false ? info!.name : person.name)
                        : local.name(person.id, info?.name.isEmpty == false ? info!.name : person.name)
        let note = (local.notes[key] ?? "").isEmpty ? (info?.bio ?? "") : (local.notes[key] ?? "")
        VStack(alignment: .leading, spacing: Theme.Space.panelPair) {
            ZStack(alignment: .bottomLeading) {
                ZStack {
                    gradient
                    if let ownBanner = local.banner(key) {
                        Image(uiImage: ownBanner).resizable().scaledToFill()
                    } else {
                        CachedImage(url: info?.cover, maxPixel: 1200, fill: true)
                    }
                }
                .frame(height: Theme.Size.banner)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.heroPanel, style: .continuous))

                Portrait(id: key, name: name, url: person.avatar ?? info?.avatar, size: Theme.Size.avatarHero)
                    .overlay(Circle().stroke(Theme.Palette.canvas, lineWidth: 4))
                    .padding(.leading, Theme.Space.panelPad)
                    .offset(y: Theme.Size.avatarHero / 2)
            }
            .padding(.bottom, Theme.Size.avatarHero / 2)

            VStack(alignment: .leading, spacing: Theme.Space.rowTextGap) {
                Text(name).font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                if !note.isEmpty { Text(note).font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2) }
            }
            .padding(.horizontal, Theme.Space.labelInset)
        }
        .task(id: key) { await s.loadProfile(isMe ? nil : person.id) }
    }
}

/// A person's profile. Nickname, description, picture and banner are yours alone: only you see them.
struct PersonSheet: View {
    let person: Person
    var isMe = false
    var onMessage: ((Person) -> Void)?
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var picPick: PhotosPickerItem?
    @State var bannerPick: PhotosPickerItem?
    @State var bioDraft = ""
    @State var savingBio = false
    @State var nickDraft = ""
    @EnvironmentObject var s: Store
    var key: String { isMe ? "me" : person.id }

    var body: some View {
        let _ = local.rev
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                Grabber().frame(maxWidth: .infinity)
                ProfileHeader(person: person, isMe: isMe)
                if let onMessage {
                    PrimaryCapsuleButton(title: "Message", symbol: "bubble.left") { dismiss(); onMessage(person) }
                }
                if isMe {
                    SectionLabel("On Zalo")
                    ListPanel {
                        FieldRow(symbol: "text.alignleft", title: "Description") {
                            TextField("", text: $bioDraft, prompt: Text("Write about yourself").foregroundStyle(Theme.Palette.ink3), axis: .vertical)
                                .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                                .lineLimit(1...4)
                        }
                    }
                    PrimaryCapsuleButton(title: savingBio ? "Saving…" : "Save to Zalo", symbol: "checkmark") {
                        Task { savingBio = true; await s.setBio(bioDraft); savingBio = false }
                    }
                }
                SectionLabel("Only you see this")
                ListPanel {
                    if !isMe {
                        Row(title: "Zalo name", sub: person.name) { RowGlyph(symbol: "person") }
                        RowSeparator()
                        FieldRow(symbol: "pencil", title: "Nickname") {
                            TextField("", text: $nickDraft, prompt: Text("Same as in Zalo").foregroundStyle(Theme.Palette.ink3))
                                .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                                .submitLabel(.done)
                                .onSubmit { Task { await s.setAlias(person.id, nickDraft) } }
                        }
                        RowSeparator()
                    }
                    if !isMe {
                        FieldRow(symbol: "note.text", title: "Your note") {
                            TextField("", text: Binding(get: { local.notes[key] ?? "" }, set: { local.notes[key] = $0 }),
                                      prompt: Text("Shown instead of their description").foregroundStyle(Theme.Palette.ink3), axis: .vertical)
                                .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                                .lineLimit(1...3)
                        }
                        RowSeparator()
                    }
                    PhotosPicker(selection: $bannerPick, matching: .images) {
                        Row(title: "Banner", sub: local.banner(key) == nil ? "Using Zalo's banner" : "Using your own banner") {
                            RowGlyph(symbol: "photo.on.rectangle")
                        } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    RowSeparator()
                    PhotosPicker(selection: $picPick, matching: .images) {
                        Row(title: "Profile picture", sub: local.picture(key) == nil ? "Using Zalo's picture" : "Using your own photo") {
                            RowGlyph(symbol: "person.crop.circle")
                        } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    if local.banner(key) != nil {
                        RowSeparator()
                        Button { local.setImage("banner-" + key, nil) } label: {
                            Row(title: "Use Zalo's banner again") { RowGlyph(symbol: "arrow.uturn.backward") }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                    }
                    if local.picture(key) != nil {
                        RowSeparator()
                        Button { local.setImage("pic-" + key, nil) } label: {
                            Row(title: "Use Zalo's picture again") { RowGlyph(symbol: "arrow.uturn.backward") }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                    }
                }
                if !isMe {
                    SectionLabel("Posts")
                    Text("Zalo doesn't share other people's posts with other apps.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                }
            }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.bottom, Theme.Space.scrollTail)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { if isMe { await s.loadProfile(nil); bioDraft = s.profiles["me"]?.bio ?? "" } else { nickDraft = local.nicknames[person.id] ?? "" } }
        .onDisappear {
            if !isMe, nickDraft != (local.nicknames[person.id] ?? "") { Task { await s.setAlias(person.id, nickDraft) } }
        }
        .onChange(of: picPick) { _, p in
            guard let p else { return }
            Task { if let d = try? await p.loadTransferable(type: Data.self) { local.setImage("pic-" + key, d) }; picPick = nil }
        }
        .onChange(of: bannerPick) { _, p in
            guard let p else { return }
            Task { if let d = try? await p.loadTransferable(type: Data.self) { local.setImage("banner-" + key, d) }; bannerPick = nil }
        }
        .presentationCornerRadius(Theme.Radius.heroPanel)
        .presentationBackground(Theme.Palette.canvas)
    }
}

/// Pick one friend (for a name card).
struct PersonPicker: View {
    let pick: (Person) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var q = ""
    var shown: [Person] { q.isEmpty ? s.friends : s.friends.filter { local.name($0.id, $0.name).localizedCaseInsensitiveContains(q) || $0.name.localizedCaseInsensitiveContains(q) } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Name card")
            SearchField(text: $q)
            ScrollView {
                ListPanel {
                    ForEach(shown) { p in
                        Button { pick(p); dismiss() } label: { PersonRow(person: p) }.buttonStyle(PressStyle(scale: 1))
                        if p.id != shown.last?.id { RowSeparator() }
                    }
                }
                .padding(.bottom, Theme.Space.scrollTail)
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .task { if s.friends.isEmpty { await s.loadContacts() } }
    }
}

/// Pick several friends to add to a group.
struct MemberPicker: View {
    let done: ([String]) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var chosen: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Add people")
            ScrollView {
                ListPanel {
                    ForEach(s.friends) { p in
                        Button { if chosen.contains(p.id) { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                            PersonRow(person: p) {
                                Image(systemName: chosen.contains(p.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(chosen.contains(p.id) ? Theme.Palette.tint : Theme.Palette.ink3)
                            }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                        if p.id != s.friends.last?.id { RowSeparator() }
                    }
                }
            }
            PrimaryCapsuleButton(title: chosen.isEmpty ? "Add" : "Add \(chosen.count)", symbol: "person.badge.plus") {
                guard !chosen.isEmpty else { return }
                done(Array(chosen)); dismiss()
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, Theme.Space.pageList)
        .task { if s.friends.isEmpty { await s.loadContacts() } }
    }
}

/// Group chat tools: name, pin, mute, people, leave.
struct GroupInfoSheet: View {
    let chat: Chat
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var name = ""
    @State var adding = false
    @State var leaving = false
    @State var members: [Person] = []
    @State var picked: Person?
    var people: [Person] { members.isEmpty ? seen : members }

    /// People we've seen write in this chat (Zalo doesn't list every member to apps).
    var seen: [Person] {
        var out: [Person] = [], ids = Set<String>()
        for m in s.msgs where !m.out && !m.fromID.isEmpty && ids.insert(m.fromID).inserted {
            out.append(Person(id: m.fromID, name: m.from.isEmpty ? m.fromID : m.from, avatar: nil))
        }
        return out
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                Grabber().frame(maxWidth: .infinity)
                VStack(spacing: Theme.Space.panelPair) {
                    Portrait(id: chat.id, name: chat.name, url: chat.avatar, size: Theme.Size.avatarHero)
                    Text(chat.name).font(Theme.Typo.statement).foregroundStyle(Theme.Palette.ink)
                    if !people.isEmpty {
                        HStack(spacing: -7) {
                            ForEach(Array(people.prefix(6))) { person in
                                Portrait(id: person.id, name: person.name, url: person.avatar, size: 25)
                                    .overlay(Circle().stroke(Theme.Palette.canvas, lineWidth: 2))
                            }
                            if people.count > 6 {
                                Text("+\\(people.count - 6)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.Palette.ink2)
                                    .frame(width: 25, height: 25)
                                    .background(Theme.Palette.well, in: Circle())
                            }
                        }
                        .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity)

                ListPanel {
                    FieldRow(symbol: "pencil", title: "Group name") {
                        TextField("", text: $name, prompt: Text(chat.name).foregroundStyle(Theme.Palette.ink3))
                            .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                            .submitLabel(.done)
                            .onSubmit { let n = name.trimmingCharacters(in: .whitespaces); if !n.isEmpty { Task { await s.renameGroup(chat.id, n) } } }
                    }
                    RowSeparator()
                    Button { Task { await s.pin(chat) } } label: {
                        Row(title: chat.pinned ? "Unpin" : "Pin to top") { RowGlyph(symbol: chat.pinned ? "pin.slash" : "pin") }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    RowSeparator()
                    Button { Task { await s.mute(chat) } } label: {
                        Row(title: chat.muted ? "Turn notifications on" : "Mute notifications") { RowGlyph(symbol: chat.muted ? "bell" : "bell.slash") }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                    RowSeparator()
                    Button { adding = true } label: {
                        Row(title: "Add people") { RowGlyph(symbol: "person.badge.plus") } trailing: { ChevronGlyph() }
                    }
                    .buttonStyle(PressStyle(scale: 1))
                }

                SectionLabel(people.isEmpty ? "Members" : "Members · \(people.count)")
                if people.isEmpty {
                    Text("Loading members…")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                } else {
                    ListPanel {
                        ForEach(people) { p in
                            Button { picked = p } label: { PersonRow(person: p) }.buttonStyle(PressStyle(scale: 1))
                                .contextMenu {
                                    Button("Remove from group", systemImage: "person.badge.minus", role: .destructive) {
                                        Task { await s.removeMember(chat.id, p.id); members.removeAll { $0.id == p.id } }
                                    }
                                }
                            if p.id != people.last?.id { RowSeparator() }
                        }
                    }
                    .sheet(item: $picked) { p in PersonSheet(person: p, isMe: false, onMessage: nil) }
                }

                Button { leaving = true } label: {
                    ListPanel { Row(title: "Leave group") { RowGlyph(symbol: "rectangle.portrait.and.arrow.right") } }
                }
                .buttonStyle(PressStyle(scale: 1))
            }
            .padding(.horizontal, Theme.Space.pageList)
            .padding(.bottom, Theme.Space.scrollTail)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { members = await s.groupMembers(chat.id) }
        .sheet(isPresented: $adding) {
            MemberPicker { ids in Task { await s.addMembers(chat.id, ids) } }
                .presentationBackground(Theme.Palette.canvas)
        }
        .confirmationDialog("Leave this group?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Leave group", role: .destructive) { Task { await s.leaveGroup(chat.id); dismiss() } }
            Button("Leave without telling the group", role: .destructive) { Task { await s.leaveGroup(chat.id, silent: true); dismiss() } }
        }
        .presentationCornerRadius(Theme.Radius.heroPanel)
        .presentationBackground(Theme.Palette.canvas)
    }
}

// MARK: - Newsfeed

struct PostCard: View {
    let post: LocalPost
    let name: String
    let avatar: URL?
    @ObservedObject var local = Local.shared

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: Theme.Space.panelPair) {
                HStack(spacing: Theme.Space.iconGap) {
                    Portrait(id: "me", name: name, url: avatar, size: Theme.Size.avatar)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink)
                        Text(post.date.formatted(date: .abbreviated, time: .shortened))
                            .font(Theme.Typo.caption).foregroundStyle(Theme.Palette.ink2)
                    }
                    Spacer()
                    Menu {
                        Button("Delete", systemImage: "trash", role: .destructive) { local.delete(post) }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(Theme.Palette.ink2).frame(width: Theme.Size.control, height: Theme.Size.chip)
                    }
                }
                if !post.text.isEmpty { Text(post.text).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink) }
                if post.hasImage, let img = local.image("post-" + post.id.uuidString) {
                    Image(uiImage: img).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
                }
            }
            .padding(Theme.Space.panelPad)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct PostSheet: View {
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var text = ""
    @State var photo: Data?
    @State var pick: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("New post")
            ListPanel {
                TextField("", text: $text, prompt: Text("What's on your mind?").foregroundStyle(Theme.Palette.ink3), axis: .vertical)
                    .font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink).lineLimit(4...8)
                    .padding(Theme.Space.panelPad)
                RowSeparator()
                PhotosPicker(selection: $pick, matching: .images) {
                    Row(title: photo == nil ? "Add a photo" : "Photo added") { RowGlyph(symbol: "photo") } trailing: { ChevronGlyph() }
                }
                .buttonStyle(PressStyle(scale: 1))
            }
            PrimaryCapsuleButton(title: "Post", symbol: "arrow.up") {
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty || photo != nil else { return }
                local.addPost(t, image: photo)
                dismiss()
            }
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
        .onChange(of: pick) { _, p in
            guard let p else { return }
            Task { photo = try? await p.loadTransferable(type: Data.self); pick = nil }
        }
        .presentationCornerRadius(Theme.Radius.heroPanel)
        .presentationBackground(Theme.Palette.canvas)
    }
}

struct FeedView: View {
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @State var composing = false
    var me: String { s.session.name ?? "Me" }
    var avatar: URL? { s.session.avatar.flatMap(URL.init(string:)) }

    var body: some View {
        NavigationStack {
            ZStack {
            Backdrop()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    Text("Zalo doesn't let other apps read or post to its Timeline, so posts here stay on this iPhone.")
                        .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                    if local.posts.isEmpty {
                        Text("No posts yet. Tap the pencil to write one.")
                            .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                    }
                    ForEach(local.posts) { p in PostCard(post: p, name: me, avatar: avatar) }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.labelGap)
            }
            .scrollContentBackground(.hidden)
            }
            .navigationTitle("Newsfeed")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { composing = true } label: { Image(systemName: "square.and.pencil") }.accessibilityLabel("New post")
                }
            }
            .sheet(isPresented: $composing) { PostSheet() }
        }
    }
}

// MARK: - Contacts

struct ContactsView: View {
    let open: (Chat) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.themeTint) var tint
    @State var q = ""
    @State var selected: Person?
    @State var contactSheet: ContactSheet?

    func matches(_ id: String, _ name: String) -> Bool {
        q.isEmpty || name.localizedCaseInsensitiveContains(q) || local.name(id, name).localizedCaseInsensitiveContains(q)
    }
    var friends: [Person] { s.friends.filter { matches($0.id, $0.name) } }
    var groups: [Chat] { s.chats.filter { $0.isGroup && matches($0.id, $0.name) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    if !s.requests.isEmpty && q.isEmpty {
                        SectionLabel("Friend requests")
                        ListPanel {
                            ForEach(s.requests) { r in
                                PersonRow(person: Person(id: r.id, name: r.name, avatar: r.avatar), sub: r.note.isEmpty ? "Wants to be friends" : r.note) {
                                    HStack(spacing: Theme.Space.panelPair) {
                                        Button("Decline") { Task { await s.answer(r, accept: false) } }
                                            .font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink2)
                                        Button("Accept") { Task { await s.answer(r, accept: true) } }
                                            .font(Theme.Typo.label).foregroundStyle(tint)
                                    }
                                    .buttonStyle(.plain)
                                }
                                if r.id != s.requests.last?.id { RowSeparator() }
                            }
                        }
                    }

                    if !s.sentRequests.isEmpty && q.isEmpty {
                        SectionLabel("Sent requests")
                        ListPanel {
                            ForEach(s.sentRequests) { r in
                                PersonRow(person: Person(id: r.id, name: r.name, avatar: r.avatar), sub: "Waiting for a reply") {
                                    Button("Cancel") { Task { await s.cancelRequest(r) } }
                                        .font(Theme.Typo.label).foregroundStyle(Theme.Palette.ink2).buttonStyle(.plain)
                                }
                                if r.id != s.sentRequests.last?.id { RowSeparator() }
                            }
                        }
                    }

                    if !groups.isEmpty {
                        SectionLabel("Groups")
                        ListPanel {
                            ForEach(groups) { g in
                                Button { open(g) } label: { PersonRow(person: Person(id: g.id, name: g.name, avatar: g.avatar)) }
                                    .buttonStyle(PressStyle(scale: 1))
                                if g.id != groups.last?.id { RowSeparator() }
                            }
                        }
                    }

                    SectionLabel("Friends · \(friends.count)")
                    if friends.isEmpty {
                        Text(q.isEmpty ? "Your Zalo friends appear here." : "No matches.")
                            .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                    } else {
                        ListPanel {
                            ForEach(friends) { p in
                                Button { selected = p } label: { PersonRow(person: p) }.buttonStyle(PressStyle(scale: 1))
                                if p.id != friends.last?.id { RowSeparator() }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.labelGap)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await s.loadContacts() }
            .background(Backdrop())
            .navigationTitle("Contacts")
            .searchable(text: $q)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add friend", systemImage: "person.badge.plus") { contactSheet = .addFriend }
                        Button("New group", systemImage: "person.3") { contactSheet = .newGroup }
                    } label: { Image(systemName: "plus") }
                }
            }
            .task { await s.loadContacts() }
            .sheet(item: $selected) { p in
                PersonSheet(person: p, isMe: false) { person in
                    open(Chat(id: person.id, kind: "user", name: person.name, last: "", t: Date(), avatar: person.avatar))
                }
            }
        }
        .sheet(item: $contactSheet) { which in
            Group {
                switch which {
                case .addFriend: AddFriendSheet()
                case .newGroup: NewGroupSheet { chat in if let chat { open(chat) } }
                }
            }
            .presentationCornerRadius(Theme.Radius.heroPanel)
            .presentationBackground(Theme.Palette.canvas)
        }
    }
}

enum ContactSheet: String, Identifiable {
    case addFriend, newGroup
    var id: String { rawValue }
}

/// Find someone by phone number and send a friend request.
struct AddFriendSheet: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @State var phone = ""
    @State var found: FoundUser?
    @State var note = "Hello! Let's be friends on Zalo."

    func search() { Task { found = await s.findUser(phone: phone.trimmingCharacters(in: .whitespaces)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("Add friend")
            ListPanel {
                FieldRow(symbol: "phone", title: "Phone") {
                    TextField("", text: $phone, prompt: Text("Number with country code").foregroundStyle(Theme.Palette.ink3))
                        .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                        .keyboardType(.phonePad)
                }
            }
            PrimaryCapsuleButton(title: "Find", symbol: "magnifyingglass") { search() }
            if let f = found {
                ListPanel {
                    PersonRow(person: Person(id: f.id, name: f.name, avatar: f.avatar),
                              sub: f.isFriend ? "Already friends" : f.requested ? "Request already sent" : nil)
                }
                if !f.isFriend && !f.requested {
                    ListPanel {
                        FieldRow(symbol: "text.bubble", title: "Message") {
                            TextField("", text: $note).multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                        }
                    }
                    PrimaryCapsuleButton(title: "Send request", symbol: "person.badge.plus") {
                        Task { await s.sendFriendRequest(f.id, message: note); dismiss() }
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, Theme.Space.pageList)
    }
}

/// Make a group chat: a name and at least two friends.
struct NewGroupSheet: View {
    let created: (Chat?) -> Void
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @Environment(\.dismiss) var dismiss
    @State var name = ""
    @State var chosen: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
            Grabber().frame(maxWidth: .infinity)
            ScreenTitle("New group")
            ListPanel {
                FieldRow(symbol: "pencil", title: "Name") {
                    TextField("", text: $name, prompt: Text("Group name").foregroundStyle(Theme.Palette.ink3))
                        .multilineTextAlignment(.trailing).font(Theme.Typo.body).foregroundStyle(Theme.Palette.ink)
                }
            }
            ScrollView {
                ListPanel {
                    ForEach(s.friends) { p in
                        Button { if chosen.contains(p.id) { chosen.remove(p.id) } else { chosen.insert(p.id) } } label: {
                            PersonRow(person: p) {
                                Image(systemName: chosen.contains(p.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(chosen.contains(p.id) ? Theme.Palette.tint : Theme.Palette.ink3)
                            }
                        }
                        .buttonStyle(PressStyle(scale: 1))
                        if p.id != s.friends.last?.id { RowSeparator() }
                    }
                }
            }
            PrimaryCapsuleButton(title: chosen.count < 2 ? "Pick at least 2 friends" : "Create group (\(chosen.count))", symbol: "person.3") {
                guard chosen.count >= 2 else { return }
                Task { let c = await s.createGroup(name: name.trimmingCharacters(in: .whitespaces), members: Array(chosen)); created(c); dismiss() }
            }
        }
        .padding(.horizontal, Theme.Space.pageList)
        .padding(.bottom, Theme.Space.pageList)
    }
}

// MARK: - Profile

struct ProfileView: View {
    @EnvironmentObject var s: Store
    @ObservedObject var local = Local.shared
    @State var settings = false
    @State var editing = false
    var me: Person { Person(id: "me", name: s.session.name ?? "Me", avatar: s.session.avatar.flatMap(URL.init(string:))) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.panelGap) {
                    ProfileHeader(person: me, isMe: true)
                    PrimaryCapsuleButton(title: "Edit profile", symbol: "pencil") { editing = true }
                    SectionLabel("My posts")
                    if local.posts.isEmpty {
                        Text("Posts you write on the Newsfeed tab show up here. They stay on this iPhone.")
                            .font(Theme.Typo.note).foregroundStyle(Theme.Palette.ink2).padding(.horizontal, Theme.Space.labelInset)
                    } else {
                        ForEach(local.posts) { p in PostCard(post: p, name: me.name, avatar: me.avatar) }
                    }
                }
                .padding(.horizontal, Theme.Space.pageList)
                .padding(.bottom, Theme.Space.labelGap)
            }
            .background(Backdrop())
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $settings) {
                Settings().presentationCornerRadius(Theme.Radius.heroPanel).presentationBackground(Theme.Palette.canvas)
            }
            .sheet(isPresented: $editing) { PersonSheet(person: me, isMe: true, onMessage: nil) }
        }
    }
}
