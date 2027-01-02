#if IUMRAH_AI_PILOT
import SwiftUI
import UIKit

/// The enclosing surface supplies a height. Photos never affect the layout.
/// HotelImageCache prepares the pilot grant, rejects redirects, coalesces
/// consumers and downsamples off the main actor.
struct AIStayImage: View {
    let path: String?
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cover: Cover?

    private struct Cover {
        let key: String
        let bitmap: UIImage
    }

    var body: some View {
        let key = observer ? nil : AIStayMedia.checked(path)
        Rectangle()
            .fill(Color.iumrahTertiaryBackground)
            .overlay {
                if let cover, cover.key == key {
                    Image(uiImage: cover.bitmap)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    AIStaySilhouette()
                }
            }
            .frame(maxWidth: .infinity)
            .clipped()
            .accessibilityHidden(true)
            .task(id: key) {
                guard let key, let url = AppConfig.apiURL(key) else { cover = nil; return }
                guard cover?.key != key else { return }
                cover = nil
                guard let bitmap = await HotelImageCache.shared.image(for: url, maximumPixelDimension: 960),
                      !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                    cover = Cover(key: key, bitmap: bitmap)
                }
            }
            .onDisappear { cover = nil }
    }
}

/// Architectural linework for missing/failed photos. Never represents a
/// particular hotel or implies a landmark view.
private struct AIStaySilhouette: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = Color.primary.opacity(scheme == .dark ? 0.36 : 0.32)
        LinearGradient(colors: [Color.iumrahJourneyGreen.opacity(0.06), Color.iumrahJourneyGreen.opacity(0.16)],
                       startPoint: .top, endPoint: .bottom)
            .overlay {
                AIStayFacade()
                    .stroke(ink, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    .frame(maxWidth: 108, maxHeight: 68)
                    .padding(8)
            }
    }
}

private struct AIStayFacade: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let scale = min(rect.width / 108, rect.height / 68)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 54) * scale, y: rect.midY + (y - 34) * scale)
        }
        func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
            path.move(to: point(x, y))
            path.addLine(to: point(endX, endY))
        }
        line(4, 62, 104, 62)
        line(21, 62, 21, 23)
        path.addLine(to: point(38, 23))
        line(70, 23, 87, 23)
        path.addLine(to: point(87, 62))
        line(38, 62, 38, 13)
        path.addLine(to: point(70, 13))
        path.addLine(to: point(70, 62))
        line(44, 13, 44, 7)
        path.addLine(to: point(64, 7))
        path.addLine(to: point(64, 13))
        for x: CGFloat in [46, 54, 62] {
            line(x, 22, x, 26)
            line(x, 32, x, 36)
        }
        for x: CGFloat in [29, 79] {
            line(x, 32, x, 36)
            line(x, 42, x, 46)
            line(x, 52, x, 56)
        }
        line(47, 62, 47, 51)
        path.addCurve(to: point(61, 51), control1: point(47, 41), control2: point(61, 41))
        path.addLine(to: point(61, 62))
        return path
    }
}
#endif
