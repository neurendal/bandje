import AppKit
import SwiftUI
import Testing
@testable import Bandje

/// The live text never runs past the bottom of its view (owner, 2026-12-10: at large sizes it ran
/// under the window's edge and the buttons): long text grows upward and is cut off at the top, at
/// every text size.
@MainActor
struct LiveTextLayoutTests {
    @Test(arguments: LiveTextSize.factors)
    func longTextStaysInsideTheView(factor: Double) throws {
        let store = Prefs.store
        let old = store.object(forKey: LiveTextSize.key)
        store.set(factor, forKey: LiveTextSize.key)
        defer { if let old { store.set(old, forKey: LiveTextSize.key) } else { store.removeObject(forKey: LiveTextSize.key) } }

        let model = LiveText()
        model.apply(committed: Array(repeating: "Dan gaat het niet meer passen of wel toch", count: 12)
                        .joined(separator: " "), tentative: "nog meer woorden")
        let width = 480.0, height = 360.0
        let view = LiveTextView(model: model)
            .frame(width: width, height: height)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let cg = try #require(renderer.cgImage)
        let rep = NSBitmapImageRep(cgImage: cg)
        #expect(rep.pixelsHigh == Int(height))

        // The bottom padding (size * 0.6, at least 13 pt) is background only: no ink there.
        var inked = 0
        for y in (rep.pixelsHigh - 8)..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                if let c = rep.colorAt(x: x, y: y), c.brightnessComponent > 0.2 { inked += 1 }
            }
        }
        #expect(inked == 0, "text drawn in the bottom 8 px at factor \(factor)")
    }
}
