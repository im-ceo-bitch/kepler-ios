import SwiftUI
import UIKit

struct CareChatMessageRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let message: ChatMessage
    let bookingID: String
    let language: AppSettingsStore.Language
    let isMine: Bool
    let groupStart: Bool
    let groupEnd: Bool
    let showDelivery: Bool
    let timestampText: String

    var body: some View {
        HStack(alignment: .bottom, spacing: 7) {
            if isMine {
                Spacer(minLength: 58)
            } else if groupEnd {
                CareProfileAvatar(size: 28)
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: 28, height: 1)
            }

            bubbleSurface
                .contextMenu {
                    if !message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            UIPasteboard.general.string = message.body
                        } label: {
                            Label(tr("Copy", "Копировать", "Nusxalash", "Нусхалаш"), systemImage: "doc.on.doc")
                        }

                        ShareLink(item: message.body) {
                            Label(tr("Share", "Поделиться", "Ulashish", "Улашиш"), systemImage: "square.and.arrow.up")
                        }
                    }
                } preview: {
                    bubbleSurface
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                }

            if !isMine { Spacer(minLength: 58) }
        }
        .padding(.top, groupStart ? 5 : 0)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.9), value: message.readByStaff)
    }

    private var bubbleSurface: some View {
        let shape = CareMessageBubbleShape(isMine: isMine, groupStart: groupStart, groupEnd: groupEnd)

        return bubbleContent
            .padding(.leading, leadingPadding)
            .padding(.trailing, trailingPadding)
            .padding(.top, verticalPadding)
            .padding(.bottom, metadataBottomPadding)
            .background {
                shape.fill(isMine ? Color.iumrahPrimaryButtonBackground : Color(uiColor: .systemGray5))
            }
            .overlay {
                if !isMine {
                    shape.stroke(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.035), lineWidth: 0.55)
                }
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.08 : 0.02), radius: 1.25, y: 1)
            .contentShape(shape)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var bubbleContent: some View {
        VStack(alignment: .trailing, spacing: 5) {
            VStack(alignment: .leading, spacing: 6) {
                if message.messageType == "image", let path = message.attachmentURL {
                    AuthenticatedCareChatImage(path: path, bookingID: bookingID)
                        .frame(maxWidth: 258)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                let trimmed = message.body.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    Text(message.body)
                        .font(IumrahType.body)
                        .foregroundStyle(isMine ? Color.white : Color.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            HStack(spacing: 4) {
                Text(timestampText)
                    .font(.system(size: 10.5, weight: .medium, design: .default))
                    .monospacedDigit()
                if isMine && showDelivery && groupEnd {
                    CareDeliveryTicks(isRead: message.readByStaff == true)
                        .accessibilityLabel(deliveryStatus)
                }
            }
            .foregroundStyle(metadataColor)
        }
    }

    private var leadingPadding: CGFloat {
        let imageOnly = message.messageType == "image" && message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if imageOnly { return groupEnd && !isMine ? 7 : 4 }
        return groupEnd && !isMine ? 16 : 12
    }

    private var trailingPadding: CGFloat {
        let imageOnly = message.messageType == "image" && message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if imageOnly { return groupEnd && isMine ? 7 : 4 }
        return groupEnd && isMine ? 16 : 12
    }

    private var verticalPadding: CGFloat {
        message.messageType == "image" && message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 4 : 8
    }

    private var metadataBottomPadding: CGFloat {
        message.messageType == "image" && message.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 5 : 6
    }

    private var metadataColor: Color {
        if isMine { return .white.opacity(0.72) }
        return .secondary
    }

    private var deliveryStatus: String {
        if message.readByStaff == true {
            return tr("Read", "Прочитано", "O‘qildi", "Ўқилди")
        }
        return tr("Delivered", "Доставлено", "Yetkazildi", "Етказилди")
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch language {
        case .english, .turkish, .indonesian, .malay, .arabic: return en
        case .russian: return ru
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}

private struct CareDeliveryTicks: View {
    let isRead: Bool

    var body: some View {
        HStack(spacing: isRead ? -3.5 : 0) {
            Image(systemName: "checkmark")
            if isRead {
                Image(systemName: "checkmark")
            }
        }
        .font(.system(size: 9.5, weight: .bold))
        .accessibilityElement(children: .ignore)
    }
}

struct CareMessageBubbleShape: Shape {
    let isMine: Bool
    let groupStart: Bool
    let groupEnd: Bool

    func path(in rect: CGRect) -> Path {
        let tailWidth: CGFloat = groupEnd ? 7 : 0
        let large: CGFloat = 19.5
        let tight: CGFloat = 6

        let bodyRect = CGRect(
            x: isMine ? rect.minX : rect.minX + tailWidth,
            y: rect.minY,
            width: max(1, rect.width - tailWidth),
            height: rect.height
        )

        let rounded: UnevenRoundedRectangle
        if isMine {
            rounded = UnevenRoundedRectangle(
                topLeadingRadius: large,
                bottomLeadingRadius: large,
                bottomTrailingRadius: groupEnd ? tight : large,
                topTrailingRadius: groupStart ? large : tight,
                style: .continuous
            )
        } else {
            rounded = UnevenRoundedRectangle(
                topLeadingRadius: groupStart ? large : tight,
                bottomLeadingRadius: groupEnd ? tight : large,
                bottomTrailingRadius: large,
                topTrailingRadius: large,
                style: .continuous
            )
        }

        var path = rounded.path(in: bodyRect)
        guard groupEnd else { return path }

        var tail = Path()
        if isMine {
            let edge = bodyRect.maxX
            tail.move(to: CGPoint(x: edge - 2, y: bodyRect.maxY - 14))
            tail.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY - 1.5),
                control1: CGPoint(x: edge + 0.5, y: bodyRect.maxY - 7),
                control2: CGPoint(x: rect.maxX - 1.5, y: rect.maxY - 3)
            )
            tail.addCurve(
                to: CGPoint(x: edge - 5, y: bodyRect.maxY - 4),
                control1: CGPoint(x: rect.maxX - 3, y: rect.maxY - 0.5),
                control2: CGPoint(x: edge - 1, y: rect.maxY - 1)
            )
            tail.closeSubpath()
        } else {
            let edge = bodyRect.minX
            tail.move(to: CGPoint(x: edge + 2, y: bodyRect.maxY - 14))
            tail.addCurve(
                to: CGPoint(x: rect.minX, y: rect.maxY - 1.5),
                control1: CGPoint(x: edge - 0.5, y: bodyRect.maxY - 7),
                control2: CGPoint(x: rect.minX + 1.5, y: rect.maxY - 3)
            )
            tail.addCurve(
                to: CGPoint(x: edge + 5, y: bodyRect.maxY - 4),
                control1: CGPoint(x: rect.minX + 3, y: rect.maxY - 0.5),
                control2: CGPoint(x: edge + 1, y: rect.maxY - 1)
            )
            tail.closeSubpath()
        }
        path.addPath(tail)
        return path
    }
}

private struct AuthenticatedCareChatImage: View {
    @EnvironmentObject private var bookings: BookingStore

    let path: String
    let bookingID: String

    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: UIImage?
    @State private var showViewer = false
    @State private var failed = false
    @State private var opening = false
    @State private var refresh = 0

    private struct Load: Hashable {
        let path, booking: String
        let refresh: Int
        let active: Bool
    }

    var body: some View {
        Button {
            opening = image != nil
            failed = false
            refresh &+= 1
        } label: {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                        .overlay { if opening { ProgressView().padding().background(.regularMaterial, in: Circle()) } }
                } else {
                    ZStack {
                        Color.black.opacity(0.055)
                        if failed {
                            Label(L10n.text("chat_retry", settings.language), systemImage: "arrow.clockwise")
                                .font(.callout.weight(.medium))
                        } else { ProgressView() }
                    }
                    .frame(width: 226, height: 156)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(opening || (!failed && image == nil) || phase != .active)
        .task(id: Load(path: path, booking: bookingID, refresh: refresh, active: phase == .active)) {
            guard phase == .active else {
                showViewer = false
                image = nil
                opening = false
                return
            }
            let requestedViewer = opening
            if !requestedViewer { image = nil }
            failed = false
            do {
                let data = try await bookings.chatAttachmentData(path: path, bookingID: bookingID)
                try Task.checkCancellation()
                guard let loaded = UIImage(data: data) else { throw APIError.invalidResponse }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.20)) { image = loaded }
                opening = false
                if requestedViewer { showViewer = true }
            } catch {
                guard !Task.isCancelled else { return }
                image = nil
                opening = false
                failed = true
            }
        }
        .fullScreenCover(isPresented: $showViewer) {
            if let image {
                CareChatImageViewer(image: image)
            }
        }
    }
}

private struct CareChatImageViewer: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var committedScale: CGFloat = 1
    @GestureState private var liveScale: CGFloat = 1
    @GestureState private var dragY: CGFloat = 0

    let image: UIImage

    private var scale: CGFloat {
        min(5, max(1, committedScale * liveScale))
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
                .ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .offset(y: committedScale == 1 ? max(0, dragY) : 0)
                .opacity(committedScale == 1 ? 1 - min(0.28, max(0, dragY) / 900) : 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    MagnifyGesture()
                        .updating($liveScale) { value, state, _ in
                            state = value.magnification
                        }
                        .onEnded { value in
                            committedScale = min(5, max(1, committedScale * value.magnification))
                            if committedScale < 1.05 { committedScale = 1 }
                        }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12)
                        .updating($dragY) { value, state, _ in
                            guard committedScale == 1, value.translation.height > 0 else { return }
                            state = value.translation.height
                        }
                        .onEnded { value in
                            guard committedScale == 1 else { return }
                            if value.translation.height > 120 || value.predictedEndTranslation.height > 220 {
                                dismiss()
                            }
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        committedScale = committedScale > 1 ? 1 : 2.2
                    }
                }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.iumrahInk)
                    .frame(width: 44, height: 44)
                    .background(Color.iumrahRaisedBackground, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("close", settings.language))
            .padding(.top, 12)
            .padding(.trailing, 16)
        }
        .statusBarHidden(true)
    }
}
