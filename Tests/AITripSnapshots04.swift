import XCTest
import UIKit
import SwiftUI
@testable import iumrah

/// Hosted only by the disposable project produced by test_ai_snapshots04.sh.
/// These are review captures with geometry and non-blank checks, not golden
/// baselines. No live model, grant, real account or automatic tap is involved.
final class AITripSnapshots04Tests: XCTestCase {
    private struct Scenario {
        let name: String
        let language: AppSettingsStore.Language
        let viewport: CGSize
        let size: DynamicTypeSize
        let scheme: ColorScheme
    }

    private func fixture() throws -> AIJourneyResult {
        let url = try XCTUnwrap(Bundle(for: AITripSnapshots04Tests.self)
            .url(forResource: "iumrah_ai_rich", withExtension: "ndjson"))
        let events = try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline)
            .map { try JSONDecoder().decode(AIWireEvent.self, from: Data($0.utf8)) }
        var cursor = AIStreamCursor(try XCTUnwrap(events.first?.runId))
        for event in events { try cursor.consume(event) }
        XCTAssertTrue(cursor.ended)
        let result = try XCTUnwrap(events.compactMap(\.travel).first)
        XCTAssertEqual(result.source, .pilot)
        let rows = AITripOption.list(result)
        XCTAssertEqual(rows.map { $0.offer.totalCents }, [489_000, 502_500])
        for row in rows {
            XCTAssertEqual(row.data.lines.reduce(0) { $0 + $1.cents }, row.offer.totalCents)
            // Fail closed before a new fixture could request a photo.
            guard row.data.stays.allSatisfy({ $0.photo == nil }) else { throw AIFailure("snapshot_media") }
        }
        return result
    }

    @MainActor
    func testNativeRichResponses() async throws {
        let result = try fixture()
        let row = try XCTUnwrap(AITripOption.list(result).first)
        let compact = CGSize(width: 375, height: 812)
        let broad = CGSize(width: 414, height: 896)
        let scenarios = [
            Scenario(name: "ru", language: .russian, viewport: compact, size: .large, scheme: .light),
            Scenario(name: "en-dark", language: .english, viewport: broad, size: .xxLarge, scheme: .dark),
            Scenario(name: "ar-rtl", language: .arabic, viewport: compact, size: .large, scheme: .light),
            Scenario(name: "ru-ax", language: .russian, viewport: broad, size: .accessibility3, scheme: .light)
        ]
        let parent = UIViewController()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = parent
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let directory = docs.appendingPathComponent("AITripSnapshots04", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Preserve the recorded timestamps, including the stale-price branch.
        print("Kepler fixture expired at capture:", result.expired(at: Date()))
        for scenario in scenarios {
            let words = IumrahAICopy(language: scenario.language)
            try await snapshot("deck", scenario, parent, directory) {
                ScrollView {
                    AITripDeck(result: result, choice: nil, copy: words, enabled: true,
                               open: { _ in XCTFail("Unexpected navigation") },
                               edit: { XCTFail("Unexpected edit") })
                        .padding(.horizontal, 18).padding(.vertical, 16)
                }
            }
            try await snapshot("compare", scenario, parent, directory) {
                NavigationStack {
                    AITripComparison(result: result, copy: words, choice: nil,
                                     show: { _ in XCTFail("Unexpected navigation") })
                }
            }
            try await snapshot("detail", scenario, parent, directory) {
                NavigationStack {
                    AITripDetail(result: result, row: row, copy: words, choice: nil,
                                 current: true, online: true, saving: false, failure: nil,
                                 edit: { XCTFail("Unexpected edit") },
                                 save: { XCTFail("Unexpected save") })
                }
            }
        }
    }

    @MainActor
    private func snapshot<Content: View>(_ surface: String, _ scenario: Scenario, _ parent: UIViewController,
                                         _ output: URL, @ViewBuilder content: () -> Content) async throws {
        let id = scenario.name + "-" + surface
        let size = scenario.viewport
        let rtl = scenario.language.isRightToLeft
        let page = content()
            .frame(width: size.width, height: size.height)
            .background(Color.iumrahPageBackground)
            .environment(\.locale, Locale(identifier: scenario.language.localeIdentifier))
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, scenario.scheme)
            .environment(\.dynamicTypeSize, scenario.size)
            .transaction { $0.disablesAnimations = true }
        let host = UIHostingController(rootView: page)
        host.safeAreaRegions = []
        host.overrideUserInterfaceStyle = scenario.scheme == .dark ? .dark : .light
        parent.addChild(host)
        let view = try XCTUnwrap(host.view)
        view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        view.frame = CGRect(origin: .zero, size: size)
        parent.view.addSubview(view)
        host.didMove(toParent: parent)
        defer {
            host.willMove(toParent: nil)
            view.removeFromSuperview()
            host.removeFromParent()
        }

        view.setNeedsLayout()
        view.layoutIfNeeded()
        await Task.yield()
        try await Task.sleep(nanoseconds: 150_000_000)
        view.layoutIfNeeded()
        XCTAssertEqual(view.bounds.size, size, id)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            XCTAssertTrue(view.drawHierarchy(in: view.bounds, afterScreenUpdates: true), id)
        }
        let pixels = try XCTUnwrap(rendered.cgImage)
        XCTAssertEqual(pixels.width, Int(size.width) * 2, id)
        XCTAssertEqual(pixels.height, Int(size.height) * 2, id)
        try checkContrast(pixels, id)
        if surface == "deck", !scenario.size.isAccessibilitySize {
            try checkEdges(pixels, id)
        }
        let data = try XCTUnwrap(rendered.pngData())
        try data.write(to: output.appendingPathComponent(id + ".png"), options: .atomic)
        let capture = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        capture.name = id + ".png"
        capture.lifetime = .keepAlways
        add(capture)
    }

    /// At these widths the horizontal carousel shows 14 pt of the next
    /// card (26 pt inset less 12 pt spacing). Both 7 pt inner edges lie
    /// outside all text. Their vertical spans must agree in LTR and RTL.
    private func checkEdges(_ image: CGImage, _ id: String) throws {
        let width = image.width, height = image.height
        guard width >= 100 else { XCTFail(id + " invalid viewport width"); return }
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        defer { withExtendedLifetime(context) {} }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        func span(_ x: Int) -> Range<Int> {
            var best = 0..<0
            var start = 0
            for y in 0..<height {
                let base = y * width
                let difference = abs(Int(bytes[base + x]) - Int(bytes[base + 4]))
                if difference < 4 { start = y + 1 }
                else if y + 1 - start > best.count { best = start..<(y + 1) }
            }
            return best
        }
        let first = span(2 * (18 + 7))
        let other = span(width - 2 * (18 + 7))
        XCTAssertGreaterThan(min(first.count, other.count), 2 * 140, id + " missing second card preview")
        XCTAssertLessThanOrEqual(abs(first.lowerBound - other.lowerBound), 4, id + " uneven upper edges")
        XCTAssertLessThanOrEqual(abs(first.upperBound - other.upperBound), 4, id + " uneven lower edges")
    }

    private func checkContrast(_ image: CGImage, _ name: String) throws {
        // A blank view or solid full-page backdrop is not a usable snapshot.
        let width = 128, height = 256
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        defer { withExtendedLifetime(context) {} }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let memory = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        let values = UnsafeBufferPointer(start: memory, count: width * height)
        let low = try XCTUnwrap(values.min())
        let high = try XCTUnwrap(values.max())
        XCTAssertGreaterThan(Int(high) - Int(low), 40, name)
    }
}
