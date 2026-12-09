// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import BandjeKit

@Suite("CloudTexts: fetch a recording's small files before an export")
struct CloudTextsTests {
    private func dir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appending(path: "bandjekit-cloudtexts-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    @Test("What still waits in iCloud: placeholders of texts, never audio")
    func pending() throws {
        let d = try dir()
        for name in ["Opa.json", ".Opa.json.icloud", ".Opa summary.md.icloud", ".Opa.m4a.icloud", "..bandje.json.icloud"] {
            FileManager.default.createFile(atPath: d.appending(path: name).path, contents: Data())
        }
        #expect(Set(CloudTexts.pending(in: d).map(\.lastPathComponent)) == ["Opa.json", "Opa summary.md", ".bandje.json"])
    }

    @Test("Local folders return at once; a placeholder that never arrives gives up at the deadline")
    func waits() async throws {
        let local = try dir()
        let start = Date()
        await CloudTexts.fetch(in: [local], timeout: 5)
        #expect(Date().timeIntervalSince(start) < 1)
        let stuck = try dir()
        FileManager.default.createFile(atPath: stuck.appending(path: ".Opa.json.icloud").path, contents: Data())
        let again = Date()
        await CloudTexts.fetch(in: [stuck], timeout: 1)
        #expect(Date().timeIntervalSince(again) < 3)
    }
}
