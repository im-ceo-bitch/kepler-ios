#if IUMRAH_AI_PILOT
import SwiftUI

/// Pull from the host only on an explicit tap. Recheck the same immutable
/// projection when the preview closes, before leaving the Smart stack.
@MainActor
struct IumrahAIConfiguratorAction: View {
    let readSelection: @MainActor () -> IumrahAIConfiguratorSelection?
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var chrome: AppChromeStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.iumrahObserverNavigation) private var observer
    @Environment(\.iumrahRootNavigationSuppressed) private var suppressed
    @Environment(\.iumrahCloseTabCover) private var closeCover
    @Environment(\.iumrahTabIsActive) private var active
    @Environment(\.scenePhase) private var phase
    @State private var preview: IumrahAIConfiguratorDraft?
    @State private var approved: IumrahAIConfiguratorDraft?
    @State private var unavailable = false

    private var allowed: Bool {
        active && !observer && !suppressed && closeCover == nil && !account.isRestoring &&
        !bookings.journeySnapshot.presentation.isPreview &&
        (chrome.currentTab == .home || chrome.currentTab == .hotels) &&
        chrome.requestedChatBookingID == nil
    }
    private var scope: String { IumrahAIStorage(account: account.iumrahID, session: account.bearerToken).scope }
    private var copy: IumrahAICopy { .init(language: settings.language) }
    private func t(_ ru: String, _ en: String, _ uz: String, _ cy: String, _ ar: String,
                   _ tr: String, _ id: String, _ ms: String) -> String {
        IumrahNavigationCopy.text(settings.language, ru, en, uz, cy, ar, tr, id, ms)
    }
    private var label: String {
        t("Обсудить в iumrah AI", "Discuss in iumrah AI", "iumrah AI bilan muhokama qilish",
          "iumrah AI билан муҳокама қилиш", "ناقش في iumrah AI", "iumrah AI ile konuş",
          "Diskusikan di iumrah AI", "Bincang dalam iumrah AI")
    }
    var body: some View {
        Group {
            if !observer && !suppressed && closeCover == nil {
                Button {
                    guard allowed, phase == .active, preview == nil, approved == nil else { return }
                    guard let selected = readSelection(),
                          let draft = IumrahAIConfiguratorDraft(selection: selected, copy: copy, scope: scope) else {
                        unavailable = true
                        return
                    }
                    preview = draft
                } label: {
                    Label(label, systemImage: "bubble.left.and.text.bubble.right")
                        .font(.body.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .disabled(!allowed)
                .accessibilityIdentifier("iumrah.ai.smart.preview")
            }
        }
        .sheet(item: $preview, onDismiss: transferIfApproved) { draft in
            consent(draft)
        }
        .alert(label, isPresented: $unavailable) {
            Button(IumrahNavigationCopy.close(settings.language), role: .cancel) {}
        } message: {
            Text(t("Не удалось перенести вариант. Проверьте параметры и снова откройте предпросмотр.",
                   "Could not copy this option. Check the details and reopen the preview.",
                   "Nusxa olinmadi. Ma’lumotlarni tekshirib, qayta ko‘ring.",
                   "Нусха олинмади. Маълумотларни текшириб, қайта кўринг.",
                   "تعذر نسخ الخيار. تحقق من التفاصيل وأعد فتح المعاينة.",
                   "Seçenek kopyalanamadı. Bilgileri kontrol edip önizlemeyi yeniden açın.",
                   "Gagal menyalin. Periksa detailnya dan buka lagi pratinjau.",
                   "Gagal menyalin. Semak butiran dan buka semula pratonton."))
        }
        .onChange(of: allowed) { _, valid in if !valid { discard() } }
        .onChange(of: account.bearerToken) { _, _ in discard() }
        .onChange(of: account.iumrahID) { _, _ in discard() }
        .onChange(of: phase) { _, value in if value == .background { discard() } }
    }
    private func consent(_ draft: IumrahAIConfiguratorDraft) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(t("Это копия для нового чата. В Smart всё останется как есть. Текст можно изменить перед отправкой.",
                           "This is a copy for a new chat. Smart stays unchanged. Edit the text before sending.",
                           "Bu yangi suhbat uchun nusxa. Smart o‘zgarmaydi. Matnni yuborishdan avval tahrirlashingiz mumkin.",
                           "Бу янги суҳбат учун нусха. Smart ўзгармайди. Матнни юборишдан аввал таҳрирлашингиз мумкин.",
                           "هذه نسخة لمحادثة جديدة. لن يتغير Smart. يمكنك تعديل النص قبل الإرسال.",
                           "Yeni sohbet için bir kopya. Smart değişmez. Göndermeden önce metni düzenleyebilirsiniz.",
                           "Ini salinan untuk obrolan baru. Smart tetap sama. Edit teks sebelum mengirim.",
                           "Ini salinan untuk sembang baharu. Smart kekal sama. Sunting teks sebelum menghantar."))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(verbatim: draft.text)
                        .font(.body).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("iumrah.ai.smart.contents")
                    Divider()
                    Text(t("В черновик попадёт только текст выше. Цена и наличие требуют отдельной проверки. Бронь не создаётся. Для чата нужен доступ к пилоту. Сохранение черновика на устройстве зависит от настроек истории чатов.",
                           "Only the text above goes into the draft. Price and availability must be checked separately. No booking is made. Chat requires pilot access. Your chat history settings control local draft storage.",
                           "Faqat yuqoridagi matn ko‘chadi. Narx va mavjudlik alohida tekshiriladi. Bron yaratilmaydi. Suhbat uchun pilotga kirish kerak. Qoralamaning qurilmada saqlanishi suhbat tarixi sozlamalariga bog‘liq.",
                           "Фақат юқоридаги матн кўчади. Нарх ва мавжудлик алоҳида текширилади. Брон яратилмайди. Суҳбат учун пилотга кириш керак. Қораламанинг қурилмада сақланиши суҳбат тарихи созламаларига боғлиқ.",
                           "سيُنسخ النص أعلاه فقط. يجب التحقق من السعر والتوفر بشكل منفصل. لن يتم إنشاء حجز. تتطلب المحادثة صلاحية الدخول للتجربة. يعتمد حفظ المسودة على الجهاز على إعدادات سجل المحادثات.",
                           "Sadece yukarıdaki metin kopyalanır. Fiyat ve müsaitlik ayrıca kontrol edilmelidir. Rezervasyon yapılmaz. Sohbet için pilot erişimi gerekir. Taslağın cihazda kaydedilmesi sohbet geçmişi ayarlarınıza bağlıdır.",
                           "Hanya teks di atas yang disalin. Harga dan ketersediaan perlu diperiksa terpisah. Tidak ada pemesanan. Obrolan memerlukan akses uji coba. Penyimpanan draf di perangkat mengikuti pengaturan riwayat obrolan.",
                           "Hanya teks di atas disalin. Harga dan ketersediaan perlu disemak berasingan. Tiada tempahan dibuat. Sembang memerlukan akses rintis. Simpanan draf pada peranti bergantung pada tetapan sejarah sembang."))
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(t("Открыть черновик в Поддержке", "Open draft in Support", "Qoralamani yordam bo‘limida ochish",
                             "Қораламани ёрдам бўлимида очиш", "افتح المسودة في الدعم", "Taslağı Destek’te aç",
                             "Buka draf di Dukungan", "Buka draf dalam Sokongan")) {
                        guard phase == .active, allowed, preview?.id == draft.id else { return }
                        approved = draft
                        preview = nil
                    }
                    .buttonStyle(IumrahPrimaryButtonStyle())
                    .accessibilityIdentifier("iumrah.ai.smart.open")
                }
                .padding(IumrahDesign.pagePadding)
            }
            .navigationTitle(label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy.cancelPlan, role: .cancel) { discard() }
                        .accessibilityIdentifier("iumrah.ai.smart.cancel")
                }
            }
        }
        .privacySensitive()
        .opacity(phase == .active ? 1 : 0)
    }

    private func discard() { approved = nil; preview = nil }
    private func transferIfApproved() {
        guard let draft = approved else { return }
        approved = nil
        guard allowed, phase == .active else { return }
        let owner = scope
        guard draft.isCurrent(scope: owner), let selected = readSelection(),
              draft.version == selected.version, selected.message(copy) == draft.text else {
            unavailable = true
            return
        }
        chrome.openConfiguratorDraft(draft, scope: owner)
    }
}
#endif
