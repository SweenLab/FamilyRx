import SwiftUI

struct RecordEditor: View {
    let store: AppStore
    let route: EditorRoute
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EntryDraft
    @State private var saving = false
    @State private var error: String?
    @State private var discard = false
    @State private var nameQuery = ""
    @State private var ndcQuery = ""
    @State private var suggestions: [CatalogResult] = []
    @State private var ndcResults: [CatalogResult] = []
    @State private var forms: [CatalogForm] = []
    @State private var catalogError: String?
    @State private var conflict = false

    init(store: AppStore, route: EditorRoute) {
        self.store = store; self.route = route
        _draft = State(initialValue: EntryDraft(section: route.section, record: route.record))
    }

    private var isMedication: Bool { route.section.key == "medications" }
    private var catalogKind: String? { isMedication ? "rxnorm" : route.section.key == "conditions" ? "icd10cm" : nil }
    private var dirty: Bool { draft != EntryDraft(section: route.section, record: route.record) }
    private var activeContext: Bool { store.sessionID == route.session && store.selectedID == route.memberID }

    var body: some View {
        NavigationStack {
            Form {
                Section(route.section.label) {
                    TextField(route.section.label, text: Binding(get: { draft.label }, set: { value in
                        draft.label = value; draft.catalogCode = ""; forms = []; suggestions = []; nameQuery = value
                    }))
                    if catalogKind != nil {
                        if !suggestions.isEmpty { ForEach(suggestions) { suggestion in
                            Button { choose(suggestion) } label: { VStack(alignment: .leading) { Text(suggestion.label); if !suggestion.code.isEmpty { Text(suggestion.code).font(.caption).foregroundStyle(.secondary) } } }
                        } }
                        Text("Search the server catalog or enter a name manually.").font(.caption).foregroundStyle(.secondary)
                        if let catalogError { Text(catalogError).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Section(isMedication ? "Prescription" : "Record information") {
                    ForEach(route.section.visibleFields.filter { $0 != "ndc" }, id: \.self) { field in fieldView(field) }
                }
                if isMedication, route.section.fields["ndc"] != nil {
                    Section("Package NDC") {
                        TextField("Package NDC", text: Binding(get: { draft.fields["ndc"] ?? "" }, set: { draft.fields["ndc"] = $0; ndcQuery = $0 }))
                        ForEach(ndcResults) { item in
                            Button("\(item.label) · \(item.code)") { draft.fields["ndc"] = item.code; ndcQuery = ""; ndcResults = [] }
                        }
                    }
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                        if conflict {
                            Button("Refresh latest records") { Task { await store.refresh() } }
                            Text("Your unsaved draft is retained here. Reopen the latest record before saving a new version.").font(.caption)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(route.record == nil ? "Add " + route.section.label.lowercased() : "Edit record")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if dirty { discard = true } else { dismiss() } }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.fontWeight(.semibold)
                        .disabled(saving || !draft.valid || !activeContext || !store.writable || conflict)
                }
            }
            .interactiveDismissDisabled(dirty || saving)
            .confirmationDialog("Discard unsaved changes?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .task(id: nameQuery) {
                guard let kind = catalogKind, nameQuery.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else { suggestions = []; return }
                do {
                    try await Task.sleep(for: .milliseconds(240))
                    let result = try await store.search(kind: kind, query: nameQuery, profileID: route.memberID, session: route.session)
                    try Task.checkCancellation(); suggestions = result; catalogError = nil
                } catch is CancellationError {} catch { suggestions = []; catalogError = "Catalog unavailable. Manual entry is available." }
            }
            .task(id: ndcQuery) {
                guard ndcQuery.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else { ndcResults = []; return }
                do {
                    try await Task.sleep(for: .milliseconds(240))
                    let result = try await store.search(kind: "ndc", query: ndcQuery, profileID: route.memberID, session: route.session)
                    try Task.checkCancellation(); ndcResults = result
                } catch is CancellationError {} catch { ndcResults = [] }
            }
        }
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { draft.fields[key] ?? "" }, set: { draft.fields[key] = $0 })
    }

    @ViewBuilder private func fieldView(_ field: String) -> some View {
        let title = route.section.fields[field] ?? field
        let current = draft.fields[field] ?? ""
        if field == "indication" && isMedication {
            let values = MultiValue.decode(current)
            let choices = Array(Set((route.dashboard.section("conditions")?.items.map(\.label) ?? []) + values)).sorted()
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.medium))
                if choices.isEmpty { Text("No conditions recorded for this profile.").font(.caption).foregroundStyle(.secondary) }
                ForEach(choices, id: \.self) { choice in
                    Toggle(choice, isOn: Binding(get: { MultiValue.decode(draft.fields[field] ?? "").contains(choice) }, set: { on in
                        var list = MultiValue.decode(draft.fields[field] ?? "")
                        if on && !list.contains(choice) { list.append(choice) } else if !on { list.removeAll { $0 == choice } }
                        draft.fields[field] = MultiValue.encode(list)
                    }))
                }
            }
        } else if ["prescriber","provider","pharmacy"].contains(field), (isMedication || route.section.key == "conditions") {
            let key = field == "pharmacy" ? "pharmacies" : "providers"
            let choices = Array(Set((route.dashboard.section(key)?.items.map(\.label) ?? []) + (current.isEmpty ? [] : [current]))).sorted()
            Picker(title, selection: binding(field)) { Text("Not recorded").tag(""); ForEach(choices, id: \.self) { Text($0).tag($0) } }
        } else if field == "form", isMedication, !forms.isEmpty {
            VStack(alignment: .leading) {
                TextField(title, text: binding(field))
                ForEach(forms) { form in
                    Button([form.label,form.strength ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")) {
                        // Explicit user selection of catalog strength/form; never infer the prescribed dose.
                        draft.fields["form"] = form.label
                        draft.fields["strength"] = form.strength ?? ""
                        draft.catalogCode = form.code
                    }
                }
            }
        } else if let options = route.dashboard.options[title] {
            let allowed = options.filter { !(route.section.key == "allergies" && ["classification","severity"].contains(field) && $0 == "Unknown" && current != "Unknown") }
            let choices = allowed + ((!current.isEmpty && !allowed.contains(current)) ? [current] : [])
            Picker(title, selection: binding(field)) { Text("Not recorded").tag(""); ForEach(choices, id: \.self) { Text($0).tag($0) } }
        } else if field == "timing" && isMedication {
            let values = current.isEmpty ? [] : current.components(separatedBy: "; ")
            let standard = ["Morning","Noon","Afternoon","Evening","Bedtime","Before meals","With meals","After meals","On an empty stomach"]
            VStack(alignment: .leading,spacing: 6) {
                Text(title).font(.subheadline.weight(.medium))
                ForEach(standard + values.filter { !standard.contains($0) }, id: \.self) { choice in
                    Toggle(choice, isOn: Binding(get: { (draft.fields[field] ?? "").components(separatedBy: "; ").contains(choice) }, set: { on in
                        var items = (draft.fields[field] ?? "").components(separatedBy: "; ").filter { !$0.isEmpty }
                        if on && !items.contains(choice) { items.append(choice) } else if !on { items.removeAll { $0 == choice } }
                        draft.fields[field] = items.joined(separator: "; ")
                    }))
                }
            }
        } else if ["sig","notes","details","hold","indication","reaction"].contains(field) {
            TextField(title, text: binding(field), axis: .vertical).lineLimit(2...7)
        } else {
            TextField(field == "dose" && draft.isLiquid ? "Prescribed volume (mL)" : title, text: binding(field))
        }
    }

    private func choose(_ result: CatalogResult) {
        draft.label = result.label; draft.catalogCode = result.code
        forms = result.forms ?? []; suggestions = []; nameQuery = ""
        if isMedication { draft.fields["form"] = ""; draft.fields["strength"] = "" }
    }

    private func save() async {
        saving = true; error = nil
        defer { saving = false }
        do {
            if try await store.save(draft, section: route.section.key, profileID: route.memberID, session: route.session) { dismiss() }
        } catch let failure {
            conflict = failure as? APIError == .conflict || failure as? APIError == .saveUnconfirmed
            error = failure.localizedDescription
        }
    }
}
