import SwiftUI

/// The two pre-payment contexts share one data-bound status/next-action panel.
/// It displays no credentials, payment requisites or private passport contents.
struct IumrahBookingExperiencePanel: View {
    let page: IumrahPageDefinition
    let session: StoredBookingSession
    let checkout: IumrahCheckoutResponse?
    let isLoading: Bool
    let hasError: Bool
    let refresh: () -> Void
    let open: (IumrahPageAction) -> Void

    private var phase: IumrahJourneyPhase { page.phase }
    private var state: IumrahBookingExperiencePolicy.CheckoutState {
        IumrahBookingExperiencePolicy.checkoutState(phase: session.journeyCandidate.status.phase, checkoutStatus: checkout?.status)
    }
    private var passportProgress: (attached: Int, expected: Int)? {
        guard state == .verification || state == .payment else { return nil }
        return IumrahBookingExperiencePolicy.passportProgress(expected: session.booking.input.travelers.totalPeople, returned: checkout?.travelers.count, attached: checkout?.travelers.filter(\.hasPassport).count)
    }
    private var receipt: IumrahBookingExperiencePolicy.ReceiptState {
        IumrahBookingExperiencePolicy.receiptState(statuses: checkout?.receipts.map(\.reviewStatus) ?? [], received: session.paymentReceivedAt != nil || checkout?.paymentReview?.satisfied == true || (checkout?.paymentReview?.paidCents ?? 0) > 0)
    }
    private var payable: Double? {
        guard state == .payment, !hasError, receipt == .none else { return nil }
        return IumrahBookingExperiencePolicy.validMoney(checkout?.rewards?.payableUsd)
    }
    private func money(_ value: Double) -> String { value.formatted(.currency(code: "USD").locale(Locale(identifier: "ru_RU"))) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page.tab {
            case .home: homePanel
            case .hotels: hotelPanel
            case .booking: overviewPanel
            case .documents, .account: passportsPanel
            case .care: carePanel
            case .flights: EmptyView()
            }
            if hasError || state == .conflict {
                Text(state == .conflict ? "Данные оформления и статус поездки обновляются. Повторите синхронизацию." : "Не удалось обновить сведения об оформлении. Показаны доступные данные бронирования.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Обновить данные", action: refresh).buttonStyle(IumrahSecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("iumrah.booking.experience.\(phase.rawValue).\(page.tab.rawValue)")
    }
    private func title(_ value: String) -> some View { Text(value).font(.system(.title2, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader) }
    private func fact(_ title: String, _ subtitle: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(.headline, design: .rounded))
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
    private func action(_ title: String, _ target: IumrahPageAction) -> some View {
        Button(title) { open(target) }.buttonStyle(IumrahPrimaryButtonStyle())
    }
    @ViewBuilder private func deadline(_ date: Date?, label: String, expired: String) -> some View {
        if let date {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                let seconds = IumrahBookingExperiencePolicy.remaining(until: date, now: timeline.date)
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(.caption).foregroundStyle(.secondary)
                    Text(seconds == 0 ? expired : String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60))
                        .font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                    Text("Истечение времени само по себе не меняет статус поездки.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.iumrahLiveInformationCard()
        }
    }
    private var homePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if phase == .verification {
                title("Проверка вашей поездки")
                deadline(session.availabilityEstimateDeadline, label: "Ориентир времени проверки", expired: "Проверка продолжается")
                VStack(alignment: .leading, spacing: 14) {
                    fact("Авиабилеты", session.booking.flight.isEmpty ? "Детали уточняются" : "Выбраны · подтверждение всей заявки ожидается", symbol: "airplane")
                    Divider()
                    fact("Отель в Мекке", hotelName(session.booking.hotelNames.makkah), symbol: "bed.double")
                    if session.booking.input.includeMadinah {
                        Divider(); fact("Отель в Медине", hotelName(session.booking.hotelNames.madinah), symbol: "bed.double")
                    }
                    Divider(); fact("Услуги поездки", "Состав доступен в деталях. Отдельные результаты проверки пока не опубликованы.", symbol: "suitcase")
                    if session.pendingChangeConfirmation == true { fact("Изменения заявки", "Ожидается подтверждение изменений", symbol: "clock") }
                }.iumrahLiveInformationCard()
                action("Открыть состав поездки", .overview)
                passportsPanel
            } else {
                title("Завершите оформление")
                if receipt == .none {
                    deadline(IumrahBookingExperiencePolicy.parseDate(session.priceLockExpiresAt), label: "Срок фиксации стоимости", expired: "Уточните актуальность стоимости")
                } else if receipt == .reviewing {
                    deadline(IumrahBookingExperiencePolicy.parseDate(session.paymentConfirmationDeadlineAt), label: "Ориентир проверки платежа", expired: "Проверка платежа продолжается")
                }
                VStack(alignment: .leading, spacing: 12) {
                    fact("Наличие подтверждено", "Серверный статус: ожидание оплаты", symbol: "checkmark.circle")
                    Divider()
                    fact("Паспорта паломников", passportText, symbol: "person.text.rectangle")
                    Divider()
                    fact("Условия бронирования", "Ознакомьтесь с правилами оплаты и возврата", symbol: "doc.text")
                    Divider()
                    fact("Оплата", receiptText, symbol: "creditcard")
                    if let payable { Text("К оплате: " + money(payable)).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit() }
                    else if receipt == .none { Text("Актуальная сумма к оплате доступна после проверки оформления.").font(.footnote).foregroundStyle(.secondary) }
                }.iumrahLiveInformationCard()
                action(receipt == .none ? "Перейти к оформлению" : "Открыть статус оплаты", .payment)
            }
        }
    }
    private var passportText: String {
        if let progress = passportProgress { return "Прикреплено \(progress.attached) из \(progress.expected)" }
        return isLoading ? "Загружаем сведения" : "Проверьте данные участников в оформлении"
    }
    private var receiptText: String {
        guard state == .payment else { return "Актуальный статус оплаты уточняется" }
        switch receipt {
        case .none: return "Ожидается оплата"
        case .reviewing: return "Чек или платёж получен · ожидается проверка"
        case .approved: return "Чек одобрен · ожидается обновление статуса бронирования"
        case .rejected: return "Чек не принят · свяжитесь с поддержкой"
        case .unknown: return "Статус чека уточняется"
        }
    }
    private var passportsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Данные паломников")
            fact("Участники поездки", "\(session.booking.input.travelers.totalPeople) чел.", symbol: "person.2")
            fact("Паспорта", passportText, symbol: "person.text.rectangle")
            if let progress = passportProgress {
                ProgressView(value: Double(progress.attached), total: Double(progress.expected)).tint(.primary)
            }
            action("Открыть паспорта", .passports)
        }.iumrahLiveInformationCard()
    }
    private func hotelName(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Название уточняется" : name }
    private var hotelPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Выбранное проживание")
            fact(hotelName(session.booking.hotelNames.makkah), "Мекка · \(session.booking.stay.makkahCheckIn) — \(session.booking.stay.makkahCheckOut)", symbol: "bed.double")
            if session.booking.input.includeMadinah {
                Divider(); fact(hotelName(session.booking.hotelNames.madinah), "Медина · \(session.booking.stay.madinahCheckIn ?? "—") — \(session.booking.stay.madinahCheckOut ?? "—")", symbol: "bed.double")
            }
            Text("Доступность проверяется в составе заявки. Изменения согласовываются с командой.").font(.footnote).foregroundStyle(.secondary)
            action("Уточнить проживание", .care)
        }.iumrahLiveInformationCard()
    }
    private var overviewPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Ваш пакет")
            fact(session.displayBookingNumber, session.booking.route.originCode + " → " + session.booking.route.outboundDestination, symbol: "suitcase")
            fact("Даты поездки", session.booking.input.startDate + " — " + session.booking.input.endDate, symbol: "calendar")
            fact("Паломники", "\(session.booking.input.travelers.totalPeople) чел. · \(session.booking.input.travelers.rooms) ном.", symbol: "person.2")
            if let total = IumrahBookingExperiencePolicy.validMoney(session.booking.totalUsd) {
                Text(phase == .verification ? "Предварительная стоимость" : "Стоимость пакета по бронированию").font(.caption).foregroundStyle(.secondary)
                Text(money(total)).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
            }
            if let payable { Text("К оплате по данным оформления: " + money(payable)).font(.subheadline) }
            action("Открыть бронирование", .overview)
        }.iumrahLiveInformationCard()
    }
    private var carePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Помощь по вашей заявке")
            fact(session.displayBookingNumber, phase.title, symbol: "message")
            Text("Команда поможет уточнить наличие, условия оформления и дальнейшие действия.").font(.subheadline).foregroundStyle(.secondary)
            action("Написать по бронированию", .care)
        }.iumrahLiveInformationCard()
    }
}
