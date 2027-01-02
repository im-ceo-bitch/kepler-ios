#if IUMRAH_AI_PILOT
import SwiftUI

/// An entrance animation runs once per appearance. Static after the entrance,
/// no display link while the user is reading or editing.
struct AIStartMark09: View {
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var settled = false

    var body: some View {
        let size: CGFloat = compact ? 42 : 64
        let rest = reduced || compact || settled
        AIMark()
            .frame(width: size, height: size)
            .rotationEffect(.degrees(rest ? 0 : -18))
            .scaleEffect(rest ? 1 : 0.89)
            .animation(reduced ? nil : .easeOut(duration: 0.46), value: settled)
            .onAppear { settled = true }
            .accessibilityHidden(true)
    }
}

@MainActor
struct AIWelcome09<Nudge: View>: View {
    let copy: IumrahAICopy
    let state: AIStartPolicy09
    let online: Bool
    let compact: Bool
    let nudge: Nudge
    let plan: () -> Void
    let search: (String) -> Void
    let act: (AIStartPolicy09.Shortcut) -> Void
    let guide: () -> Void

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityDifferentiateWithoutColor) private var distinguish
    private var words: CompanionCopy07 { .init(language: copy.language) }

    var body: some View {
        VStack(spacing: compact ? 12 : 18) {
            VStack(spacing: compact ? 10 : 14) {
                AIStartMark09(compact: compact)
                Text(copy.hello)
                    .font(compact ? .title2.bold() : .largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("iumrah.ai.start.title")
            }
            nudge
            VStack(spacing: 10) {
                if online {
                    planning
                    cities
                }
                if let next = state.shortcut { continuation(next) }
                Button(action: guide) {
                    Label(words.guide, systemImage: "book")
                        .font(.callout.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain).disabled(!state.available)
                .accessibilityIdentifier("iumrah.ai.start.guide")
            }
            Text(copy.privacy).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center).frame(maxWidth: 390)
        }
        .frame(maxWidth: 460).frame(maxWidth: .infinity)
        .padding(.top, compact ? 0 : 16)
    }

    private var planning: some View {
        Button(action: plan) {
            HStack(spacing: 14) {
                if !type.isAccessibilitySize {
                    Image(systemName: "airplane").font(.title3).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.startManual09).font(.headline)
                    Text(copy.startDetails09).font(.subheadline)
                        .foregroundStyle(Color.iumrahOnAccent.opacity(0.82))
                }.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.forward").font(.callout.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(Color.iumrahOnAccent)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 20).padding(.vertical, 17)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Color.iumrahAccent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!state.showPlanning)
        .accessibilityLabel(copy.startManual09)
        .accessibilityHint(copy.startDetails09)
        .accessibilityIdentifier("iumrah.ai.plan.open")
    }

    @ViewBuilder private var cities: some View {
        // A single row only when the complete labels fit, including Arabic.
        // In the vertical fallback no city name or action is line-limited.
        if type.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    city("Makkah", copy.makkah, singleLine: true)
                    city("Madinah", copy.madinah, singleLine: true)
                }
                stacked
            }
        }
    }
    private var stacked: some View {
        VStack(spacing: 10) {
            city("Makkah", copy.makkah, singleLine: false)
            city("Madinah", copy.madinah, singleLine: false)
        }
    }
    private func city(_ key: String, _ title: String, singleLine: Bool) -> some View {
        Button { search(key) } label: {
            Label(title, systemImage: "bed.double")
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: singleLine, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: singleLine ? .center : .leading)
                .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.primary.opacity(distinguish ? 0.32 : 0.09), lineWidth: 0.75))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!state.showPlanning)
        .accessibilityIdentifier("iumrah.ai.catalogue." + key)
    }

    @ViewBuilder private func continuation(_ item: AIStartPolicy09.Shortcut) -> some View {
        switch item {
        case .prompt:
            Button { act(item) } label: {
                HStack(spacing: 12) {
                    Text(copy.startPrompt09)
                        .font(.body).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "square.and.pencil").accessibilityHidden(true)
                }.frame(minHeight: 48).padding(.horizontal, 10)
            }
            .buttonStyle(.plain)
            .accessibilityHint(copy.startInsert09)
            .accessibilityIdentifier("iumrah.ai.start.prompt")
        case .prior, .draft:
            let editing = item == .draft
            Button { act(item) } label: {
                Label(editing ? copy.startDraft09 : copy.startPrior09,
                      systemImage: editing ? "square.and.pencil" : "clock.arrow.circlepath")
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(editing ? "iumrah.ai.start.draft" : "iumrah.ai.start.prior")
        }
    }
}
#endif
