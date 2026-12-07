import SwiftUI

/// Public profiles are loaded from the existing directory; no synthetic team or office addresses.
struct IumrahHomeBrandFooter: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var chrome: AppChromeStore
    @State private var members: [IumrahPublicProfile] = []
    @State private var selected: IumrahPublicProfile?
    @State private var loaded = false
    let openSmart: () -> Void
    init(openSmart: @escaping () -> Void) { self.openSmart = openSmart }
    private func t(_ r: String, _ e: String, _ u: String, _ c: String) -> String { IumrahServiceLabels.text(settings.language, r, e, u, c) }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ZStack {
                IumrahWorldDotsMap(waveSpeed: 0.55, waveIntensity: 0.75, opacity: 0.55)
                Image("HeaderWordmarkDark").resizable().scaledToFit().frame(maxWidth: 220, maxHeight: 72).accessibilityLabel("iumrah")
            }.frame(height: 210)
            heading("heart", t("Зачем мы создали iumrah", "Why we created iumrah", "Nega iumrahni yaratdik", "Нега iumrahни яратдик"))
            Text(t("Мы создаём технологии, которые помогают семьям совершать умру самостоятельно, осознанно и без лишних сложностей.", "We build technology to help families perform Umrah independently, thoughtfully and with less difficulty.", "Oilalarga umrani mustaqil, ongli va oson ado etishga yordam beradigan texnologiyalar yaratamiz.", "Оилаларга умрани мустақил, онгли ва осон адо этишга ёрдам берадиган технологиялар яратамиз.")).foregroundStyle(.white.opacity(0.75))
            heading("target", t("Наша миссия", "Our mission", "Missiyamiz", "Миссиямиз"))
            Text(t("Сделать путешествие к святым местам доступнее, прозрачнее и свободнее. Чтобы паломники могли сосредоточиться на поклонении.", "Make journeys to holy places more accessible, transparent and flexible, so pilgrims can focus on worship.", "Muqaddas joylarga safarni qulay, shaffof va erkin qilish. Ziyoratchilar ibodatga e’tibor qaratsin.", "Муқаддас жойларга сафарни қулай, шаффоф ва эркин қилиш. Зиёратчилар ибодатга эътибор қаратсин.")).foregroundStyle(.white.opacity(0.75))
            Divider().overlay(Color.white.opacity(0.18))
            VStack(spacing: 16) {
                Label("the iumrah team", systemImage: "person.2").font(.headline).foregroundStyle(.white.opacity(0.85))
                if !members.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(members.prefix(3)) { member in
                            Button { selected = member } label: {
                                IumrahTeamAvatar(member: member, size: 80).overlay { Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1) }
                            }.buttonStyle(.plain).accessibilityLabel(member.displayName)
                        }
                    }
                } else if !loaded { ProgressView().tint(.white) }
                else { Button { chrome.openHotels(board: .guide) } label: { Label(t("Познакомиться с гидами", "Meet the guides", "Gidlar bilan tanishing", "Гидлар билан танишинг"), systemImage: "person.2") }.buttonStyle(.plain) }
                Text(t("3–5 лет служим паломникам", "Serving pilgrims for 3–5 years", "3–5 yildan beri ziyoratchilarga xizmat qilamiz", "3–5 йилдан бери зиёратчиларга хизмат қиламиз")).font(.subheadline).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
            Divider().overlay(Color.white.opacity(0.18))
            heading("globe", t("Наша география", "Our geography", "Geografiyamiz", "Географиямиз"))
            Label(t("Узбекистан, Ташкент", "Uzbekistan, Tashkent", "O‘zbekiston, Toshkent", "Ўзбекистон, Тошкент"), systemImage: "mappin.and.ellipse")
            Label(t("Саудовская Аравия, Мекка и Медина", "Saudi Arabia, Makkah and Madinah", "Saudiya Arabistoni, Makka va Madina", "Саудия Арабистони, Макка ва Мадина"), systemImage: "mappin.and.ellipse")
            Divider().overlay(Color.white.opacity(0.18))
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    heading("square.grid.2x2", t("Платформа", "Platform", "Platforma", "Платформа"))
                    row("calendar", t("Собрать умру", "Plan Umrah", "Umra tuzish", "Умра тузиш")) { chrome.openUmrahPlan() }
                    row("airplane", t("Авиабилеты", "Flights", "Aviachiptalar", "Авиачипталар")) { chrome.openHotels(board: .flights) }
                    row("bed.double", t("Отели", "Hotels", "Mehmonxonalar", "Меҳмонхоналар")) { chrome.openHotels(board: .hotels) }
                    row("suitcase", t("Поездки", "Trips", "Safarlar", "Сафарлар")) { chrome.navigate(to: .booking) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 14) {
                    heading("sparkles", t("Сервисы", "Services", "Xizmatlar", "Хизматлар"))
                    row("sparkles", IumrahServiceLabels.smart(settings.language), action: openSmart)
                    NavigationLink { ScrollView { UmrahAdvisorHomeCard().padding(16) }.navigationTitle(IumrahServiceLabels.advisor(settings.language)) } label: { Label(IumrahServiceLabels.advisor(settings.language), systemImage: "headphones").font(.subheadline) }.buttonStyle(.plain)
                    row("car.side", t("Трансфер", "Transfer", "Transfer", "Трансфер")) { chrome.openHotels(board: .transfer) }
                    row("person.2", t("Гиды", "Guides", "Gidlar", "Гидлар")) { chrome.openHotels(board: .guide) }
                    row("headphones", t("Поддержка", "Support", "Yordam", "Ёрдам")) { chrome.navigate(to: .care) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().overlay(Color.white.opacity(0.18))
            heading("info.circle", t("Информация и политики", "Information and policies", "Ma’lumot va siyosatlar", "Маълумот ва сиёсатлар"))
            NavigationLink { WhyIumrahView() } label: { Label(t("О проекте", "About", "Loyiha haqida", "Лойиҳа ҳақида"), systemImage: "info.circle") }.buttonStyle(.plain)
            row("questionmark.circle", t("Центр помощи", "Help center", "Yordam markazi", "Ёрдам маркази")) { chrome.navigate(to: .care) }
            ForEach([IumrahPolicyKind.refund, .privacy, .paymentSecurity]) { kind in
                NavigationLink { IumrahPolicyDetailView(kind: kind) } label: { Label(kind.title(settings.language), systemImage: kind.icon) }.buttonStyle(.plain)
            }
            Divider().overlay(Color.white.opacity(0.18))
            heading("phone", t("Контакты", "Contacts", "Aloqa", "Алоқа"))
            link("phone", "+998 50 889 88 45", "tel:+998508898845")
            link("paperplane", "Telegram", "https://t.me/saudiclub966")
            link("envelope", "support@iumrah.app", "mailto:support@iumrah.app")
            Divider().overlay(Color.white.opacity(0.18))
            VStack(alignment: .leading, spacing: 12) {
                ForEach(["iumrah.uz", "iumrahproject.com", "iumrah.app"], id: \.self) { host in link("globe", host, "https://" + host) }
            }.font(.footnote).foregroundStyle(.white.opacity(0.65))
            Image("HeaderWordmarkDark").resizable().scaledToFit().frame(maxWidth: 210, maxHeight: 65).opacity(0.45).frame(maxWidth: .infinity).accessibilityHidden(true)
            Text(t("© 2026. Все права защищены.", "© 2026. All rights reserved.", "© 2026. Barcha huquqlar himoyalangan.", "© 2026. Барча ҳуқуқлар ҳимояланган.")).font(.footnote).foregroundStyle(.white.opacity(0.55)).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, IumrahDesign.pagePadding)
        .padding(.top, 16).padding(.bottom, 64)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white).background(Color.black).environment(\.colorScheme, .dark)
        .accessibilityIdentifier("iumrah.home.brandFooter")
        .task {
            guard !loaded else { return }
            do {
                let values = try await ChatService().loadTeamProfiles()
                guard !Task.isCancelled else { return }
                members = Array(values.filter { !$0.isOwner && $0.roleKind.lowercased() == "guide" }.prefix(3))
                loaded = true
            } catch { if !Task.isCancelled { loaded = true } }
        }
        .sheet(item: $selected) { member in
            IumrahTeamProfileSheet(member: member) { selected = nil; chrome.navigate(to: .care) }
        }
    }
    private func heading(_ icon: String, _ title: String) -> some View { Label(title, systemImage: icon).font(.system(.headline, design: .default, weight: .bold)) }
    private func row(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View { Button(action: action) { Label(title, systemImage: icon).font(.subheadline).fixedSize(horizontal: false, vertical: true) }.buttonStyle(.plain) }
    @ViewBuilder private func link(_ icon: String, _ title: String, _ address: String) -> some View { if let url = URL(string: address) { Link(destination: url) { Label(title, systemImage: icon) } } }
}
