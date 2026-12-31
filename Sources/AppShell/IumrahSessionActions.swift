import SwiftUI

/// Both actions use one full-width label. The destructive action is separate
/// from the local sign-out flow and still requires server confirmation.
struct IumrahSessionActions: View {
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var bookings: BookingStore
    @State private var confirmSignOut = false
    @State private var confirmDeletion = false
    @State private var pending = false
    @State private var failure: String?
    private var language: AppSettingsStore.Language { settings.language }
    private var deletionTitle: String {
        IumrahNavigationCopy.text(language, "Удалить аккаунт", "Delete account", "Akkauntni o‘chirish", "Аккаунтни ўчириш",
                                  "حذف الحساب", "Hesabı sil", "Hapus akun", "Padam akaun")
    }

    var body: some View {
        VStack(spacing: 14) {
            Button { confirmSignOut = true } label: {
                actionLabel(IumrahNavigationCopy.text(language, "Выйти из аккаунта", "Sign out", "Akkauntdan chiqish",
                            "Аккаунтдан чиқиш", "تسجيل الخروج", "Çıkış yap", "Keluar", "Log keluar"),
                            icon: "rectangle.portrait.and.arrow.right")
                    .foregroundStyle(.primary).background(Color.iumrahRaisedBackground, in: Capsule())
            }
            .accessibilityIdentifier("iumrah.account.signout")
            .confirmationDialog(tr("Sign out of iumrah?", "Выйти из iumrah?", "Akkauntdan chiqilsinmi?", "Аккаунтдан чиқилсинми?"),
                                isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button(tr("Sign out", "Выйти", "Chiqish", "Чиқиш"), role: .destructive) {
                    Task { await perform(delete: false) }
                }
            } message: {
                Text(tr("Your trips will stay linked to your account. You’ll need to sign in again on this device.",
                        "Поездки сохранятся в аккаунте. На этом устройстве потребуется войти снова.",
                        "Safarlar saqlanadi. Bu qurilmada qayta kirishingiz kerak.",
                        "Сафарлар сақланади. Бу қурилмада қайта киришингиз керак."))
            }
            Button(role: .destructive) { confirmDeletion = true } label: {
                actionLabel(deletionTitle, icon: "trash")
                    .foregroundStyle(.red).overlay(Capsule().strokeBorder(Color.red.opacity(0.5)))
            }
            .accessibilityIdentifier("iumrah.account.delete")
            .confirmationDialog(tr("Delete account permanently?", "Удалить аккаунт навсегда?",
                "Akkaunt butunlay o‘chirilsinmi?", "Аккаунт бутунлай ўчирилсинми?"),
                isPresented: $confirmDeletion, titleVisibility: .visible) {
                Button(deletionTitle, role: .destructive) { Task { await perform(delete: true) } }
            } message: {
                Text(tr("Your account access will be deleted. Resolve existing trips first.",
                        "Доступ к аккаунту будет удалён. Сначала необходимо урегулировать существующие поездки.",
                        "Akkaunt o‘chiriladi. Avval mavjud safarlarni yakunlang.",
                        "Аккаунт ўчирилади. Аввал мавжуд сафарларни якунланг."))
            }
            if pending { ProgressView() }
            if let failure { Text(failure).font(.footnote).foregroundStyle(.red) }
        }
        .buttonStyle(.plain)
        .disabled(pending)
    }

    private func actionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .font(.body.weight(.semibold))
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .center)
        .contentShape(Capsule())
    }

    @MainActor private func perform(delete: Bool) async {
        guard !pending, let owner = account.bearerToken else { return }
        pending = true
        failure = nil
        defer { pending = false }
        do {
            if delete { try await account.deleteAccount() }
            else { await account.logout() }
            guard account.bearerToken == nil else { return }
            bookings.setAccountToken(nil)
            IumrahHaptics.soft()
        } catch {
            guard owner == account.bearerToken else { return }
            let code = error.localizedDescription.uppercased()
            if ["ACCOUNT_HAS_TRIPS", "ACCOUNT_HAS_FINANCIAL_HISTORY", "ACCOUNT_SECURITY_REVIEW_REQUIRED"].contains(where: { code.contains($0) }) {
                failure = tr("Please contact support to resolve existing trips or obligations before deleting the account.",
                    "Для удаления аккаунта с поездками или финансовыми обязательствами обратитесь в поддержку.",
                    "Akkauntni o‘chirish uchun yordamga murojaat qiling.", "Аккаунтни ўчириш учун ёрдамга мурожаат қилинг.")
            } else { failure = IumrahAccountSecurityCopy.message(for: error, language: language) }
        }
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(language, ru, en, uz, cy)
    }
}
