import SwiftUI

/// Profile, credentials and Wallet have independent lifetimes. Only the active
/// account branch is mounted, including its presentations and unsubmitted drafts.
struct IumrahAccountView: View {
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @State private var refreshFailed = false

    var body: some View {
        IumrahNativeTabPage(.account, onRefresh: refresh,
                            helpContext: account.isAuthenticated ? "account.signed_in" : (observer ? "account.observer" : "account.guest"),
                            header: { Color.clear.frame(height: 0) }) {
            VStack(spacing: IumrahDesign.pagePadding) {
                if let profile = account.account, account.isAuthenticated {
                    IumrahAccountCard(profile: profile)
                    if refreshFailed {
                        Text(IumrahNavigationCopy.text(settings.language,
                            "Не удалось обновить данные. Потяните вниз, чтобы повторить.",
                            "Couldn’t refresh. Pull down to try again.",
                            "Yangilanmadi. Qayta urinish uchun pastga torting.",
                            "Янгиланмади. Қайта уриниш учун пастга тортинг.",
                            "تعذر التحديث. اسحب للأسفل للمحاولة مجددًا.",
                            "Güncellenemedi. Tekrar denemek için aşağı çekin.",
                            "Gagal memuat. Tarik ke bawah untuk mencoba lagi.",
                            "Gagal memuat semula. Tarik ke bawah untuk mencuba lagi."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    IumrahAccountPersonalLinks()
                } else if observer {
                    ObserverAccountActions()
                } else {
                    IumrahGuestAccessForm()
                }
                IumrahAccountPreferences(isSignedIn: account.isAuthenticated)
                IumrahAccountInformation()
                if account.isAuthenticated { IumrahSessionActions() }
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.bottom, 28)
        }
        .onChange(of: account.iumrahID) { _, _ in refreshFailed = false }
    }

    @MainActor private func refresh() async {
        guard account.isAuthenticated, let owner = account.bearerToken else { return }
        await account.refreshProfile()
        guard account.bearerToken == owner, !Task.isCancelled else { return }
        refreshFailed = account.lastError != nil
    }
}

private struct IumrahAccountCard: View {
    let profile: IumrahAccountProfile
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.iumrahObserverNavigation) private var observer
    @State private var showIdentity = false

    var body: some View {
        IumrahAccountGroup {
            NavigationLink { IumrahUserDataView() } label: {
                HStack(spacing: 14) {
                    if !typeSize.isAccessibilitySize {
                        ZStack {
                            Circle().fill(Color.iumrahRaisedBackground)
                            if let initials = IumrahProfileSummary.initials(name) {
                                Text(initials).font(.title2.weight(.semibold))
                                    .lineLimit(1).minimumScaleFactor(0.55).padding(6)
                            } else {
                                Image(systemName: "person").font(.title2)
                            }
                        }
                        .frame(width: 62, height: 62)
                        .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(name).font(.title3.bold()).foregroundStyle(Color.iumrahInk)
                        if let contact = IumrahProfileSummary.contact(phone: profile.phone, email: profile.email) {
                            Text(verbatim: contact).font(.subheadline).foregroundStyle(.secondary)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.iumrahMuted).accessibilityHidden(true)
                }
                .padding(.vertical, IumrahDesign.cardPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(IumrahServiceLabels.text(settings.language, "Изменить данные профиля", "Edit profile details", "Profilni tahrirlash", "Профилни таҳрирлаш"))
            .accessibilityIdentifier("iumrah.account.header.profile")

            if !observer {
                Divider()
                Button { showIdentity = true } label: {
                    IumrahAccountRow(symbol: "qrcode.viewfinder", title: "iumrah ID")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("iumrah.account.identity")
            }
        }
        .fullScreenCover(isPresented: $showIdentity) {
            if !observer { IumrahIdentityCardScreen(owner: profile.iumrahID) }
        }
    }

    private var name: String {
        let fallback = AppTab.account.title(for: settings.language)
        guard let display = IumrahProfileSummary.name(profile) else { return fallback }
        if observer, !profile.iumrahID.isEmpty, display.contains(profile.iumrahID) { return fallback }
        return display
    }
}

private struct IumrahAccountPersonalLinks: View {
    @Environment(\.iumrahObserverNavigation) private var observer
    @EnvironmentObject private var settings: AppSettingsStore
    private var language: AppSettingsStore.Language { settings.language }

    var body: some View {
        IumrahAccountGroup {
            NavigationLink { IumrahWalletTripsView() } label: {
                IumrahAccountRow(symbol: "doc",
                    title: IumrahAccountCopy.documents(language),
                    detail: IumrahNavigationCopy.text(language, "Документы поездок и архив", "Travel documents and archive",
                        "Safar hujjatlari va arxiv", "Сафар ҳужжатлари ва архив", "وثائق السفر والأرشيف",
                        "Seyahat belgeleri ve arşiv", "Dokumen perjalanan dan arsip", "Dokumen perjalanan dan arkib"))
            }
            .buttonStyle(.plain)
            IumrahAccountDivider()
            NavigationLink { IumrahTravelCompanionsView() } label: {
                IumrahAccountRow(symbol: "person.2",
                    title: IumrahAccountCopy.family(language),
                    detail: IumrahNavigationCopy.text(language, "Кто едет со мной", "Travelling with me", "Men bilan ketuvchilar",
                        "Мен билан кетувчилар", "المسافرون معي", "Birlikte seyahat ettiklerim", "Teman perjalanan", "Rakan perjalanan"))
            }
            .buttonStyle(.plain)
            if !observer {
                IumrahAccountDivider()
                NavigationLink { IumrahFamilyCircleView() } label: {
                    IumrahAccountRow(symbol: "location.circle",
                        title: IumrahNavigationCopy.family(language),
                        detail: IumrahNavigationCopy.text(language, "Доступ по приглашению", "Access by invitation", "Taklif orqali",
                            "Таклиф орқали", "الدخول بدعوة", "Davetle erişim", "Akses dengan undangan", "Akses melalui jemputan"))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum IumrahAccountCopy {
    static func family(_ language: AppSettingsStore.Language) -> String {
        IumrahNavigationCopy.text(language, "Семья", "Family", "Oila", "Оила", "العائلة", "Aile", "Keluarga", "Keluarga")
    }

    static func documents(_ language: AppSettingsStore.Language) -> String {
        IumrahNavigationCopy.text(language, "Мои документы", "My documents", "Hujjatlarim", "Ҳужжатларим",
                                  "مستنداتي", "Belgelerim", "Dokumen saya", "Dokumen saya")
    }
}
