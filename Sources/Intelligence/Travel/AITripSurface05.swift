#if IUMRAH_AI_PILOT
import SwiftUI

extension BookingStore {
    /// Hide even the previous frame while account restoration and the root
    /// binding change independently. The owner is part of the device scope.
    func aiVisibleScope05(_ account: IumrahAccountStore) -> String? {
        guard !account.isRestoring, account.bearerToken == nil || account.isAuthenticated,
              let snapshot = journeySnapshot(accountToken: account.bearerToken),
              !snapshot.presentation.isPreview, let scope = aiStorage05?.scope,
              scope == IumrahAIStorage(account: account.iumrahID, session: account.bearerToken).scope else { return nil }
        return scope
    }
}

private extension IumrahAICopy {
    var reservationNotice05: String {
        IumrahNavigationCopy.text(language,
            "Тестовая бронь. Деньги не списываются, поставщики не получают заявку.",
            "Test booking. No charge or supplier request.",
            "Sinov broni. Pul yechilmaydi, ta’minotchilarga so‘rov yuborilmaydi.",
            "Синов брони. Пул ечилмайди, таъминотчиларга сўров юборилмайди.",
            "حجز تجريبي. لن يتم خصم أي مبلغ أو إرسال طلب إلى المورّدين.",
            "Test rezervasyonu. Ödeme alınmaz ve tedarikçilere talep iletilmez.",
            "Pemesanan uji. Tidak ada biaya atau permintaan ke pemasok.",
            "Tempahan ujian. Tiada caj atau permintaan kepada pembekal.")
    }

    var accessUntil05: String {
        IumrahNavigationCopy.text(language, "Доступно до", "Available until", "Amal qilish muddati",
            "Амал қилиш муддати", "متاح حتى", "Son erişim", "Tersedia hingga", "Tersedia sehingga")
    }

    var checkFailed05: String {
        IumrahNavigationCopy.text(language, "Не удалось обновить тестовые бронирования.",
            "Couldn’t refresh test bookings.", "Sinov bronlarini yangilab bo‘lmadi.",
            "Синов бронларини янгилаб бўлмади.", "تعذّر تحديث الحجوزات التجريبية.",
            "Test rezervasyonları güncellenemedi.", "Pemesanan uji gagal diperbarui.",
            "Tempahan ujian gagal dikemas kini.")
    }

    var question05: String {
        IumrahNavigationCopy.text(language, "Подскажите, пожалуйста, на каком этапе проверка бронирования?",
            "Could you check the status of my booking?", "Bronim holatini tekshirib bera olasizmi?",
            "Броним ҳолатини текшириб бера оласизми?", "هل يمكنكم التحقق من حالة حجزي؟",
            "Rezervasyonumun durumunu kontrol edebilir misiniz?",
            "Bisakah Anda memeriksa status pemesanan saya?", "Boleh semak status tempahan saya?")
    }
}

private struct AITripHeader05: View {
    let row: AITripRecord05
    let copy: IumrahAICopy

    var body: some View {
        let input = row.booking.input
        let travel = IumrahAITravelCopy(language: copy.language)
        let path = [copy.journeyAirport(input.originCode), copy.journeyRoute(row.route)]
            .joined(separator: copy.language.isRightToLeft ? " ← " : " → ")
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
            Text([copy.testData, travel.isolated(row.numberLabel)].joined(separator: " · "))
                .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            Text(path).font(.title3.weight(.semibold))
            Text(copy.dateLabel(input.startDate) + " – " + copy.dateLabel(input.endDate))
                .font(.subheadline).foregroundStyle(.secondary)
            Label(L10n.status(row.trip.status, copy.language), systemImage: "clock")
                .font(.subheadline.weight(.medium))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// First-class rows in the native Trips tab. The ordinary trip reducer has
/// no reference to these IDs, even when an imported pilot trip also exists.
struct AITripRows05: View {
    let select: (String) -> Void
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore

    var body: some View {
        let copy = IumrahAICopy(language: settings.language)
        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            if bookings.aiRetry05 {
                VStack(alignment: .leading) {
                    Text(copy.checkFailed05).font(.subheadline)
                    Button(copy.retry) { Task { await bookings.refreshAITrips05(force: true) } }
                        .frame(minHeight: 44).disabled(bookings.aiLoading05)
                }
                .iumrahLiveInformationCard()
            } else if bookings.aiLoading05 && bookings.aiTrips05.isEmpty {
                ProgressView(copy.testData).frame(maxWidth: .infinity)
            }
            ForEach(bookings.aiTrips05) { row in
                if bookings.aiTrip05(row.id) != nil {
                    Button {
                        guard bookings.aiTrip05(row.id) != nil else { return }
                        IumrahHaptics.selection()
                        select(row.id)
                    } label: {
                        HStack(spacing: IumrahFoundation.Space.sm) {
                            AITripHeader05(row: row, copy: copy)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .iumrahLiveInformationCard()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(copy.tripDetails)
                    .accessibilityIdentifier("iumrah.ai.booking.row")
                }
            }
        }
    }
}

/// One projection for both tabs. Care uses the existing editable, unsent
/// composer only. No live contact, attachment or payment controls are created.
struct AITripDetail05: View {
    let id: String
    let care: Bool
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var scene
    @State private var draft: String?
    @State private var focused = false
    @State private var verified = false
    @State private var unavailable = false

    private var scope: String? {
        guard !observer, !suppressed, bookings.aiTrip05(id) != nil else { return nil }
        return bookings.aiVisibleScope05(account)
    }

    private var visibleScope: String? { active && scene == .active ? scope : nil }

    var body: some View {
        let copy = IumrahAICopy(language: settings.language)
        let travel = IumrahAITravelCopy(language: settings.language)
        Group {
            if scope == nil {
                ContentUnavailableView(travel.withdrawn, systemImage: "clock.badge.questionmark")
            } else if unavailable {
                ContentUnavailableView {
                    Label(copy.checkFailed05, systemImage: "arrow.clockwise")
                } description: {
                    EmptyView()
                } actions: {
                    Button(copy.retry) { Task { await verify() } }.disabled(bookings.aiLoading05)
                }
            } else if verified, let row = bookings.aiTrip05(id) {
                ScrollView {
                    VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                        AITripHeader05(row: row, copy: copy)
                            .padding(.horizontal, IumrahDesign.pagePadding)
                        if care {
                            IumrahAICareDraftEditor(text: Binding(
                                get: { draft ?? (travel.isolated(row.numberLabel) + "\n" + copy.question05) },
                                set: { draft = $0 }
                            ), focused: $focused)
                        } else {
                            details(row, copy)
                                .padding(.horizontal, IumrahDesign.pagePadding)
                        }
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                            Text(copy.reservationNotice05)
                            if let observed = IumrahFlightIntelligencePolicy.date(row.observedAt) {
                                Text(copy.updated + " " + copy.priceTime(observed))
                            }
                            Text(copy.accessUntil05 + " " + copy.priceTime(bookings.aiTripDeadline05(row)))
                        }
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal, IumrahDesign.pagePadding)
                        if !care {
                            Button {
                                if !bookings.openAICare(id: id, chrome: chrome) { unavailable = true }
                            } label: {
                                Label(travel.prepare, systemImage: "square.and.pencil")
                            }
                            .buttonStyle(IumrahPrimaryButtonStyle())
                            .padding(.horizontal, IumrahDesign.pagePadding)
                            .accessibilityIdentifier("iumrah.ai.booking.careDraft")
                        }
                    }
                    .frame(maxWidth: 600, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, IumrahFoundation.Space.md)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await verify() }
            } else {
                ProgressView(copy.testData)
            }
        }
        .privacySensitive()
        .opacity(scene == .active ? 1 : 0)
        .navigationTitle(care ? copy.tripSupport : copy.tripDetails)
        .navigationBarTitleDisplayMode(.inline)
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .task(id: visibleScope) {
            guard visibleScope != nil else { verified = false; return }
            await verify()
        }
        .onChange(of: scope) { _, _ in
            draft = nil
            focused = false
            verified = false
        }
    }

    @MainActor private func verify() async {
        guard let expected = visibleScope else { return }
        unavailable = false
        let checked = await bookings.refreshAITrips05(force: true, id: id)
        guard !Task.isCancelled, visibleScope == expected else { return }
        verified = checked
        unavailable = !checked
    }

    private func details(_ row: AITripRecord05, _ copy: IumrahAICopy) -> some View {
        let booking = row.booking
        let people = booking.input.travelers
        return VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
            LabeledContent(copy.tripFlights, value: booking.flight)
            LabeledContent(copy.makkahName, value: booking.hotelNames.makkah)
            if booking.input.includeMadinah {
                LabeledContent(copy.madinahName, value: booking.hotelNames.madinah)
            }
            Divider()
            LabeledContent(copy.nights, value: String(booking.stay.totalNights))
            LabeledContent(copy.adults, value: String(people.adults))
            if people.children > 0 { LabeledContent(copy.children, value: String(people.children)) }
            if people.infants > 0 { LabeledContent(copy.infants, value: String(people.infants)) }
            LabeledContent(copy.rooms, value: String(people.rooms))
            Divider()
            LabeledContent(copy.perPerson, value: copy.amountLabel(row.perPersonCents))
            LabeledContent(copy.scopeGroup, value: copy.amountLabel(row.totalCents))
                .font(.headline)
        }
        .font(.subheadline)
        .iumrahLiveInformationCard()
    }
}
#endif
