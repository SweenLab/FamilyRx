import Foundation

public struct Account: Decodable, Equatable, Sendable {
    public let id: Int
    public let username: String
    public let role: String
    public let homeMemberID: Int?
    enum CodingKeys: String, CodingKey { case id, username, role; case homeMemberID = "home_member_id" }
}

public struct Member: Decodable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let firstName: String
    public let lastName: String
    public let relationship: String
    public let dob: String?
    public let bloodType: String?
    public let access: String
    enum CodingKeys: String, CodingKey {
        case id, relationship, dob, access
        case firstName = "first_name", lastName = "last_name", bloodType = "blood_type"
    }
    public var name: String { [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ") }
    public var writable: Bool { access == "rw" }
}

public struct Record: Decodable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let version: Int
    public let label: String
    public let catalogCode: String
    public let values: [String: String]
    private struct Key: CodingKey {
        let stringValue: String
        let intValue: Int? = nil
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(Int.self, forKey: Key(stringValue: "id")!)
        version = try c.decode(Int.self, forKey: Key(stringValue: "version")!)
        label = try c.decode(String.self, forKey: Key(stringValue: "label")!)
        catalogCode = try c.decodeIfPresent(String.self, forKey: Key(stringValue: "catalog_code")!) ?? ""
        var data: [String: String] = [:]
        for k in c.allKeys where !["id", "version", "label", "catalog_code", "member_id", "actor_id", "recorded_at"].contains(k.stringValue) {
            if let value = try? c.decode(String.self, forKey: k) { data[k.stringValue] = value }
        }
        values = data
    }
    public subscript(field: String) -> String { values[field] ?? "" }
    public var status: MedicationStatus { .init(value: self["status"]) }
    public func display(_ key: String) -> String {
        if key == "indication" || key == "reaction" { return MultiValue.decode(self[key]).joined(separator: "; ") }
        return self[key]
    }
}

public enum MedicationStatus: String, CaseIterable, Sendable {
    case active = "Active", held = "On hold", discontinued = "Discontinued", unknown = "Unknown"
    public init(value: String) { self = Self(rawValue: value) ?? .unknown }
    public var heading: String {
        switch self {
        case .active: return "Active"
        case .held: return "Temporarily held"
        case .discontinued: return "Discontinued"
        case .unknown: return "Status unknown"
        }
    }
}

public struct MedicalSection: Decodable, Identifiable, Equatable, Sendable {
    public let key: String
    public let title: String
    public let label: String
    public let fields: [String: String]
    public let items: [Record]
    public var id: String { key }
    public var visibleFields: [String] {
        let order = Self.fieldOrder[key] ?? fields.keys.sorted()
        return (order + fields.keys.filter { !order.contains($0) }.sorted())
            .filter { fields[$0] != nil && !(key == "allergies" && $0 == "status") }
    }
    private static let fieldOrder: [String: [String]] = [
        "medications": ["strength", "dose", "form", "route", "frequency", "timing", "sig", "indication", "prescriber", "pharmacy", "status", "hold", "ndc"],
        "conditions": ["status", "onset", "provider", "notes"],
        "allergies": ["classification", "reaction", "severity", "notes"],
        "history": ["when_recorded", "provider", "details"],
        "providers": ["specialty", "practice_name", "phone", "address", "notes"],
        "pharmacies": ["phone", "address", "notes"],
        "devices": ["model", "placed", "details"],
        "contacts": ["relationship", "phone", "alternate"],
        "insurance": ["plan", "member_number", "group_number", "phone"],
        "directives": ["proxy", "phone", "location", "details"],
        "notes": ["details"]
    ]
}

public struct Dashboard: Decodable, Equatable, Sendable {
    public let sections: [MedicalSection]
    public let options: [String: [String]]
    public let supportsEntryDeletion: Bool?
    enum CodingKeys: String, CodingKey {
        case sections, options
        case supportsEntryDeletion = "supports_entry_deletion"
    }
    public var visibleSections: [MedicalSection] {
        sections.filter { !["precautions", "accessibility", "hospitals"].contains($0.key) }
    }
    public func section(_ key: String) -> MedicalSection? { visibleSections.first { $0.key == key } }
}

public struct CatalogResult: Decodable, Equatable, Sendable, Identifiable {
    public let code: String
    public let label: String
    public let forms: [CatalogForm]?
    public let route: String?
    public var id: String { code + "|" + label }
}
public struct CatalogForm: Decodable, Equatable, Sendable, Identifiable {
    public let code: String
    public let label: String
    public let strength: String?
    public let route: String?
    public var id: String { code }
}

/// Editor-only provenance. Catalog data is a suggestion, never a prescription.
/// Replace or remove a previous automatic value; preserve recorded/manual values.
public struct MedicationRouteSelection: Equatable, Sendable {
    public static let choices = ["Oral", "Injection — unspecified", "Subcutaneous injection",
        "Intramuscular injection", "Intravenous", "Inhalation", "Topical", "Transdermal",
        "Sublingual", "Buccal", "Intranasal", "Ophthalmic (eye)", "Otic (ear)", "Rectal",
        "Vaginal", "Feeding tube", "Intradermal"]

    public private(set) var suggestion: String?
    public private(set) var automatic: String?
    public init() {}

    public mutating func selectCatalogRoute(_ route: String?, current: String) -> String {
        suggestion = route.flatMap { Self.choices.contains($0) ? $0 : nil }
        if current.isEmpty || current == automatic {
            automatic = suggestion
            return suggestion ?? ""
        }
        automatic = nil
        return current
    }

    public mutating func manualOverride() { automatic = nil }
    public mutating func useSuggestion(current: String) -> String {
        guard let suggestion else { return current }
        automatic = suggestion
        return suggestion
    }
}
public struct CatalogState: Decodable, Equatable, Sendable {
    public let state: String
    public let count: Int
}
public struct SaveResult: Decodable, Equatable, Sendable { public let id: Int; public let version: Int }
public struct DeleteResult: Decodable, Equatable, Sendable { public let id: Int; public let version: Int; public let deleted: Bool }

public struct EntryDraft: Codable, Equatable, Sendable {
    public var label: String
    public var catalogCode: String
    public var fields: [String: String]
    public let id: Int?
    public let version: Int?
    enum CodingKeys: String, CodingKey { case label, fields, id, version; case catalogCode = "catalog_code" }
    public init(section: MedicalSection, record: Record? = nil) {
        label = record?.label ?? ""
        catalogCode = record?.catalogCode ?? ""
        id = record?.id
        version = record?.version
        // The server replaces the entire record. Preserve all declared values, even hidden fields.
        fields = Dictionary(uniqueKeysWithValues: section.fields.keys.map { ($0, record?[$0] ?? "") })
        if record == nil && ["medications", "conditions"].contains(section.key) && fields["status"] != nil { fields["status"] = "Active" }
    }
    public var valid: Bool { !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && label.count <= 500 && catalogCode.count <= 50 && fields.values.allSatisfy { $0.count <= 8000 } }
    public var isLiquid: Bool {
        (label + " " + (fields["form"] ?? "")).range(of: #"\b(solution|suspension|syrup|elixir|liquid|drops)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

public enum MultiValue {
    public static func decode(_ value: String) -> [String] {
        guard !value.isEmpty else { return [] }
        if let data = value.data(using: .utf8), let array = try? JSONDecoder().decode([String].self, from: data) {
            return array.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        }
        return [value]
    }
    public static func encode(_ values: [String]) -> String {
        if values.count <= 1 { return values.first ?? "" }
        return (try? JSONEncoder().encode(values)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}
