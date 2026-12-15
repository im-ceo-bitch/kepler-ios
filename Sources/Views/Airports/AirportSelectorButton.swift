import SwiftUI

struct AirportSelectorButton: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @Binding var airport: Airport?
    @Binding var fallbackCode: String
    var cornerRadius: CGFloat = 17
    var monochrome: Bool = false
    var compact: Bool = false
    @State private var isPresented = false
    @State private var didAttemptAutoLocation = false
    @StateObject private var locator = DepartureAirportLocationResolver()

    var body: some View {
        HStack(spacing: 0) {
            Button {
                locator.cancel()
                isPresented = true
                IumrahHaptics.soft()
            } label: {
                HStack(spacing: 13) {
                    if monochrome {
                        Image(systemName: "airplane.departure")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.iumrahInk)
                            .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                            .background(Color.iumrahRaisedBackground, in: Circle())
                    } else {
                        IumrahIconBadge(
                            systemName: "airplane.departure",
                            role: .travel,
                            size: 38,
                            symbolSize: 17,
                            shape: .circle
                        )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.text("airport_title", settings.language))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let airport {
                            Text(airport.compactTitle)
                                .font(.headline)
                            if !compact {
                                Text(airport.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        } else {
                            Text(fallbackCode.isEmpty ? L10n.text("airport_search_title", settings.language) : fallbackCode.uppercased())
                                .font(.headline)
                        }
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityHint(airport?.name ?? "")
            }
            .buttonStyle(.plain)

            Button {
                locate()
                IumrahHaptics.soft()
            } label: {
                Group {
                    if locator.isLocating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "location.fill")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
                .frame(width: 42, height: 42)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(locator.isLocating)
            .accessibilityLabel("Определить ближайший аэропорт")
        }
        .padding(.horizontal, compact ? 0 : 12)
        .padding(.vertical, compact ? 0 : 10)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: cornerRadius))
        .sheet(isPresented: $isPresented) {
            AirportPickerView(selection: $airport, fallbackCode: $fallbackCode)
                .modifier(IumrahJourneySheetStyle())
        }
        .task {
            // The default TAS value is only a safe fallback. Until a concrete Airport
            // object exists, ask iOS once for location and resolve the nearest airport.
            guard !didAttemptAutoLocation else { return }
            didAttemptAutoLocation = true
            if airport == nil && (fallbackCode.isEmpty || fallbackCode.uppercased() == "TAS") { locate() }
        }
        .onDisappear { locator.cancel() }
        .accessibilityHint(locator.errorMessage ?? "Можно выбрать город вручную.")
    }

    private func locate() {
        let originalAirport = airport, originalCode = fallbackCode
        locator.locateNearestAirport { resolved in
            guard !isPresented, airport == originalAirport, fallbackCode == originalCode else { return }
            airport = resolved
            fallbackCode = resolved.iata.uppercased()
            IumrahHaptics.success()
        }
    }
}
