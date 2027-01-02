import SwiftUI

/// The same guest checkout is used by Hotel First, Flight First and Configurator.
/// No account form is shown; a verified contact can establish an internal profile session.
struct IumrahBookingConfirmationView: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.smartBookingDone) private var smartBookingDone

    var quote: PackageQuote? = nil
    let createBooking: @MainActor (BookingPilgrimProfile, BookingCreationNotificationIntent) async throws -> StoredBookingSession

    init(quote: PackageQuote? = nil, createBooking: @escaping @MainActor (BookingPilgrimProfile, BookingCreationNotificationIntent) async throws -> StoredBookingSession) {
        self.quote = quote
        self.createBooking = createBooking
    }

    // Compatibility with native Business offers: the verified contact proof is
    // passed through, rather than falling back to the unverified legacy closure.
    init(quote: PackageQuote? = nil,
         createVerifiedBooking: @escaping @MainActor (BookingPilgrimProfile, String, String) async throws -> StoredBookingSession,
         createBooking: @escaping @MainActor (BookingPilgrimProfile) async throws -> StoredBookingSession) {
        self.quote = quote
        self.createBooking = { profile, intent in
            try await createVerifiedBooking(profile, intent.contactChannel, intent.verificationToken)
        }
    }

    @ObservedObject private var push = PushNotificationManager.shared
    @State private var bookingRequestID = UUID().uuidString.lowercased()
    @State private var uncertainAttempt: GuestBookingAttempt?
    @State private var confirmingResolution = false
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var phone = "+998"
    @State private var email = ""
    @State private var channel: ContactChannel = .sms
    @State private var verificationCode = ""
    @State private var challengeID: String?
    @State private var verificationProof: String?
    @State private var confirmedPhone: String?
    @State private var confirmedEmail: String?
    @State private var savedBooking: StoredBookingSession?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var isCodeStep = false
    @State private var isFinished = false
    @State private var profileAccessPending = false
    @FocusState private var activeField: IdentityField?

    private let verificationService = IumrahBookingContactService()

    private enum IdentityField: Hashable { case firstName, lastName, phone, email, code }
    private enum ContactChannel: String, CaseIterable, Identifiable { case sms, email; var id: String { rawValue } }
    private var normalizedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var verifiedContact: String { channel == .sms ? normalizedPhone : normalizedEmail }

    private var normalizedPhone: String {
        "+" + phone.filter(\.isNumber)
    }

    private var canRequestCode: Bool {
        firstName.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 &&
        lastName.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 &&
        (channel == .sms
         ? normalizedPhone.range(of: "^\\+998[0-9]{9}$", options: .regularExpression) != nil
         : normalizedEmail.range(of: "^[^\\s@]+@[^\\s@.]+(\\.[^\\s@.]+)+$", options: .regularExpression) != nil)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                if isFinished, let savedBooking {
                    completion(savedBooking)
                } else if let uncertainAttempt {
                    recovery(uncertainAttempt)
                } else {
                    identityAnimation
                    introduction
                    identityFields
                    notificationPlan
                    if let quote, quote.bookingAllowed != false, !quote.isEstimated { priceSummary(quote) }
                    noPaymentNotice
                    if isCodeStep { verificationFields }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, 42)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isFinished && uncertainAttempt == nil {
                nextButton
                    .padding(.horizontal, IumrahDesign.pagePadding)
                    .padding(.vertical, 10)
                    .background(Color.iumrahPageBackground)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.iumrahPageBackground)
        .toolbarBackground(Color.iumrahPageBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .statusBarHidden(false)
        .navigationTitle(isFinished ? "" : copy("Подтверждение брони", "Booking confirmation", "Bronni tasdiqlash", "Бронни тасдиқлаш", "تأكيد الحجز"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isFinished)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            if firstName.isEmpty { firstName = settings.firstName }
            if lastName.isEmpty { lastName = settings.lastName }
            if phone == "+998", !settings.phone.isEmpty { phone = settings.phone }
            if email.isEmpty, let profile = account.account { email = profile.email }
            if let profile = account.account, !profile.email.isEmpty, profile.phone.isEmpty { channel = .email }
        }
        .onChange(of: channel) { _, _ in resetVerification() }
        .onChange(of: phone) { _, _ in if channel == .sms && !isWorking { resetVerification() } }
        .onChange(of: email) { _, _ in if channel == .email && !isWorking { resetVerification() } }
    }

    private var identityAnimation: some View {
        ZStack {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .fill(.black)
            IumrahOrbitAdaptive(maxDiameter: 104, logo: Image("HeaderWordmarkDark"),
                               lightOnDark: true, accessibilityTitle: "iumrah",
                               pinnedSymbol: verificationProof != nil ? "checkmark.shield.fill" : (channel == .sms ? "iphone" : "envelope.fill"),
                               isActive: activeField == nil)
        }
        .frame(height: 120)
        .accessibilityHidden(true)
    }

    private var checkUnavailable: String {
        copy("Не удалось проверить предыдущую заявку на устройстве. Новый запрос не отправлен. Обратитесь в поддержку.",
             "Could not check the earlier request on this device. No new request was sent. Contact support.",
             "Oldingi so‘rovni tekshirib bo‘lmadi. Yangi so‘rov yuborilmadi. Yordamga murojaat qiling.",
             "Олдинги сўровни текшириб бўлмади. Янги сўров юборилмади. Ёрдамга мурожаат қилинг.",
             "تعذر التحقق من الطلب السابق. لم يُرسل طلب جديد. تواصل مع الدعم.")
    }

    private func recovery(_ attempt: GuestBookingAttempt) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(copy("Статус заявки неизвестен", "Booking status unknown", "Bron holati noma’lum", "Брон ҳолати номаълум", "حالة الحجز غير معروفة"), systemImage: "clock.badge.exclamationmark")
                .font(.title2.bold())
            Text(copy("Бронь могла быть создана. Не оформляйте её повторно. Проверьте свои поездки, SMS и почту. Если подтверждения нет, откройте «Поддержку» и сообщите команде номер заявки. Не передавайте код из SMS или письма.",
                      "The booking may exist. Do not book again. Check your trips, texts and email. If there is no confirmation, open Support and give the team this request ID. Never share a verification code.",
                      "Bron yaratilgan bo‘lishi mumkin. Takrorlamang. Safarlar, SMS va pochtani tekshiring. Tasdiq bo‘lmasa, yordam jamoasiga so‘rov raqamini ayting. Kodni bermang.",
                      "Брон яратилган бўлиши мумкин. Такрорламанг. Сафарлар, SMS ва почтани текширинг. Тасдиқ бўлмаса, ёрдам жамоасига сўров рақамини айтинг. Кодни берманг.",
                      "قد يكون الحجز قد تم. لا تكرر الحجز. تحقق من رحلاتك ورسائلك وبريدك. إن لم تجد تأكيدًا فتواصل مع فريق الدعم برقم الطلب. لا تشارك رمز التحقق."))
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: attempt.requestID).font(.footnote.monospaced()).textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
            if let errorMessage { Text(errorMessage).foregroundStyle(.red).font(.footnote) }
            Button(copy("Открыть поддержку", "Open support", "Yordam", "Ёрдам", "فتح الدعم")) {
                if let smartBookingDone { smartBookingDone() } else { dismiss() }
                chrome.navigate(to: .care)
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            Button(copy("Статус проверен с командой", "I checked with the team", "Jamoa bilan tekshirdim", "Жамоа билан текширдим", "تحققت مع الفريق")) {
                confirmingResolution = true
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .disabled(isWorking)
            .confirmationDialog(copy("Команда проверила заявку и подтвердила, что можно оформить новую бронь?",
                                     "Has the team checked the request and confirmed it is safe to make a new booking?",
                                     "Jamoa tekshirib, yangi bron qilish mumkinligini tasdiqladimi?",
                                     "Жамоа текшириб, янги брон қилиш мумкинлигини тасдиқладими?",
                                     "هل تحقق الفريق وأكد إمكانية إجراء حجز جديد؟"),
                                isPresented: $confirmingResolution, titleVisibility: .visible) {
                Button(copy("Да, вернуться к форме", "Yes, return to the form", "Ha, shaklga qaytish", "Ҳа, шаклга қайтиш", "نعم، العودة للنموذج"), role: .destructive) {
                    Task { @MainActor in
                        guard !isWorking, uncertainAttempt == attempt else { return }
                        isWorking = true
                        do {
                            try await GuestBookingGuard.shared.acknowledge(attempt)
                            bookingRequestID = UUID().uuidString.lowercased()
                            uncertainAttempt = nil
                            isWorking = false
                            resetVerification()
                        } catch {
                            isWorking = false
                            errorMessage = checkUnavailable
                        }
                    }
                }
                Button(copy("Отмена", "Cancel", "Bekor qilish", "Бекор қилиш", "إلغاء"), role: .cancel) {}
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(copy("Подтвердите бронирование", "Confirm your booking", "Ziyoratchi ma’lumotlarini tasdiqlang", "Зиёратчи маълумотларини тасдиқланг", "تأكيد بيانات المعتمر"))
                .font(IumrahType.sectionTitle)
            Text(copy("Укажите имя и фамилию как в загранпаспорте и контакт для уведомлений.",
                      "Enter your passport name and a contact for booking updates.",
                      "Pasportdagi ism va familiyangizni hamda aloqa ma’lumotini kiriting.",
                      "Паспортдаги исм ва фамилиянгизни ҳамда алоқа маълумотини киритинг.",
                      "أدخل اسمك كما في جواز السفر وبيانات الاتصال للإشعارات."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var passportWarning: some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(copy("ВАЖНО: как в загранпаспорте", "IMPORTANT: match your passport", "MUHIM: pasportdagidek", "МУҲИМ: паспортдагидек", "مهم: كما في جواز السفر"))
                    .font(.subheadline.weight(.bold))
                Text(copy("Имя и фамилия должны точно совпадать с загранпаспортом. Ошибки могут повлиять на оформление билетов и документов.",
                          "Enter your first and last name exactly as in your passport. Errors may affect tickets and documents.",
                          "Ism va familiyani xorijga chiqish pasportidagi kabi aniq kiriting.",
                          "Исм ва фамилияни хорижга чиқиш паспортидаги каби аниқ киритинг.",
                          "أدخل الاسم الأول واسم العائلة كما يظهران تمامًا في جواز السفر."))
                    .font(.footnote)
            }
        } icon: {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.title2)
        }
        .foregroundStyle(Color.red)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .iumrahSurface(radius: IumrahDesign.compactRadius, fill: .red.opacity(0.075), stroke: .red.opacity(0.24))
    }

    private func priceSummary(_ quote: PackageQuote) -> some View {
        HStack(alignment: .center) {
            Text(copy("Стоимость поездки", "Trip total", "Safar narxi", "Сафар нархи", "إجمالي الرحلة"))
                .font(.subheadline.weight(.medium))
            Spacer()
            PackagePriceView(amount: quote.totalPackagePrice, currency: quote.currency, showsPerPerson: false)
        }
        .iumrahCard()
    }

    private var noPaymentNotice: some View {
        Label {
            VStack(alignment: .leading, spacing: 5) {
                Text(copy("Сейчас вы ничего не платите", "No payment is required now", "Hozir hech narsa to‘lamaysiz", "Ҳозир ҳеч нарса тўламайсиз", "لا يلزم الدفع الآن"))
                    .font(.subheadline.weight(.bold))
                Text(copy("Мы зарегистрируем бронирование и повторно проверим доступность каждого компонента. Оплата потребуется только после подтверждения наличия.",
                          "We will recheck availability of every component. Payment is requested only after availability is confirmed.",
                          "Har bir xizmat mavjudligi qayta tekshiriladi. To‘lov faqat tasdiqdan keyin so‘raladi.",
                          "Ҳар бир хизмат мавжудлиги қайта текширилади. Тўлов фақат тасдиқдан кейин сўралади.",
                          "سنتحقق مجددًا من توفر كل مكوّن. لن يُطلب الدفع إلا بعد تأكيد التوفر."))
                    .font(.footnote)
            }
        } icon: {
            Image(systemName: "creditcard.fill")
                .font(.title3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(IumrahDesign.cardPadding)
        .foregroundStyle(Color.primary)
        .iumrahSurface(radius: IumrahDesign.compactRadius)
    }

    private var identityFields: some View {
        VStack(alignment: .leading, spacing: 14) {
            fieldLabel("01", copy("Имя", "First name", "Ism", "Исм", "الاسم الأول"))
            TextField(copy("Имя в паспорте", "Passport first name", "Pasportdagi ism", "Паспортдаги исм", "الاسم كما في الجواز"), text: $firstName)
                .textContentType(.givenName)
                .textInputAutocapitalization(.words)
                .submitLabel(.next)
                .focused($activeField, equals: .firstName)
                .onSubmit { activeField = .lastName }
                .textFieldStyle(.plain)
                .iumrahFieldSurface(focused: activeField == .firstName)
                .disabled(isCodeStep)

            fieldLabel("02", copy("Фамилия", "Last name", "Familiya", "Фамилия", "اسم العائلة"))
            TextField(copy("Фамилия в паспорте", "Passport last name", "Pasportdagi familiya", "Паспортдаги фамилия", "اسم العائلة كما في الجواز"), text: $lastName)
                .textContentType(.familyName)
                .textInputAutocapitalization(.words)
                .submitLabel(.next)
                .focused($activeField, equals: .lastName)
                .onSubmit { activeField = channel == .sms ? .phone : .email }
                .textFieldStyle(.plain)
                .iumrahFieldSurface(focused: activeField == .lastName)
                .disabled(isCodeStep || firstName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)

            fieldLabel("03", copy("Куда отправлять уведомления?", "Booking updates", "Tasdiqlash usuli", "Тасдиқлаш усули", "طريقة التحقق"))
            Picker(copy("Куда отправлять уведомления?", "Booking updates", "Tasdiqlash usuli", "Тасдиқлаш усули", "طريقة التحقق"), selection: $channel) {
                Label("SMS", systemImage: "iphone.gen3").tag(ContactChannel.sms)
                Label("Email", systemImage: "envelope.fill").tag(ContactChannel.email)
            }
            .pickerStyle(.segmented)
            .disabled(isCodeStep)
            if channel == .sms {
                fieldLabel("", copy("Номер телефона", "Phone number", "Telefon raqami", "Телефон рақами", "رقم الهاتف"))
            TextField("+998 90 123 45 67", text: $phone)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .focused($activeField, equals: .phone)
                .environment(\.layoutDirection, .leftToRight)
                .textFieldStyle(.plain)
                .iumrahFieldSurface(focused: activeField == .phone)
                .disabled(isCodeStep || lastName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
            Text(copy("SMS-подтверждение доступно для номеров Узбекистана (+998).", "SMS confirmation currently supports Uzbekistan numbers (+998).", "SMS tasdiqlash hozircha O‘zbekiston raqamlari (+998) uchun.", "SMS тасдиқлаш ҳозирча Ўзбекистон рақамлари (+998) учун.", "التحقق عبر الرسائل متاح حاليًا للأرقام الأوزبكية (+998)."))
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                fieldLabel("", "Email")
                TextField("name@example.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($activeField, equals: .email)
                    .textFieldStyle(.plain)
                    .iumrahFieldSurface(focused: activeField == .email)
                    .disabled(isCodeStep || lastName.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
            }
            if isCodeStep {
                Button(copy("Изменить данные", "Edit details", "Ma’lumotlarni o‘zgartirish", "Маълумотларни ўзгартириш", "تعديل البيانات")) {
                    resetVerification()
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface()
    }

    private var notificationPlan: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(copy("Подтверждение и статус поездки", "Booking confirmation and trip status", "Bron tasdig‘i va safar holati", "Брон тасдиғи ва сафар ҳолати", "تأكيد الحجز وحالة الرحلة"), systemImage: "bell.badge")
                .font(.subheadline.weight(.semibold))
            Label(channel == .sms
                  ? copy("SMS · номер брони и ссылка на поездку", "SMS · booking number and trip link", "SMS · bron raqami va safar havolasi", "SMS · брон рақами ва сафар ҳаволаси", "رسالة · رقم الحجز ورابط الرحلة")
                  : copy("Email · данные брони и состав пакета", "Email · booking details and package contents", "Email · bron va paket tarkibi", "Email · брон ва пакет таркиби", "البريد · تفاصيل الحجز ومكونات الباقة"), systemImage: channel == .sms ? "message" : "envelope")
                .font(.footnote)
            Label(copy("Push · если разрешены уведомления iOS", "Push · when iOS notifications are allowed", "Push · iOS bildirishnomalari yoqilgan bo‘lsa", "Push · iOS билдиришномалари ёқилган бўлса", "إشعارات التطبيق عند السماح بها"), systemImage: "iphone")
                .font(.footnote)
            if push.authorizationStatus == .denied {
                Text(copy("Push отключены. SMS или email остаются доступны.", "Push is disabled. SMS or email remains available.", "Push o‘chiq. SMS yoki email mavjud.", "Push ўчиқ. SMS ёки email мавжуд.", "إشعارات التطبيق معطلة. الرسائل أو البريد متاحان."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface(radius: IumrahDesign.compactRadius)
    }

    private var verificationFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(channel == .sms ? copy("Введите код из SMS", "Enter your SMS code", "SMS kodini kiriting", "SMS кодини киритинг", "أدخل رمز الرسالة") : copy("Введите код из письма", "Enter your email code", "Email kodini kiriting", "Email кодини киритинг", "أدخل رمز البريد"), systemImage: channel == .sms ? "message.fill" : "envelope.fill")
                .font(.headline)
            Text(copy("Шестизначный код отправлен на", "A six-digit code was sent to", "6 xonali kod yuborildi:", "6 хонали код юборилди:", "تم إرسال رمز مكوّن من 6 أرقام إلى") + " \(verifiedContact)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("000000", text: $verificationCode)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($activeField, equals: .code)
                .environment(\.layoutDirection, .leftToRight)
                .onChange(of: verificationCode) { _, newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(6))
                    if newValue != digits { verificationCode = digits }
                }
                .textFieldStyle(.plain)
                .iumrahFieldSurface(.oneTimeCode, focused: activeField == .code)
            Button(copy("Отправить код повторно", "Resend code", "Kodni qayta yuborish", "Кодни қайта юбориш", "إعادة إرسال الرمز")) {
                Task { await requestCode() }
            }
            .font(.footnote.weight(.semibold))
            .disabled(isWorking)
        }
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface()
    }

    private func fieldLabel(_ number: String, _ title: String) -> some View {
        HStack(spacing: 9) {
            Text(number).font(.caption.monospacedDigit().weight(.bold)).foregroundStyle(.secondary)
            Text(title).font(.subheadline.weight(.semibold))
        }
    }

    private var nextButton: some View {
        Button {
            Task { if isCodeStep { await confirmCodeAndBook() } else { await requestCode() } }
        } label: {
            HStack(spacing: 10) {
                if isWorking { ProgressView().tint(Color.iumrahPrimaryButtonText) }
                Text(isWorking
                     ? copy("Проверяем…", "Checking…", "Tekshirilmoqda…", "Текширилмоқда…", "جارٍ التحقق…")
                     : isCodeStep
                     ? copy("Подтвердить и забронировать", "Confirm booking", "Tasdiqlash va bron qilish", "Тасдиқлаш ва брон қилиш", "تأكيد الحجز")
                     : copy("Забронировать Умру", "Book Umrah", "Umrani bron qilish", "Умрани брон қилиш", "احجز العمرة"))

            }
        }
        .buttonStyle(IumrahPrimaryButtonStyle())
        .disabled(isWorking || (isCodeStep ? verificationCode.count != 6 : !canRequestCode))
        .opacity(isWorking || (isCodeStep ? verificationCode.count == 6 : canRequestCode) ? 1 : 0.5)
    }

    @MainActor
    private func requestCode() async {
        guard canRequestCode, !isWorking, uncertainAttempt == nil else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let result: BookingContactStartResponse
            if channel == .sms { result = try await verificationService.requestCode(phone: normalizedPhone) }
            else { result = try await verificationService.requestEmailCode(email: normalizedEmail, locale: settings.language.rawValue) }
            challengeID = result.challengeID
            verificationProof = nil
            confirmedPhone = nil
            confirmedEmail = nil
            verificationCode = ""
            isCodeStep = true
            activeField = .code
            IumrahHaptics.selection()
        } catch {
            errorMessage = error.localizedDescription
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func confirmCodeAndBook() async {
        guard !isWorking, uncertainAttempt == nil, let challengeID, verificationCode.count == 6 else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            // Verify before any booking is created. This is a guest contact check,
            // not registration and not the account's SMS login flow.
            if verificationProof == nil {
                if channel == .sms {
                    let verification = try await verificationService.confirmCode(challengeID: challengeID, code: verificationCode)
                    guard verification.phone == normalizedPhone else { throw IumrahBookingContactError.invalidPhone }
                    verificationProof = verification.verificationToken
                    confirmedPhone = verification.phone
                } else {
                    let verification = try await verificationService.confirmEmailCode(challengeID: challengeID, code: verificationCode)
                    guard verification.email.lowercased() == normalizedEmail else { throw IumrahBookingContactError.invalidEmail }
                    verificationProof = verification.verificationToken
                    confirmedEmail = verification.email
                }
            }
            guard let verificationProof else { throw IumrahBookingContactError.invalidPhone }
            if channel == .sms && confirmedPhone != normalizedPhone { throw IumrahBookingContactError.invalidPhone }
            if channel == .email && confirmedEmail?.lowercased() != normalizedEmail { throw IumrahBookingContactError.invalidEmail }
            let profile = BookingPilgrimProfile(
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                telegram: "",
                whatsapp: ""
            )
            let committed: StoredBookingSession
            if let savedBooking { committed = savedBooking }
            else {
                // Request permission before creation, not after the first event has fired.
                // Denial or an unavailable APNs token never blocks guest checkout.
                let deviceToken = await push.prepareBookingCreationToken()
                let intent = BookingCreationNotificationIntent(
                    requestID: bookingRequestID, event: "booking_created",
                    contactChannel: channel.rawValue, contact: verifiedContact,
                    verificationToken: verificationProof, locale: settings.language.rawValue,
                    pushDeviceToken: deviceToken, pushEnvironment: "production",
                    appBundleID: AppIdentity.runtimeBundleID,
                    installationID: ClientNotificationCenter.shared.installationID,
                    soundMode: IumrahNotificationSound.mode
                )
                // Only disclose a previous request after proving this contact.
                // Check before FinalPackageView can refresh the quote.
                try await GuestBookingGuard.shared.check(GuestBookingAttempt(intent))
                committed = try await createBooking(profile, intent)
                savedBooking = committed // retries never create a duplicate booking
            }
            let session = try await bookings.resolveBookingIdentity(committed)
            savedBooking = session
            if channel == .sms {
                try await verificationService.attachVerifiedPhone(
                    verificationToken: verificationProof,
                    bookingID: session.id,
                    bookingToken: session.accessToken
                )
            } else {
                try await verificationService.attachVerifiedEmail(
                    verificationToken: verificationProof,
                    bookingID: session.id,
                    bookingToken: session.accessToken,
                    locale: settings.language.rawValue
                )
            }
            bookings.recordVerifiedContact(id: session.id, email: confirmedEmail, phone: confirmedPhone)
            // Attaching the verified notification contact is already a successful booking.
            // Exchange failure never rolls it back and never creates a second trip.
            if !account.isAuthenticated {
                do {
                    let auth = try await verificationService.exchangeProfile(bookingID: session.id, bookingToken: session.accessToken, verificationToken: verificationProof, channel: channel.rawValue, locale: settings.language.rawValue)
                    let linked = try await IumrahAccountService().linkBooking(bookingID: session.id, bookingToken: session.accessToken, token: auth.session.token)
                    guard IumrahSeamlessBookingPolicy.sameIdentity(linked.pilgrimID, auth.account.iumrahID) else { throw APIError.invalidResponse }
                    let local = bookings.booking(id: session.id) ?? session
                    _ = await account.acceptVerifiedSession(auth, locale: settings.language.rawValue)
                    bookings.setAccountToken(account.bearerToken, owner: account.iumrahID)
                    bookings.adoptVerifiedBooking(local, link: linked)
                    savedBooking = bookings.booking(id: session.id) ?? local
                } catch {
                    profileAccessPending = true
                }
            }
            if let current = account.bearerToken, !profileAccessPending, let identity = account.iumrahID {
                if let existing = bookings.booking(id: session.id), !IumrahSeamlessBookingPolicy.sameIdentity(existing.displayPilgrimID, identity) {
                    do {
                        let link = try await IumrahAccountService().linkBooking(bookingID: session.id, bookingToken: session.accessToken, token: current)
                        guard IumrahSeamlessBookingPolicy.sameIdentity(link.pilgrimID, identity) else { throw APIError.invalidResponse }
                        bookings.adoptVerifiedBooking(existing, link: link)
                    } catch { profileAccessPending = true }
                }
            }
            savedBooking = bookings.booking(id: session.id) ?? savedBooking
            settings.firstName = profile.firstName
            settings.lastName = profile.lastName
            if let confirmedPhone { settings.phone = confirmedPhone }
            isFinished = true
            // A late APNs callback is handled by RootView as well. The server should
            // replay the pending creation event only once for the registered device.
            Task { @MainActor in
                if let token = push.deviceToken, push.isAuthorized {
                    await bookings.syncPushSubscriptions(deviceToken: token, locale: settings.language.rawValue)
                }
                await ClientNotificationCenter.shared.sync(deviceToken: push.deviceToken, accountToken: account.bearerToken, hasTrip: true, locale: settings.language.rawValue)
            }
        } catch {
            if let attempt = error as? GuestBookingAttempt {
                uncertainAttempt = attempt
                activeField = nil
                verificationProof = nil
                verificationCode = ""
                challengeID = nil
            } else if let failure = error as? GuestBookingGuard.Failure {
                switch failure {
                case .busy:
                    errorMessage = copy("Заявка ещё обрабатывается. Дождитесь результата.", "A request is in progress. Wait for the result.", "So‘rov bajarilmoqda. Kuting.", "Сўров бажарилмоқда. Кутинг.", "الطلب قيد المعالجة. انتظر النتيجة.")
                case .unavailable: errorMessage = checkUnavailable
                }
            } else if let savedBooking, !savedBooking.hasServerIdentity {
                errorMessage = copy("Бронирование сохранено. Не удалось получить номер бронирования и iumrah ID. Повторите подтверждение — новое бронирование не будет создано.",
                                    "Booking saved. The booking number and iumrah ID are not ready. Retry confirmation; no new booking will be created.",
                                    "Bron saqlandi. Bron raqami va iumrah ID hali tayyor emas. Tasdiqlashni qaytaring — yangi bron yaratilmaydi.",
                                    "Брон сақланди. Брон рақами ва iumrah ID ҳали тайёр эмас. Тасдиқлашни такрорланг — янги брон яратилмайди.",
                                    "تم حفظ الحجز. رقم الحجز ومعرف iumrah غير جاهزين. أعد التأكيد دون إنشاء حجز جديد.")
            } else {
                errorMessage = error.localizedDescription
            }
            IumrahHaptics.error()
        }
    }

    private func resetVerification() {
        if isWorking { return }
        challengeID = nil
        verificationProof = nil
        confirmedPhone = nil
        confirmedEmail = nil
        verificationCode = ""
        isCodeStep = false
        errorMessage = nil
    }

    private func completion(_ session: StoredBookingSession) -> some View {
        VStack(spacing: 18) {
            IumrahBookingCreatedContent(
                session: session,
                contact: channel == .sms ? confirmedPhone.map { .sms($0) } : confirmedEmail.map { .email($0) }
            )
            if profileAccessPending {
                Text(copy("Бронирование сохранено. При необходимости подтвердите доступ к поездке по тому же контакту.", "Booking saved. If needed, confirm access using the same contact.", "Bron saqlandi. Zarur bo‘lsa, shu aloqa orqali kirishni tasdiqlang.", "Брон сақланди. Зарур бўлса, шу алоқа орқали киришни тасдиқланг.", "تم حفظ الحجز. أكد الوصول بنفس وسيلة الاتصال عند الحاجة."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                if let smartBookingDone { smartBookingDone() } else { dismiss() }
                chrome.openBooking(id: session.id)
            } label: {
                Text(copy("Открыть бронирование", "Open booking", "Bronni ochish", "Бронни очиш", "عرض الحجز"))
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            Button {
                if let smartBookingDone { smartBookingDone() } else { dismiss() }
                chrome.openBooking(id: session.id)
            } label: {
                Text(copy("Готово", "Done", "Tayyor", "Тайёр", "تم"))
            }
            .buttonStyle(IumrahSecondaryButtonStyle())
        }
    }

    // Guest checkout has its own complete copy instead of relying on English fallbacks
    // from legacy per-screen translation switches.
    private static let turkish: [String: String] = [
        "Booking confirmation": "Rezervasyon onayı",
        "Confirm the pilgrim's details": "Umre yolcusunun bilgilerini doğrulayın",
        "This is a booking request, not account registration or sign-in.": "Bu, hesap açma veya giriş işlemi değil, rezervasyon onayıdır.",
        "IMPORTANT: match your passport": "ÖNEMLİ: Pasaportunuzla aynı olmalı",
        "Enter your first and last name exactly as in your passport. Errors may affect tickets and documents.": "Adınızı ve soyadınızı pasaportunuzda yazdığı gibi girin. Hatalar biletleri ve belgeleri etkileyebilir.",
        "No payment is required now": "Şimdi ödeme yapmanız gerekmiyor",
        "We will recheck availability of every component. Payment is requested only after availability is confirmed.": "Tüm hizmetlerin müsaitliğini yeniden kontrol edeceğiz. Ödeme yalnızca müsaitlik onaylandıktan sonra istenir.",
        "First name": "Ad",
        "Passport first name": "Pasaporttaki adınız",
        "Last name": "Soyad",
        "Passport last name": "Pasaporttaki soyadınız",
        "Phone number": "Telefon numarası",
        "SMS confirmation currently supports Uzbekistan numbers (+998).": "SMS doğrulaması şu anda Özbekistan numaralarını (+998) destekliyor.",
        "Edit details": "Bilgileri düzenle",
        "Enter your SMS code": "SMS kodunu girin",
        "A six-digit code was sent to": "Altı haneli kod gönderildi:",
        "Resend code": "Kodu yeniden gönder",
        "Checking…": "Kontrol ediliyor…",
        "Confirm booking": "Rezervasyonu onayla",
        "Send SMS code": "SMS kodu gönder",
        "We are rechecking hotels, flights and services. We will provide payment instructions after availability is confirmed. Nothing is due now.": "Otel, uçuş ve hizmetlerin müsaitliğini yeniden kontrol ediyoruz. Onaylandıktan sonra ödeme bilgilerini ileteceğiz. Şimdi ödeme yapmanıza gerek yok.",
        "Open booking": "Rezervasyonu aç",
        "Done": "Tamam",
    ]
    private static let indonesian: [String: String] = [
        "Booking confirmation": "Konfirmasi pemesanan",
        "Confirm the pilgrim's details": "Konfirmasi data jemaah",
        "This is a booking request, not account registration or sign-in.": "Ini adalah konfirmasi pemesanan, bukan pendaftaran atau masuk akun.",
        "IMPORTANT: match your passport": "PENTING: sesuai paspor",
        "Enter your first and last name exactly as in your passport. Errors may affect tickets and documents.": "Masukkan nama depan dan belakang persis seperti di paspor. Kesalahan dapat memengaruhi tiket dan dokumen.",
        "No payment is required now": "Belum perlu membayar sekarang",
        "We will recheck availability of every component. Payment is requested only after availability is confirmed.": "Kami akan memeriksa kembali ketersediaan setiap komponen. Pembayaran hanya diminta setelah ketersediaan dikonfirmasi.",
        "First name": "Nama depan",
        "Passport first name": "Nama depan sesuai paspor",
        "Last name": "Nama belakang",
        "Passport last name": "Nama belakang sesuai paspor",
        "Phone number": "Nomor telepon",
        "SMS confirmation currently supports Uzbekistan numbers (+998).": "Konfirmasi SMS saat ini hanya tersedia untuk nomor Uzbekistan (+998).",
        "Edit details": "Ubah data",
        "Enter your SMS code": "Masukkan kode SMS",
        "A six-digit code was sent to": "Kode enam digit dikirim ke",
        "Resend code": "Kirim ulang kode",
        "Checking…": "Memeriksa…",
        "Confirm booking": "Konfirmasi pemesanan",
        "Send SMS code": "Kirim kode SMS",
        "We are rechecking hotels, flights and services. We will provide payment instructions after availability is confirmed. Nothing is due now.": "Kami sedang memeriksa kembali hotel, penerbangan, dan layanan. Instruksi pembayaran akan diberikan setelah ketersediaan dikonfirmasi. Belum ada pembayaran sekarang.",
        "Open booking": "Buka pemesanan",
        "Done": "Selesai",
    ]
    private static let malay: [String: String] = [
        "Booking confirmation": "Pengesahan tempahan",
        "Confirm the pilgrim's details": "Sahkan maklumat jemaah",
        "This is a booking request, not account registration or sign-in.": "Ini pengesahan tempahan, bukan pendaftaran atau log masuk akaun.",
        "IMPORTANT: match your passport": "PENTING: ikut pasport anda",
        "Enter your first and last name exactly as in your passport. Errors may affect tickets and documents.": "Masukkan nama pertama dan nama keluarga sama seperti dalam pasport. Kesilapan boleh menjejaskan tiket dan dokumen.",
        "No payment is required now": "Tiada bayaran diperlukan sekarang",
        "We will recheck availability of every component. Payment is requested only after availability is confirmed.": "Kami akan menyemak semula ketersediaan setiap komponen. Bayaran hanya diminta selepas ketersediaan disahkan.",
        "First name": "Nama pertama",
        "Passport first name": "Nama pertama dalam pasport",
        "Last name": "Nama keluarga",
        "Passport last name": "Nama keluarga dalam pasport",
        "Phone number": "Nombor telefon",
        "SMS confirmation currently supports Uzbekistan numbers (+998).": "Pengesahan SMS buat masa ini hanya menyokong nombor Uzbekistan (+998).",
        "Edit details": "Ubah maklumat",
        "Enter your SMS code": "Masukkan kod SMS",
        "A six-digit code was sent to": "Kod enam digit dihantar ke",
        "Resend code": "Hantar semula kod",
        "Checking…": "Menyemak…",
        "Confirm booking": "Sahkan tempahan",
        "Send SMS code": "Hantar kod SMS",
        "We are rechecking hotels, flights and services. We will provide payment instructions after availability is confirmed. Nothing is due now.": "Kami sedang menyemak semula hotel, penerbangan dan perkhidmatan. Arahan bayaran diberikan selepas ketersediaan disahkan. Tiada bayaran diperlukan sekarang.",
        "Open booking": "Buka tempahan",
        "Done": "Selesai",
    ]
    private func copy(_ ru: String, _ en: String, _ uz: String, _ uzCy: String, _ ar: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .english: return en
        case .arabic: return ar
        case .uzbek: return uz
        case .uzbekCyrillic: return uzCy
        case .turkish: return Self.turkish[en] ?? TurkishLocalization.phrase(en)
        case .indonesian: return Self.indonesian[en] ?? IndonesianLocalization.phrase(en)
        case .malay: return Self.malay[en] ?? MalayLocalization.phrase(en)
        }
    }
}
