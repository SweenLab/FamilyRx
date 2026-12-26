import SwiftUI

struct EditorRoute: Identifiable {
    let id = UUID()
    let memberID: Int
    let session: UUID
    let section: MedicalSection
    let record: Record?
    let dashboard: Dashboard
}

private struct DeleteRoute {
    let memberID: Int
    let memberName: String
    let session: UUID
    let section: String
    let record: Record
}

struct AppShell: View {
    let store: AppStore
    @State private var page: String? = "overview"
    @State private var tab = "overview"
    @State private var morePath: [String] = []
    @State private var editor: EditorRoute?
    @State private var emergency = false
    @State private var pendingDeletion: DeleteRoute?
    @State private var confirmDeletion = false

    var body: some View {
        Group {
            #if os(macOS)
            NavigationSplitView {
                VStack(alignment: .leading, spacing: 12) {
                    ProfilePicker(store: store).padding(.horizontal, 12).padding(.top, 10)
                    List(selection: $page) {
                        Label("Overview", systemImage: "square.grid.2x2").tag("overview")
                        ForEach(store.dashboard?.visibleSections ?? []) { section in
                            Label(section.title, systemImage: sectionIcon(section.key)).tag(section.key)
                        }
                        Label("Search", systemImage: "magnifyingglass").tag("search")
                    }.listStyle(.sidebar)
                    Button("Emergency summary", systemImage: "cross.case") { emergency = true }
                        .buttonStyle(.borderless).padding(.horizontal, 14).disabled(store.dashboard == nil)
                    Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") { Task { await store.signOut() } }
                        .buttonStyle(.borderless).padding([.horizontal, .bottom], 14)
                }.navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
            } detail: {
                VStack(spacing: 0) {
                    statusBanner
                    if store.dashboard == nil { unavailable }
                    else if page == "overview" { OverviewView(store: store, open: { page = $0 }, add: startEditor, emergency: { emergency = true }) }
                    else if page == "search" { SearchView(store: store, edit: startEditor, remove: requestDeletion) }
                    else if let key = page, let section = store.dashboard?.section(key) {
                        SectionView(store: store, section: section, edit: startEditor, remove: requestDeletion).id("\(store.selectedID ?? 0):\(key)")
                    } else { ContentUnavailableView("Select a section", systemImage: "sidebar.left") }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .navigationTitle(page == "overview" ? "Overview" : (store.dashboard?.section(page ?? "")?.title ?? "Search"))
                .toolbar {
                    ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } }.disabled(store.refreshing) }
                }
            }
            #else
            TabView(selection: $tab) {
                NavigationStack {
                    profileContent {
                        OverviewView(store: store, open: { key in
                            if key == "medications" { tab = "medications" }
                            else if key == "search" { tab = "search" }
                            else { morePath = [key]; tab = "more" }
                        }, add: startEditor, emergency: { emergency = true })
                    }.navigationTitle("FamilyRx")
                }.tabItem { Label("Overview", systemImage: "square.grid.2x2") }.tag("overview")
                NavigationStack {
                    profileContent {
                        if let section = store.dashboard?.section("medications") { SectionView(store: store, section: section, edit: startEditor, remove: requestDeletion) }
                    }.navigationTitle("Medications")
                }.id(store.selectedID).tabItem { Label("Medications", systemImage: "pills") }.tag("medications")
                NavigationStack {
                    profileContent { SearchView(store: store, edit: startEditor, remove: requestDeletion) }.navigationTitle("Search")
                }.id(store.selectedID).tabItem { Label("Search", systemImage: "magnifyingglass") }.tag("search")
                NavigationStack(path: $morePath) {
                    VStack(spacing: 0) {
                        ProfilePicker(store: store).padding([.horizontal, .top])
                        statusBanner
                        List {
                            Section("Medical records") {
                                ForEach((store.dashboard?.visibleSections ?? []).filter { $0.key != "medications" }) { s in
                                    NavigationLink(value: s.key) { Label(s.title, systemImage: sectionIcon(s.key)) }
                                }
                            }
                            Section("Account") {
                                NavigationLink { PreferencesView(store: store) } label: { Label("Settings", systemImage: "gearshape") }
                                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") { Task { await store.signOut() } }
                            }
                        }.navigationDestination(for: String.self) { key in
                            if let section = store.dashboard?.section(key) { SectionView(store: store, section: section, edit: startEditor, remove: requestDeletion).navigationTitle(section.title) }
                        }
                        .refreshable { await store.refresh() }
                    }
                    .navigationTitle("More")
                }.id(store.selectedID).tabItem { Label("More", systemImage: "ellipsis.circle") }.tag("more")
            }
            #endif
        }
        .sheet(item: $editor) { route in
            RecordEditor(store: store, route: route)
                #if os(macOS)
                .frame(minWidth: 520, idealWidth: 620, minHeight: 540, idealHeight: 690)
                #endif
        }
        .sheet(isPresented: $emergency) {
            NavigationStack {
                EmergencyView(store: store)
                    .navigationTitle("Emergency summary")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { emergency = false } } }
            }
            #if os(macOS)
            .frame(minWidth: 550, minHeight: 580)
            #endif
        }
        .onChange(of: store.selectedID) { _, _ in editor = nil; emergency = false; page = "overview"; morePath = []; confirmDeletion = false; pendingDeletion = nil }
        .onChange(of: store.sessionID) { _, _ in editor = nil; emergency = false; confirmDeletion = false; pendingDeletion = nil }
        .alert("Delete record?", isPresented: $confirmDeletion, presenting: pendingDeletion) { target in
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
            Button("Delete", role: .destructive) {
                pendingDeletion = nil
                Task { await store.delete(section: target.section, record: target.record, profileID: target.memberID, session: target.session) }
            }
        } message: { target in
            Text("Remove “\(target.record.label)” from \(target.memberName)’s records? Its previous versions will be retained on the server." + (target.section == "medications" ? " To record a medication as discontinued instead, cancel and edit its status." : ""))
        }
        #if os(macOS)
        .alert("Protected sign-in", isPresented: Binding(
            get: { store.deviceSignInNotice != nil },
            set: { if !$0 { store.deviceSignInNotice = nil } }
        )) {
            Button("OK") { store.deviceSignInNotice = nil }
        } message: {
            Text(store.deviceSignInNotice ?? "")
        }
        #endif
    }

    @ViewBuilder private func profileContent<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            ProfilePicker(store: store).padding([.horizontal, .top])
            statusBanner
            if store.dashboard == nil { unavailable } else { content() }
        }.toolbar {
            ToolbarItem { Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } }.disabled(store.refreshing) }
        }
    }

    @ViewBuilder private var statusBanner: some View {
        if let notice = store.notice {
            HStack(alignment: .top) {
                Image(systemName: "exclamationmark.circle")
                Text(notice).font(.footnote)
                Spacer()
                Button("Retry") { Task { await store.refresh() } }.disabled(store.refreshing)
            }.padding(10).background(.orange.opacity(0.12))
        }
    }

    @ViewBuilder private var unavailable: some View {
        if store.refreshing { ProgressView("Loading profile…").frame(maxWidth: .infinity,maxHeight:.infinity) }
        else { ContentUnavailableView(store.members.isEmpty ? "No accessible profiles" : "Profile unavailable", systemImage: "person.crop.circle.badge.questionmark", description: Text("Refresh or choose an authorized profile.")) }
    }

    private func requestDeletion(_ section: MedicalSection, _ record: Record) {
        guard store.canDelete, let member = store.selected else { return }
        pendingDeletion = DeleteRoute(memberID: member.id, memberName: member.name, session: store.sessionID, section: section.key, record: record)
        confirmDeletion = true
    }

    private func startEditor(_ section: MedicalSection, _ record: Record?) {
        guard store.writable, let id = store.selectedID, let dashboard = store.dashboard else { return }
        editor = EditorRoute(memberID: id, session: store.sessionID, section: section, record: record, dashboard: dashboard)
    }
}

struct ProfilePicker: View {
    let store: AppStore
    var body: some View {
        Menu {
            ForEach(store.members) { member in
                Button {
                    Task { await store.select(member.id) }
                } label: {
                    if member.id == store.selectedID { Label(member.name, systemImage: "checkmark") }
                    else { Text(member.name) }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.fill").font(.system(size: 33)).foregroundStyle(FamilyTheme.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.selected?.name ?? "Select profile").font(.headline)
                    Text(store.selected?.writable == true ? "Read and write" : "Read only").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
            }.padding(10)
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        #endif
        .disabled(store.members.count < 2)
    }
}

func sectionIcon(_ key: String) -> String {
    switch key {
    case "medications": return "pills"
    case "conditions": return "heart.text.clipboard"
    case "allergies": return "exclamationmark.shield"
    case "contacts": return "phone"
    case "history": return "cross.case"
    case "providers": return "stethoscope"
    case "pharmacies": return "cross.vial"
    case "devices": return "waveform.path.ecg"
    case "insurance": return "creditcard"
    case "directives": return "doc.text"
    default: return "note.text"
    }
}
