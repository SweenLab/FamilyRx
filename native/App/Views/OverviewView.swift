import SwiftUI

struct OverviewView: View {
    let store: AppStore
    let open: (String) -> Void
    let add: (MedicalSection, Record?) -> Void
    let emergency: () -> Void
    private let keys = ["medications", "allergies", "conditions", "contacts"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                if let member = store.selected {
                    Text(member.name).font(.largeTitle.bold())
                    HStack(spacing: 9) {
                        if let dob = member.dob, !dob.isEmpty { Text("DOB: " + dob) }
                        if let blood = member.bloodType, !blood.isEmpty { Text("Blood type: " + blood) }
                    }.foregroundStyle(.secondary).font(.subheadline)
                }
                Button(action: emergency) {
                    Label("Emergency summary", systemImage: "cross.case").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                }.buttonStyle(.bordered).disabled(store.dashboard == nil)
                if store.writable, let med = store.dashboard?.section("medications") {
                    Button("Add medication", systemImage: "plus") { add(med,nil) }.buttonStyle(.borderedProminent)
                }
                Text("Medical overview").font(.title2.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 12)], spacing: 12) {
                    ForEach(keys, id: \.self) { key in
                        if let section = store.dashboard?.section(key) {
                            Button { open(key) } label: {
                                Panel {
                                    VStack(alignment:.leading,spacing:9) {
                                        Image(systemName: sectionIcon(key)).font(.title2).foregroundStyle(FamilyTheme.orange)
                                        Text(section.title).font(.subheadline.weight(.medium))
                                        Text("\(count(section))").font(.system(size: 32, weight: .semibold, design: .rounded))
                                        Text("Recorded").font(.caption).foregroundStyle(.secondary)
                                    }.foregroundStyle(.primary)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(18).frame(maxWidth: 840, alignment: .leading).frame(maxWidth: .infinity)
        }.refreshable { await store.refresh() }
    }

    private func count(_ section: MedicalSection) -> Int {
        section.key == "medications" ? section.items.filter { $0.status != .discontinued }.count : section.items.count
    }
}

struct EmergencyView: View {
    let store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                Text(store.selected?.name ?? "Profile unavailable").font(.largeTitle.bold())
                if let member = store.selected {
                    if let dob = member.dob, !dob.isEmpty { Text("DOB: " + dob) }
                    if let blood = member.bloodType, !blood.isEmpty { Text("Blood type: " + blood) }
                }
                if store.stale { Label("Connection unavailable. Displayed records may be out of date.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.footnote) }
                Text("User-maintained reference. Review recorded information for accuracy. Missing entries do not establish a negative finding.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(["allergies","medications","conditions","devices","contacts"], id: \.self) { key in
                    if let section = store.dashboard?.section(key) {
                        Panel {
                            VStack(alignment:.leading,spacing:10) {
                                Label(section.title, systemImage: sectionIcon(key)).font(.title3.bold())
                                if key == "medications" {
                                    ForEach([MedicationStatus.active,.held,.unknown], id: \.self) { status in
                                        let records = section.items.filter { $0.status == status }
                                        if !records.isEmpty {
                                            Text(status.heading).font(.subheadline.bold())
                                            ForEach(records) { record in
                                                Text(record.label).font(.headline)
                                                if status == .held { Text("On hold").foregroundStyle(.orange); Text("Regimen before hold").font(.caption.weight(.semibold)) }
                                                ForEach(["strength","dose","route","frequency","timing","sig","hold"], id: \.self) { field in
                                                    if !record[field].isEmpty { LabeledContent(section.fields[field] ?? field, value: record[field]) }
                                                }
                                                Divider()
                                            }
                                        }
                                    }
                                    if section.items.allSatisfy({ $0.status == .discontinued }) { Text("No current entries recorded.").foregroundStyle(.secondary) }
                                } else if section.items.isEmpty {
                                    Text("No entries recorded.").foregroundStyle(.secondary)
                                } else {
                                    ForEach(section.items) { record in
                                        Text(record.label).font(.headline)
                                        ForEach(section.visibleFields, id: \.self) { field in
                                            if !record[field].isEmpty { LabeledContent(section.fields[field] ?? field, value: record.display(field)) }
                                        }
                                        Divider()
                                    }
                                }
                            }
                        }
                    }
                }
            }.padding(20)
        }
    }
}
