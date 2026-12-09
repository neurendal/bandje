import AppKit
import BandjeKit
import Foundation
import StoreKit
import StoreKitTest
import Testing

/// Checklist C (docs/1.1.1-test-checklist.md): the App Store build's ProStatusExporter against the
/// local StoreKit configuration (mas/Bandje.storekit): buy, refund while Band·je runs
/// (`Transaction.updates`), refund while it was closed (`Transaction.all` at the next launch).
/// Writes into a temporary folder and a defaults suite of its own, never the App Group.
@Suite(.serialized) struct ProStatusStoreKitTests {
    static let config = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../mas/Bandje.storekit").standardizedFileURL

    /// The JWS payload (the middle part, base64url).
    static func payload(_ jws: String) -> [String: Any] {
        let parts = jws.split(separator: ".")
        guard parts.count == 3 else { return [:] }
        var b64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    static func file(_ name: String, in dir: URL) -> [String: Any]? {
        (try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)).map(payload)
    }

    /// Polls until `check` holds (Transaction.updates arrives asynchronously).
    static func eventually(_ seconds: Double = 10, _ check: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if check() { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return check()
    }

    /// Runs one StoreKit step; an error names the step (StoreKit's own errors say little).
    static func step<T>(_ name: String, _ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch {
            Issue.record("\(name): \(error)")
            throw error
        }
    }

    /// Buys `product` in this app, as the paywall does (no dialog: `disableDialogs`).
    static func buy(_ product: BandjeProduct) async throws -> Transaction {
        try await step("buy \(product.rawValue)") {
            guard let p = try await Product.products(for: [product.rawValue]).first else {
                throw StoreKitError.notAvailableInStorefront
            }
            // macOS wants a window to anchor the purchase to (nothing shows: `disableDialogs`).
            let window = await MainActor.run { () -> NSWindow in
                let w = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 40, height: 40), styleMask: .borderless,
                                 backing: .buffered, defer: false)
                w.orderFrontRegardless()
                return w
            }
            defer { Task { @MainActor in window.close() } }
            guard case .success(let result) = try await p.purchase(confirmIn: window), case .verified(let t) = result else {
                throw StoreKitError.unknown
            }
            await t.finish()
            return t
        }
    }

    static func scratch() -> (URL, UserDefaults, String) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bandje-storekit-\(UUID().uuidString)")
        let name = "je.bandje.selftest.storekit.\(UUID().uuidString)"
        return (dir, UserDefaults(suiteName: name)!, name)
    }

    @Test func refundWhileRunningAndWhileClosed() async throws {
        let session = try await Self.step("SKTestSession(\(Self.config.path))") { try SKTestSession(contentsOf: Self.config) }
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let (dir, defaults, suite) = Self.scratch()
        defer {
            try? FileManager.default.removeItem(at: dir)
            defaults.removePersistentDomain(forName: suite)
        }

        // Nothing bought: no pro.jws, no pro.revoked.
        let running = ProStatusExporter(groupIdentifier: nil, directory: dir, defaults: defaults)
        await running.start()
        #expect(Self.file("pro.jws", in: dir) == nil)

        // Both bought: pro.jws holds Onbeperkt (preferred).
        let unlimited = try await Self.buy(.unlimited)
        let dictation = try await Self.buy(.dictation)
        #expect(await running.export() == .unlimited)
        #expect(Self.file("pro.jws", in: dir)?["productId"] as? String == BandjeProduct.unlimited.rawValue)

        // Refund Onbeperkt while running: pro.revoked = Onbeperkt with its revocationDate, pro.jws = Dicteren.
        try await Self.step("refund Onbeperkt") { try session.refundTransaction(identifier: UInt(unlimited.id)) }
        let revoked = await Self.eventually {
            Self.file("pro.revoked", in: dir)?["productId"] as? String == BandjeProduct.unlimited.rawValue
                && Self.file("pro.jws", in: dir)?["productId"] as? String == BandjeProduct.dictation.rawValue
        }
        #expect(revoked, "pro.revoked \(Self.file("pro.revoked", in: dir) ?? [:]), pro.jws \(Self.file("pro.jws", in: dir) ?? [:])")
        let first = Self.file("pro.revoked", in: dir) ?? [:]
        #expect(first["revocationDate"] != nil)
        #expect(first["originalTransactionId"] as? String == String(unlimited.originalID))

        // "Quit Band·je": the next launch is a new exporter on a copy of the files and defaults; the
        // running one keeps writing into its own folder. Refund Dicteren while "closed".
        let (next, nextDefaults, nextSuite) = Self.scratch()
        defer {
            try? FileManager.default.removeItem(at: next)
            nextDefaults.removePersistentDomain(forName: nextSuite)
        }
        try FileManager.default.copyItem(at: dir, to: next)
        nextDefaults.set(defaults.object(forKey: ProStatusExporter.revokedDateKey), forKey: ProStatusExporter.revokedDateKey)
        try await Task.sleep(nanoseconds: 1_100_000_000)  // a later revocation date than Onbeperkt's
        try await Self.step("refund Dicteren") { try session.refundTransaction(identifier: UInt(dictation.id)) }

        // Started again, without its updates listener (as Band·je after a refund made while closed):
        // pro.revoked = Dicteren from Transaction.all, pro.jws gone.
        let relaunched = ProStatusExporter(groupIdentifier: nil, directory: next, defaults: nextDefaults)
        #expect(await relaunched.export() == nil)
        let second = Self.file("pro.revoked", in: next) ?? [:]
        #expect(second["productId"] as? String == BandjeProduct.dictation.rawValue, "\(second)")
        #expect(second["revocationDate"] != nil)
        #expect(Self.file("pro.jws", in: next) == nil)

        // Again: nothing changes (the newest revocation stays, never the older Onbeperkt).
        #expect(await relaunched.export() == nil)
        #expect(Self.file("pro.revoked", in: next)?["productId"] as? String == BandjeProduct.dictation.rawValue)
    }

    @Test func revocationsNeverGoBack() async throws {
        let session = try await Self.step("SKTestSession(\(Self.config.path))") { try SKTestSession(contentsOf: Self.config) }
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let (dir, defaults, suite) = Self.scratch()
        defer {
            try? FileManager.default.removeItem(at: dir)
            defaults.removePersistentDomain(forName: suite)
        }
        // A newer revocation already written (e.g. by an earlier launch): an older one is never written over it.
        defaults.set(Date().addingTimeInterval(3600), forKey: ProStatusExporter.revokedDateKey)
        try ProStatusFiles.write("newer.revocation.jws", named: ProStatusFiles.revoked, in: dir)
        let bought = try await Self.buy(.unlimited)
        try await Self.step("refund Onbeperkt") { try session.refundTransaction(identifier: UInt(bought.id)) }
        let exporter = ProStatusExporter(groupIdentifier: nil, directory: dir, defaults: defaults)
        #expect(await exporter.export() == nil)
        #expect(try String(contentsOf: dir.appendingPathComponent(ProStatusFiles.revoked), encoding: .utf8) == "newer.revocation.jws")
    }
}
