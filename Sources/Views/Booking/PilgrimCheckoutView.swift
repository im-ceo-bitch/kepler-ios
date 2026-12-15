import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit
import AuthenticationServices

private enum IumrahActivationMethod: String, CaseIterable, Identifiable {
    case email
    case sms

    var id: String { rawValue }
}

private enum IumrahCheckoutLoginMethod: String, CaseIterable, Identifiable {
    case email
    case sms

    var id: String { rawValue }
}


enum PilgrimCheckoutPresentation {
    case screen
    case bookingStatus
}

struct PilgrimCheckoutView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.iumrahTabIsActive) private var activeTab
    @Environment(\.scenePhase) private var scenePhase

    let bookingID: String
    let presentation: PilgrimCheckoutPresentation

    init(bookingID: String, presentation: PilgrimCheckoutPresentation = .screen) {
        self.bookingID = bookingID
        self.presentation = presentation
    }

    private var checkout: IumrahCheckoutResponse? {
        bookings.cachedCheckout(id: bookingID, token: account.bearerToken)
    }
    private struct CheckoutTaskKey: Hashable {
        let bookingID: String
        let status: String?
        let accountToken: String?
        let accessToken: String?
        let visible: Bool
    }
    private var checkoutTaskKey: CheckoutTaskKey {
        .init(bookingID: bookingID, status: session?.effectiveStatus, accountToken: account.bearerToken, accessToken: session?.accessToken, visible: activeTab && scenePhase == .active)
    }
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var activationMethod: IumrahActivationMethod = .email
    @State private var activationEmail = ""
    @State private var activationEmailChallengeID = ""
    @State private var activationEmailCode = ""
    @State private var activationPhone = "+998"
    @State private var activationSMSChallengeID = ""
    @State private var activationSMSCode = ""
    @State private var appleNonce = ""
    @State private var isAppleSigningIn = false
    @State private var isGoogleSigningIn = false
    @State private var existingLoginMethod: IumrahCheckoutLoginMethod = .email
    @State private var existingLoginEmail = ""
    @State private var existingLoginEmailChallengeID = ""
    @State private var existingLoginEmailCode = ""
    @State private var existingLoginSMSChallengeID = ""
    @State private var existingLoginSMSCode = ""
    @State private var existingLoginPhone = "+998"
    @State private var showExistingAccountLogin = false
    @State private var screenPrimaryPage: BookingPrimaryPage = .status
    @State private var isSubmittingAccount = false
    @State private var travelerEditor: IumrahTravelerForm?
    @State private var paymentMethod = "visa"
    @State private var receiptPhoto: PhotosPickerItem?
    @State private var isUploadingReceipt = false
    @State private var paymeQRImage: UIImage?
    @State private var friendsSummaryLocal: IumrahFriendsBookingSummary?
    @State private var friendsSummaryOwner: String?
    private var friendsSummary: IumrahFriendsBookingSummary? {
        guard accountMatchesTrip else { return nil }
        return friendsSummaryOwner == account.bearerToken ? (bookings.cachedCheckoutFriends(id: bookingID, token: account.bearerToken) ?? friendsSummaryLocal) : bookings.cachedCheckoutFriends(id: bookingID, token: account.bearerToken)
    }
    @State private var giftCode = ""
    @State private var isApplyingFriendBenefit = false
    @State private var confirmCreditAmount: Int? = nil
    @AppStorage(IumrahReferralLink.codeKey) private var referralCode = ""
    @AppStorage(IumrahReferralLink.consentKey) private var referralConsent = false
    @State private var friendsMessage: String?
    @State private var showBookingPage = false

    private let service = IumrahAccountService()
    private let bookingService = BookingService()
    private var session: StoredBookingSession? { bookings.booking(id: bookingID) }
    private var checkoutState: IumrahBookingExperiencePolicy.CheckoutState {
        IumrahBookingExperiencePolicy.checkoutState(phase: session?.journeyCandidate.status.phase, checkoutStatus: checkout?.status)
    }
    private var isPaymentPending: Bool { checkoutState == .payment }
    private func hasRecordedPayment(_ value: IumrahCheckoutResponse) -> Bool {
        session?.paymentReceivedAt != nil || value.paymentReview?.satisfied == true || (value.paymentReview?.paidCents ?? 0) > 0
    }
    private func canAttachReceipt(_ value: IumrahCheckoutResponse, method: String) -> Bool {
        IumrahBookingExperiencePolicy.canSubmitReceipt(
            state: IumrahBookingExperiencePolicy.checkoutState(phase: session?.journeyCandidate.status.phase, checkoutStatus: value.status),
            accountMatches: IumrahSeamlessBookingPolicy.sameIdentity(account.iumrahID, value.iumrahID),
            hasToken: account.bearerToken != nil, methodAvailable: paymentOptions(value).contains(method),
            hasAuthoritativeAmount: IumrahBookingExperiencePolicy.validMoney(value.rewards?.payableUsd) != nil,
            receiptCount: value.receipts.count, received: hasRecordedPayment(value))
    }
    private var isAvailabilityChecking: Bool { checkoutState == .verification }
    private var isTravelerEditingAllowed: Bool { isAvailabilityChecking || isPaymentPending }
    private var shouldShowDocuments: Bool {
        guard let checkout else { return false }
        return !checkout.documents.isEmpty || !checkout.receipts.isEmpty || ["paid", "booking_confirmed", "documents_ready", "ready_to_travel", "in_trip", "completed"].contains(checkout.status.lowercased())
    }
    private var accountMatchesTrip: Bool {
        guard let checkout, let id = account.iumrahID else { return false }
        return IumrahSeamlessBookingPolicy.sameIdentity(id, checkout.iumrahID)
    }

    var body: some View {
        Group {
            if presentation == .screen {
                BookingDetailView(bookingID: bookingID, initialPage: .status)
            } else {
                embeddedStatusBody
            }
        }
        .task(id: checkoutTaskKey) {
            guard presentation == .bookingStatus, activeTab, scenePhase == .active else { return }
            await loadCheckout()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
                guard !Task.isCancelled else { break }
                await loadCheckout()
            }
        }
        .sheet(item: $travelerEditor) { traveler in
            TravelerFormEditorSheet(
                bookingID: bookingID,
                traveler: traveler,
                language: settings.language,
                onSaved: { Task { await loadCheckout(showLoader: false) } }
            )
            .environmentObject(account)
        }
        .onChange(of: checkoutTaskKey) { _, _ in
            paymeQRImage = nil
        }
        .onChange(of: checkout?.payment.paymeQRURL) { _, _ in paymeQRImage = nil }
        .onChange(of: receiptPhoto) { _, item in
            guard let item else { return }
            Task { await uploadReceipt(item) }
        }
    }

    private var screenBody: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                BookingPageSwitcher(
                    selection: screenPrimaryPage,
                    onBooking: { dismiss() },
                    onStatus: { withAnimation(.snappy(duration: 0.24)) { screenPrimaryPage = .status } },
                    onSchedule: { withAnimation(.snappy(duration: 0.24)) { screenPrimaryPage = .schedule } }
                )

                if screenPrimaryPage == .schedule, let session {
                    BookingItineraryCalendarView(
                        bookingID: session.id,
                        startDate: session.booking.input.startDate,
                        endDate: session.booking.input.endDate,
                        booking: session.booking,
                        presentation: .fullScreen
                    )
                    .transition(.opacity)
                } else {
                    hero
                    checkoutContent(includeProgress: true)
                    if let session {
                        IumrahTelegramConnectCard(
                            session: session,
                            accountToken: account.bearerToken,
                            style: .compact
                        )
                    }
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 48)
        }
        .background(Color.iumrahPageBackground)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(tr("Pilgrim details & payment", "Данные и оплата", "Ma’lumotlar va to‘lov", "Маълумотлар ва тўлов"))
                        .font(.headline)
                        .lineLimit(1)
                    if let id = checkout?.iumrahID ?? session?.displayPilgrimID {
                        Text("iumrah ID \(normalizedID(id))")
                            .font(.caption2.monospaced().weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .iumrahInternalNavigation()
    }

    private var embeddedStatusBody: some View {
        VStack(spacing: 18) {
            checkoutContent(includeProgress: false)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func checkoutContent(includeProgress: Bool) -> some View {
        if session?.isCheckingAvailability == true && checkout == nil {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "clock").font(.title2).padding(12).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
                Text(tr("Nothing to do yet", "Пока ничего делать не нужно", "Hozircha hech narsa qilish shart emas", "Ҳозирча ҳеч нарса қилиш шарт эмас")).font(.title2.bold())
                Text(tr("We are checking your trip. Passport and payment actions will appear after confirmation.", "Проверяем наличие. Паспорта можно подготовить заранее; оплата откроется после подтверждения.", "Safar tekshirilmoqda. Tasdiqdan keyin pasport va to‘lov ochiladi.", "Сафар текширилмоқда. Тасдиқдан кейин паспорт ва тўлов очилади.")).font(.subheadline).foregroundStyle(.secondary)
                NavigationLink { IumrahBookingPassportsView(bookingID: bookingID) } label: {
                    Text("Открыть паспорта")
                }.buttonStyle(IumrahSecondaryButtonStyle())
            }.frame(maxWidth: .infinity, alignment: .leading).iumrahCard()
        } else if isLoading && checkout == nil {
            loadingCard
        } else if let checkout {
            if checkoutState == .conflict || checkoutState == .unavailable {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Уточняем статус оформления").font(.headline)
                    Text("Статус бронирования и сведения об оформлении пока не совпадают. Реквизиты и операции недоступны до обновления.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Обновить данные") { Task { await bookings.refreshJourneyStatuses(); await loadCheckout(showLoader: false) } }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                }.iumrahCard()
            } else if accountMatchesTrip {
                if includeProgress { progressCard(checkout) }
                travelersCard(checkout)

                if isAvailabilityChecking {
                    availabilityPaymentLockedCard
                    documentsLockedCard
                    guideTransferCheckoutCard(enabled: false)
                } else if isPaymentPending {
                    paymentCard(checkout)
                    documentsLockedCard
                    guideTransferCheckoutCard(enabled: false)
                } else if isPostPaymentStatus(checkout.status) {
                    if let session {
                        IumrahPaidReceiptCard(
                            session: session,
                            checkout: checkout,
                            receipt: checkout.receipts.first(where: { $0.reviewStatus.lowercased() == "approved" }) ?? checkout.receipts.first
                        )
                    }
                    documentsCard(checkout)
                    guideTransferCheckoutCard(enabled: session?.guide != nil || ["booking_confirmed", "documents_ready", "ready_to_travel", "in_trip", "completed"].contains(checkout.status.lowercased()))
                } else {
                    Text("Операции оформления недоступны для текущего статуса.").font(.subheadline).foregroundStyle(.secondary).iumrahCard()
                }
            } else if isAvailabilityChecking {
                if includeProgress { progressCard(checkout) }
                NavigationLink { IumrahBookingPassportsView(bookingID: bookingID) } label: {
                    Text(tr("Attach passports", "Прикрепить паспорта", "Pasportlarni biriktirish", "Паспортларни бириктириш"))
                }.buttonStyle(IumrahPrimaryButtonStyle())
                availabilityPaymentLockedCard
                documentsLockedCard
            } else {
                IumrahBookingAccessCard(bookingID: bookingID)
            }
        } else if session != nil {
            IumrahBookingAccessCard(bookingID: bookingID)
        }

        if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            Button(tr("Retry", "Повторить", "Qayta urinish", "Қайта уриниш")) {
                Task { await loadCheckout(showLoader: false) }
            }.buttonStyle(.bordered)
        }
    }

    private var availabilityPaymentLockedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IumrahIconBadge(systemName: "creditcard", role: .payment, size: 44, symbolSize: 17, cornerRadius: 15)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Payment opens after confirmation", "Оплата откроется после подтверждения", "To‘lov tasdiqdan keyin ochiladi", "Тўлов тасдиқдан кейин очилади"))
                        .font(.subheadline.weight(.semibold))
                    Text(tr(
                        "Attach the passport information page for every pilgrim now. Invoice and payment details stay hidden until availability is confirmed.",
                        "Сейчас прикрепите страницу паспорта с данными для каждого паломника. Инвойс и реквизиты оплаты появятся после подтверждения наличия.",
                        "Hozir har bir ziyoratchining pasport ma’lumotlar sahifasini biriktiring. Invoice va to‘lov rekvizitlari mavjudlik tasdiqlangach ochiladi.",
                        "Ҳозир ҳар бир зиёратчининг паспорт маълумотлар саҳифасини бириктиринг. Invoice ва тўлов реквизитлари мавжудлик тасдиқлангач очилади."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.7)
        }
    }

    private var documentsLockedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IumrahIconBadge(systemName: "lock.doc.fill", role: .document, size: 44, symbolSize: 17, cornerRadius: 15)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Travel documents", "Документы поездки", "Safar hujjatlari", "Сафар ҳужжатлари"))
                        .font(.subheadline.weight(.semibold))
                    Text(tr(
                        "Airline tickets, visa and booking references become available after payment and booking confirmation.",
                        "Авиабилеты, виза и номера бронирований будут доступны после оплаты и подтверждения бронирования.",
                        "Aviachiptalar, viza va bron raqamlari to‘lov hamda bron tasdiqlangach ochiladi.",
                        "Авиачипталар, виза ва брон рақамлари тўлов ҳамда брон тасдиқлангач очилади."
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

    }

    @ViewBuilder
    private func guideTransferCheckoutCard(enabled: Bool) -> some View {
        if enabled {
            NavigationLink {
                IumrahGuideTransferView(bookingID: bookingID)
            } label: {
                HStack(spacing: 13) {
                    IumrahIconBadge(systemName: "person.badge.shield.checkmark.fill", role: .transfer, size: 46, symbolSize: 18, cornerRadius: 15)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr("Guide & transfer", "Гид и трансфер", "Gid va transfer", "Гид ва трансфер"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(tr("Contacts, transfer details and airport meeting photo.", "Контакты, данные трансфера и фото для встречи в аэропорту.", "Kontaktlar, transfer va aeroportdagi uchrashuv rasmi.", "Контактлар, трансфер ва аэропортдаги учрашув расми."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(16)
                .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 13) {
                IumrahIconBadge(systemName: "lock.fill", role: .transfer, size: 46, symbolSize: 18, cornerRadius: 15)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Guide & transfer", "Гид и трансфер", "Gid va transfer", "Гид ва трансфер"))
                        .font(.subheadline.weight(.semibold))
                    Text(tr("Opens after booking confirmation and team assignment.", "Откроется после подтверждения бронирования и назначения команды.", "Bron tasdiqlanib, jamoa tayinlangach ochiladi.", "Брон тасдиқланиб, жамоа тайинлангач очилади."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)
            .background(Color.iumrahCardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    
        }
    }

    private func isPostPaymentStatus(_ raw: String) -> Bool {
        ["paid", "booking_confirmed", "documents_ready", "ready_to_travel", "in_trip", "completed"].contains(raw.lowercased())
    }


    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(isAvailabilityChecking
                         ? tr("We are checking availability", "Проверяем наличие", "Mavjudlik tekshirilmoqda", "Мавжудлик текширилмоқда")
                         : tr("Continue your booking", "Продолжите оформление", "Bronni davom ettiring", "Бронни давом эттиринг"))
                        .font(.system(size: 29, weight: .bold, design: .default))
                        .tracking(-0.5)
                    Text(isAvailabilityChecking
                         ? tr(
                            "You can safely close the app — we will update the status automatically. Attach each pilgrim passport now so payment can start immediately after confirmation.",
                            "Вы можете спокойно закрыть приложение — статус обновится автоматически. Сейчас прикрепите паспорта паломников, чтобы после подтверждения сразу перейти к оплате.",
                            "Ilovani bemalol yopishingiz mumkin — holat avtomatik yangilanadi. Tasdiqdan keyin darhol to‘lovga o‘tish uchun hozir ziyoratchilar pasportlarini biriktiring.",
                            "Иловани бемалол ёпишингиз мумкин — ҳолат автоматик янгиланади. Тасдиқдан кейин дарҳол тўловга ўтиш учун ҳозир зиёратчилар паспортларини бириктиринг."
                         )
                         : tr(
                            "Attach the passports, then complete payment when it opens. Manual passport fields remain optional.",
                            "Прикрепите паспорта, затем оплатите, когда этап откроется. Ручное заполнение паспортных данных остаётся необязательным.",
                            "Pasportlarni biriktiring, keyin to‘lov ochilganda to‘lang. Pasport ma’lumotlarini qo‘lda kiritish ixtiyoriy.",
                            "Паспортларни бириктиринг, кейин тўлов очилганда тўланг. Паспорт маълумотларини қўлда киритиш ихтиёрий."
                         ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                IumrahIconBadge(
                    systemName: "person.text.rectangle.fill",
                    role: .profile,
                    size: 50,
                    symbolSize: 21,
                    cornerRadius: 17
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahCard()
    }

    private var loadingCard: some View {
        HStack(spacing: 13) {
            ProgressView()
            Text(tr("Loading secure checkout…", "Загружаем защищённое оформление…", "Himoyalangan sahifa yuklanmoqda…", "Ҳимояланган саҳифа юкланмоқда…"))
                .font(.subheadline.weight(.medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahCard()
    }

    private func activationCard(_ value: IumrahCheckoutResponse) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            stageHeader(
                number: "01",
                icon: "person.badge.key.fill",
                title: tr("Activate your iumrah account", "Активируйте аккаунт iumrah", "iumrah akkauntingizni faollashtiring", "iumrah аккаунтингизни фаоллаштиринг")
            )

            Label("iumrah Security", systemImage: "checkmark.shield.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            Text(tr(
                "Confirm your email or phone with a one-time code. You won't need to create a password.",
                "Подтвердите почту или телефон одноразовым кодом. Создавать пароль не нужно.",
                "Email yoki telefon raqamingizni bir martalik kod bilan tasdiqlang. Parol talab qilinmaydi.",
                "Email ёки телефон рақамингизни бир марталик код билан тасдиқланг. Парол талаб қилинмайди."
            ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                TextField(tr("Invitation code (optional)", "Код приглашения (необязательно)", "Taklif kodi (ixtiyoriy)", "Таклиф коди (ихтиёрий)"), text: $referralCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 14))
                if !referralCode.isEmpty {
                    Toggle(tr("Share my name, ID and invitation status with my inviter", "Разрешаю показать пригласившему моё имя, ID и статус приглашения", "Ismim, ID va taklif holatini ulashishga roziman", "Исмим, ID ва таклиф ҳолатини улашишга розиман"), isOn: $referralConsent).font(.caption)
                }
            }
            Picker("", selection: $activationMethod) {
                Text("Email").tag(IumrahActivationMethod.email)
                Text("SMS").tag(IumrahActivationMethod.sms)
            }
            .pickerStyle(.segmented)
            .onChange(of: activationMethod) { _, _ in
                errorMessage = nil
                activationEmailChallengeID = ""
                activationEmailCode = ""
                activationSMSChallengeID = ""
                activationSMSCode = ""
            }

            if activationMethod == .email {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 11) {
                        Image(systemName: "envelope.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                        TextField("name@example.com", text: $activationEmail)
                            .keyboardType(.emailAddress)
                            .textContentType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(!activationEmailChallengeID.isEmpty)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 54)
                    .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

                    if !activationEmailChallengeID.isEmpty {
                        HStack(spacing: 11) {
                            Image(systemName: "number.square.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            TextField(tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"), text: $activationEmailCode)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .font(.body.monospaced())
                                .onChange(of: activationEmailCode) { _, raw in
                                    let digits = String(raw.filter(\.isNumber).prefix(6))
                                    if digits != raw { activationEmailCode = digits }
                                }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

                        Text(tr(
                            "We sent a verification code to your email. It expires in 10 minutes.",
                            "Мы отправили код подтверждения на почту. Он действует 10 минут.",
                            "Tasdiqlash kodi emailingizga yuborildi. U 10 daqiqa amal qiladi.",
                            "Тасдиқлаш коди emailingizга юборилди. У 10 дақиқа амал қилади."
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 11) {
                        Image(systemName: "phone.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: 22)
                        TextField("+998 90 123 45 67", text: $activationPhone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .disabled(!activationSMSChallengeID.isEmpty)
                            .onChange(of: activationPhone) { _, raw in
                                let formatted = activationPhoneInput(raw)
                                if formatted != raw { activationPhone = formatted }
                            }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 54)
                    .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

                    if activationSMSCovered {
                        if activationSMSChallengeID.isEmpty {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "message.badge.fill")
                                    .foregroundStyle(Color.blue)
                                Text(tr(
                                    "We will send a one-time confirmation code to this Uzbekistan number through DevSMS.",
                                    "Мы отправим одноразовый код подтверждения на этот номер Узбекистана через DevSMS.",
                                    "Ushbu O‘zbekiston raqamiga DevSMS orqali bir martalik tasdiqlash kodi yuboramiz.",
                                    "Ушбу Ўзбекистон рақамига DevSMS орқали бир марталик тасдиқлаш коди юборамиз."
                                ))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.blue.opacity(0.18), lineWidth: 0.8) }
                        } else {
                            HStack(spacing: 11) {
                                Image(systemName: "number.square.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)
                                TextField(tr("6-digit SMS code", "Код SMS из 6 цифр", "6 xonali SMS kodi", "6 хонали SMS коди"), text: $activationSMSCode)
                                    .keyboardType(.numberPad)
                                    .textContentType(.oneTimeCode)
                                    .font(.body.monospaced())
                                    .onChange(of: activationSMSCode) { _, raw in
                                        let digits = String(raw.filter(\.isNumber).prefix(6))
                                        if digits != raw { activationSMSCode = digits }
                                    }
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 54)
                            .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

                            Text(tr(
                                "The code was sent by DevSMS and is valid for 10 minutes.",
                                "Код отправлен через DevSMS и действует 10 минут.",
                                "Kod DevSMS orqali yuborildi va 10 daqiqa amal qiladi.",
                                "Код DevSMS орқали юборилди ва 10 дақиқа амал қилади."
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.bubble.fill")
                                .foregroundStyle(Color.orange)
                            Text(tr(
                                "SMS is temporarily unavailable for this country. Please continue by email or use your Google or Apple account. SMS currently supports only Uzbekistan numbers beginning with +998.",
                                "SMS для этой страны временно недоступны. Продолжите по электронной почте или воспользуйтесь аккаунтом Google или Apple. Сейчас SMS поддерживает только номера Узбекистана, начинающиеся с +998.",
                                "Bu davlat uchun SMS vaqtincha mavjud emas. Email orqali davom eting yoki Google/Apple akkauntingizdan foydalaning. Hozir SMS faqat +998 bilan boshlanuvchi O‘zbekiston raqamlarini qo‘llaydi.",
                                "Бу давлат учун SMS вақтинча мавжуд эмас. Email орқали давом этинг ёки Google/Apple аккаунтингиздан фойдаланинг. Ҳозир SMS фақат +998 билан бошланувчи Ўзбекистон рақамларини қўллайди."
                            ))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.orange.opacity(0.18), lineWidth: 0.8) }
                    }
                }
            }

            Button {
                Task {
                    switch activationMethod {
                    case .email:
                        if activationEmailChallengeID.isEmpty { await startEmailActivation(value) }
                        else { await confirmEmailActivation(value) }
                    case .sms:
                        if activationSMSChallengeID.isEmpty { await startSMSActivation(value) }
                        else { await confirmSMSActivation(value) }
                    }
                }
            } label: {
                HStack {
                    if isSubmittingAccount { ProgressView().tint(.white) }
                    Text(activationPrimaryTitle)
                    
                    
                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!activationPrimaryReady || isSubmittingAccount || !isTravelerEditingAllowed)

            if activationMethod == .email && !activationEmailChallengeID.isEmpty {
                HStack {
                    Button {
                        activationEmailChallengeID = ""
                        activationEmailCode = ""
                        errorMessage = nil
                    } label: {
                        Text(tr("Change email", "Изменить почту", "Emailni o‘zgartirish", "Emailни ўзгартириш"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        Task { await startEmailActivation(value) }
                    } label: {
                        Text(tr("Send again", "Отправить ещё раз", "Qayta yuborish", "Қайта юбориш"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSubmittingAccount)
                }
            }

            if activationMethod == .sms && !activationSMSChallengeID.isEmpty {
                HStack {
                    Button {
                        activationSMSChallengeID = ""
                        activationSMSCode = ""
                        errorMessage = nil
                    } label: {
                        Text(tr("Change number", "Изменить номер", "Raqamni o‘zgartirish", "Рақамни ўзгартириш"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        Task { await startSMSActivation(value) }
                    } label: {
                        Text(tr("Send again", "Отправить ещё раз", "Qayta yuborish", "Қайта юбориш"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSubmittingAccount)
                }
            }

            HStack(spacing: 10) {
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                Text(tr("or", "или", "yoki", "ёки"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
            }

            IumrahLocalizedAppleAuthButton(
                title: tr("Continue with Apple", "Продолжить с Apple", "Apple bilan davom etish", "Apple билан давом этиш"),
                isDisabled: isSubmittingAccount || isGoogleSigningIn || !isTravelerEditingAllowed,
                onRequest: prepareActivationAppleSignIn,
                onCompletion: completeActivationAppleSignIn
            )

            IumrahGoogleAuthButton(
                title: tr("Continue with Google", "Продолжить с Google", "Google bilan davom etish", "Google билан давом этиш"),
                isDisabled: isSubmittingAccount || isAppleSigningIn || isGoogleSigningIn || !isTravelerEditingAllowed
            ) {
                startActivationGoogleSignIn()
            }

            Button {
                errorMessage = nil
                showExistingAccountLogin = true
            } label: {
                Text(value.accountActive
                    ? tr("Sign in to your account", "Войти в существующий аккаунт", "Akkauntga kirish", "Аккаунтга кириш")
                    : tr("I already have an iumrah account", "У меня уже есть аккаунт iumrah", "Menda iumrah akkaunti bor", "Менда iumrah аккаунти бор"))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        }
        .iumrahCard()
    }

    private func loginCard(_ value: IumrahCheckoutResponse) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            stageHeader(number: "01", icon: "person.crop.circle.badge.checkmark", title: tr("Use an existing iumrah account", "Войдите в существующий аккаунт", "Mavjud iumrah akkauntiga kiring", "Мавжуд iumrah аккаунтига киринг"))
            Text(tr(
                "Sign in with your existing account. This booking will then be securely linked to that same permanent iumrah ID.",
                "Войдите в свой существующий аккаунт. После входа эта бронь будет безопасно привязана к тому же постоянному iumrah ID.",
                "Mavjud akkauntingizga kiring. Shundan keyin bu bron aynan shu doimiy iumrah ID ga xavfsiz ulanadi.",
                "Мавжуд аккаунтингизга киринг. Шундан кейин бу брон айнан шу доимий iumrah ID га хавфсиз уланади."
            ))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Picker("", selection: $existingLoginMethod) {
                Text("Email").tag(IumrahCheckoutLoginMethod.email)
                Text("SMS").tag(IumrahCheckoutLoginMethod.sms)
            }
            .pickerStyle(.segmented)
            .onChange(of: existingLoginMethod) { _, _ in
                errorMessage = nil
                existingLoginEmailCode = ""
                existingLoginEmailChallengeID = ""
                existingLoginSMSCode = ""
                existingLoginSMSChallengeID = ""
            }

            switch existingLoginMethod {
            case .email:
                HStack(spacing: 11) {
                    Image(systemName: "envelope.fill").foregroundStyle(.secondary).frame(width: 22)
                    TextField("name@example.com", text: $existingLoginEmail)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(!existingLoginEmailChallengeID.isEmpty)
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

            case .sms:
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 11) {
                        Image(systemName: "phone.fill").foregroundStyle(.secondary).frame(width: 22)
                        TextField("+998 90 123 45 67", text: $existingLoginPhone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .disabled(!existingLoginSMSChallengeID.isEmpty)
                            .onChange(of: existingLoginPhone) { _, raw in
                                let formatted = activationPhoneInput(raw)
                                if formatted != raw { existingLoginPhone = formatted }
                            }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 54)
                    .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)

                    if !activationPhoneInput(existingLoginPhone).hasPrefix("+998") {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(.orange)
                            Text(tr(
                                "SMS sign-in is temporarily unavailable for this country. Use Email, Google or Apple.",
                                "Вход по SMS для этой страны временно недоступен. Используйте Email, Google или Apple.",
                                "Bu davlat uchun SMS orqali kirish vaqtincha mavjud emas. Email, Google yoki Apple’dan foydalaning.",
                                "Бу давлат учун SMS орқали кириш вақтинча мавжуд эмас. Email, Google ёки Apple’дан фойдаланинг."
                            ))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.orange)
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }

            if existingLoginMethod == .email && !existingLoginEmailChallengeID.isEmpty {
                HStack(spacing: 11) {
                    Image(systemName: "number.square.fill").frame(width: 22).foregroundStyle(.secondary)
                    TextField(tr("6-digit email code", "6-значный код из письма", "Emaildan 6 xonali kod", "Emailдан 6 хонали код"), text: $existingLoginEmailCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .onChange(of: existingLoginEmailCode) { _, raw in
                            let digits = String(raw.filter(\.isNumber).prefix(6))
                            if digits != raw { existingLoginEmailCode = digits }
                        }
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
            }

            if existingLoginMethod == .sms && !existingLoginSMSChallengeID.isEmpty {
                HStack(spacing: 11) {
                    Image(systemName: "number.square.fill").frame(width: 22).foregroundStyle(.secondary)
                    TextField(tr("6-digit SMS code", "Код SMS из 6 цифр", "6 xonali SMS kodi", "6 хонали SMS коди"), text: $existingLoginSMSCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .onChange(of: existingLoginSMSCode) { _, raw in
                            let digits = String(raw.filter(\.isNumber).prefix(6))
                            if digits != raw { existingLoginSMSCode = digits }
                        }
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .iumrahGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
            }

            Button {
                errorMessage = nil
                showExistingAccountLogin = false
            } label: {
                Text(tr("Create an account for this booking", "Создать аккаунт для этой брони", "Bu bron uchun akkaunt yaratish", "Бу брон учун аккаунт яратиш"))
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)

            Button {
                Task { await startOrConfirmExistingLogin(value) }
            } label: {
                HStack {
                    if isSubmittingAccount { ProgressView().tint(.white) }
                    Text(existingLoginChallengePending
                        ? tr("Confirm code and sign in", "Подтвердить код и войти", "Kodni tasdiqlab kirish", "Кодни тасдиқлаб кириш")
                        : tr("Send sign-in code", "Отправить код для входа", "Kirish kodini yuborish", "Кириш кодини юбориш"))
                    
                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!existingLoginReady || isSubmittingAccount || isAppleSigningIn || isGoogleSigningIn)

            HStack(spacing: 10) {
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                Text(tr("or", "или", "yoki", "ёки")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
            }

            IumrahLocalizedAppleAuthButton(
                title: tr("Sign in with Apple", "Войти с Apple", "Apple orqali kirish", "Apple орқали кириш"),
                isDisabled: isSubmittingAccount || isGoogleSigningIn || isAppleSigningIn,
                onRequest: prepareActivationAppleSignIn,
                onCompletion: completeActivationAppleSignIn
            )

            IumrahGoogleAuthButton(
                title: tr("Sign in with Google", "Войти с Google", "Google orqali kirish", "Google орқали кириш"),
                isDisabled: isSubmittingAccount || isAppleSigningIn || isGoogleSigningIn
            ) {
                startActivationGoogleSignIn()
            }
        }
        .iumrahCard()
    }

    private var existingLoginChallengePending: Bool {
        switch existingLoginMethod {
        case .email: return !existingLoginEmailChallengeID.isEmpty
        case .sms: return !existingLoginSMSChallengeID.isEmpty
        }
    }

    private var existingLoginReady: Bool {
        switch existingLoginMethod {
        case .email:
            let email = existingLoginEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            return email.contains("@") && email.contains(".") &&
                (existingLoginEmailChallengeID.isEmpty || existingLoginEmailCode.count == 6)
        case .sms:
            let phone = activationPhoneInput(existingLoginPhone)
            return phone.hasPrefix("+998") && phone.count == 13 &&
                (existingLoginSMSChallengeID.isEmpty || existingLoginSMSCode.count == 6)
        }
    }

    private var activationPrimaryTitle: String {
        switch activationMethod {
        case .email:
            if activationEmailChallengeID.isEmpty {
                return tr("Send verification code", "Отправить код", "Tasdiqlash kodini yuborish", "Тасдиқлаш кодини юбориш")
            }
            return tr("Confirm email and continue", "Подтвердить почту и продолжить", "Emailni tasdiqlash va davom etish", "Emailни тасдиқлаш ва давом этиш")
        case .sms:
            if activationSMSChallengeID.isEmpty {
                return tr("Send SMS code", "Отправить SMS-код", "SMS kodini yuborish", "SMS кодини юбориш")
            }
            return tr("Confirm SMS and continue", "Подтвердить SMS и продолжить", "SMSni tasdiqlash va davom etish", "SMSни тасдиқлаш ва давом этиш")
        }
    }

    private var activationPrimaryReady: Bool {
        switch activationMethod {
        case .email:
            let email = activationEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            guard email.contains("@"), email.contains(".") else { return false }
            if activationEmailChallengeID.isEmpty { return true }
            return activationEmailCode.count == 6
        case .sms:
            guard activationSMSCovered, activationPhoneInput(activationPhone).count == 13 else { return false }
            if activationSMSChallengeID.isEmpty { return true }
            return activationSMSCode.count == 6
        }
    }

    private var activationSMSCovered: Bool {
        activationPhoneInput(activationPhone).hasPrefix("+998")
    }

    private func activationPhoneInput(_ raw: String) -> String {
        let digits = String(raw.filter(\.isNumber).prefix(15))
        return digits.isEmpty ? "" : "+" + digits
    }

    private func activationRequirement(_ title: String, ready: Bool) -> some View {
        Label(title, systemImage: ready ? "checkmark.circle.fill" : "circle")
            .font(.caption.weight(.semibold))
            .foregroundStyle(ready ? Color.iumrahCareDark : Color.secondary)
    }

    private func progressCard(_ value: IumrahCheckoutResponse) -> some View {
        let complete = value.travelers.filter(\.hasPassport).count
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Booking readiness", "Готовность оформления", "Rasmiylashtirish holati", "Расмийлаштириш ҳолати"))
                        .font(.headline)
                    Text(L10n.status(value.status, settings.language))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(complete)/\(value.travelers.count)")
                    .font(.headline.monospacedDigit())
            }
            ProgressView(value: Double(complete), total: Double(max(1, value.travelers.count)))
                .tint(Color.iumrahCareDark)
            HStack(spacing: 8) {
                readinessChip(tr("Access", "Доступ", "Kirish", "Кириш"), ready: accountMatchesTrip)
                readinessChip(tr("Passports", "Паспорта", "Pasportlar", "Паспортлар"), ready: !value.travelers.isEmpty && complete == value.travelers.count)
                readinessChip(tr("Receipt", "Чек", "Chek", "Чек"), ready: !value.receipts.isEmpty)
            }
        }
        .iumrahCard()
    }

    private func travelersCard(_ value: IumrahCheckoutResponse) -> some View {
        let attached = value.travelers.filter(\.hasPassport).count
        let total = value.travelers.count
        let ready = total > 0 && attached == total

        return VStack(alignment: .leading, spacing: 15) {
            stageHeader(
                number: "01",
                icon: ready ? "checkmark.circle.fill" : "person.text.rectangle.fill",
                title: tr("Attach passports", "Прикрепить паспорта", "Pasportlarni biriktirish", "Паспортларни бириктириш")
            )

            HStack(spacing: 12) {
                IumrahOrbitV5(services: [.init(id: "passport", symbol: "person.text.rectangle.fill")], diameter: 78, accessibilityTitle: "Passport", pinnedSymbol: "person.text.rectangle.fill")
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Passports", "Паспорта", "Pasportlar", "Паспортлар")).font(.title3.bold())
                    Text("\(attached) / \(total)").font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            ProgressView(value: Double(attached), total: Double(max(1, total))).tint(Color.iumrahCareDark)

            Text(ready
                 ? tr("Every pilgrim passport is attached.", "Паспорта всех паломников прикреплены.", "Barcha ziyoratchilar pasporti biriktirilgan.", "Барча зиёратчилар паспорти бириктирилган.")
                 : tr("A clear photo of the passport information page is enough. Manual details are optional.", "Достаточно чёткой фотографии страницы паспорта с данными. Ручное заполнение — по желанию.", "Pasport ma’lumotlar sahifasining aniq rasmi yetarli. Qo‘lda to‘ldirish ixtiyoriy.", "Паспорт маълумотлар саҳифасининг аниқ расми етарли. Қўлда тўлдириш ихтиёрий."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(value.travelers) { traveler in
                NavigationLink {
                    IumrahTravelerProfileView(
                        bookingID: bookingID,
                        traveler: traveler,
                        passportOnly: true,
                        bookingContactName: bookingHolderName(traveler),
                        onSaved: { Task { await loadCheckout(showLoader: false) } }
                    )
                } label: {
                    HStack(spacing: 13) {
                        IumrahIconBadge(
                            systemName: traveler.hasPassport ? "checkmark.circle.fill" : "person.text.rectangle.fill",
                            role: traveler.hasPassport ? .success : .document,
                            size: 48,
                            symbolSize: 19,
                            cornerRadius: 16
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(travelerName(traveler))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(traveler.hasPassport
                                 ? tr("Passport attached", "Паспорт прикреплён", "Pasport biriktirilgan", "Паспорт бириктирилган")
                                 : tr("Attach passport photo", "Прикрепите фото паспорта", "Pasport rasmini biriktiring", "Паспорт расмини бириктиринг"))
                                .font(.caption)
                                .foregroundStyle(traveler.hasPassport ? Color.green : Color.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .iumrahCard()
    }

    @ViewBuilder
    private func travelerDetailFact(_ title: String, _ rawValue: String) -> some View {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 10)
                Text(value)
                    .font(.caption.weight(.semibold))
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
        }
    }


    private func paymentCard(_ value: IumrahCheckoutResponse) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            stageHeader(number: "02", icon: "creditcard.fill", title: tr("Payment", "Оплата", "To‘lov", "Тўлов"))

            if isAvailabilityChecking {
                VStack(alignment: .leading, spacing: 12) {
                    Label(tr("Payment will open after availability is confirmed", "Оплата откроется после подтверждения наличия", "To‘lov mavjudlik tasdiqlangach ochiladi", "Тўлов мавжудлик тасдиқлангач очилади"), systemImage: "creditcard")
                        .font(.headline)
                    Text(tr(
                        "No payment is needed now. Attach the passports above.",
                        "Сейчас ничего оплачивать не нужно. Прикрепите паспорта выше.",
                        "Hozir to‘lov qilish shart emas. Yuqorida pasportlarni biriktiring.",
                        "Ҳозир тўлов қилиш шарт эмас. Юқорида паспортларни бириктиринг."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else if isPaymentPending && accountMatchesTrip {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Оплата по реквизитам").font(.system(.headline, design: .rounded))
                    Text("Используйте только актуальные реквизиты вашего бронирования. После перевода прикрепите чек; подтверждение оплаты выполняет команда iumrah.").font(.subheadline).foregroundStyle(.secondary)
                    NavigationLink { IumrahPolicyDetailView(kind: .paymentSecurity) } label: { Text("Безопасность оплаты") }
                        .buttonStyle(IumrahSecondaryButtonStyle())
                }.iumrahLiveInformationCard()
                IumrahRefundPolicyCard(component: .package, compact: true)
                if let session {
                    IumrahInvoiceShareCard(session: session, compact: true, rewards: value.rewards)
                        .disabled(errorMessage != nil || isApplyingFriendBenefit || IumrahBookingExperiencePolicy.validMoney(value.rewards?.payableUsd) == nil || (friendsSummary.map { $0.totalDiscountUsd != value.rewards?.totalDiscountUsd } ?? false))
                }

                if value.receipts.isEmpty && !hasRecordedPayment(value) && errorMessage == nil { friendsBenefitCard }

                if !value.receipts.isEmpty {
                    ForEach(value.receipts) { receipt in paymentReceiptSummary(receipt, checkout: value) }
                    Text("Не отправляйте повторный платёж без согласования с командой.").font(.footnote).foregroundStyle(.secondary)
                } else if hasRecordedPayment(value) {
                    Text("В оформлении зафиксирован платёж. Проверьте его статус и возможный остаток с командой.").font(.subheadline).foregroundStyle(.secondary)
                } else if errorMessage != nil || isApplyingFriendBenefit || IumrahBookingExperiencePolicy.validMoney(value.rewards?.payableUsd) == nil || (friendsSummary.map { $0.totalDiscountUsd != value.rewards?.totalDiscountUsd } ?? false) {
                    Text("Сначала обновите актуальные сведения об оплате и сумме.").font(.subheadline).foregroundStyle(.secondary)
                } else if paymentOptions(value).isEmpty {
                    Label(tr("Payment details will appear after iumrah Business adds them.", "Реквизиты появятся после того, как iumrah Business их добавит.", "To‘lov rekvizitlari iumrah Business qo‘shgandan keyin paydo bo‘ladi.", "Тўлов реквизитлари iumrah Business қўшгандан кейин пайдо бўлади."), systemImage: "clock")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        ForEach(paymentOptions(value), id: \.self) { method in
                            Button {
                                paymentMethod = method
                                if method == "payme" { Task { await loadPaymeQR(value) } }
                            } label: {
                                Text(paymentTitle(method))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(paymentMethod == method ? Color.iumrahPrimaryButtonText : Color.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 42)
                                    .background(paymentMethod == method ? Color.iumrahPrimaryButtonBackground : Color.iumrahRaisedBackground, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if paymentOptions(value).contains(paymentMethod) { paymentDetails(value) }
                    else { Text("Выберите доступный способ оплаты.").font(.footnote).foregroundStyle(.secondary) }

                    if !value.payment.instructions.isEmpty {
                        Text(value.payment.instructions)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }

                    Divider()

                    if isPaymentPending {
                        PhotosPicker(selection: $receiptPhoto, matching: .images) {
                            HStack {
                                if isUploadingReceipt { ProgressView().tint(.white) }
                                
                                Text(tr("Attach payment receipt", "Прикрепить чек оплаты", "To‘lov chekini biriktirish", "Тўлов чекини бириктириш"))
                                
                                
                            }
                        }
                        .buttonStyle(IumrahPrimaryButtonStyle())
                        .disabled(isUploadingReceipt || isApplyingFriendBenefit || !canAttachReceipt(value, method: paymentMethod) || (friendsSummary.map { $0.totalDiscountUsd != value.rewards?.totalDiscountUsd } ?? false))
                    }
                }
            }
        }
        .iumrahCard()
    }

    private func paymentReceiptSummary(_ receipt: IumrahPaymentReceipt, checkout: IumrahCheckoutResponse) -> some View {
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IumrahIconBadge(systemName: receipt.reviewStatus == "approved" ? "checkmark.seal.fill" : "clock.badge.checkmark.fill", role: receipt.reviewStatus == "approved" ? .success : .payment, size: 48, symbolSize: 19, cornerRadius: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Payment receipt", "Чек об оплате", "To‘lov cheki", "Тўлов чеки"))
                        .font(.headline)
                    Text(receiptStatus(receipt.reviewStatus))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(receipt.reviewStatus == "approved" ? Color.green : Color.secondary)
                }
                Spacer()
            }

            VStack(spacing: 9) {
                receiptFact(tr("Booking", "Бронирование", "Bron", "Брон"), session?.displayBookingNumber ?? "—")
                receiptFact(tr("Payment method", "Способ оплаты", "To‘lov usuli", "Тўлов усули"), paymentTitle(receipt.paymentMethod))
                receiptFact(tr("Platform", "Платформа", "Platforma", "Платформа"), "iumrah")
                receiptFact(tr("Responsible team", "Ответственное лицо", "Mas’ul jamoa", "Масъул жамоа"), "iumrah Booking Operations")
                receiptFact(tr("Sent", "Отправлен", "Yuborildi", "Юборилди"), checkoutDate(receipt.createdAt))
                if let amount = IumrahBookingExperiencePolicy.validMoney(receipt.amountUsd) {
                    receiptFact("Сумма чека", amount.formatted(.currency(code: "USD").locale(Locale(identifier: "ru_RU"))))
                }
                if let reason = receipt.reviewReason, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { receiptFact("Комментарий проверки", reason) }
            }

            Label(tr(
                "iumrah is responsible for issuing and delivering the airline ticket after payment confirmation. Refund and change conditions follow the airline fare rules.",
                "iumrah несёт ответственность за оформление и передачу авиабилета после подтверждения оплаты. Условия возврата и изменений зависят от тарифа авиакомпании.",
                "To‘lov tasdiqlangach, aviachiptani rasmiylashtirish va yetkazish uchun iumrah javob beradi. Qaytarish va o‘zgartirish shartlari aviakompaniya tarifiga bog‘liq.",
                "Тўлов тасдиқлангач, авиачиптани расмийлаштириш ва етказиш учун iumrah жавоб беради. Қайтариш ва ўзгартириш шартлари авиакомпания тарифига боғлиқ."
            ), systemImage: "shield.checkered")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if let url = receipt.url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                NavigationLink {
                    IumrahTravelWalletScreen(bookingID: bookingID, initialDocumentID: "receipt:" + receipt.id)
                } label: { Text("Открыть чек оплаты") }
                .buttonStyle(IumrahPrimaryButtonStyle())
            }

            NavigationLink {
                IumrahPolicyDetailView(kind: .refund)
            } label: {
                Text(tr("Refund policy", "Политика возврата", "Qaytarish siyosati", "Қайтариш сиёсати"))
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
        }
        .padding(16)
        .background(Color.iumrahRaisedBackground.opacity(0.72), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func receiptFact(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 10)
            Text(value).font(.caption.weight(.semibold)).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var friendsBenefitCard: some View {
        if accountMatchesTrip {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    IumrahIconBadge(systemName: "gift.fill", role: .gift, size: 42, symbolSize: 17, cornerRadius: 15)
                    Text("iumrah Balance").font(.headline)
                    Spacer()
                }
                if let summary = friendsSummary {
                    friendsPricingSummary(summary)
                    if summary.identityConfirmed, summary.creditAppliedUsd == 0, isPaymentPending, checkout?.receipts.isEmpty == true, checkout?.rewards != nil {
                        ForEach([100, 200], id: \.self) { amount in
                            if summary.availableCreditUsd >= Double(amount) && summary.remainingAllowanceUsd >= Double(amount) {
                                Button { confirmCreditAmount = amount } label: {
                                    Text(tr("Apply", "Применить", "Qo‘llash", "Қўллаш") + " $\(amount)")
                                }
                                .buttonStyle(IumrahPrimaryButtonStyle())
                                .disabled(isApplyingFriendBenefit || isUploadingReceipt)
                            }
                        }
                    } else if !summary.identityConfirmed {
                        Text(tr("Verify your identity before using rewards.", "Подтвердите личность для использования бонусов.", "Bonuslar uchun shaxsingizni tasdiqlang.", "Бонуслар учун шахсингизни тасдиқланг.")).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text(tr("Balance unavailable. Refresh to try again.", "Баланс недоступен. Обновите страницу.", "Balans mavjud emas. Yangilang.", "Баланс мавжуд эмас. Янгиланг.")).font(.caption).foregroundStyle(.secondary)
                }
                if let friendsMessage { Text(friendsMessage).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(14)
            .background(Color.iumrahRaisedBackground.opacity(0.45), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .confirmationDialog(tr("Apply rewards to this booking?", "Списать бонусы в счёт этой поездки?", "Bonuslarni ushbu bronga qo‘llaysizmi?", "Бонусларни ушбу бронга қўллайсизми?"), isPresented: Binding(get: { confirmCreditAmount != nil }, set: { if !$0 { confirmCreditAmount = nil } }), titleVisibility: .visible) {
                if let amount = confirmCreditAmount {
                    Button(tr("Apply", "Применить", "Qo‘llash", "Қўллаш") + " $\(amount)") {
                        confirmCreditAmount = nil
                        Task { await applyFriendCredit(amountUsd: amount) }
                    }
                }
                Button(tr("Cancel", "Отмена", "Bekor qilish", "Бекор қилиш"), role: .cancel) { confirmCreditAmount = nil }
            }
        }
    }

    private func friendsPricingSummary(_ summary: IumrahFriendsBookingSummary) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(tr("Gift Card limit", "Лимит Gift Card", "Gift Card limiti", "Gift Card лимити"))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(friendMoney(summary.maxDiscountUsd)).fontWeight(.semibold)
            }
            if summary.totalUsd > 0 {
                HStack {
                    Text(tr("Package", "Пакет", "Paket", "Пакет"))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(friendMoney(summary.totalUsd))
                }
            }
            if summary.totalDiscountUsd > 0 {
                HStack {
                    Text(settings.language == .turkish ? "iumrah Hediye Kartları" : "iumrah Gift Cards")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("−\(friendMoney(summary.totalDiscountUsd))")
                        .fontWeight(.semibold)
                        .foregroundStyle(.green)
                }
            }
            if summary.totalUsd > 0 {
                Divider()
                HStack {
                    Text(tr("Amount to pay", "К оплате", "To‘lov summasi", "Тўлов суммаси"))
                        .fontWeight(.semibold)
                    Spacer()
                    Text(friendMoney(summary.payableUsd))
                        .font(.headline.monospacedDigit())
                }
            }
            HStack {
                Text(tr("Available iumrah Balance", "Доступный iumrah Balance", "Mavjud iumrah Balance", "Мавжуд iumrah Balance"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(friendMoney(summary.availableCreditUsd))
                    .font(.caption.weight(.bold))
            }
        }
        .font(.subheadline)
    }

    private var normalizedGiftCode: String {
        giftCode.uppercased().filter { !$0.isWhitespace }
    }

    private var friendsMessageIsError: Bool {
        guard let value = friendsMessage?.lowercased() else { return false }
        return value.contains("не ") || value.contains("cannot") || value.contains("required") || value.contains("нельзя") || value.contains("xato") || value.contains("kerak") || value.contains("керак")
    }

    private func friendMoney(_ amount: Double) -> String {
        "$\(Int(amount.rounded()))"
    }

    @MainActor
    private func loadFriendsSummary(force: Bool = false) async {
        guard accountMatchesTrip, let token = account.bearerToken else { return }
        do {
            let value = try await bookings.loadCheckoutFriends(id: bookingID, token: token, force: force)
            guard !Task.isCancelled, account.bearerToken == token else { return }
            friendsSummaryLocal = value
            friendsSummaryOwner = token
        } catch {
            // Supplemental benefit data never blocks checkout.
        }
    }

    @MainActor
    private func redeemFriendGift() async {
        guard let session, let token = account.bearerToken, accountMatchesTrip else { return }
        isApplyingFriendBenefit = true
        friendsMessage = nil
        defer { isApplyingFriendBenefit = false }
        do {
            let headers = account.authorizationHeaders(bookingToken: session.accessToken)
            let result = try await bookingService.redeemFriendGift(
                id: bookingID,
                headers: headers,
                code: normalizedGiftCode
            )
            guard account.bearerToken == token, bookings.booking(id: bookingID) != nil else { return }
            friendsSummaryLocal = result
            friendsSummaryOwner = token
            await loadCheckout(showLoader: false)
            giftCode = ""
            friendsMessage = tr("$100 Gift Card applied.", "Gift Card на $100 применён.", "$100 Gift Card qo‘llandi.", "$100 Gift Card қўлланди.")
            IumrahHaptics.success()
        } catch APIError.server(_, let code) {
            friendsMessage = friendError(code)
            IumrahHaptics.error()
        } catch {
            friendsMessage = L10n.error(error, settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func applyFriendCredit(amountUsd: Int) async {
        guard let session, let token = account.bearerToken, accountMatchesTrip, isPaymentPending, checkout?.receipts.isEmpty == true, session.paymentReceivedAt == nil, errorMessage == nil, !isApplyingFriendBenefit, !isUploadingReceipt else { return }
        isApplyingFriendBenefit = true
        friendsMessage = nil
        defer { isApplyingFriendBenefit = false }
        do {
            let headers = account.authorizationHeaders(bookingToken: session.accessToken)
            let result = try await bookingService.applyFriendCredit(
                id: bookingID,
                headers: headers,
                amountUsd: amountUsd
            )
            guard account.bearerToken == token, bookings.booking(id: bookingID) != nil else { return }
            friendsSummaryLocal = result
            friendsSummaryOwner = token
            await loadCheckout(showLoader: false)
            friendsMessage = tr("iumrah Balance applied.", "iumrah Balance применён.", "iumrah Balance qo‘llandi.", "iumrah Balance қўлланди.")
            IumrahHaptics.success()
        } catch APIError.server(_, let code) {
            friendsMessage = friendError(code)
            IumrahHaptics.error()
        } catch {
            friendsMessage = L10n.error(error, settings.language)
            IumrahHaptics.error()
        }
    }

    private func friendError(_ code: String) -> String {
        switch code.uppercased() {
        case "IDENTITY_CONFIRMATION_REQUIRED":
            return tr("iumrah Security Confirmation is required.", "Сначала пройдите iumrah Security Confirmation.", "Avval iumrah Security Confirmation dan o‘ting.", "Аввал iumrah Security Confirmation дан ўтинг.")
        case "FRIENDS_GIFT_INVALID":
            return tr("Check the Gift code.", "Проверьте код Gift-карты.", "Gift kodini tekshiring.", "Gift кодини текширинг.")
        case "FRIENDS_GIFT_NOT_AVAILABLE":
            return tr("This Gift is unavailable or already used.", "Эта Gift-карта недоступна или уже использована.", "Bu Gift mavjud emas yoki allaqachon ishlatilgan.", "Бу Gift мавжуд эмас ёки аллақачон ишлатилган.")
        case "FRIENDS_NEW_CUSTOMER_ONLY":
            return tr("This identity already has a previously paid iumrah trip or has used a first-booking Gift Card.", "У этой личности уже есть ранее оплаченная поездка iumrah или использованная Gift Card первого бронирования.", "Bu shaxsning avval to‘langan iumrah safari bor yoki birinchi bron Gift Card idan foydalangan.", "Бу шахснинг аввал тўланган iumrah сафари бор ёки биринчи брон Gift Card идан фойдаланган.")
        case "FRIENDS_DISCOUNT_LIMIT_REACHED":
            return tr("The Gift Card limit for this trip is already reached.", "Лимит Gift Card для этой поездки уже исчерпан.", "Bu safar uchun Gift Card limiti tugagan.", "Бу сафар учун Gift Card лимити тугаган.")
        case "FRIENDS_SELF_REFERRAL":
            return tr("You cannot use your own Gift.", "Нельзя применить собственную Gift-карту.", "O‘z Gift kartangizni ishlata olmaysiz.", "Ўз Gift картангизни ишлата олмайсиз.")
        case "FRIENDS_CREDIT_UNAVAILABLE":
            return tr("There is not enough available iumrah Balance for this booking.", "Недостаточно доступного iumrah Balance для этого бронирования.", "Bu bron uchun iumrah Balance yetarli emas.", "Бу брон учун iumrah Balance етарли эмас.")
        default:
            return L10n.error(APIError.server(409, code), settings.language)
        }
    }

    private func documentsCard(_ value: IumrahCheckoutResponse) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader(number: "03", icon: "doc.fill", title: tr("Travel documents", "Документы поездки", "Safar hujjatlari", "Сафар ҳужжатлари"))
            Text(tr("Each document appears here as soon as it is ready.", "Каждый документ появится здесь отдельно сразу после готовности.", "Har bir hujjat tayyor bo‘lishi bilan shu yerda alohida paydo bo‘ladi.", "Ҳар бир ҳужжат тайёр бўлиши билан шу ерда алоҳида пайдо бўлади."))
                .font(.subheadline).foregroundStyle(.secondary)

            let visas = (value.documentRequirements ?? []).filter { $0.kind == "visa" }
            if !visas.isEmpty {
                let ready = visas.allSatisfy(\.ready)
                Label(ready ? tr("Visas ready · tickets are next", "Визы готовы · далее покупка билетов", "Vizalar tayyor · keyin chiptalar", "Визалар тайёр · кейин чипталар") : tr("Visas first · tickets after visas are issued", "Сначала визы · билеты после получения виз", "Avval vizalar · keyin aviachiptalar", "Аввал визалар · кейин авиачипталар"), systemImage: ready ? "checkmark.circle" : "clock").font(.subheadline.weight(.semibold))
                if visas.contains(where: { $0.state == "refused" }) { Text(tr("Visa requires support review", "Отказ в визе · требуется решение поддержки", "Viza bo‘yicha yordam kerak", "Виза бўйича ёрдам керак")).font(.caption).foregroundStyle(.secondary) }
                ForEach(visas) { visa in
                    HStack { Text(tr("Visa", "Виза", "Viza", "Виза") + " · \(visa.travelerPosition ?? 1)"); Spacer(); Text(visa.ready ? tr("Issued", "Оформлена", "Tayyor", "Тайёр") : visa.state == "submitted" ? tr("Submitted", "Подана", "Topshirildi", "Топширилди") : tr("Pending", "Ожидается", "Kutilmoqda", "Кутилмоқда")) }.font(.caption).foregroundStyle(.secondary)
                }
            }
            documentStatusRow(kind: "visa", title: tr("Visa", "Виза", "Viza", "Виза"), icon: "checkmark.seal.fill", documents: value.documents)
            documentStatusRow(kind: "ticket", title: tr("Airline ticket", "Авиабилет", "Aviachipta", "Авиачипта"), icon: "airplane", documents: value.documents)
            documentStatusRow(kind: "voucher", title: tr("Hotel confirmation", "Подтверждение отеля", "Mehmonxona tasdig‘i", "Меҳмонхона тасдиғи"), icon: "building.2.fill", documents: value.documents)
            documentStatusRow(kind: "insurance", title: tr("Insurance", "Страховка", "Sug‘urta", "Суғурта"), icon: "cross.case.fill", documents: value.documents)

            ForEach(value.documents.filter { !["ticket", "voucher", "visa", "insurance"].contains($0.documentKind) && IumrahWalletPolicy.isPublished($0.publicationStatus) }) { document in
                readyDocumentButton(document, title: document.title, icon: "doc.fill")
            }
        }
        .iumrahCard()
    }

    @ViewBuilder
    private func documentStatusRow(kind: String, title: String, icon: String, documents: [IumrahTravelDocument]) -> some View {
        let matching = documents.filter { $0.documentKind == kind && IumrahWalletPolicy.isPublished($0.publicationStatus) }
        if !matching.isEmpty {
            ForEach(matching) { document in
                readyDocumentButton(document, title: document.title.isEmpty ? title : document.title, icon: icon)
            }
        } else {
            HStack(spacing: 13) {
                IumrahIconBadge(systemName: icon, role: .document, size: 48, symbolSize: 18, cornerRadius: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(tr("Being prepared", "Готовится", "Tayyorlanmoqda", "Тайёрланмоқда"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                ProgressView().controlSize(.small)
            }
            .padding(14)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func readyDocumentButton(_ document: IumrahTravelDocument, title: String, icon: String) -> some View {
        NavigationLink { IumrahTravelWalletScreen(bookingID: bookingID, initialDocumentID: "doc:" + document.id) } label: {
            HStack(spacing: 13) {
                IumrahIconBadge(systemName: icon, role: .success, size: 48, symbolSize: 18, cornerRadius: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(tr("Ready to open", "Готов · можно открыть", "Tayyor · ochish mumkin", "Тайёр · очиш мумкин"))
                        .font(.caption).foregroundStyle(.secondary)
                    if let reference = document.bookingReference, !reference.isEmpty {
                        Text(tr("Booking code: ", "Код бронирования: ", "Bron kodi: ", "Брон коди: ") + reference)
                            .font(.caption2.monospaced().weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func paymentDetails(_ value: IumrahCheckoutResponse) -> some View {
        switch paymentMethod {
        case "payme":
            VStack(spacing: 12) {
                if let image = paymeQRImage {
                    Image(uiImage: image)
                        .resizable().scaledToFit()
                        .padding(14)
                        .frame(maxWidth: 260, maxHeight: 260)
                        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 150)
                        .task { await loadPaymeQR(value) }
                }
                Text(tr("Scan the QR in PayMe, then attach the receipt below.", "Отсканируйте QR в PayMe, затем прикрепите чек ниже.", "PayMe orqali QR ni skanerlang, so‘ng chekni biriktiring.", "PayMe орқали QR ни сканерланг, сўнг чекни бириктиринг."))
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        case "humo":
            paymentNumberBlock(title: "Humo", number: value.payment.humoCardNumber, holder: value.payment.humoHolder)
        default:
            paymentNumberBlock(title: "Visa", number: value.payment.visaCardNumber, holder: value.payment.visaHolder)
        }
    }

    private func paymentNumberBlock(title: String, number: String, holder: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    Text(groupedCard(number))
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .minimumScaleFactor(0.78)
                        .lineLimit(1)
                    if !holder.isEmpty { Text(holder).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                Button {
                    UIPasteboard.general.string = number
                    IumrahHaptics.success()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .frame(width: 42, height: 42)
                        .contentShape(Circle())
                        .iumrahGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(15)
        .background(Color.iumrahRaisedBackground.opacity(0.70), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func stageHeader(number: String, icon: String, title: String) -> some View {
        HStack(spacing: 11) {
            IumrahIconBadge(
                systemName: icon,
                size: 38,
                symbolSize: 15,
                cornerRadius: 12
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(number).font(.caption2.monospaced().weight(.bold)).foregroundStyle(.secondary)
                Text(title).font(.headline)
            }
        }
    }

    private func readinessChip(_ title: String, ready: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: ready ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ready ? .green : .secondary)
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.caption2.weight(.semibold))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.iumrahRaisedBackground, in: Capsule())
    }

    @MainActor
    private func loadCheckout(showLoader: Bool = true) async {
        guard session != nil else { isLoading = false; return }
        let token = account.bearerToken
        let key = checkoutTaskKey
        if showLoader && checkout == nil { isLoading = true }
        defer { isLoading = false }
        do {
            let loaded = try await bookings.loadCheckout(id: bookingID, token: token, force: !showLoader)
            guard checkoutTaskKey == key, !Task.isCancelled else { return }
            errorMessage = nil
            let options = paymentOptions(loaded)
            if let first = options.first, !options.contains(paymentMethod) { paymentMethod = first }
            if account.isAuthenticated && loaded.status.lowercased() == "payment_pending" {
                await loadFriendsSummary(force: !showLoader)
            }
        } catch {
            guard checkoutTaskKey == key, !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = L10n.error(error, settings.language)
        }
    }

    private func prepareActivationAppleSignIn(_ request: ASAuthorizationAppleIDRequest) {
        do {
            appleNonce = try IumrahAppleSignInSupport.prepare(request)
            isAppleSigningIn = true
            errorMessage = nil
        } catch {
            isAppleSigningIn = false
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
        }
    }

    private func completeActivationAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        Task { @MainActor in
            defer { isAppleSigningIn = false }
            do {
                let authorization = try result.get()
                let credential = try IumrahAppleSignInSupport.credential(from: authorization, nonce: appleNonce)
                let profile = try await account.signInWithApple(credential, locale: settings.language.rawValue)
                guard let session else { throw APIError.missingBookingToken }
                await finishAccountActivation(profile, session: session)
            } catch let error as ASAuthorizationError where error.code == .canceled {
                errorMessage = nil
            } catch {
                errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    private func startActivationGoogleSignIn() {
        guard !isGoogleSigningIn, !isAppleSigningIn, !isSubmittingAccount else { return }
        isGoogleSigningIn = true
        errorMessage = nil
        Task { @MainActor in
            defer { isGoogleSigningIn = false }
            do {
                let credential = try await IumrahGoogleSignInSupport.signIn()
                let profile = try await account.signInWithGoogle(credential, locale: settings.language.rawValue)
                guard let session else { throw APIError.missingBookingToken }
                await finishAccountActivation(profile, session: session)
            } catch where IumrahGoogleSignInSupport.isCancellation(error) {
                errorMessage = nil
            } catch {
                errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    @MainActor
    private func startEmailActivation(_ value: IumrahCheckoutResponse) async {
        guard let session, !session.accessToken.isEmpty else { return }
        isSubmittingAccount = true
        errorMessage = nil
        defer { isSubmittingAccount = false }
        do {
            let response = try await account.startActivationEmail(
                bookingID: bookingID,
                bookingToken: session.accessToken,
                email: activationEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                locale: settings.language.rawValue
            )
            activationEmailChallengeID = response.challengeID
            activationEmailCode = ""
            IumrahHaptics.success()
        } catch APIError.server(_, let message) where message.uppercased().contains("ACCOUNT_ALREADY_ACTIVE") {
            errorMessage = IumrahAccountSecurityCopy.message(for: APIError.server(409, "ACCOUNT_ALREADY_ACTIVE"), language: settings.language)
            showExistingAccountLogin = true
            IumrahHaptics.error()
        } catch {
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmEmailActivation(_ value: IumrahCheckoutResponse) async {
        guard let session, !session.accessToken.isEmpty, !activationEmailChallengeID.isEmpty else { return }
        isSubmittingAccount = true
        errorMessage = nil
        defer { isSubmittingAccount = false }
        do {
            let profile = try await account.confirmActivationEmail(
                bookingID: bookingID,
                bookingToken: session.accessToken,
                challengeID: activationEmailChallengeID,
                code: activationEmailCode,
                locale: settings.language.rawValue
            )
            await finishAccountActivation(profile, session: session)
        } catch APIError.server(_, let message) where message.uppercased().contains("ACCOUNT_ALREADY_ACTIVE") {
            errorMessage = IumrahAccountSecurityCopy.message(for: APIError.server(409, "ACCOUNT_ALREADY_ACTIVE"), language: settings.language)
            showExistingAccountLogin = true
            IumrahHaptics.error()
        } catch {
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func startSMSActivation(_ value: IumrahCheckoutResponse) async {
        guard let session, !session.accessToken.isEmpty, activationSMSCovered else { return }
        isSubmittingAccount = true
        errorMessage = nil
        defer { isSubmittingAccount = false }
        do {
            let response = try await IumrahAccountActivationBridge().startBookingSMS(
                bookingID: bookingID,
                bookingToken: session.accessToken,
                phone: activationPhoneInput(activationPhone),
                locale: settings.language.rawValue
            )
            activationSMSChallengeID = response.challengeID
            activationSMSCode = ""
            IumrahHaptics.success()
        } catch APIError.server(_, let message) where message.uppercased().contains("ACCOUNT_ALREADY_ACTIVE") {
            errorMessage = IumrahAccountSecurityCopy.message(for: APIError.server(409, "ACCOUNT_ALREADY_ACTIVE"), language: settings.language)
            showExistingAccountLogin = true
            IumrahHaptics.error()
        } catch {
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmSMSActivation(_ value: IumrahCheckoutResponse) async {
        guard let session, !session.accessToken.isEmpty, !activationSMSChallengeID.isEmpty else { return }
        isSubmittingAccount = true
        errorMessage = nil
        defer { isSubmittingAccount = false }
        do {
            let response = try await IumrahAccountActivationBridge().confirmBookingSMS(
                bookingID: bookingID,
                bookingToken: session.accessToken,
                challengeID: activationSMSChallengeID,
                code: activationSMSCode,
                locale: settings.language.rawValue
            )
            let profile = await account.acceptVerifiedSession(response, locale: settings.language.rawValue)
            await finishAccountActivation(profile, session: session)
        } catch APIError.server(_, let message) where message.uppercased().contains("ACCOUNT_ALREADY_ACTIVE") {
            errorMessage = IumrahAccountSecurityCopy.message(for: APIError.server(409, "ACCOUNT_ALREADY_ACTIVE"), language: settings.language)
            showExistingAccountLogin = true
            IumrahHaptics.error()
        } catch {
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func finishAccountActivation(_ profile: IumrahAccountProfile, session: StoredBookingSession) async {
        _ = profile
        bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
        if let linked = try? await account.linkBooking(bookingID: bookingID, bookingToken: session.accessToken) {
            await bookings.applyCanonicalLink(linked, to: bookingID)
        }
        if let token = account.bearerToken {
            await bookings.restoreAccountTrips(token: token)
        }
        activationEmailCode = ""
        activationSMSCode = ""
        activationSMSChallengeID = ""
        await loadCheckout(showLoader: false)
        IumrahHaptics.success()
    }

    @MainActor
    private func startOrConfirmExistingLogin(_ value: IumrahCheckoutResponse) async {
        isSubmittingAccount = true
        errorMessage = nil
        defer { isSubmittingAccount = false }
        do {
            let profile: IumrahAccountProfile
            switch existingLoginMethod {
            case .email:
                if existingLoginEmailChallengeID.isEmpty {
                    let response = try await account.startEmailLogin(
                        email: existingLoginEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                        locale: settings.language.rawValue
                    )
                    existingLoginEmailChallengeID = response.challengeID
                    existingLoginEmailCode = ""
                    IumrahHaptics.success()
                    return
                }
                profile = try await account.confirmEmailLogin(
                    challengeID: existingLoginEmailChallengeID,
                    code: existingLoginEmailCode,
                    locale: settings.language.rawValue
                )
            case .sms:
                if existingLoginSMSChallengeID.isEmpty {
                    let response = try await account.startPhoneLogin(
                        phone: activationPhoneInput(existingLoginPhone),
                        locale: settings.language.rawValue
                    )
                    existingLoginSMSChallengeID = response.challengeID
                    existingLoginSMSCode = ""
                    IumrahHaptics.success()
                    return
                }
                profile = try await account.confirmPhoneLogin(
                    challengeID: existingLoginSMSChallengeID,
                    code: existingLoginSMSCode,
                    locale: settings.language.rawValue
                )
            }
            guard let session else { throw APIError.missingBookingToken }
            bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
            let linked = try await account.linkBooking(bookingID: bookingID, bookingToken: session.accessToken)
            await bookings.applyCanonicalLink(linked, to: bookingID)
            if let token = account.bearerToken { await bookings.restoreAccountTrips(token: token) }
            await loadCheckout(showLoader: false)
            IumrahHaptics.success()
            _ = profile // Session is already saved in IumrahAccountStore.
            existingLoginEmailChallengeID = ""
            existingLoginEmailCode = ""
            existingLoginSMSChallengeID = ""
            existingLoginSMSCode = ""
        } catch {
            errorMessage = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func uploadReceipt(_ item: PhotosPickerItem) async {
        guard !isUploadingReceipt, let token = account.bearerToken, let original = checkout,
              let access = session?.accessToken, canAttachReceipt(original, method: paymentMethod) else { receiptPhoto = nil; return }
        let method = paymentMethod
        isUploadingReceipt = true; errorMessage = nil
        defer { isUploadingReceipt = false; receiptPhoto = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw URLError(.cannotDecodeContentData) }
            guard !Task.isCancelled, account.bearerToken == token, session?.accessToken == access else { return }
            let fresh = try await bookings.loadCheckout(id: bookingID, token: token, force: true)
            guard !Task.isCancelled, account.bearerToken == token, session?.accessToken == access else { return }
            guard canAttachReceipt(fresh, method: method), fresh.rewards == original.rewards,
                  fresh.payment == original.payment, paymentMethod == method,
                  !isApplyingFriendBenefit, !(friendsSummary.map { $0.totalDiscountUsd != fresh.rewards?.totalDiscountUsd } ?? false) else {
                errorMessage = "Сведения об оплате изменились. Проверьте сумму и статус перед отправкой чека."
                return
            }
            let contentType = item.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
            _ = try await service.uploadReceipt(bookingID: bookingID, method: method, data: data, contentType: contentType, token: token)
            guard !Task.isCancelled, account.bearerToken == token, session?.accessToken == access else { return }
            await loadCheckout(showLoader: false)
            IumrahHaptics.success()
        } catch {
            guard !Task.isCancelled, account.bearerToken == token, session?.accessToken == access else { return }
            errorMessage = L10n.error(error, settings.language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func loadPaymeQR(_ value: IumrahCheckoutResponse) async {
        guard isPaymentPending, accountMatchesTrip, value.payment.hasPaymeQR, let path = value.payment.paymeQRURL, let token = account.bearerToken else { return }
        do {
            let data = try await service.media(path: path, token: token)
            guard !Task.isCancelled, token == account.bearerToken, isPaymentPending, accountMatchesTrip,
                  checkout?.payment.paymeQRURL == path else { return }
            paymeQRImage = UIImage(data: data)
        } catch { errorMessage = L10n.error(error, settings.language) }
    }

    private func paymentOptions(_ value: IumrahCheckoutResponse) -> [String] {
        var result: [String] = []
        if !value.payment.visaCardNumber.isEmpty { result.append("visa") }
        if value.payment.hasPaymeQR, let url = value.payment.paymeQRURL, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { result.append("payme") }
        if !value.payment.humoCardNumber.isEmpty { result.append("humo") }
        return result
    }

    private func paymentTitle(_ value: String) -> String {
        switch value.lowercased() { case "payme": return "PayMe"; case "humo": return "Humo"; case "visa": return "Visa"; default: return "Способ уточняется" }
    }
    private func receiptStatus(_ value: String) -> String {
        switch value { case "approved": return tr("Verified", "Проверен", "Tekshirildi", "Текширилди"); case "rejected": return tr("Needs attention", "Нужно исправить", "Qayta yuklang", "Қайта юкланг"); default: return tr("Sent for verification", "Отправлен на проверку", "Tekshiruvga yuborildi", "Текширувга юборилди") }
    }
    private func checkoutDate(_ value: String) -> String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = parser.date(from: value) ?? ISO8601DateFormatter().date(from: value) else { return value }
        return date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute())
    }
    private func relationshipTitle(_ value: String?, position: Int) -> String {
        switch value ?? (position == 1 ? "self" : "other") {
        case "self": return tr("You", "Вы", "Siz", "Сиз")
        case "spouse": return tr("Spouse", "Муж / жена", "Turmush o‘rtog‘i", "Турмуш ўртоғи")
        case "mother": return tr("Mother", "Мама", "Ona", "Она")
        case "father": return tr("Father", "Папа", "Ota", "Ота")
        case "brother": return tr("Brother", "Брат", "Aka / uka", "Ака / ука")
        case "sister": return tr("Sister", "Сестра", "Opa / singil", "Опа / сингил")
        case "child": return tr("Child", "Ребёнок", "Farzand", "Фарзанд")
        case "relative": return tr("Relative", "Родственник", "Qarindosh", "Қариндош")
        case "friend": return tr("Friend", "Друг / подруга", "Do‘st", "Дўст")
        default: return tr("Travel companion", "Попутчик", "Hamroh", "Ҳамроҳ")
        }
    }
    private func bookingHolderName(_ traveler: IumrahTravelerForm) -> String? {
        let relationship = traveler.relationship?.lowercased() ?? ""
        guard relationship == "self" || (relationship.isEmpty && traveler.position == 1) else { return nil }
        return session?.booking.pilgrimProfile?.displayName ?? session?.travelerName
    }

    private func travelerName(_ traveler: IumrahTravelerForm) -> String {
        let name = [traveler.firstName, traveler.lastName].filter { !$0.isEmpty }.joined(separator: " ")
        if !name.isEmpty { return name }
        if let holder = bookingHolderName(traveler), !holder.isEmpty { return holder }
        return "\(travelerType(traveler.travelerType)) · \(traveler.position)"
    }
    private func travelerType(_ value: String) -> String {
        switch value { case "child": return tr("Child", "Ребёнок", "Bola", "Бола"); case "infant": return tr("Infant", "Младенец", "Chaqaloq", "Чақалоқ"); default: return tr("Adult", "Взрослый", "Katta", "Катта") }
    }
    private func travelerIcon(_ value: String) -> String { value == "infant" ? "figure.and.child.holdinghands" : value == "child" ? "figure.child" : "person.fill" }
    private func documentKind(_ value: String) -> String { value == "visa" ? tr("Visa", "Виза", "Viza", "Виза") : value == "voucher" ? tr("Voucher", "Ваучер", "Vaucher", "Ваучер") : value == "ticket" ? tr("Ticket", "Билет", "Chipta", "Чипта") : value == "insurance" ? tr("Insurance", "Страховка", "Sug‘urta", "Суғурта") : tr("Document", "Документ", "Hujjat", "Ҳужжат") }
    private func groupedCard(_ value: String) -> String {
        let compact = value.replacingOccurrences(of: " ", with: "")
        return stride(from: 0, to: compact.count, by: 4).map { offset in
            let start = compact.index(compact.startIndex, offsetBy: offset)
            let end = compact.index(start, offsetBy: min(4, compact.distance(from: start, to: compact.endIndex)))
            return String(compact[start..<end])
        }.joined(separator: " ")
    }
    private func normalizedID(_ value: String) -> String {
        let digits = value.filter(\.isNumber)
        guard !digits.isEmpty else { return value }
        if digits.count >= 8 { return digits }
        return String(repeating: "0", count: 8 - digits.count) + digits
    }
    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch settings.language { case .russian: return ru; case .arabic: return ArabicLocalization.phrase(en); case .indonesian, .malay, .english: return en; case .turkish: return TurkishLocalization.phrase(en); case .uzbek: return uz; case .uzbekCyrillic: return cyrl }
    }
}

