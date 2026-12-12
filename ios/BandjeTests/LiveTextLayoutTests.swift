// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import Testing
import UIKit
@testable import Bandje

/// The live text never runs past the bottom of its view (owner, 2026-12-10, on the Mac: at large
/// sizes it ran under the buttons): long text grows upward and is cut off at the top, at every
/// text size.
@Suite(.serialized) @MainActor
struct LiveTextLayoutTests {
    @Test(arguments: LiveTextSize.factors)
    func longTextStaysInsideTheView(factor: Double) throws {
        let store = UserDefaults.standard
        let old = store.object(forKey: LiveTextSize.key)
        store.set(factor, forKey: LiveTextSize.key)
        defer { if let old { store.set(old, forKey: LiveTextSize.key) } else { store.removeObject(forKey: LiveTextSize.key) } }

        let model = LiveText()
        model.apply(committed: Array(repeating: "Dan gaat het niet meer passen of wel toch", count: 12)
                        .joined(separator: " "), tentative: "nog meer woorden")
        let width = 390.0, height = 500.0
        let view = LiveTextView(model: model)
            .frame(width: width, height: height)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let cg = try #require(renderer.cgImage)
        #expect(cg.height == Int(height))

        // Draw into a known RGBA layout and look at the bottom rows: background only, no ink.
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        #expect(drawn)
        var inked = 0
        var inkedAnywhere = 0
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let bright = max(pixels[i], pixels[i + 1], pixels[i + 2]) > 51
                if bright { inkedAnywhere += 1 }
                // Row 0 of the buffer is the image's top row (CGContext memory order).
                if bright, y >= h - 8 { inked += 1 }
            }
        }
        #expect(inkedAnywhere > 0, "no text drawn at factor \(factor)")
        #expect(inked == 0, "text drawn in the bottom 8 px at factor \(factor)")
    }
}
