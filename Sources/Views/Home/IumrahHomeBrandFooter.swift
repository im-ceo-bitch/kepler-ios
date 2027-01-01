import SwiftUI
import Observation

/// Shared public, non-booking data. A lazy footer can disappear and reappear
/// many times. Only an explicit refresh or retry repeats its initial read.
@MainActor
@Observable
final class IumrahHomeTeamDirectory {
    enum Phase { case idle, loading, ready, failed }
    static let shared = IumrahHomeTeamDirectory {
        try await ChatService().loadTeamProfiles()
    }

    private let fetch: @MainActor () async throws -> [IumrahPublicProfile]
    private(set) var phase: Phase = .idle
    private(set) var members: [IumrahPublicProfile] = []
    // Same public response, including guides outside the three-person Home preview.
    private(set) var publicProfiles: [IumrahPublicProfile] = []
    @ObservationIgnored private var inFlight: Task<Void, Never>?

    init(fetch: @escaping @MainActor () async throws -> [IumrahPublicProfile]) {
        self.fetch = fetch
    }

    func refreshIfLoaded() async {
        guard phase != .idle else { return }
        await load(refresh: true)
    }

    func load(refresh: Bool = false) async {
        guard !Task.isCancelled else { return }
        if let inFlight {
            await inFlight.value
            return
        }
        guard phase == .idle || refresh else { return }
        phase = .loading
        let task = Task { @MainActor in
            defer { self.inFlight = nil }
            do {
                let profiles = try await self.fetch()
                self.publicProfiles = profiles.filter { $0.active && $0.publicVisible }
                self.members = Array(self.publicProfiles.lazy.filter {
                    !$0.isOwner && $0.roleKind.lowercased() == "guide"
                }.prefix(3))
                self.phase = .ready
            } catch {
                self.phase = .failed
            }
        }
        inFlight = task
        await task.value
    }
}

/// Public profiles are loaded from the existing directory; no synthetic team or office addresses.
struct IumrahHomeBrandFooter: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.scenePhase) private var scenePhase
    private var directory: IumrahHomeTeamDirectory { .shared }
    private var isActive: Bool { activeTab && scenePhase == .active }
    @State private var selected: IumrahPublicProfile?
    private func t(_ r: String, _ e: String, _ u: String, _ c: String) -> String { IumrahServiceLabels.text(settings.language, r, e, u, c) }
    var body: some View {
        let members = directory.members
        VStack(alignment: .leading, spacing: 18) {
            Image("HeaderWordmarkLight")
                .resizable().renderingMode(.template).scaledToFit()
                .frame(maxWidth: 142, maxHeight: 46)
                .foregroundStyle(Color.iumrahInk).accessibilityLabel("iumrah")
            heading("heart", t("Зачем мы создали iumrah", "Why we created iumrah", "Nega iumrahni yaratdik", "Нега iumrahни яратдик"))
            Text(t("Мы создаём технологии, которые помогают семьям совершать умру самостоятельно, осознанно и без лишних сложностей.", "We build technology to help families perform Umrah independently, thoughtfully and with less difficulty.", "Oilalarga umrani mustaqil, ongli va oson ado etishga yordam beradigan texnologiyalar yaratamiz.", "Оилаларга умрани мустақил, онгли ва осон адо этишга ёрдам берадиган технологиялар яратамиз.")).foregroundStyle(Color.iumrahMuted)
            heading("target", t("Наша миссия", "Our mission", "Missiyamiz", "Миссиямиз"))
            Text(t("Сделать путешествие к святым местам доступнее, прозрачнее и свободнее. Чтобы паломники могли сосредоточиться на поклонении.", "Make journeys to holy places more accessible, transparent and flexible, so pilgrims can focus on worship.", "Muqaddas joylarga safarni qulay, shaffof va erkin qilish. Ziyoratchilar ibodatga e’tibor qaratsin.", "Муқаддас жойларга сафарни қулай, шаффоф ва эркин қилиш. Зиёратчилар ибодатга эътибор қаратсин.")).foregroundStyle(Color.iumrahMuted)
            Color.iumrahLine.frame(height: 1)
            VStack(spacing: 16) {
                Label(t("Команда iumrah", "Meet the iumrah team", "iumrah jamoasi", "iumrah жамоаси"), systemImage: "person.2").font(.headline).foregroundStyle(Color.iumrahMuted)
                if !members.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(members.prefix(3)) { member in
                            Button { selected = member } label: {
                                IumrahTeamAvatar(member: member, size: 80).overlay { Circle().strokeBorder(Color.iumrahLine, lineWidth: 1) }
                            }.buttonStyle(.plain).accessibilityLabel(member.displayName)
                        }
                    }
                } else if directory.phase == .failed {
                    Button(L10n.text("retry", settings.language)) {
                        guard isActive else { return }
                        Task { await directory.refreshIfLoaded() }
                    }
                    .buttonStyle(IumrahSecondaryButtonStyle())
                } else if directory.phase != .ready {
                    ProgressView().tint(Color.iumrahInk)
                } else { Button { chrome.openHotels(board: .guide) } label: { Text(t("Познакомиться с гидами", "Meet the guides", "Gidlar bilan tanishing", "Гидлар билан танишинг")) }.buttonStyle(IumrahSecondaryButtonStyle()) }
                Text(t("3–5 лет служим паломникам", "Serving pilgrims for 3–5 years", "3–5 yildan beri ziyoratchilarga xizmat qilamiz", "3–5 йилдан бери зиёратчиларга хизмат қиламиз")).font(.subheadline).foregroundStyle(Color.iumrahMuted).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
            Color.iumrahLine.frame(height: 1)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(["iumrah.uz", "iumrahproject.com", "iumrah.app"], id: \.self) { host in link("globe", host, "https://" + host) }
            }.font(.footnote).foregroundStyle(Color.iumrahMuted)
            ForEach([IumrahPolicyKind.privacy, .refund, .paymentSecurity]) { kind in
                NavigationLink {
                    IumrahPolicyDetailView(kind: kind)
                } label: {
                    HStack {
                        Label(kind.title(settings.language), systemImage: kind.icon)
                        Spacer()
                        Image(systemName: "chevron.forward").accessibilityHidden(true)
                    }.font(.subheadline).frame(minHeight: IumrahFoundation.Size.minimumTapTarget)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Text(t("© 2026. Все права защищены.", "© 2026. All rights reserved.", "© 2026. Barcha huquqlar himoyalangan.", "© 2026. Барча ҳуқуқлар ҳимояланган.")).font(.footnote).foregroundStyle(Color.iumrahMuted).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.top, 16).padding(.bottom, 64)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color.iumrahInk).background(Color.iumrahPageBackground)
        .accessibilityIdentifier("iumrah.home.brandFooter")
        .task(id: isActive) {
            guard isActive else { return }
            await directory.load()
        }
        .sheet(item: $selected) { member in
            IumrahTeamProfileSheet(member: member) { selected = nil; chrome.navigate(to: .care) }
        }
    }
    private func heading(_ icon: String, _ title: String) -> some View { Label(title, systemImage: icon).font(.system(.headline, design: .default, weight: .bold)) }
    @ViewBuilder private func link(_ icon: String, _ title: String, _ address: String) -> some View { if let url = URL(string: address) { Link(destination: url) { Label(title, systemImage: icon) } } }
}
