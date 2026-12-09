import Foundation
import Testing
@testable import Bandje

/// pro.revoked (docs/pro-sharing.md); the StoreKit side is tested by hand.
@Suite struct ProStatusTests {
    @Test func recordsOnlyRevokedProducts() {
        let date = Date()
        #expect(ProStatusFiles.recordsRevocation(productID: "com.neurendal.bandje.unlimited", revocationDate: date))
        #expect(ProStatusFiles.recordsRevocation(productID: "com.neurendal.bandje.dictation", revocationDate: date))
        #expect(!ProStatusFiles.recordsRevocation(productID: "com.neurendal.bandje.unlimited", revocationDate: nil))
        #expect(!ProStatusFiles.recordsRevocation(productID: "com.example.other", revocationDate: date))
    }

    @Test func writesTheJWSAsOneLine() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bandje-revoked-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(ProStatusFiles.revoked == "pro.revoked")
        #expect(ProStatusFiles.proof == "pro.jws")
        try ProStatusFiles.write("aaa.bbb.ccc", named: ProStatusFiles.revoked, in: dir)
        let data = try Data(contentsOf: dir.appendingPathComponent("pro.revoked"))
        #expect(String(decoding: data, as: UTF8.self) == "aaa.bbb.ccc")
        try ProStatusFiles.write("ddd.eee.fff", named: ProStatusFiles.revoked, in: dir)
        #expect(try String(contentsOf: dir.appendingPathComponent("pro.revoked"), encoding: .utf8) == "ddd.eee.fff")
    }

    @Test func differsOnlyForOtherContent() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bandje-revoked-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(ProStatusFiles.differs("aaa.bbb.ccc", named: ProStatusFiles.revoked, in: dir))
        try ProStatusFiles.write("aaa.bbb.ccc", named: ProStatusFiles.revoked, in: dir)
        #expect(!ProStatusFiles.differs("aaa.bbb.ccc", named: ProStatusFiles.revoked, in: dir))
        #expect(ProStatusFiles.differs("ddd.eee.fff", named: ProStatusFiles.revoked, in: dir))
    }

    @Test func neverAnOlderRevocation() {
        let now = Date()
        #expect(ProStatusFiles.replacesRevocation(now, last: nil))
        #expect(ProStatusFiles.replacesRevocation(now, last: now))
        #expect(ProStatusFiles.replacesRevocation(now, last: now.addingTimeInterval(-60)))
        #expect(!ProStatusFiles.replacesRevocation(now.addingTimeInterval(-60), last: now))
    }
}
