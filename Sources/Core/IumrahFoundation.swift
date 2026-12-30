import SwiftUI
import UIKit

// Semantic graphite token used by root chrome and navigation.
extension Color {
    static let iumrahJourneyGreen = Color(red: 0.18, green: 0.51, blue: 0.36)
    static let iumrahSignatureBlack = Color.black
}

// MARK: - iumrah Design Foundation v1
// Single source of truth for customer-facing screen geometry and motion.
// No package, pricing, authentication or booking state is stored here.
enum IumrahFoundation {
    enum Space {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let page: CGFloat = 18
        static let cardInset: CGFloat = 18
        static let section: CGFloat = 18
        static let fieldInset: CGFloat = 18
        static let lg: CGFloat = 22
        static let xl: CGFloat = section
    }

    enum Radius {
        static let control: CGFloat = 28
        static let smallCard: CGFloat = 28
        static let card: CGFloat = 36
        static let hero: CGFloat = 42
    }

    enum Size {
        static let buttonHeight: CGFloat = 56
        static let fieldHeight: CGFloat = 56
        static let minimumTapTarget: CGFloat = 44
        static let chromeDiameter: CGFloat = minimumTapTarget
        static let navigationCapsuleHeight: CGFloat = minimumTapTarget
    }

    enum TypeStyle {
        static let eyebrow: Font = .system(.caption2, design: .default, weight: .bold)
        static var hero: Font { IumrahType.display }
        static var section: Font { IumrahType.sectionTitle }
        static var title: Font { IumrahType.cardTitle }
        static var body: Font { IumrahType.body }
        static var caption: Font { IumrahType.caption }
    }

    enum Motion {
        static let press: Animation = .easeOut(duration: 0.16)
        static let change: Animation = .easeInOut(duration: 0.24)
        static let entrance: Animation = .spring(response: 0.48, dampingFraction: 0.88)
        static let orbitRevolution: TimeInterval = 11
        static let orbitReveal: TimeInterval = 0.95
    }
}

struct IumrahFoundationSectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(IumrahFoundation.TypeStyle.section)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(IumrahFoundation.TypeStyle.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small step counter used by the eight-page family configuration branch.
struct IumrahFoundationCompactSteps: View {
    let total: Int
    let current: Int // 1-based
    var language: AppSettingsStore.Language = .english

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(1, total), id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index < current ? Color.primary : Color.primary.opacity(0.12))
                    .frame(maxWidth: .infinity)
                    .frame(height: 4)
            }
            Text("\(min(max(current, 1), max(1, total))) / \(max(1, total))")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        switch language {
        case .russian: return "Шаг \(current) из \(total)"
        case .uzbek: return "\(current)-bosqich, jami \(total)"
        case .uzbekCyrillic: return "\(current)-босқич, жами \(total)"
        default: return "Step \(current) of \(total)"
        }
    }
}
