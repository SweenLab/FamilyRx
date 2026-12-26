import Foundation
import XCTest
@testable import FamilyRxCore

final class CoreTests: XCTestCase {
    func testServerValidation() throws {
        XCTAssertEqual(try ServerAddress(" HTTPS://EXAMPLE.invalid:443/ ").origin, "https://example.invalid")
        for input in ["http://example.invalid", "https://u:p@example.invalid", "https://example.invalid/sub", "https://example.invalid?x=1", "https://example.invalid#fragment", "example.invalid"] {
            XCTAssertThrowsError(try ServerAddress(input))
        }
    }

    private func section() throws -> MedicalSection {
        try JSONDecoder().decode(MedicalSection.self, from: Data(#"""
        {"key":"medications","title":"Medications","label":"Medication name","fields":{"strength":"Strength","dose":"Dose","form":"Form","status":"Status","sig":"Instructions","timing":"Timing","indication":"Indication","ndc":"Package NDC","future_field":"Future field"},"items":[{"id":1,"member_id":7,"version":2,"label":"Example","catalog_code":"00123","recorded_at":123,"actor_id":9,"strength":"25 mg","dose":"1/2","form":"Tablet","status":"On hold","sig":"Recorded instructions","timing":"Morning; Evening","indication":"[\"Condition; punctuation\",\"Second\"]","ndc":"00123-0000","future_field":"keep this"}]}
        """#.utf8))
    }
    func testCompleteVersionedSaveAndStringIdentifiers() throws {
        let s = try section(), r = try XCTUnwrap(s.items.first)
        var d = EntryDraft(section: s, record: r)
        d.fields["status"] = "Active"
        XCTAssertEqual(d.fields["future_field"], "keep this")
        XCTAssertEqual(d.fields["dose"], "1/2")
        XCTAssertEqual(d.fields["sig"], "Recorded instructions")
        XCTAssertEqual(d.catalogCode, "00123")
        XCTAssertEqual(d.id, 1)
        XCTAssertEqual(d.version, 2)
        XCTAssertEqual(d.fields["ndc"], "00123-0000")
        XCTAssertEqual(r.display("indication"), "Condition; punctuation; Second")
        XCTAssertEqual(r.status, .held)
        XCTAssertEqual(EntryDraft(section: s).fields["status"], "Active")
    }
    func testLegacyAndStructuredMultiselect() {
        let original = ["Condition; A","Condition, B"]
        XCTAssertEqual(MultiValue.decode(MultiValue.encode(original)), original)
        XCTAssertEqual(MultiValue.decode("Legacy; text"), ["Legacy; text"])
        XCTAssertEqual(MultiValue.encode([]), "")
        XCTAssertEqual(MultiValue.encode(["Only"]), "Only")
        XCTAssertEqual(MedicationStatus(value: ""), .unknown)
    }
    func testHiddenSectionsAndAllergyStatus() throws {
        let dash = try JSONDecoder().decode(Dashboard.self, from: Data(#"""
        {"sections":[{"key":"precautions","title":"Precautions","label":"Name","fields":{},"items":[]},{"key":"allergies","title":"Allergies","label":"Allergen","fields":{"status":"Status","reaction":"Reaction"},"items":[]}],"options":{}}
        """#.utf8))
        XCTAssertNil(dash.section("precautions"))
        XCTAssertEqual(dash.section("allergies")?.visibleFields, ["reaction"])
    }
    func testRouteMetadataIsOptionalAndManualRoutesArePreserved() throws {
        let results = try JSONDecoder().decode([CatalogResult].self, from: Data(#"""
        [{"code":"","label":"Synthetic oral group","forms":[{"code":"001","label":"Tablet","strength":"5 mg","route":"Oral"},{"code":"002","label":"Capsule","strength":"10 mg"}]},
         {"code":"003","label":"Synthetic nasal product","route":"Intranasal"},
         {"code":"004","label":"Synthetic legacy product"}]
        """#.utf8))
        XCTAssertNil(results[0].route)
        XCTAssertEqual(results[0].forms?[0].route, "Oral")
        XCTAssertNil(results[0].forms?[1].route)
        XCTAssertEqual(results[1].route, "Intranasal")
        XCTAssertNil(results[2].route)
        var selection = MedicationRouteSelection()
        XCTAssertEqual(selection.selectCatalogRoute(results[0].forms?[0].route, current: ""), "Oral")
        XCTAssertEqual(selection.selectCatalogRoute(results[1].route, current: "Oral"), "Intranasal")
        XCTAssertEqual(selection.selectCatalogRoute(nil, current: "Intranasal"), "")
        XCTAssertNil(selection.automatic)
        XCTAssertEqual(selection.selectCatalogRoute("Oral", current: "Manual route"), "Manual route")
        XCTAssertEqual(selection.suggestion, "Oral")
        XCTAssertEqual(selection.useSuggestion(current: "Manual route"), "Oral")
        selection.manualOverride()
        XCTAssertEqual(selection.selectCatalogRoute("Intranasal", current: "Oral"), "Oral")
        XCTAssertEqual(selection.selectCatalogRoute(nil, current: "Oral"), "Oral")
        XCTAssertEqual(selection.selectCatalogRoute("Unsupported route", current: ""), "")
        XCTAssertNil(selection.suggestion)
    }
    func testDeletionCapabilityIsBackwardCompatible() throws {
        let legacy = try JSONDecoder().decode(Dashboard.self, from: Data(#"{"sections":[],"options":{}}"#.utf8))
        let supported = try JSONDecoder().decode(Dashboard.self, from: Data(#"{"sections":[],"options":{},"supports_entry_deletion":true}"#.utf8))
        XCTAssertNil(legacy.supportsEntryDeletion)
        XCTAssertEqual(supported.supportsEntryDeletion, true)
    }
    func testVersionedDeleteRequestAndResponse() async throws {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [FixtureProtocol.self]
        let client = APIClient(server: try ServerAddress("https://fixture.invalid"), configuration: cfg)
        defer { client.invalidate() }
        FixtureProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://fixture.invalid/api/v1/members/7/dashboard/medications/delete")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Origin"), "https://fixture.invalid")
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-FamilyRx-Request"), "1")
            return (200, #"{"id":1,"version":2,"deleted":true}"#)
        }
        let result = try await client.delete(memberID: 7, section: "medications", recordID: 1, version: 2)
        XCTAssertTrue(result.deleted)
        FixtureProtocol.handler = { _ in (409, #"{"detail":"stale"}"#) }
        do {
            _ = try await client.delete(memberID: 7, section: "medications", recordID: 1, version: 2)
            XCTFail("Expected conflict")
        } catch { XCTAssertEqual(error as? APIError, .conflict) }
        FixtureProtocol.handler = { _ in (200, #"{"id":99,"version":2,"deleted":true}"#) }
        do {
            _ = try await client.delete(memberID: 7, section: "medications", recordID: 1, version: 2)
            XCTFail("Expected mismatched confirmation")
        } catch { XCTAssertEqual(error as? APIError, .invalidResponse) }
    }
    func testOriginHeaderAndConflictMapping() async throws {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [FixtureProtocol.self]
        let client = APIClient(server: try ServerAddress("https://fixture.invalid"), configuration: cfg)
        FixtureProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString,"https://fixture.invalid/api/v1/auth/login")
            XCTAssertEqual(request.httpMethod,"POST")
            XCTAssertEqual(request.value(forHTTPHeaderField:"Origin"), "https://fixture.invalid")
            XCTAssertEqual(request.value(forHTTPHeaderField:"X-FamilyRx-Request"), "1")
            return (200, #"{"username":"fixture"}"#)
        }
        try await client.login(username:"fixture",password:"synthetic-only")
        FixtureProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString,"https://fixture.invalid/api/v1/members/7/dashboard/medications")
            return (409, #"{"detail":"stale"}"#)
        }
        do {
            let s = try section()
            _ = try await client.save(memberID: 7, section: "medications", draft: .init(section: s, record: s.items[0]))
            XCTFail("Expected conflict")
        } catch { XCTAssertEqual(error as? APIError,.conflict) }
        client.invalidate()
    }
}
private final class FixtureProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int,String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let (status,body) = Self.handler?(request), let url = request.url else { return }
        let response = HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:["Content-Type":"application/json"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
