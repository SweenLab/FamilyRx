import SwiftUI

struct SectionView: View {
    let store: AppStore
    let section: MedicalSection
    let edit: (MedicalSection, Record?) -> Void
    let remove: (MedicalSection, Record) -> Void
    @State private var query = ""
    @State private var selected: Int?

    private var results: [Record] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return section.items.filter { record in q.isEmpty || record.label.localizedCaseInsensitiveContains(q) || section.visibleFields.contains { field in record[field].localizedCaseInsensitiveContains(q) } }
    }
    var body: some View {
        Group {
            #if os(macOS)
            HSplitView {
                VStack(alignment: .leading, spacing: 8) {
                    header
                    TextField("Search " + section.title.lowercased(), text: $query).textFieldStyle(.roundedBorder).padding(.horizontal, 10)
                    List(selection: $selected) { rows }
                        .contextMenu(forSelectionType: Int.self) { ids in
                            if store.writable {
                                Button("New", systemImage: "plus") { edit(section, nil) }
                                if ids.count == 1, let record = results.first(where: { ids.contains($0.id) }) {
                                    Button("Edit", systemImage: "pencil") { selected = record.id; edit(section, record) }
                                    if store.canDelete {
                                        Divider()
                                        Button(role: .destructive) { selected = record.id; remove(section, record) } label: { Label("Delete", systemImage: "trash") }
                                    }
                                }
                            }
                        }
                        .listStyle(.inset)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay {
                            if results.isEmpty { emptyResults }
                        }
                }
                .frame(minWidth: 245, idealWidth: 310, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let record = section.items.first(where: { $0.id == selected }) {
                    RecordDetail(section: section, record: record, writable: store.writable,
                                 edit: { edit(section, record) }, new: { edit(section, nil) },
                                 remove: store.canDelete ? { remove(section, record) } : nil)
                        .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ContentUnavailableView("Select a record", systemImage: sectionIcon(section.key), description: Text("Choose a record to review its details."))
                        .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: section.items) { _, items in
                if let selected, !items.contains(where: { $0.id == selected }) { self.selected = nil }
            }
            #else
            List { rows }
                .searchable(text: $query, prompt: "Search " + section.title.lowercased())
                .refreshable { await store.refresh() }
                .navigationDestination(for: Int.self) { id in
                    if let currentSection = store.dashboard?.section(section.key), let record = currentSection.items.first(where: { $0.id == id }) {
                        RecordDetail(section: currentSection, record: record, writable: store.writable, edit: { edit(currentSection, record) })
                    } else { ContentUnavailableView("Record unavailable", systemImage: "exclamationmark.circle") }
                }
                .toolbar {
                    ToolbarItem { if store.writable { Button("Add", systemImage: "plus") { edit(section,nil) } } }
                }
                .overlay {
                    if results.isEmpty { emptyResults }
                }
            #endif
        }
    }

    private var emptyResults: some View {
        ContentUnavailableView(query.isEmpty ? "No entries recorded" : "No matching records", systemImage: sectionIcon(section.key))
            .allowsHitTesting(false)
    }

    @ViewBuilder private var header: some View {
        HStack {
            Text(section.title).font(.headline)
            Spacer()
            if store.writable { Button("Add", systemImage: "plus") { edit(section,nil) }.buttonStyle(.borderedProminent) }
        }.padding([.horizontal,.top],10)
    }

    @ViewBuilder private var rows: some View {
        if section.key == "medications" {
            ForEach(MedicationStatus.allCases, id: \.self) { status in
                let records = results.filter { $0.status == status }
                if !records.isEmpty {
                    Section(status.heading) { ForEach(records) { record in row(record) } }
                }
            }
        } else { ForEach(results) { record in row(record) } }
    }

    @ViewBuilder private func row(_ record: Record) -> some View {
        #if os(macOS)
        RecordRow(section: section, record: record).tag(record.id)
        #else
        NavigationLink(value: record.id) { RecordRow(section: section, record: record) }
        #endif
    }
}

struct RecordRow: View {
    let section: MedicalSection
    let record: Record
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(record.label).font(.headline)
            if section.key == "medications" {
                let details = [record["strength"].isEmpty ? "" : "Strength: " + record["strength"], record["dose"].isEmpty ? "" : "Dose: " + record["dose"], record["frequency"]].filter { !$0.isEmpty }
                if !details.isEmpty { Text(details.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                StatusBadge(status: record.status)
            } else {
                let detail = section.visibleFields.first(where: { !record[$0].isEmpty })
                if let detail { Text(record.display(detail)).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
        }.padding(.vertical, 5)
    }
}

struct StatusBadge: View {
    let status: MedicationStatus
    var body: some View {
        Label(status.rawValue, systemImage: status == .active ? "checkmark.circle.fill" : status == .held ? "pause.circle.fill" : "circle.dashed")
            .font(.caption.weight(.medium))
            .foregroundStyle(status == .active ? FamilyTheme.green : status == .held ? .orange : .secondary)
            .accessibilityLabel("Medication status: " + status.rawValue)
    }
}

struct RecordDetail: View {
    let section: MedicalSection
    let record: Record
    let writable: Bool
    let edit: () -> Void
    var new: (() -> Void)? = nil
    var remove: (() -> Void)? = nil

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            header
                .padding(18)
                .frame(maxWidth: 750, alignment: .leading)
                .frame(maxWidth: .infinity)
                .contextMenu {
                    if writable {
                        if let new { Button("New", systemImage: "plus", action: new) }
                        Button("Edit", systemImage: "pencil", action: edit)
                        if let remove {
                            Divider()
                            Button(role: .destructive, action: remove) { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            Divider()
            ScrollView { details }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding([.horizontal, .top], 18)
                details
            }
        }
        #endif
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(record.label).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
            if section.key == "medications" { StatusBadge(status: record.status) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var actions: some View {
        if writable {
            HStack(spacing: 8) {
                if let remove {
                    Button(role: .destructive, action: remove) { Label("Delete", systemImage: "trash") }
                        .buttonStyle(.bordered).tint(.red)
                        .help("Delete this record from the profile")
                }
                Button("Edit", systemImage: "pencil", action: edit).buttonStyle(.borderedProminent)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                title
                Spacer(minLength: 12)
                actions
            }
            VStack(alignment: .leading, spacing: 12) {
                title
                HStack { Spacer(); actions }
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 17) {
            if section.key == "medications", record.status == .held { Text("Regimen before hold").font(.headline).foregroundStyle(.orange) }
            Panel {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(section.visibleFields, id: \.self) { field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.fields[field] ?? field).font(.caption).foregroundStyle(.secondary)
                            Text(record.display(field).isEmpty ? "Not recorded" : record.display(field))
                                .font(.body).textSelection(.enabled)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        if field != section.visibleFields.last { Divider() }
                    }
                }
            }
            if section.key == "medications" { Text("Prescription version \(record.version)").font(.caption).foregroundStyle(.secondary) }
        }.padding(18).frame(maxWidth: 750, alignment: .leading).frame(maxWidth: .infinity)
    }
}

struct SearchView: View {
    let store: AppStore
    let edit: (MedicalSection, Record?) -> Void
    let remove: (MedicalSection, Record) -> Void
    @State private var query = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Search this profile’s records", text: $query).textFieldStyle(.roundedBorder).padding(.horizontal)
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView("Search this profile", systemImage: "magnifyingglass", description: Text("Search by medication name or recorded information."))
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:10) {
                        ForEach(store.dashboard?.visibleSections ?? []) { section in
                            let matches = section.items.filter { record in record.label.localizedCaseInsensitiveContains(query) || section.visibleFields.contains { field in record[field].localizedCaseInsensitiveContains(query) } }
                            if !matches.isEmpty {
                                Text(section.title).font(.headline)
                                ForEach(matches) { record in
                                    DisclosureGroup {
                                        #if os(macOS)
                                        RecordDetail(section: section, record: record, writable: store.writable,
                                                     edit: { edit(section, record) }, new: { edit(section, nil) },
                                                     remove: store.canDelete ? { remove(section, record) } : nil)
                                        #else
                                        RecordDetail(section: section, record: record, writable: store.writable, edit: { edit(section, record) })
                                        #endif
                                    } label: {
                                        RecordRow(section: section, record: record)
                                            #if os(macOS)
                                            .contextMenu {
                                                if store.writable {
                                                    Button("New", systemImage: "plus") { edit(section, nil) }
                                                    Button("Edit", systemImage: "pencil") { edit(section, record) }
                                                    if store.canDelete {
                                                        Divider()
                                                        Button(role: .destructive) { remove(section, record) } label: { Label("Delete", systemImage: "trash") }
                                                    }
                                                }
                                            }
                                            #endif
                                    }
                                    Divider()
                                }
                            }
                        }
                    }.padding(.horizontal)
                }
            }
        }.padding(.top,10).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
}

struct PreferencesView: View {
    let store: AppStore
    @AppStorage("appearance") private var theme = Appearance.dark.rawValue
    @State private var catalogs: [String: CatalogState] = [:]
    @State private var feedback: String?
    var body: some View {
        Form {
            Picker("Appearance", selection: $theme) { ForEach(Appearance.allCases) { Text($0.title).tag($0.rawValue) } }
            Section("Connection") {
                LabeledContent("Server", value: store.serverURL ?? "Not signed in")
                LabeledContent("Account", value: store.account?.username ?? "Not signed in")
                Text("Sign out to change the server. Sessions are kept in memory only.").font(.caption).foregroundStyle(.secondary)
            }
            if store.account != nil {
                Section("Reference catalogs") {
                    ForEach(["rxnorm","icd10cm","ndc"], id: \.self) { key in
                        LabeledContent(["rxnorm":"RxNorm","icd10cm":"ICD-10-CM","ndc":"Package NDC"][key] ?? key, value: catalogs[key].map { "\($0.state) · \($0.count.formatted())" } ?? "Not loaded")
                    }
                    Button("Refresh status") { Task { await load() } }
                    if let feedback { Text(feedback).foregroundStyle(.secondary).font(.caption) }
                }
            }
        }.navigationTitle("Settings").task { if store.account != nil { await load() } }
    }
    private func load() async {
        do { catalogs = try await store.catalogStatus(); feedback = nil }
        catch { feedback = error.localizedDescription }
    }
}
