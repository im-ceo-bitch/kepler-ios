import SwiftUI

struct TogetherCodePanel: View {
    private struct Code {
        let image: CGImage
        let lifetime: TogetherInvitationLifetime
    }

    let booking: String
    let scan: () -> Void
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject private var network = IumrahConnectivityMonitor.shared
    @State private var generation = UUID()
    @State private var code: Code?
    @State private var failure: FamilyAccessError?
    @State private var awaiting = false
    private var copy: TogetherHomeCopy { .init(language: settings.language) }
    private var active: Bool {
        guard scene == .active, network.status != .offline, case let .invite(id) = together.sheet else { return false }
        return booking == id && together.bookingID == booking
    }

    var body: some View {
        VStack(spacing: IumrahFoundation.Space.lg) {
            IumrahFoundationSectionTitle(title: copy.add, subtitle: copy.inviteHint)
            VStack(spacing: IumrahFoundation.Space.md) {
                if let failure {
                    Text(failure.message(settings.language)).multilineTextAlignment(.center)
                    Button(FamilySharingCopy(language: settings.language).retry) { generation = UUID() }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                } else if awaiting || network.status == .offline {
                    Label(FamilyAccessError.offline.message(settings.language), systemImage: "wifi.slash")
                        .font(IumrahType.secondary).fixedSize(horizontal: false, vertical: true)
                } else if let code, active {
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        let seconds = Int(ceil(code.lifetime.remaining(now: max(tick.date, .now))))
                        if seconds > 0 {
                            invitation(code.image, seconds: seconds)
                        } else {
                            loading
                        }
                    }
                } else {
                    loading
                }
            }
            .frame(maxWidth: .infinity).iumrahCard()
            Button(action: scan) {
                Label(copy.observer.scan, systemImage: "qrcode.viewfinder")
            }.buttonStyle(IumrahSecondaryButtonStyle())
        }
        .task(id: active ? generation : nil) {
            guard active, !Task.isCancelled else { return }
            await present()
        }
        .onChange(of: active) { _, visible in
            if !visible { code = nil }
        }
    }

    private var loading: some View {
        ProgressView().frame(minHeight: 200).accessibilityLabel(copy.add)
    }

    private func invitation(_ image: CGImage, seconds: Int) -> some View {
        let time = Duration.seconds(seconds)
        let locale = Locale(identifier: copy.language.localeIdentifier)
        return VStack(spacing: IumrahFoundation.Space.md) {
            Image(decorative: image, scale: 1)
                .interpolation(.none).resizable().scaledToFit().frame(maxWidth: 256)
                .padding(28)
                .background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { countdown(time, locale: locale) }.fixedSize()
                VStack(spacing: 4) { countdown(time, locale: locale) }
            }
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.observer.oneUse)
        .accessibilityValue(time.formatted(.units(allowed: [.minutes, .seconds], width: .wide).locale(locale)))
        .accessibilityIdentifier("together.invitation.qr")
    }

    @ViewBuilder private func countdown(_ time: Duration, locale: Locale) -> some View {
        Text(copy.observer.oneUse)
        Text(time.formatted(.time(pattern: .minuteSecond).locale(locale)))
            .monospacedDigit()
            .contentTransition(reduced ? .identity : .numericText(countsDown: true))
            .animation(reduced ? nil : IumrahFoundation.Motion.press, value: time)
    }

    @MainActor private func present() async {
        failure = nil
        code = nil
        awaiting = false
        do {
            while active && !Task.isCancelled {
                let key = try FamilyAccessRandom.secret()
                guard let ticket = TogetherTicket(code: key) else { throw FamilyAccessError.unavailable }
                var accepted = false
                defer { if !accepted { together.cancelInvitation(key) } }
                let response = try await together.issue(booking, key: key)
                try Task.checkCancellation()
                guard active else { return }
                guard let expires = response.expiresAt,
                      let lifetime = TogetherInvitationLifetime(expiresAt: expires) else {
                    throw FamilyAccessError(code: "INVITE_EXPIRED")
                }
                guard let image = await FamilySenderQR.render(ticket.link) else { throw FamilyAccessError.unavailable }
                try Task.checkCancellation()
                guard active else { return }
                code = Code(image: image, lifetime: lifetime)
                // Check once at expiry too. Someone may have joined just before
                // the deadline while the previous status read was in flight.
                repeat {
                    try await Task.sleep(for: .seconds(max(0.1, min(2.5, lifetime.remaining()))))
                    do {
                        accepted = try await together.status(key)
                        try Task.checkCancellation()
                        guard active else { return }
                        awaiting = false
                    } catch {
                        if !Task.isCancelled, FamilyAccessError.sanitized(error) == .offline, lifetime.remaining() > 0 {
                            awaiting = true
                            continue
                        }
                        throw error
                    }
                    if accepted {
                        code = nil
                        IumrahHaptics.success()
                        together.sheet = nil
                        return
                    }
                } while lifetime.remaining() > 0
                code = nil
            }
        } catch {
            guard !Task.isCancelled, active else { return }
            code = nil
            failure = FamilyAccessError.sanitized(error)
        }
    }
}
