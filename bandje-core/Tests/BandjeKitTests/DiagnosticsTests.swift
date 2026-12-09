// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import BandjeKit

@Suite(.serialized) struct DiagnosticsTests {
    let dir = FileManager.default.temporaryDirectory.appending(path: "diagnostics-\(UUID().uuidString)")

    @Test func logsLinesAndReportsWithHeader() throws {
        let file = dir.appending(path: "diagnostics.log")
        Diagnostics.configure(file: file)
        Diagnostics.log("launch 1.2.0", now: Date(timeIntervalSince1970: 0))
        Diagnostics.log("two\nlines", now: Date(timeIntervalSince1970: 60))
        let report = Diagnostics.report(header: ["privacy", "version 1.2.0"])
        #expect(report == "privacy\nversion 1.2.0\n\n1970-01-01T00:00:00Z launch 1.2.0\n1970-01-01T00:01:00Z two lines\n")
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func rollsOverAndKeepsBothParts() throws {
        let file = dir.appending(path: "diagnostics.log")
        Diagnostics.configure(file: file)
        let long = String(repeating: "x", count: 1_000)
        for i in 0...(Diagnostics.maxBytes / 1_000 + 2) { Diagnostics.log("\(i) \(long)") }
        #expect(FileManager.default.fileExists(atPath: file.path + ".1"))
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        #expect(size < Diagnostics.maxBytes)
        let report = Diagnostics.report(header: [])
        #expect(report.contains(" 0 x"))  // the oldest line, in the rolled-over part
        #expect(report.hasSuffix("x\n"))
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func codeLeavesOutTheDescription() {
        let error = NSError(domain: "NSCocoaErrorDomain", code: 4,
                            userInfo: [NSLocalizedDescriptionKey: "“Interview Anna” couldn’t be moved."])
        #expect(Diagnostics.code(error) == "NSCocoaErrorDomain 4")
    }
}
