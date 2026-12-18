import SwiftUI

struct IumrahPostTravelPanel: View {
    let session: StoredBookingSession
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @State private var rating = 5
    @State private var comment = ""
    @State private var submitted: IumrahTravelFeedback?
    @State private var message: String?
    @State private var submitting = false
    private var checkout: IumrahCheckoutResponse? { bookings.cachedCheckout(id: session.id, token: account.bearerToken) }
    private var accessible: Bool { bookings.journeySessions(accountToken: account.bearerToken).contains { $0.id == session.id && $0.accessToken == session.accessToken && $0.journeyCandidate.status.phase == .completed } }
    var body: some View {
        if accessible {
            VStack(alignment: .leading, spacing: 12) {
                Text("Итоги путешествия").font(IumrahType.sectionTitle)
                Text(L10n.date(session.booking.input.startDate, settings.language) + " — " + L10n.date(session.booking.input.endDate, settings.language)).font(.subheadline).foregroundStyle(.secondary)
                IumrahTravelFact(title: "Маршрут", value: session.booking.route.originCode + " → " + session.booking.route.outboundDestination, symbol: "airplane")
                IumrahTravelFact(title: "Паломники", value: String(session.booking.input.travelers.totalPeople), symbol: "person.2")
                IumrahTravelStatusLabel(status: session.effectiveStatus, language: settings.language)
                if let total = IumrahFamilyPolicy.packageTotal(session.booking.totalUsd) {
                    Text("Стоимость пакета").font(.caption).foregroundStyle(.secondary)
                    Text(total.formatted(.currency(code: "USD").locale(Locale(identifier: settings.language.localeIdentifier)))).font(.system(.title, design: .default, weight: .bold))
                }
                if let review = checkout?.paymentReview, review.paidCents >= 0 {
                    Text("Учтено при проверке оплаты").font(.caption).foregroundStyle(.secondary)
                    Text((Double(review.paidCents) / 100).formatted(.currency(code: "USD").locale(Locale(identifier: settings.language.localeIdentifier)))).font(.headline)
                    Text("Не является расчётом чистой суммы после возвратов.").font(.caption).foregroundStyle(.secondary)
                }
                Text("Стоимость пакета не является выпиской фактических платежей. Чеки, возвраты и разбивка доступны только при наличии соответствующих подтверждений.").font(.caption).foregroundStyle(.secondary)
                NavigationLink { BookingDetailView(bookingID: session.id) } label: { Text("История бронирования") }.buttonStyle(IumrahSecondaryButtonStyle())
                NavigationLink { IumrahTravelWalletScreen(bookingID: session.id) } label: { Text("Архив документов") }.buttonStyle(IumrahSecondaryButtonStyle())
                NavigationLink { BookingScheduleView(bookingID: session.id) } label: { Text("Программа путешествия") }.buttonStyle(IumrahSecondaryButtonStyle())
                Button("Обновить подтверждения оплаты") { Task { await load() } }.buttonStyle(IumrahSecondaryButtonStyle())
                Divider()
                Text("Ваши впечатления").font(.headline)
                if let feedback = submitted ?? checkout?.feedback {
                    Text("Ваша оценка: \(feedback.rating) из 5").font(.subheadline)
                    if !feedback.comment.isEmpty { Text(feedback.comment).font(.caption).foregroundStyle(.secondary) }
                } else {
                    Picker("Оценка", selection: $rating) { ForEach(1...5, id: \.self) { value in Text("\(value)").tag(value) } }.pickerStyle(.segmented)
                    TextField("Комментарий", text: $comment, axis: .vertical).lineLimit(2...5).iumrahField(.multiline)
                    Button("Отправить отзыв") { Task { await submit() } }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(submitting || comment.count > 1000)
                }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }.iumrahLiveInformationCard()
            .task(id: (account.bearerToken ?? "") + session.id) { await load() }
            .onChange(of: account.bearerToken) { _, _ in submitted = nil; comment = ""; message = nil }
        }
    }
    @MainActor private func load() async {
        guard accessible else { return }
        let token = account.bearerToken
        do { _ = try await bookings.loadCheckout(id: session.id, token: token, force: false) }
        catch { if token == account.bearerToken && accessible && !Task.isCancelled { message = "Подтверждения оплаты пока недоступны." } }
    }
    @MainActor private func submit() async {
        guard accessible, !submitting, (1...5).contains(rating), comment.count <= 1000 else { return }
        let token = account.bearerToken; submitting = true; defer { submitting = false }
        do {
            let result = try await BookingService().submitTravelFeedback(id: session.id, rating: rating, comment: comment, headers: account.authorizationHeaders(bookingToken: session.accessToken))
            guard result.ok, accessible, token == account.bearerToken, !Task.isCancelled else { return }
            submitted = result.feedback; comment = ""; message = "Отзыв получен сервером."
        } catch { if accessible && token == account.bearerToken { message = "Не удалось подтвердить отправку отзыва." } }
    }
}
