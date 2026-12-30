import SwiftUI

struct IumrahIdentityUnlockSheet: View {
    let language: AppSettingsStore.Language
    let onContinue: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer(minLength: 10)

                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Color.black)
                        .frame(width: 106, height: 82)
                    Image(systemName: "person.text.rectangle.fill")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(spacing: 9) {
                    Text(title)
                        .font(IumrahType.sectionTitle)

                        .multilineTextAlignment(.center)

                    Text(bodyText)
                        .font(.system(size: 15.5, weight: .regular, design: .default))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 10) {
                    benefit(icon: "qrcode", text: benefitID)
                    benefit(icon: "wallet.pass.fill", text: benefitWallet)
                    benefit(icon: "suitcase.fill", text: benefitTrips)
                }
                .frame(maxWidth: .infinity)

                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                        onContinue()
                    }
                } label: {
                    HStack(spacing: 10) {

                        Text(primaryCTA)


                    }
                }
                .buttonStyle(IumrahPrimaryButtonStyle())

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .background(Color.iumrahPageBackground.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func benefit(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(text)
                .font(.system(size: 14.5, weight: .semibold, design: .default))
            Spacer(minLength: 0)
        }
    }

    private var title: String {
        switch language {
        case .russian: return "Откройте свою iumrah ID"
        case .turkish: return TurkishLocalization.phrase("Unlock your iumrah ID")
        case .arabic: return ArabicLocalization.phrase("Unlock your iumrah ID")
        case .indonesian, .malay, .english: return "Unlock your iumrah ID"
        case .uzbek: return "iumrah ID kartangizni oching"
        case .uzbekCyrillic: return "iumrah ID картангизни очинг"
        }
    }

    private var bodyText: String {
        switch language {
        case .russian: return "Чтобы активировать виртуальную ID-карту iumrah, войдите в существующий аккаунт или зарегистрируйтесь через Apple или Google."
        case .turkish: return TurkishLocalization.phrase("To activate your virtual iumrah ID, sign in to your account or create one with Apple or Google.")
        case .arabic: return ArabicLocalization.phrase("To activate your virtual iumrah ID, sign in to your account or create one with Apple or Google.")
        case .indonesian, .malay, .english: return "To activate your virtual iumrah ID, sign in to your account or create one with Apple or Google."
        case .uzbek: return "Virtual iumrah ID kartangizni faollashtirish uchun akkauntingizga kiring yoki Apple yoxud Google orqali ro‘yxatdan o‘ting."
        case .uzbekCyrillic: return "Виртуал iumrah ID картангизни фаоллаштириш учун аккаунтингизга киринг ёки Apple ёхуд Google орқали рўйхатдан ўтинг."
        }
    }

    private var benefitID: String {
        switch language {
        case .russian: return "Постоянный восьмизначный iumrah ID"
        case .turkish: return TurkishLocalization.phrase("Permanent eight-digit iumrah ID")
        case .arabic: return ArabicLocalization.phrase("Permanent eight-digit iumrah ID")
        case .indonesian, .malay, .english: return "Permanent eight-digit iumrah ID"
        case .uzbek: return "Doimiy sakkiz xonali iumrah ID"
        case .uzbekCyrillic: return "Доимий саккиз хонали iumrah ID"
        }
    }

    private var benefitWallet: String {
        switch language {
        case .russian: return "Добавление цифровой карты в Apple Wallet"
        case .turkish: return TurkishLocalization.phrase("Add your digital card to Apple Wallet")
        case .arabic: return ArabicLocalization.phrase("Add your digital card to Apple Wallet")
        case .indonesian, .malay, .english: return "Add your digital card to Apple Wallet"
        case .uzbek: return "Raqamli kartani Apple Wallet’ga qo‘shish"
        case .uzbekCyrillic: return "Рақамли картани Apple Wallet’га қўшиш"
        }
    }

    private var benefitTrips: String {
        switch language {
        case .russian: return "Все Ваши поездки привязаны к одной ID"
        case .turkish: return TurkishLocalization.phrase("All your trips stay linked to one ID")
        case .arabic: return ArabicLocalization.phrase("All your trips stay linked to one ID")
        case .indonesian, .malay, .english: return "All your trips stay linked to one ID"
        case .uzbek: return "Barcha safarlaringiz bitta ID bilan bog‘lanadi"
        case .uzbekCyrillic: return "Барча сафарларингиз битта ID билан боғланади"
        }
    }

    private var primaryCTA: String {
        switch language {
        case .russian: return "Войти или зарегистрироваться"
        case .turkish: return TurkishLocalization.phrase("Sign in or register")
        case .arabic: return ArabicLocalization.phrase("Sign in or register")
        case .indonesian, .malay, .english: return "Sign in or register"
        case .uzbek: return "Kirish yoki ro‘yxatdan o‘tish"
        case .uzbekCyrillic: return "Кириш ёки рўйхатдан ўтиш"
        }
    }
}
