import AuthenticationServices
import SwiftUI
import UIKit

enum IumrahGuestAccountMode: String, Hashable, Identifiable {
    case register, signIn
    var id: String { rawValue }

    func actionTitle(_ language: AppSettingsStore.Language) -> String {
        switch self {
        case .signIn:
            return IumrahNavigationCopy.text(language, "Войти", "Sign in", "Kirish", "Кириш",
                "تسجيل الدخول", "Giriş yap", "Masuk", "Log masuk")
        case .register:
            return IumrahNavigationCopy.text(language, "Зарегистрироваться", "Sign up", "Ro‘yxatdan o‘tish", "Рўйхатдан ўтиш",
                "إنشاء حساب", "Kayıt ol", "Daftar", "Daftar")
        }
    }
}

/// The same sheet serves the initial sign-in shortcut and both voluntary actions
/// in Account. Dismissing it discards only this form's in-memory challenge.
struct FamilyEntrySignInView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @State private var submitting = false
    private let mode: IumrahGuestAccountMode

    init(mode: IumrahGuestAccountMode = .signIn) {
        self.mode = mode
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                IumrahGuestAccessForm(initialMode: mode, onBusy: { submitting = $0 })
                    .frame(maxWidth: 540)
                    .padding(IumrahDesign.pagePadding)
                    .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.iumrahPageBackground)
            .navigationTitle(AppTab.account.title(for: settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                        .disabled(submitting)
                }
            }
        }
        .interactiveDismissDisabled(submitting)
        .onChange(of: account.isAuthenticated, initial: true) { _, active in
            if active { dismiss() }
        }
    }
}

struct ObserverAccountActions: View {
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @EnvironmentObject private var settings: AppSettingsStore
    @State private var presentedMode: IumrahGuestAccountMode?

    var body: some View {
        VStack(spacing: IumrahFoundation.Space.sm) {
            Button(IumrahGuestAccountMode.signIn.actionTitle(settings.language)) { presentedMode = .signIn }
                .buttonStyle(IumrahPrimaryButtonStyle())
                .accessibilityIdentifier("iumrah.observer.signIn")
            Button(IumrahGuestAccountMode.register.actionTitle(settings.language)) { presentedMode = .register }
                .buttonStyle(IumrahSecondaryButtonStyle())
                .accessibilityIdentifier("iumrah.observer.register")
        }
        .onChange(of: suppressed) { _, hidden in if hidden { presentedMode = nil } }
        .sheet(item: $presentedMode) { mode in FamilyEntrySignInView(mode: mode) }
    }
}

private enum IumrahGuestAuthMethod: Hashable {
    case sms, email
}

private enum IumrahFieldIssueTone {
    case warning
    case error

    var color: Color {
        switch self {
        case .warning: return .orange
        case .error: return .red
        }
    }
}

private struct IumrahFieldIssue {
    let message: String
    let tone: IumrahFieldIssueTone
}

/// Account creation and authentication are mounted only while signed out.
/// The root owns session restoration, subscription sync and trip hydration.
struct IumrahGuestAccessForm: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore

    @State private var guestAccountMode: IumrahGuestAccountMode
    private let contactOnly: Bool
    private let onBusy: ((Bool) -> Void)?

    init(initialMode: IumrahGuestAccountMode? = nil, onBusy: ((Bool) -> Void)? = nil) {
        _guestAccountMode = State(initialValue: initialMode ?? .signIn)
        contactOnly = initialMode != nil
        self.onBusy = onBusy
    }

    @State private var guestAuthMethod: IumrahGuestAuthMethod = .sms
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var email = ""
    @State private var phone = "+998"
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var registrationEmailIssue: IumrahFieldIssue?
    @State private var challengeID: String?
    @State private var code = ""
    @State private var submitting = false
    @State private var loginError: String?
    @State private var appleNonce = ""
    @State private var isAppleSigningIn = false
    @State private var isGoogleSigningIn = false

    private var busy: Bool { submitting || isAppleSigningIn || isGoogleSigningIn }

    var body: some View {
        loginCard
            .disabled(busy)
            .onChange(of: busy) { _, value in onBusy?(value) }
            .onChange(of: guestAccountMode) { _, _ in resetChallenge() }
            .onChange(of: guestAuthMethod) { _, _ in resetChallenge() }
    }

    // Only one challenge can be active. Editing a recipient, switching a method
    // or switching between sign-in and registration always invalidates its code.
    private func resetChallenge() {
        challengeID = nil
        code = ""
        loginError = nil
        registrationEmailIssue = nil
    }

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !contactOnly {
                sectionHeader(
                    icon: guestAccountMode == .signIn ? "key.fill" : "person.badge.plus",
                    title: guestAccountMode == .signIn
                        ? tr("Sign in", "Вход", "Kirish", "Кириш")
                        : tr("Create account", "Регистрация", "Ro‘yxatdan o‘tish", "Рўйхатдан ўтиш"),
                    subtitle: guestAccountMode == .signIn
                        ? tr("Use the method linked to your permanent iumrah account", "Используйте способ, привязанный к Вашему постоянному аккаунту iumrah", "Doimiy iumrah akkauntingizga ulangan usuldan foydalaning", "Доимий iumrah аккаунтингизга уланган усулдан фойдаланинг")
                        : tr("Create one permanent account for all future trips", "Создайте один постоянный аккаунт для всех будущих поездок", "Barcha keyingi safarlar uchun bitta doimiy akkaunt yarating", "Барча кейинги сафарлар учун битта доимий аккаунт яратинг")
                )
            }

            if typeSize.isAccessibilitySize {
                modePicker.pickerStyle(.menu)
                methodPicker.pickerStyle(.menu)
            } else {
                modePicker.pickerStyle(.segmented)
                methodPicker.pickerStyle(.segmented)
            }

            if guestAccountMode == .register { registrationNames }
            contactFields
            if challengeID != nil { verificationFields }
            Button { Task { await submit() } } label: {
                HStack(spacing: 10) {
                    if submitting { ProgressView().tint(.white) }
                    Text(submitTitle)
                }
            }
            .buttonStyle(IumrahPrimaryButtonStyle())
            .disabled(!canSubmit)

            if let loginError {
                Text(loginError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !contactOnly { thirdPartyMethods }
        }
        .padding(IumrahDesign.cardPadding)
        .iumrahSurface()
    }

    @ViewBuilder
    private var thirdPartyMethods: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Color.secondary.opacity(0.20)).frame(height: 1)
            Text(tr("or", "или", "yoki", "ёки"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Rectangle().fill(Color.secondary.opacity(0.20)).frame(height: 1)
        }

        IumrahLocalizedAppleAuthButton(
            isLogin: guestAccountMode == .signIn,
            isDisabled: busy,
            onRequest: prepareAppleSignIn,
            onCompletion: completeAppleSignIn
        )

        IumrahGoogleAuthButton(
            title: guestAccountMode == .signIn
                ? tr("Sign in with Google", "Войти с Google", "Google orqali kirish", "Google орқали кириш")
                : tr("Continue with Google", "Продолжить с Google", "Google bilan davom etish", "Google билан давом этиш"),
            isDisabled: busy
        ) {
            startGoogleSignIn()
        }

        Text(tr(
            "Apple and Google use the same permanent iumrah account; they do not create a separate trip profile.",
            "Apple и Google используют тот же постоянный аккаунт iumrah и не создают отдельный профиль поездки.",
            "Apple va Google aynan shu doimiy iumrah akkauntidan foydalanadi va alohida safar profili yaratmaydi.",
            "Apple ва Google айнан шу доимий iumrah аккаунтидан фойдаланади ва алоҳида сафар профили яратмайди."
        ))
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var modePicker: some View {
        Picker(tr("Account action", "Действие с аккаунтом", "Akkaunt amali", "Аккаунт амали"), selection: $guestAccountMode) {
            Text(IumrahNavigationCopy.text(settings.language, "Вход", "Sign in", "Kirish", "Кириш", "الدخول", "Giriş", "Masuk", "Log masuk"))
                .tag(IumrahGuestAccountMode.signIn)
            Text(IumrahNavigationCopy.text(settings.language, "Регистрация", "Sign up", "Ro‘yxatdan o‘tish", "Рўйхатдан ўтиш", "التسجيل", "Kayıt", "Daftar", "Daftar"))
                .tag(IumrahGuestAccountMode.register)
        }
    }

    private var methodPicker: some View {
        Picker(tr("Method", "Способ входа", "Kirish usuli", "Кириш усули"), selection: $guestAuthMethod) {
            Text("SMS").tag(IumrahGuestAuthMethod.sms)
            Text(IumrahNavigationCopy.text(settings.language, "Почта", "Email", "Email", "Email", "البريد", "E-posta", "Email", "E-mel"))
                .tag(IumrahGuestAuthMethod.email)
        }
    }

    private var registrationNames: some View {
        let layout = typeSize > .large ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            accountInputField(symbol: "person.fill", placeholder: tr("First name", "Имя", "Ism", "Исм"),
                              text: $firstName, keyboard: .default, contentType: .givenName)
            accountInputField(symbol: "person.fill", placeholder: tr("Last name", "Фамилия", "Familiya", "Фамилия"),
                              text: $lastName, keyboard: .default, contentType: .familyName)
        }
        .disabled(challengeID != nil)
    }

    @ViewBuilder private var contactFields: some View {
        switch guestAuthMethod {
        case .email:
            accountInputField(symbol: "envelope.fill", placeholder: "name@example.com",
                              text: $email, keyboard: .emailAddress, contentType: .emailAddress) { raw in
                let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if cleaned != raw { email = cleaned }
                registrationEmailIssue = nil
                loginError = nil
            }
            .accessibilityLabel(tr("Email address", "Электронная почта", "Email manzili", "Email манзили"))
            .disabled(challengeID != nil)
            if let issue = registrationEmailIssue ?? emailFieldIssue(for: email) { fieldIssueView(issue) }
        case .sms:
            accountInputField(symbol: "phone.fill", placeholder: "+998 90 123 45 67",
                              text: $phone, keyboard: .phonePad, contentType: .telephoneNumber) { raw in
                let digits = Self.digits(raw, limit: 12)
                let formatted = digits.isEmpty ? "" : "+" + digits
                if formatted != raw { phone = formatted }
                loginError = nil
            }
            .accessibilityLabel(tr("Phone number", "Номер телефона", "Telefon raqami", "Телефон рақами"))
            .disabled(challengeID != nil)
            if !phone.hasPrefix("+998") && !"+998".hasPrefix(phone) {
                unsupportedSMSNotice
            } else if challengeID == nil {
                Text(IumrahNavigationCopy.text(settings.language,
                    "SMS доступны для номеров Узбекистана (+998).",
                    "SMS is available for Uzbekistan numbers (+998).",
                    "SMS O‘zbekiston raqamlari (+998) uchun mavjud.",
                    "SMS Ўзбекистон рақамлари (+998) учун мавжуд.",
                    "الرسائل النصية متاحة لأرقام أوزبكستان (‎+998).",
                    "SMS, Özbekistan numaraları (+998) için kullanılabilir.",
                    "SMS tersedia untuk nomor Uzbekistan (+998).",
                    "SMS tersedia untuk nombor Uzbekistan (+998)."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var verificationFields: some View {
        Text(codePrompt)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
        accountInputField(symbol: "number.square.fill",
                          placeholder: tr("6-digit code", "Код из 6 цифр", "6 xonali kod", "6 хонали код"),
                          text: $code, keyboard: .numberPad, contentType: .oneTimeCode) { raw in
            let digits = Self.digits(raw, limit: 6)
            if digits != raw { code = digits }
            loginError = nil
        }
        Button(action: resetChallenge) {
            Text(resetTitle)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
    }

    private var codePrompt: String {
        if guestAuthMethod == .sms {
            return IumrahNavigationCopy.text(settings.language,
                "Введите код из SMS.", "Enter the code from the SMS.",
                "SMS orqali kelgan kodni kiriting.", "SMS орқали келган кодни киритинг.",
                "أدخل الرمز من الرسالة النصية.", "SMS ile gelen kodu girin.",
                "Masukkan kode dari SMS.", "Masukkan kod daripada SMS.")
        }
        return IumrahNavigationCopy.text(settings.language,
            "Введите код из письма.", "Enter the code from the email.",
            "Email orqali kelgan kodni kiriting.", "Email орқали келган кодни киритинг.",
            "أدخل الرمز من البريد الإلكتروني.", "E-postadaki kodu girin.",
            "Masukkan kode dari email.", "Masukkan kod daripada e-mel.")
    }

    private var resetTitle: String {
        if guestAuthMethod == .sms {
            return IumrahNavigationCopy.text(settings.language,
                "Изменить номер или запросить новый код", "Change number or request a new code",
                "Raqamni o‘zgartirish yoki yangi kod so‘rash", "Рақамни ўзгартириш ёки янги код сўраш",
                "تغيير الرقم أو طلب رمز جديد", "Numarayı değiştir veya yeni kod iste",
                "Ubah nomor atau minta kode baru", "Tukar nombor atau minta kod baharu")
        }
        return IumrahNavigationCopy.text(settings.language,
            "Изменить почту или запросить новый код", "Change email or request a new code",
            "Emailni o‘zgartirish yoki yangi kod so‘rash", "Emailни ўзгартириш ёки янги код сўраш",
            "تغيير البريد الإلكتروني أو طلب رمز جديد", "E-postayı değiştir veya yeni kod iste",
            "Ubah email atau minta kode baru", "Tukar e-mel atau minta kod baharu")
    }

    private var submitTitle: String {
        if contactOnly {
            if challengeID != nil { return guestAccountMode.actionTitle(settings.language) }
            return IumrahNavigationCopy.text(settings.language, "Отправить код", "Send code", "Kodni yuborish", "Кодни юбориш",
                "إرسال الرمز", "Kodu gönder", "Kirim kode", "Hantar kod")
        }
        if challengeID == nil {
            return guestAuthMethod == .sms
                ? tr("Send SMS code", "Отправить SMS-код", "SMS kodni yuborish", "SMS кодни юбориш")
                : tr("Send code", "Отправить код", "Kodni yuborish", "Кодни юбориш")
        }
        return guestAccountMode == .signIn
            ? tr("Sign in", "Войти", "Kirish", "Кириш")
            : tr("Create account", "Создать аккаунт", "Akkaunt yaratish", "Аккаунт яратиш")
    }

    private var unsupportedSMSNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.bubble.fill")
                .foregroundStyle(.orange)
            Text(contactOnly ? IumrahNavigationCopy.text(settings.language,
                "Для этого номера SMS недоступны. Выберите почту.", "SMS is unavailable for this number. Choose email.",
                "Bu raqamga SMS yuborib bo‘lmaydi. Emailni tanlang.", "Бу рақамга SMS юбориб бўлмайди. Emailни танланг.",
                "الرسائل النصية غير متاحة لهذا الرقم. اختر البريد الإلكتروني.", "Bu numara için SMS kullanılamıyor. E-postayı seçin.",
                "SMS tidak tersedia untuk nomor ini. Pilih email.", "SMS tidak tersedia untuk nombor ini. Pilih e-mel.") : tr(
                "SMS is temporarily unavailable for this country. Continue by Email or use Google or Apple. SMS currently supports Uzbekistan numbers beginning with +998.",
                "SMS для этой страны временно недоступны. Продолжите по Email или используйте Google либо Apple. Сейчас SMS поддерживает номера Узбекистана, начинающиеся с +998.",
                "Bu davlat uchun SMS vaqtincha mavjud emas. Email orqali davom eting yoki Google/Apple’dan foydalaning. Hozir SMS faqat +998 bilan boshlanuvchi O‘zbekiston raqamlarini qo‘llaydi.",
                "Бу давлат учун SMS вақтинча мавжуд эмас. Email орқали давом этинг ёки Google/Apple’дан фойдаланинг. Ҳозир SMS фақат +998 билан бошланувчи Ўзбекистон рақамларини қўллайди."
            ))
            .font(.caption.weight(.medium))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.orange.opacity(0.18), lineWidth: 0.8) }
    }

    private func accountInputField(
        symbol: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        contentType: UITextContentType?,
        onChange: ((String) -> Void)? = nil
    ) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
            .autocorrectionDisabled(keyboard == .emailAddress)
            .onChange(of: text.wrappedValue) { _, raw in onChange?(raw) }
            .iumrahField(contentType == .oneTimeCode ? .oneTimeCode : .standard, symbol: symbol)
    }

    private static func digits(_ raw: String, limit: Int) -> String {
        // The server expects ASCII digits, including for Arabic keyboards.
        raw.compactMap { character -> String? in
            guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
            return String(digit)
        }.prefix(limit).joined()
    }

    private var canSubmit: Bool {
        if challengeID != nil { return code.count == 6 }
        if guestAccountMode == .register,
           firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
           lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        switch guestAuthMethod {
        case .email: return !email.isEmpty && registrationEmailIssue == nil && emailFieldIssue(for: email) == nil
        case .sms: return phone.hasPrefix("+998") && phone.count == 13
        }
    }

    private func sectionHeader(icon: String, title: String, subtitle: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @MainActor private func submit() async {
        guard !busy, canSubmit, !account.isAuthenticated else { return }
        submitting = true
        loginError = nil
        defer { submitting = false }
        do {
            let locale = settings.language.rawValue
            if let challengeID {
                let profile = try await confirm(challengeID, locale: locale)
                completeAuthenticatedLogin(profile)
                resetChallenge()
            } else {
                let nextID = try await requestCode(locale: locale)
                code = ""
                challengeID = nextID
            }
            IumrahHaptics.success()
        } catch {
            if guestAuthMethod == .email, guestAccountMode == .register, challengeID == nil,
               let issue = serverIssueForRegistrationEmail(error) {
                registrationEmailIssue = issue
            } else {
                loginError = smartLoginError(error)
            }
            IumrahHaptics.error()
        }
    }

    private func requestCode(locale: String) async throws -> String {
        switch guestAuthMethod {
        case .sms:
            let response: IumrahPhoneLoginStartResponse
            if guestAccountMode == .signIn {
                response = try await account.startPhoneLogin(phone: phone, locale: locale)
            } else {
                response = try await account.startPhoneRegistration(
                    phone: phone,
                    firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    locale: locale
                )
            }
            guard response.ok, !response.challengeID.isEmpty else { throw APIError.invalidResponse }
            return response.challengeID
        case .email:
            let response: IumrahEmailChallengeStartResponse
            if guestAccountMode == .signIn {
                response = try await account.startEmailLogin(email: email, locale: locale)
            } else {
                response = try await IumrahAccountActivationBridge().startEmailRegistration(email: email, locale: locale)
            }
            guard response.ok, !response.challengeID.isEmpty else { throw APIError.invalidResponse }
            return response.challengeID
        }
    }

    private func confirm(_ id: String, locale: String) async throws -> IumrahAccountProfile {
        switch (guestAuthMethod, guestAccountMode) {
        case (.sms, .signIn):
            return try await account.confirmPhoneLogin(challengeID: id, code: code, locale: locale)
        case (.sms, .register):
            return try await account.confirmPhoneRegistration(challengeID: id, code: code, locale: locale)
        case (.email, .signIn):
            return try await account.confirmEmailLogin(challengeID: id, code: code, locale: locale)
        case (.email, .register):
            let response = try await IumrahAccountActivationBridge().confirmEmailRegistration(
                challengeID: id, code: code,
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastName: lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                locale: locale
            )
            return await account.acceptVerifiedSession(response, locale: locale)
        }
    }

    private func prepareAppleSignIn(_ request: ASAuthorizationAppleIDRequest) {
        guard !busy, !account.isAuthenticated else { return }
        do {
            appleNonce = try IumrahAppleSignInSupport.prepare(request)
            isAppleSigningIn = true
            loginError = nil
        } catch {
            loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
        }
    }

    private func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        guard isAppleSigningIn else { return }
        Task { @MainActor in
            defer { isAppleSigningIn = false; appleNonce = "" }
            do {
                let authorization = try result.get()
                let credential = try IumrahAppleSignInSupport.credential(from: authorization, nonce: appleNonce)
                let profile = try await account.signInWithApple(credential, locale: settings.language.rawValue)
                completeAuthenticatedLogin(profile)
                IumrahHaptics.success()
            } catch let error as ASAuthorizationError where error.code == .canceled {
                loginError = nil
            } catch {
                loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    private func startGoogleSignIn() {
        guard !busy, !account.isAuthenticated else { return }
        isGoogleSigningIn = true
        loginError = nil
        Task { @MainActor in
            defer { isGoogleSigningIn = false }
            do {
                let credential = try await IumrahGoogleSignInSupport.signIn()
                let profile = try await account.signInWithGoogle(credential, locale: settings.language.rawValue)
                completeAuthenticatedLogin(profile)
                IumrahHaptics.success()
            } catch where IumrahGoogleSignInSupport.isCancellation(error) {
                loginError = nil
            } catch {
                loginError = IumrahAccountSecurityCopy.message(for: error, language: settings.language)
                IumrahHaptics.error()
            }
        }
    }

    @MainActor private func completeAuthenticatedLogin(_ profile: IumrahAccountProfile) {
        guard account.iumrahID == profile.iumrahID else { return }
        bookings.setAccountToken(account.bearerToken, owner: profile.iumrahID)
        settings.firstName = profile.firstName
        settings.lastName = profile.lastName
        settings.phone = profile.phone
        settings.email = profile.email
        settings.telegram = profile.telegram
        settings.whatsapp = profile.whatsapp.isEmpty ? profile.phone : profile.whatsapp
    }

    @ViewBuilder
    private func fieldIssueView(_ issue: IumrahFieldIssue) -> some View {
        Text(issue.message)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(issue.tone.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func emailFieldIssue(for raw: String) -> IumrahFieldIssue? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        if value.contains(" ") {
            return IumrahFieldIssue(
                message: tr(
                    "Email must not contain spaces.",
                    "Email не должен содержать пробелы.",
                    "Email ichida bo‘sh joy bo‘lmasligi kerak.",
                    "Email ичида бўш жой бўлмаслиги керак."
                ),
                tone: .error
            )
        }
        if !value.contains("@") {
            return IumrahFieldIssue(
                message: tr(
                    "Add @ to the email address.",
                    "Добавьте @ в адрес email.",
                    "Email manziliga @ qo‘shing.",
                    "Email манзилига @ қўшинг."
                ),
                tone: .warning
            )
        }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count != 2 || parts[0].isEmpty || parts[1].isEmpty {
            return IumrahFieldIssue(
                message: tr(
                    "Check the email format.",
                    "Проверьте формат email.",
                    "Email formatini tekshiring.",
                    "Email форматини текширинг."
                ),
                tone: .error
            )
        }
        if !parts[1].contains(".") {
            return IumrahFieldIssue(
                message: tr(
                    "Add a domain such as .com or .uz.",
                    "Добавьте домен, например .com или .uz.",
                    "Masalan .com yoki .uz domenini qo‘shing.",
                    "Масалан .com ёки .uz доменини қўшинг."
                ),
                tone: .warning
            )
        }
        let domainPieces = parts[1].split(separator: ".")
        if domainPieces.last?.count ?? 0 < 2 {
            return IumrahFieldIssue(
                message: tr(
                    "The email domain looks incomplete.",
                    "Домен email выглядит неполным.",
                    "Email domeni to‘liq emasga o‘xshaydi.",
                    "Email домени тўлиқ эмасга ўхшайди."
                ),
                tone: .error
            )
        }
        return nil
    }

    private func smartLoginError(_ error: Error) -> String {
        if case APIError.server(_, let message) = error {
            let code = message.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            switch code {
            case "INVALID_CREDENTIALS":
                if guestAuthMethod == .sms {
                    return tr(
                        "We could not verify this phone sign-in. Check the number or code and try again.",
                        "Не удалось подтвердить вход по телефону. Проверьте номер или код и попробуйте снова.",
                        "Telefon orqali kirishni tasdiqlab bo‘lmadi. Raqam yoki kodni tekshirib, qayta urinib ko‘ring.",
                        "Телефон орқали киришни тасдиқлаб бўлмади. Рақам ёки кодни текшириб, қайта уриниб кўринг."
                    )
                }
                return IumrahNavigationCopy.text(settings.language,
                    "Проверьте адрес почты и код.", "Check the email address and code.",
                    "Email manzili va kodni tekshiring.", "Email манзили ва кодни текширинг.",
                    "تحقق من عنوان البريد الإلكتروني والرمز.", "E-postayı ve kodu kontrol edin.",
                    "Periksa alamat email dan kodenya.", "Semak alamat e-mel dan kod.")
            case "VERIFICATION_CODE_EXPIRED", "VERIFICATION_CODE_INVALID":
                return IumrahNavigationCopy.text(settings.language,
                    "Код неверный или устарел. Проверьте его или запросите новый.",
                    "The code is incorrect or expired. Check it or request a new one.",
                    "Kod noto‘g‘ri yoki muddati tugagan. Uni tekshiring yoki yangi kod so‘rang.",
                    "Код нотўғри ёки муддати тугаган. Уни текширинг ёки янги код сўранг.",
                    "الرمز غير صحيح أو منتهي الصلاحية. تحقّق منه أو اطلب رمزًا جديدًا.",
                    "Kod yanlış veya süresi dolmuş. Kontrol edin ya da yeni bir kod isteyin.",
                    "Kode salah atau kedaluwarsa. Periksa atau minta kode baru.",
                    "Kod salah atau tamat tempoh. Semak atau minta kod baharu.")
            case "PHONE_INVALID":
                return tr(
                    "Enter a valid Uzbekistan phone number.",
                    "Введите корректный номер Узбекистана.",
                    "To‘g‘ri O‘zbekiston telefon raqamini kiriting.",
                    "Тўғри Ўзбекистон телефон рақамини киритинг."
                )
            case "SMS_COUNTRY_UNSUPPORTED" where contactOnly:
                return IumrahNavigationCopy.text(settings.language,
                    "Выберите вход по почте.", "Choose email to continue.",
                    "Emailni tanlang.", "Emailни танланг.", "اختر البريد الإلكتروني للمتابعة.",
                    "Devam etmek için e-postayı seçin.", "Pilih email untuk melanjutkan.", "Pilih e-mel untuk meneruskan.")
            case "SMS_RATE_LIMITED":
                return tr(
                    "Too many SMS attempts. Please wait a little and try again.",
                    "Слишком много попыток по SMS. Подождите немного и попробуйте снова.",
                    "SMS urinishlari juda ko‘p bo‘ldi. Biroz kutib, yana urinib ko‘ring.",
                    "SMS уринишлари жуда кўп бўлди. Бироз кутиб, яна уриниб кўринг."
                )
            case "PHONE_ACCOUNT_NOT_FOUND":
                return tr(
                    "No account was found for this phone number. Choose Sign up to create one.",
                    "Аккаунт с таким номером не найден. Выберите «Регистрация».",
                    "Bu raqamga hali iumrah akkaunti ulanmagan. Akkaunt yaratish uchun Ro‘yxatdan o‘tishga o‘ting.",
                    "Бу рақамга ҳали iumrah аккаунти уланмаган. Аккаунт яратиш учун Рўйхатдан ўтишга ўтинг."
                )
            case "PHONE_ALREADY_CONNECTED", "ACCOUNT_ALREADY_ACTIVE":
                if guestAuthMethod == .email {
                    return tr("An account already exists for this email. Sign in with your email.",
                              "Аккаунт с такой почтой уже есть. Выберите «Вход».",
                              "Bu email iumrah akkauntiga ulangan. Email orqali kiring.",
                              "Бу email iumrah аккаунтига уланган. Email орқали киринг.")
                }
                return tr(
                    "This phone already belongs to an iumrah account. Switch to Sign in and use the SMS code.",
                    "Аккаунт с таким номером уже есть. Выберите «Вход» и введите код из SMS.",
                    "Bu raqam allaqachon iumrah akkauntiga ulangan. Kirish bo‘limiga o‘tib SMS kodi bilan kiring.",
                    "Бу рақам аллақачон iumrah аккаунтига уланган. Кириш бўлимига ўтиб SMS коди билан киринг."
                )
            case "SMS_DELIVERY_NOT_CONFIGURED", "SMS_DELIVERY_UNAVAILABLE":
                return tr(
                    "The SMS service could not send the code right now. Please try again shortly.",
                    "Сейчас SMS-сервис не смог отправить код. Попробуйте ещё раз через некоторое время.",
                    "SMS xizmati hozir kodni yubora olmadi. Birozdan so‘ng yana urinib ko‘ring.",
                    "SMS хизмати ҳозир кодни юбора олмади. Бироздан сўнг яна уриниб кўринг."
                )
            default:
                break
            }
        }
        return IumrahAccountSecurityCopy.message(for: error, language: settings.language)
    }

    private func serverIssueForRegistrationEmail(_ error: Error) -> IumrahFieldIssue? {
        guard case APIError.server(_, let message) = error else { return nil }
        let code = message.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "EMAIL_INVALID":
            return IumrahFieldIssue(
                message: tr(
                    "Enter a real email address to continue.",
                    "Введите реальный email-адрес, чтобы продолжить.",
                    "Davom etish uchun haqiqiy email manzilini kiriting.",
                    "Давом этиш учун ҳақиқий email манзилини киритинг."
                ),
                tone: .error
            )
        case "EMAIL_ALREADY_CONNECTED":
            return IumrahFieldIssue(
                message: tr(
                    "An account already exists for this email. Sign in with your email.",
                    "Аккаунт с такой почтой уже есть. Выберите «Вход».",
                    "Bu email allaqachon boshqa iumrah akkauntiga ulangan.",
                    "Бу email аллақачон бошқа iumrah аккаунтига уланган."
                ),
                tone: .error
            )
        default:
            return nil
        }
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, cyrl)
    }
}
