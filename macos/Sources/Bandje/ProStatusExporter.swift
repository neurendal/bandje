import BandjeKit
import Foundation

/// The files the App Store build puts in the App Group container (docs/pro-sharing.md). Outside
/// `APPSTORE`, without StoreKit, so the tests reach it.
enum ProStatusFiles {
    /// The owned purchase.
    static let proof = "pro.jws"
    /// The last revoked purchase (a refund): the notarized build drops a copy of that transaction.
    static let revoked = "pro.revoked"

    /// A transaction update that `revoked` records: a revoked one, for one of the products.
    static func recordsRevocation(productID: String, revocationDate: Date?) -> Bool {
        revocationDate != nil && BandjeProduct(rawValue: productID) != nil
    }

    /// Whether a revocation of `date` may replace the one written last (`last`, nil: none yet): never
    /// an older one, so an old refund StoreKit still lists does not push out a newer one.
    static func replacesRevocation(_ date: Date, last: Date?) -> Bool {
        last.map { date >= $0 } ?? true
    }

    /// True when `name` in `dir` does not hold `jws` yet (missing or different).
    static func differs(_ jws: String, named name: String, in dir: URL) -> Bool {
        (try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)) != jws
    }

    /// Writes `jws` as `name` in `dir` (created when missing): one line of UTF-8 without a newline,
    /// atomically.
    static func write(_ jws: String, named name: String, in dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(jws.utf8).write(to: dir.appendingPathComponent(name), options: .atomic)
    }
}

#if APPSTORE
import OSLog
import StoreKit

/// Puts the App Store's signed proof of a Band·je purchase in the App Group container, for other
/// apps of the same team to read (docs/pro-sharing.md). Band·je itself shows nothing about this and
/// says nothing about other apps (App Review).
///
/// `<group container>/pro.jws` holds the `jwsRepresentation` of the verified, unrevoked transaction
/// of Band·je Onbeperkt, or else of Band·je Dicteren (both count, owner 2026-11-20). Nothing
/// bought: the file does not exist. Customers from before the free version (`AppTransaction`) get
/// no file (owner 2026-11-20).
///
/// Written at launch, when Band·je comes to the front, after a purchase and after Restore, and
/// again on every `Transaction.updates` for one of the products (a refund or revocation removes or
/// replaces it). A revoked transaction is also written to `<group container>/pro.revoked` (its
/// `jwsRepresentation`, with `revocationDate`), so a copy imported elsewhere is dropped.
/// Errors go to the log; nothing here throws, blocks the interface or shows anything.
actor ProStatusExporter {
    /// The App Group from Info.plist (`groupKey`).
    static let shared = ProStatusExporter(groupIdentifier: infoPlistGroup(Bundle.main))

    static let fileName = ProStatusFiles.proof
    /// Per build (`.standard`): the revocation date of what `pro.revoked` holds.
    static let revokedDateKey = "proRevokedDate"
    /// Info.plist key with the App Group identifier. scripts/mas.sh puts `$(BANDJE_APP_GROUP)` there;
    /// Xcode fills it in from mas/project.yml (`$(DEVELOPMENT_TEAM).je.bandje.shared`), the same
    /// setting as the entitlement, so the team id is written down once.
    static let groupKey = "BandjeAppGroup"
    /// Preference order when both are owned.
    static let products: [BandjeProduct] = [.unlimited, .dictation]

    /// The system log and the diagnostics log (BandjeKit). Not `DiagLog`: this file is also built on
    /// its own for the StoreKit tests.
    private enum Log {
        static let os = Logger(subsystem: "com.neurendal.bandje", category: "prostatus")
        static func notice(_ message: String) {
            os.notice("\(message, privacy: .public)")
            Diagnostics.log("prostatus: \(message)")
        }
        static func error(_ message: String) {
            os.error("\(message, privacy: .public)")
            Diagnostics.log("prostatus: error: \(message)")
        }
    }
    private static let log = Log.self

    /// The App Group identifier, or nil when the build does not have one.
    let groupIdentifier: String?
    /// The tests' folder instead of the App Group container (StoreKit tests, `Tests/StoreKitTests`).
    private let directory: URL?
    /// This build's own defaults (`revokedDateKey`); the tests pass a suite of their own.
    private nonisolated(unsafe) let defaults: UserDefaults
    private var listener: Task<Void, Never>?
    /// The latest export run; an older run that finishes later does not write.
    private var generation = 0

    /// The app passes its App Group; the StoreKit tests a folder and defaults of their own.
    init(groupIdentifier: String?, directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.groupIdentifier = groupIdentifier
        self.directory = directory
        self.defaults = defaults
    }

    /// `BandjeAppGroup` from `bundle`'s Info.plist, when Xcode filled it in.
    static func infoPlistGroup(_ bundle: Bundle) -> String? {
        guard let id = bundle.object(forInfoDictionaryKey: groupKey) as? String,
              !id.isEmpty, !id.contains("$(") else { return nil }
        return id
    }

    /// The App Group container, or nil without an App Group.
    nonisolated var containerURL: URL? {
        directory ?? groupIdentifier.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }

    /// `<group container>/pro.jws`, or nil without an App Group.
    nonisolated var fileURL: URL? { containerURL?.appendingPathComponent(Self.fileName) }

    /// At launch: listen for transaction updates, then export once.
    func start() async {
        if listener == nil {
            listener = Task { [weak self] in
                for await result in Transaction.updates {
                    guard case .verified(let t) = result, BandjeProduct(rawValue: t.productID) != nil else { continue }
                    if ProStatusFiles.recordsRevocation(productID: t.productID, revocationDate: t.revocationDate) {
                        await self?.writeRevoked(result.jwsRepresentation, product: t.productID, revoked: t.revocationDate ?? Date())
                    }
                    // A revoked transaction may still be listed for a moment: leave it out explicitly.
                    await self?.export(excluding: t.revocationDate == nil ? nil : t.id)
                }
            }
        }
        await export()
    }

    /// `<group container>/pro.revoked`: the revoked transaction's JWS. Written only when the content
    /// changes and the revocation is not older than the one written last (`revokedDateKey`).
    private func writeRevoked(_ jws: String, product: String, revoked date: Date) {
        guard let dir = containerURL else {
            Self.log.error("no App Group container (\(self.groupIdentifier ?? "no identifier"))")
            return
        }
        let last = defaults.object(forKey: Self.revokedDateKey) as? Date
        guard ProStatusFiles.differs(jws, named: ProStatusFiles.revoked, in: dir),
              ProStatusFiles.replacesRevocation(date, last: last) else { return }
        do {
            try ProStatusFiles.write(jws, named: ProStatusFiles.revoked, in: dir)
            defaults.set(date, forKey: Self.revokedDateKey)
            Self.log.notice("revoked written: \(product)")
        } catch {
            Self.log.error("revoked failed: \(Diagnostics.code(error))")
        }
    }

    /// Writes or removes pro.jws from `Transaction.currentEntitlements`. Returns the product written,
    /// or nil when there is no file now (or the run was overtaken by a newer one).
    @discardableResult
    func export(excluding revoked: UInt64? = nil) async -> BandjeProduct? {
        generation += 1
        let run = generation
        var best: (product: BandjeProduct, jws: String)?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil, t.id != revoked,
                  let product = BandjeProduct(rawValue: t.productID),
                  let rank = Self.products.firstIndex(of: product) else { continue }
            if let current = best, Self.products.firstIndex(of: current.product)! <= rank { continue }
            best = (product, result.jwsRepresentation)
        }
        // A refund made while Band·je was closed may not come through `Transaction.updates`: the
        // newest revoked transaction of the products, if StoreKit lists it, goes to pro.revoked too.
        var revokedNewest: (date: Date, product: String, jws: String)?
        for await result in Transaction.all {
            guard case .verified(let t) = result, let date = t.revocationDate,
                  ProStatusFiles.recordsRevocation(productID: t.productID, revocationDate: date) else { continue }
            if let newest = revokedNewest, newest.date >= date { continue }
            revokedNewest = (date, t.productID, result.jwsRepresentation)
        }
        guard run == generation else { return nil }
        if let revokedNewest { writeRevoked(revokedNewest.jws, product: revokedNewest.product, revoked: revokedNewest.date) }
        guard let url = fileURL else {
            Self.log.error("no App Group container (\(self.groupIdentifier ?? "no identifier"))")
            return nil
        }
        let files = FileManager.default
        do {
            if let best {
                try ProStatusFiles.write(best.jws, named: Self.fileName, in: url.deletingLastPathComponent())
                Self.log.notice("written: \(best.product.rawValue)")
                return best.product
            }
            if files.fileExists(atPath: url.path) {
                try files.removeItem(at: url)
                Self.log.notice("removed: nothing owned")
            }
        } catch {
            Self.log.error("failed: \(Diagnostics.code(error))")
        }
        return nil
    }
}
#endif
