import SwiftUI
import UIKit

struct FamilyLocatorReceipt {
    struct Key: Hashable {
        let id: String
        let right: FamilyRight
    }

    let until: Date
    let limited: Bool
}

/// Only explicit taps open a system activity or submit a request. A receipt
/// acknowledges the request, never the person's wellbeing or even delivery.
struct FamilyLocatorActions: View {
    let row: FamilyLocatorMapRow
    let now: Date
    @Binding var receipts: [FamilyLocatorReceipt.Key: FamilyLocatorReceipt]
    @EnvironmentObject private var family: FamilyAccessStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.openURL) private var openURL
    @State private var sending: FamilyRight?
    @State private var failure: FamilyAccessError?

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    private var direct: [FamilyRight] {
        [FamilyRight.call, .message].filter {
            guard let url = row.contact($0, now: now) else { return false }
            return UIApplication.shared.canOpenURL(url)
        }
    }
    private var requests: [FamilyRight] {
        [FamilyRight.refreshLocation, .checkIn].filter {
            row.item.version != nil && row.permits($0, now: now)
        }
    }

    var body: some View {
        if !direct.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { contactButtons }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 8) { contactButtons }
            }
        }
        ForEach(requests, id: \.self) { right in
            let receipt = recent(right)
            Button {
                Task { await send(right) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: right == .checkIn ? "bubble.left" : "location")
                        .frame(width: 24).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(right == .checkIn ? copy.locatorAsk : copy.locatorRequest)
                            .font(.body.weight(.medium))
                        if let receipt {
                            Text(receipt.limited ? copy.locatorRepeatAfter(receipt.until) : copy.locatorSent)
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if sending == right { ProgressView() }
                    else if let receipt { Image(systemName: receipt.limited ? "clock" : "checkmark") }
                    else { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(minHeight: 56)
                .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(sending != nil || receipt != nil)
            .accessibilityIdentifier(right == .checkIn ? "family.locator.ask" : "family.locator.refresh")
        }
        if let failure {
            Text(failure.message(settings.language)).font(IumrahType.secondary).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var contactButtons: some View {
        ForEach(direct, id: \.self) { right in
            Button {
                guard stillValid(right), let url = row.contact(right, now: Date()),
                      UIApplication.shared.canOpenURL(url) else { return }
                receipts[.init(id: row.id, right: right)] = .init(until: Date().addingTimeInterval(5), limited: false)
                openURL(url)
            } label: {
                Label(right == .call ? copy.locatorPhone : copy.locatorWrite,
                      systemImage: right == .call ? "phone.fill" : "message.fill")
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
            .disabled(recent(right) != nil)
            .accessibilityIdentifier(right == .call ? "family.locator.call" : "family.locator.message")
        }
    }

    private func recent(_ right: FamilyRight) -> FamilyLocatorReceipt? {
        guard let receipt = receipts[.init(id: row.id, right: right)], receipt.until > now else { return nil }
        return receipt
    }

    private func stillValid(_ right: FamilyRight) -> Bool {
        guard family.lastError == nil, family.verifiedAt != nil,
              let live = family.received.first(where: { $0.id == row.id }),
              live.version == row.item.version, !live.paused, live.state == "active",
              live.access.allows(right), row.permits(right, now: Date()),
              (live.deadline ?? .distantFuture) > Date() else { return false }
        return (right != .call && right != .message) || live.details?.phone == row.item.details?.phone
    }

    @MainActor private func send(_ right: FamilyRight) async {
        guard sending == nil, recent(right) == nil, stillValid(right) else { return }
        sending = right
        failure = nil
        defer { sending = nil }
        let key = FamilyLocatorReceipt.Key(id: row.id, right: right)
        do {
            try await family.ask(right == .checkIn ? "checkIn" : "refresh", for: row.item)
            guard stillValid(right) else { return }
            receipts[key] = .init(until: Date().addingTimeInterval(300), limited: false)
            IumrahHaptics.success()
        } catch {
            guard stillValid(right) else { return }
            let issue = FamilyAccessError.sanitized(error)
            if issue.code == "RATE_LIMITED" {
                receipts[key] = .init(until: Date().addingTimeInterval(300), limited: true)
            } else {
                failure = issue
                await family.refresh()
            }
        }
    }
}
