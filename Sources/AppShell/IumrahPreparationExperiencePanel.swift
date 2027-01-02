import SwiftUI
import CryptoKit

/// A local personal checklist, never a substitute for server document status.
struct IumrahPreparationChecklist: View {
    @AppStorage private var stored: String
    private let compact: Bool
    init(session: StoredBookingSession, compact: Bool = false) {
        self.compact = compact
        // Scope to the booking credential without persisting the credential itself.
        let digest = SHA256.hash(data: Data((session.id + "|" + session.accessToken).utf8))
        let key = digest.map { String(format: "%02x", $0) }.joined()
        _stored = AppStorage(wrappedValue: "", "iumrah.preparation.checklist.v1." + key)
    }
    private var checked: Set<IumrahPreparationPolicy.ChecklistItem> { IumrahPreparationPolicy.checklist(stored) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Перед отправлением").font(.system(.title2, design: .default, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("Личный список подготовки · \(checked.count) из \(IumrahPreparationPolicy.ChecklistItem.allCases.count)").font(.subheadline).foregroundStyle(.secondary)
            ProgressView(value: Double(checked.count), total: Double(IumrahPreparationPolicy.ChecklistItem.allCases.count)).tint(.primary)
            if !compact {
            ForEach(IumrahPreparationPolicy.ChecklistItem.allCases, id: \.self) { item in
                Toggle(isOn: Binding(get: { checked.contains(item) }, set: { value in
                    var next = checked
                    if value { next.insert(item) } else { next.remove(item) }
                    stored = IumrahPreparationPolicy.encodeChecklist(next)
                })) { Text(item.title).font(.subheadline) }.tint(.primary)
            }
            Text("Отметки сохраняются на этом устройстве и не изменяют готовность документов или статус бронирования.").font(.footnote).foregroundStyle(.secondary)
            }
        }.iumrahLiveInformationCard()
    }
}

struct IumrahPreparationExperiencePanel: View {
    let page: IumrahPageDefinition
    let session: StoredBookingSession
    let checkout: IumrahCheckoutResponse?
    let isLoading: Bool
    let hasError: Bool
    let refresh: () -> Void
    let open: (IumrahPageAction) -> Void
    private var verifiedCheckout: IumrahCheckoutResponse? {
        guard let checkout, IumrahPreparationPolicy.acceptsCheckout(phase: page.phase, status: checkout.status, ok: checkout.ok) else { return nil }
        return checkout
    }
    private var requirements: [IumrahPreparationPolicy.Requirement] {
        (verifiedCheckout?.documentRequirements ?? []).map { .init(key: $0.key, kind: $0.kind, ready: $0.ready, state: $0.state) }
    }
    private var summary: IumrahPreparationPolicy.Summary? { IumrahPreparationPolicy.summary(requirements) }
    private var outboundDate: Date? { session.outboundFlight?.departureAt ?? IumrahBookingExperiencePolicy.parseDate(session.booking.generatorTrace?.outbound.departureAt) }
    private var inboundDate: Date? { session.inboundFlight?.departureAt ?? IumrahBookingExperiencePolicy.parseDate(session.booking.generatorTrace?.inbound?.departureAt) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch page.tab {
            case .home:
                if page.phase == .ready { if IumrahJourneyFlight.all(session).isEmpty { flightPanel }; documentPanel; checklistPanel }
                else { documentPanel; checklistPanel }
            case .flights: if IumrahJourneyFlight.all(session).isEmpty { flightPanel }; ticketPanel
            case .booking: journeyPanel
            case .documents: documentPanel; requirementsPanel
            case .care: carePanel
            case .hotels, .account, .together: EmptyView()
            }
            if hasError || (checkout != nil && verifiedCheckout == nil) {
                Text("Сведения о подготовке не удалось подтвердить. Обновите данные; показанные сведения могут быть устаревшими.").font(.footnote).foregroundStyle(.secondary)
                Button("Обновить данные", action: refresh).buttonStyle(IumrahSecondaryButtonStyle())
            }
        }.accessibilityIdentifier("iumrah.preparation.\(page.phase.rawValue).\(page.tab.rawValue)")
    }
    private func heading(_ value: String) -> some View { Text(value).font(.system(.title2, design: .default, weight: .bold)).accessibilityAddTraits(.isHeader) }
    private func action(_ label: String, _ perform: @escaping () -> Void) -> some View { Button(label, action: perform).buttonStyle(IumrahPrimaryButtonStyle()) }
    private func fact(_ label: String, _ detail: String, _ icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) { Text(label).font(.system(.headline, design: .default)); Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 0)
        }
    }
    private func text(_ state: IumrahPreparationPolicy.Readiness) -> String {
        switch state {
        case .unknown: return "Отдельный статус не опубликован"
        case .pending: return "Ожидается готовность"
        case .ready: return "Готово по данным сервера"
        case .attention: return "Требуется уточнение с командой"
        }
    }
    private func groupRow(_ title: String, kind: String, icon: String) -> some View {
        let state = IumrahPreparationPolicy.group(requirements, kind: kind)
        return fact(title, text(state), state == .ready ? "checkmark.circle" : icon)
    }
    private var documentPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(page.phase == .ready ? "Готовность документов" : "Подготовка поездки")
            fact("Оплата подтверждена", "Статус бронирования получен с сервера", "checkmark.circle")
            if page.phase == .preparation, let deadline = IumrahBookingExperiencePolicy.parseDate(session.documentsDeadlineAt) {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    if let mins = IumrahPreparationPolicy.countdown(deadline, now: timeline.date) {
                        fact("Ориентир подготовки", "\(mins / 1440) дн. \(mins / 60 % 24) ч \(mins % 60) мин", "clock")
                    } else { fact("Ориентир подготовки", "Срок прошёл · уточните у команды", "clock") }
                }
            }
            if let summary {
                Text("Готово требований: \(summary.ready) из \(summary.total)").font(.headline)
                ProgressView(value: Double(summary.ready), total: Double(summary.total)).tint(.primary)
                if summary.attention > 0 { Text("Требуют уточнения: \(summary.attention)").font(.footnote).foregroundStyle(.secondary) }
            } else { Text(isLoading ? "Загружаем сведения о документах" : "Подробные требования пока не опубликованы").font(.subheadline).foregroundStyle(.secondary) }
            groupRow("Визы", kind: "visa", icon: "doc.text")
            groupRow("Авиабилеты", kind: "ticket", icon: "airplane")
            groupRow("Ваучеры", kind: "voucher", icon: "bed.double")
            if requirements.contains(where: { IumrahPreparationPolicy.normalized($0.kind) == "insurance" }) { groupRow("Страховка", kind: "insurance", icon: "cross.case") }
            if let verifiedCheckout { Text("Документов в ответе сервера: \(verifiedCheckout.documents.count)").font(.caption).foregroundStyle(.secondary) }
            if page.phase == .preparation { Text("Сначала визы, затем выписка авиабилетов. Готовность остальных услуг уточняется отдельно.").font(.footnote).foregroundStyle(.secondary) }
            if page.phase == .ready && (summary.map { $0.ready < $0.total } ?? false) { Text("Общий статус и отдельные требования различаются. Уточните комплект документов у команды.").font(.footnote).foregroundStyle(.secondary) }
            action(page.tab == .documents ? "Открыть оформление и документы" : "Открыть документы") { open(.documents) }
        }.iumrahLiveInformationCard()
    }
    private var requirementsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Документы паломников")
            ForEach(IumrahPreparationPolicy.unique(requirements), id: \.key) { item in
                let original = verifiedCheckout?.documentRequirements?.first { $0.key == item.key }
                let title = original?.label.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let state = IumrahPreparationPolicy.readiness(item)
                let statusText = state == .pending && IumrahPreparationPolicy.normalized(item.state) == "submitted" ? "Подано · ожидается решение" : text(state)
                fact(title.isEmpty ? "Документ" : title, statusText, "doc.text")
            }
            if requirements.isEmpty { Text("Отдельные сведения уточняются.").font(.subheadline).foregroundStyle(.secondary) }
            action("Открыть данные паломников") { open(.passports) }
        }.iumrahLiveInformationCard()
    }
    private var checklistPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            IumrahPreparationChecklist(session: session, compact: true)
            action("Открыть чек-лист") { open(.preparation) }
        }
    }
    private var ticketPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Выписка билетов")
            groupRow("Электронные авиабилеты", kind: "ticket", icon: "ticket")
            Text("Выбранный рейс и опубликованный авиабилет — разные сведения.").font(.footnote).foregroundStyle(.secondary)
            action("Открыть документы") { open(.documents) }
        }.iumrahLiveInformationCard()
    }
    private var flightPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading(page.tab == .home ? "Ближайший рейс" : "Ваши перелёты")
            if page.tab == .home {
                if let next = IumrahPreparationPolicy.nextFlight(outbound: outboundDate, inbound: inboundDate, now: .now) { flightRow(outbound: next) }
                else { Text("Будущий рейс по сохранённому расписанию не найден. Уточните время отправления у команды.").font(.subheadline).foregroundStyle(.secondary) }
            } else {
                flightRow(outbound: true)
                Divider()
                flightRow(outbound: false)
            }
            Text("Сохранённое расписание. Изменения рейса, гейт и посадку уточняйте у авиакомпании или аэропорта.").font(.footnote).foregroundStyle(.secondary)
            action("Открыть рейсы") { open(.flights) }
        }.iumrahLiveInformationCard()
    }
    @ViewBuilder private func flightRow(outbound: Bool) -> some View {
        let offer = outbound ? session.outboundFlight : session.inboundFlight
        let trace = outbound ? session.booking.generatorTrace?.outbound : session.booking.generatorTrace?.inbound
        let date = outbound ? outboundDate : inboundDate
        let origin = offer?.origin ?? trace?.origin
        let target = offer?.destination ?? trace?.destination
        let number = offer?.flightNumber ?? trace?.flightNumbers
        let carrier = offer?.airline ?? trace?.airline
        VStack(alignment: .leading, spacing: 5) {
            Text(outbound ? "Рейс туда" : "Обратный рейс").font(.caption).foregroundStyle(.secondary)
            if let origin, let target { Text(origin + " → " + target).font(.system(.title2, design: .default, weight: .bold)) }
            if let carrier, let number { Text(carrier + " · " + number).font(.subheadline) }
            if let date, let origin, let parts = IumrahPremiumFlightLeg.localParts(ISO8601DateFormatter().string(from: date), code: origin) { Text(parts.day + " · " + parts.time + " · местное время аэропорта").font(.caption).foregroundStyle(.secondary) }
            if date == nil { Text("Расписание уточняется").font(.subheadline).foregroundStyle(.secondary) }
            if let date, IumrahPreparationPolicy.nextFlight(outbound: outboundDate, inbound: inboundDate, now: .now) == outbound {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    if let mins = IumrahPreparationPolicy.countdown(date, now: timeline.date) { Text("До вылета по расписанию: \(mins / 1440) дн. \(mins / 60 % 24) ч \(mins % 60) мин").font(.subheadline).monospacedDigit() }
                }
            }
        }
    }
    private var journeyPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Ваше проживание и встреча")
            fact("Мекка", session.booking.hotelNames.makkah.isEmpty ? "Отель уточняется" : session.booking.hotelNames.makkah + " · " + session.booking.stay.makkahCheckIn + " — " + session.booking.stay.makkahCheckOut, "bed.double")
            if session.booking.input.includeMadinah { fact("Медина", session.booking.hotelNames.madinah.isEmpty ? "Отель уточняется" : session.booking.hotelNames.madinah + " · " + (session.booking.stay.madinahCheckIn ?? "—") + " — " + (session.booking.stay.madinahCheckOut ?? "—"), "bed.double") }
            fact("Трансфер", session.transferVehicle?.modelName ?? "Автомобиль уточняется", "car.side")
            fact("Гид", session.guide?.displayName ?? "Назначение уточняется", "person.crop.circle")
            Text("Контакты водителя и место встречи уточняйте у команды.").font(.footnote).foregroundStyle(.secondary)
            action("Открыть программу") { open(.schedule) }
            action("Гид и трансфер") { open(.team) }
        }.iumrahLiveInformationCard()
    }
    private var carePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Ваше персональное сопровождение")
            fact(session.displayBookingNumber, page.phase.title, "message")
            fact("Персональный гид", session.guide?.displayName ?? "Назначение уточняется", "person.crop.circle")
            action("Написать по бронированию") { open(.care) }
            action("Гид и трансфер") { open(.team) }
        }.iumrahLiveInformationCard()
    }
}
