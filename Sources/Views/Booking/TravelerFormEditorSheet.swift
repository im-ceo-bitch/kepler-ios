import SwiftUI
import PhotosUI
import QuickLook
import UniformTypeIdentifiers
import UIKit
import AuthenticationServices

struct TravelerFormEditorSheet: View {
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    let bookingID: String
    let language: AppSettingsStore.Language
    let onSaved: () -> Void

    @State private var form: IumrahTravelerForm
    @State private var dateOfBirthInput: String
    @State private var passportExpiryDateInput: String
    @State private var countryTarget: CountryTarget?
    @State private var passportPhoto: PhotosPickerItem?
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let service = IumrahAccountService()

    init(bookingID: String, traveler: IumrahTravelerForm, language: AppSettingsStore.Language, onSaved: @escaping () -> Void) {
        self.bookingID = bookingID
        self.language = language
        self.onSaved = onSaved
        var initial = traveler
        if initial.relationship?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
            initial.relationship = traveler.position == 1 ? "self" : "other"
        }
        _form = State(initialValue: initial)
        _dateOfBirthInput = State(initialValue: Self.displayDate(traveler.dateOfBirth))
        _passportExpiryDateInput = State(initialValue: Self.displayDate(traveler.passportExpiryDate))
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    introCard

                    section(tr("Personal details", "Личные данные", "Shaxsiy ma’lumotlar", "Шахсий маълумотлар"), icon: "person.fill") {
                        relationshipRow
                        field(tr("First name", "Имя", "Ism", "Исм"), $form.firstName, contentType: .givenName)
                        field(tr("Middle name", "Отчество / второе имя", "Otasining ismi", "Отасининг исми"), $form.middleName, contentType: .middleName)
                        field(tr("Last name", "Фамилия", "Familiya", "Фамилия"), $form.lastName, contentType: .familyName)
                        genderRow
                        smartDateField(tr("Date of birth", "Дата рождения", "Tug‘ilgan sana", "Туғилган сана"), text: $dateOfBirthInput)
                        countryRow(target: .nationality, title: tr("Citizenship", "Гражданство", "Fuqarolik", "Фуқаролик"), value: form.nationality)
                    }

                    section(tr("Passport", "Паспорт", "Pasport", "Паспорт"), icon: "person.text.rectangle.fill") {
                        field(
                            tr("Passport number", "Номер паспорта", "Pasport raqami", "Паспорт рақами"),
                            $form.passportNumber,
                            keyboard: .asciiCapable,
                            autocapitalization: .characters
                        )
                        smartDateField(tr("Expiry date", "Срок действия", "Amal qilish muddati", "Амал қилиш муддати"), text: $passportExpiryDateInput)

                        PhotosPicker(selection: $passportPhoto, matching: .images) {
                            HStack(spacing: 12) {
                                IumrahIconBadge(
                                    systemName: (passportPhoto != nil || form.hasPassport) ? "checkmark.circle.fill" : "camera.fill",
                                    role: (passportPhoto != nil || form.hasPassport) ? .success : .document,
                                    size: 40,
                                    symbolSize: 17,
                                    cornerRadius: 13
                                )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text((passportPhoto != nil || form.hasPassport) ? tr("Passport photo attached", "Фото паспорта прикреплено", "Pasport rasmi biriktirildi", "Паспорт расми бириктирилди") : tr("Attach passport photo", "Прикрепить фото паспорта", "Pasport rasmini biriktirish", "Паспорт расмини бириктириш"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(tr("Clear photo of the information page", "Чёткое фото страницы с данными", "Ma’lumotlar sahifasining aniq rasmi", "Маълумотлар саҳифасининг аниқ расми"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 66)
                            .iumrahGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), interactive: true)
                        }
                        .buttonStyle(.plain)
                    }

                    section(tr("Contacts", "Контакты", "Aloqa", "Алоқа"), icon: "phone.fill") {
                        field(
                            tr("Phone", "Номер телефона", "Telefon", "Телефон"),
                            $form.phone,
                            keyboard: .phonePad,
                            contentType: .telephoneNumber,
                            autocapitalization: .never
                        )
                        field(
                            "Email",
                            $form.email,
                            keyboard: .emailAddress,
                            contentType: .emailAddress,
                            autocapitalization: .never
                        )

                        Divider()

                        Text(tr("Emergency contact", "Экстренный контакт", "Favqulodda kontakt", "Фавқулодда контакт"))
                            .font(.subheadline.weight(.semibold))
                        field(tr("Contact name", "Имя контакта", "Kontakt ismi", "Контакт исми"), $form.emergencyName, contentType: .name)
                        field(
                            tr("Emergency phone", "Экстренный номер телефона", "Favqulodda telefon", "Фавқулодда телефон"),
                            $form.emergencyPhone,
                            keyboard: .phonePad,
                            contentType: .telephoneNumber,
                            autocapitalization: .never
                        )
                        field(tr("Relationship", "Кем приходится", "Qarindoshlik", "Қариндошлик"), $form.emergencyRelation)

                        if (form.relationship ?? "").lowercased() == "self" {
                            let telegram = account.account?.telegram.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                                ? (account.account?.telegram ?? "")
                                : settings.telegram
                            if !telegram.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                HStack(spacing: 10) {
                                    IumrahTelegramMark(size: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Telegram")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(telegram)
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    Spacer()
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                                .padding(.horizontal, 14)
                                .frame(minHeight: 56)
                                .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                            }
                        }
                    }

                    if !canSave {
                        missingFieldsCard
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    Button { Task { await save() } } label: {
                        HStack(spacing: 10) {
                            if isSaving { ProgressView().tint(.white) }
                            
                            Text(tr("Save pilgrim", "Сохранить анкету", "Anketani saqlash", "Анкетани сақлаш"))
                            
                        }
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .disabled(!canSave || isSaving)
                }
                .padding(.horizontal, IumrahDesign.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .background(Color.iumrahPageBackground)
            .navigationTitle(tr("Pilgrim \(form.position)", "Паломник \(form.position)", "Ziyoratchi \(form.position)", "Зиёратчи \(form.position)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Close", "Закрыть", "Yopish", "Ёпиш")) { dismiss() }
                }
            }
            .task { autofillOwnerIfNeeded() }
            .sheet(item: $countryTarget) { target in
                CountryPickerSheet(
                    language: language,
                    selectedCanonicalName: selectedCountry(for: target),
                    title: countryTitle(target),
                    onSelect: { option in
                        setCountry(option.canonicalName, for: target)
                        countryTarget = nil
                    }
                )
            }
        }
    }

    private var introCard: some View {
        HStack(spacing: 12) {
            IumrahIconBadge(
                systemName: "wand.and.stars",
                role: .umrah,
                size: 42,
                symbolSize: 17,
                cornerRadius: 14
            )
            Text(tr(
                "Dates format automatically while you type. Countries can be selected from the searchable list.",
                "Даты форматируются автоматически. Страны можно выбрать из списка с поиском.",
                "Sanalar avtomatik formatlanadi. Davlatlarni qidiruv orqali ro‘yxatdan tanlang.",
                "Саналар автоматик форматланади. Давлатларни қидирув орқали рўйхатдан танланг."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(Color.iumrahCareLight.opacity(0.085), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var relationshipRow: some View {
        Menu {
            ForEach(["self", "spouse", "mother", "father", "brother", "sister", "child", "relative", "friend", "other"], id: \.self) { value in
                Button {
                    form.relationship = value
                    if value == "self" { autofillOwnerIfNeeded(force: true) }
                    IumrahHaptics.selection()
                } label: {
                    Label(relationshipOptionTitle(value), systemImage: form.relationship == value ? "checkmark" : relationshipOptionIcon(value))
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: relationshipOptionIcon(form.relationship ?? "other"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Who is traveling?", "Кто едет?", "Kim bormoqda?", "Ким бормоқда?"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(relationshipOptionTitle(form.relationship ?? "other"))
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .background(Color.iumrahRaisedBackground, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        }
    }

    private func relationshipOptionTitle(_ value: String) -> String {
        switch value {
        case "self": return tr("Me", "Я", "Men", "Мен")
        case "spouse": return tr("Husband / wife", "Муж / жена", "Turmush o‘rtog‘i", "Турмуш ўртоғи")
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

    private func relationshipOptionIcon(_ value: String) -> String {
        switch value {
        case "self": return "person.fill"
        case "spouse": return "heart.fill"
        case "mother", "father": return "person.crop.circle.fill"
        case "brother", "sister": return "person.2.fill"
        case "child": return "figure.and.child.holdinghands"
        case "friend": return "person.2.fill"
        default: return "person.2.fill"
        }
    }

    private var genderRow: some View {
        Menu {
            Button {
                form.gender = "male"
                IumrahHaptics.selection()
            } label: {
                Label(tr("Male", "Мужской", "Erkak", "Эркак"), systemImage: form.gender == "male" ? "checkmark" : "person.fill")
            }
            Button {
                form.gender = "female"
                IumrahHaptics.selection()
            } label: {
                Label(tr("Female", "Женский", "Ayol", "Аёл"), systemImage: form.gender == "female" ? "checkmark" : "person.fill")
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                Text(form.gender == "male" ? tr("Male", "Мужской", "Erkak", "Эркак") : form.gender == "female" ? tr("Female", "Женский", "Ayol", "Аёл") : tr("Gender", "Пол", "Jins", "Жинс"))
                    .foregroundStyle(form.gender.isEmpty ? Color.secondary : Color.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .iumrahGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), interactive: true)
        }
    }

    @MainActor
    private func autofillOwnerIfNeeded(force: Bool = false) {
        guard (form.relationship ?? "").lowercased() == "self" else { return }
        let profile = account.account

        func set(_ current: inout String, _ value: String?) {
            guard let value else { return }
            let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            if force || current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                current = clean
            }
        }

        set(&form.firstName, profile?.firstName.isEmpty == false ? profile?.firstName : settings.firstName)
        set(&form.lastName, profile?.lastName.isEmpty == false ? profile?.lastName : settings.lastName)
        set(&form.gender, settings.gender)
        set(&form.nationality, settings.nationality)
        set(&form.phone, profile?.phone.isEmpty == false ? profile?.phone : settings.phone)
        set(&form.email, profile?.email.isEmpty == false ? profile?.email : settings.email)
        set(&form.emergencyName, settings.emergencyName)
        set(&form.emergencyPhone, settings.emergencyPhone)
        set(&form.emergencyRelation, settings.emergencyRelation)

        if (force || dateOfBirthInput.isEmpty), !settings.dateOfBirth.isEmpty {
            dateOfBirthInput = Self.displayDate(settings.dateOfBirth)
        }
        if !form.nationality.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            form.passportIssuingCountry = form.nationality
        }
    }

    private var canSave: Bool {
        missingRequiredFields.isEmpty
    }

    private var missingRequiredFields: [String] {
        var missing: [String] = []
        func needs(_ value: String, _ title: String) {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { missing.append(title) }
        }
        needs(form.relationship ?? "", tr("Traveler", "Кто едет", "Kim bormoqda", "Ким бормоқда"))
        needs(form.firstName, tr("First name", "Имя", "Ism", "Исм"))
        needs(form.lastName, tr("Last name", "Фамилия", "Familiya", "Фамилия"))
        needs(form.gender, tr("Gender", "Пол", "Jins", "Жинс"))
        needs(form.nationality, tr("Citizenship", "Гражданство", "Fuqarolik", "Фуқаролик"))
        needs(form.passportNumber, tr("Passport number", "Номер паспорта", "Pasport raqami", "Паспорт рақами"))
        needs(form.phone, tr("Phone", "Телефон", "Telefon", "Телефон"))
        needs(form.emergencyName, tr("Emergency contact", "Экстренный контакт", "Favqulodda kontakt", "Фавқулодда контакт"))
        needs(form.emergencyPhone, tr("Emergency phone", "Экстренный телефон", "Favqulodda telefon", "Фавқулодда телефон"))
        if Self.isoDate(dateOfBirthInput) == nil { missing.append(tr("Date of birth", "Дата рождения", "Tug‘ilgan sana", "Туғилган сана")) }
        if Self.isoDate(passportExpiryDateInput) == nil { missing.append(tr("Passport expiry", "Срок действия паспорта", "Pasport muddati", "Паспорт муддати")) }
        if !(form.hasPassport || passportPhoto != nil) { missing.append(tr("Passport photo", "Фото паспорта", "Pasport rasmi", "Паспорт расми")) }
        return missing
    }

    private var missingFieldsCard: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Complete the required fields", "Заполните обязательные поля", "Majburiy maydonlarni to‘ldiring", "Мажбурий майдонларни тўлдиринг"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                Text(missingRequiredFields.prefix(5).joined(separator: " · ") + (missingRequiredFields.count > 5 ? " …" : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.red.opacity(0.16), lineWidth: 0.8)
        }
    }

    private func section<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                IumrahIconBadge(
                    systemName: icon,
                    size: 38,
                    symbolSize: 16,
                    cornerRadius: 13
                )
                Text(title).font(.headline)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .iumrahCard()
    }

    private func field(
        _ title: String,
        _ text: Binding<String>,
        keyboard: UIKeyboardType = .default,
        contentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .words
    ) -> some View {
        TextField(title, text: text)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled(keyboard == .emailAddress || keyboard == .asciiCapable)
            .padding(.horizontal, 16)
            .frame(height: 56)
            .iumrahGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), interactive: true)
    }

    private func smartDateField(_ title: String, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22)
            TextField("\(title) · DD.MM.YYYY", text: text)
                .keyboardType(.numberPad)
                .textContentType(.none)
                .onChange(of: text.wrappedValue) { _, value in
                    let formatted = Self.formatDateInput(value)
                    if formatted != value { text.wrappedValue = formatted }
                }
            Spacer(minLength: 0)
            if text.wrappedValue.count == 10 {
                Image(systemName: Self.isoDate(text.wrappedValue) == nil ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(Self.isoDate(text.wrappedValue) == nil ? Color.red : Color.green)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .iumrahGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), interactive: true)
    }

    private func countryRow(target: CountryTarget, title: String, value: String) -> some View {
        Button {
            countryTarget = target
            IumrahHaptics.selection()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: target == .nationality ? "flag.fill" : "globe.europe.africa.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(CountryCatalog.displayName(for: value, language: language) ?? tr("Select country", "Выберите страну", "Davlatni tanlang", "Давлатни танланг"))
                        .font(.body)
                        .foregroundStyle(value.isEmpty ? Color.secondary : Color.primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .iumrahGlass(in: RoundedRectangle(cornerRadius: 19, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func save() async {
        guard let token = account.bearerToken,
              let dob = Self.isoDate(dateOfBirthInput),
              let expiry = Self.isoDate(passportExpiryDateInput) else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            var payload = form
            payload.dateOfBirth = dob
            payload.passportExpiryDate = expiry
            // The client asks only for citizenship. Keep the legacy backend field derived from it.
            payload.passportIssuingCountry = payload.nationality
            _ = try await service.saveTraveler(bookingID: bookingID, position: form.position, form: payload, token: token)
            if (payload.relationship ?? "").lowercased() == "self" {
                await persistSelfTravelerProfile(payload)
            }
            if let passportPhoto, let data = try await passportPhoto.loadTransferable(type: Data.self) {
                let type = passportPhoto.supportedContentTypes.first?.preferredMIMEType ?? "image/jpeg"
                try await service.uploadPassport(bookingID: bookingID, position: form.position, data: data, contentType: type, token: token)
            }
            IumrahHaptics.success()
            onSaved()
            dismiss()
        } catch {
            errorMessage = L10n.error(error, language)
            IumrahHaptics.error()
        }
    }

    @MainActor
    private func persistSelfTravelerProfile(_ payload: IumrahTravelerForm) async {
        settings.firstName = payload.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.lastName = payload.lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.phone = payload.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.email = payload.email.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.dateOfBirth = payload.dateOfBirth
        settings.gender = payload.gender
        settings.nationality = payload.nationality.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.emergencyName = payload.emergencyName.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.emergencyPhone = payload.emergencyPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.emergencyRelation = payload.emergencyRelation.trimmingCharacters(in: .whitespacesAndNewlines)

        guard account.isAuthenticated, let current = account.account else { return }
        let resolvedEmail = payload.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? current.email : payload.email.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try? await account.updateProfile(
            firstName: settings.firstName,
            lastName: settings.lastName,
            phone: settings.phone,
            email: resolvedEmail,
            telegram: current.telegram,
            whatsapp: current.whatsapp
        )
    }

    private func selectedCountry(for target: CountryTarget) -> String {
        form.nationality
    }

    private func setCountry(_ value: String, for target: CountryTarget) {
        form.nationality = value
    }

    private func countryTitle(_ target: CountryTarget) -> String {
        tr("Citizenship", "Гражданство", "Fuqarolik", "Фуқаролик")
    }

    private static func formatDateInput(_ raw: String) -> String {
        let digits = String(raw.filter(\.isNumber).prefix(8))
        guard digits.count > 2 else { return digits }
        let day = String(digits.prefix(2))
        let afterDay = digits.dropFirst(2)
        guard afterDay.count > 2 else { return day + "." + String(afterDay) }
        let month = String(afterDay.prefix(2))
        let year = String(afterDay.dropFirst(2))
        return day + "." + month + "." + year
    }

    private static func displayDate(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
            let pieces = value.split(separator: "-")
            if pieces.count == 3 { return "\(pieces[2]).\(pieces[1]).\(pieces[0])" }
        }
        return formatDateInput(value)
    }

    private static func isoDate(_ display: String) -> String? {
        guard display.range(of: #"^\d{2}\.\d{2}\.\d{4}$"#, options: .regularExpression) != nil else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "dd.MM.yyyy"
        formatter.isLenient = false
        guard let date = formatter.date(from: display) else { return nil }
        let output = DateFormatter()
        output.locale = Locale(identifier: "en_US_POSIX")
        output.calendar = Calendar(identifier: .gregorian)
        output.dateFormat = "yyyy-MM-dd"
        return output.string(from: date)
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cyrl: String) -> String {
        switch language {
        case .russian: return ru
        case .turkish: return TurkishLocalization.phrase(en)
        case .arabic: return ArabicLocalization.phrase(en)
        case .indonesian, .malay, .english: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cyrl
        }
    }
}

private enum CountryTarget: String, Identifiable {
    case nationality
    var id: String { rawValue }
}

private struct CountryOption: Identifiable, Hashable {
    let code: String
    let canonicalName: String
    let localizedName: String
    var id: String { code }
    var flag: String {
        code.uppercased().unicodeScalars.compactMap { scalar in
            UnicodeScalar(127397 + scalar.value).map(String.init)
        }.joined()
    }
}

private enum CountryCatalog {
    static func options(language: AppSettingsStore.Language) -> [CountryOption] {
        let localized = Locale(identifier: language.localeIdentifier)
        let canonical = Locale(identifier: "en_US_POSIX")
        return Locale.isoRegionCodes.compactMap { code in
            guard let englishName = canonical.localizedString(forRegionCode: code),
                  let localizedName = localized.localizedString(forRegionCode: code) else { return nil }
            return CountryOption(code: code, canonicalName: englishName, localizedName: localizedName)
        }
        .sorted { $0.localizedName.localizedCaseInsensitiveCompare($1.localizedName) == .orderedAscending }
    }

    static func displayName(for stored: String, language: AppSettingsStore.Language) -> String? {
        let value = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if let option = options(language: language).first(where: {
            $0.canonicalName.caseInsensitiveCompare(value) == .orderedSame ||
            $0.localizedName.caseInsensitiveCompare(value) == .orderedSame ||
            $0.code.caseInsensitiveCompare(value) == .orderedSame
        }) {
            return option.localizedName
        }
        return value
    }
}

private struct CountryPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let language: AppSettingsStore.Language
    let selectedCanonicalName: String
    let title: String
    let onSelect: (CountryOption) -> Void
    @State private var search = ""

    private var filtered: [CountryOption] {
        let all = CountryCatalog.options(language: language)
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.localizedName.localizedCaseInsensitiveContains(q) ||
            $0.canonicalName.localizedCaseInsensitiveContains(q) ||
            $0.code.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { option in
                Button {
                    onSelect(option)
                    IumrahHaptics.selection()
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Text(option.flag)
                            .font(.system(size: 24))
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.localizedName)
                                .foregroundStyle(.primary)
                            Text(option.code)
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if option.canonicalName.caseInsensitiveCompare(selectedCanonicalName) == .orderedSame {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.iumrahCareLight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: searchPrompt)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(closeTitle) { dismiss() }
                }
            }
        }
    }

    private var searchPrompt: String {
        switch language {
        case .russian: return "Поиск страны"
        case .turkish: return TurkishLocalization.phrase("Search country")
        case .arabic: return ArabicLocalization.phrase("Search country")
        case .indonesian, .malay, .english: return "Search country"
        case .uzbek: return "Davlatni qidirish"
        case .uzbekCyrillic: return "Давлатни қидириш"
        }
    }

    private var closeTitle: String {
        switch language {
        case .russian: return "Закрыть"
        case .turkish: return TurkishLocalization.phrase("Close")
        case .arabic: return ArabicLocalization.phrase("Close")
        case .indonesian, .malay, .english: return "Close"
        case .uzbek: return "Yopish"
        case .uzbekCyrillic: return "Ёпиш"
        }
    }
}

