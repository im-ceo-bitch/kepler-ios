import SwiftUI

struct UmrahAdvisorHomeCard: View {
    @EnvironmentObject private var settings: AppSettingsStore
    @AppStorage("iumrah.umrahFlow.guideLanguage") private var savedGuideLanguageCode = ""

    @State private var showsLanguagePicker = false
    @State private var startsFlow = false
    @State private var selectedGuideLanguage: UmrahGuideLanguage = .uzbek

    var body: some View {
        Button {
            IumrahHaptics.selection()
            selectedGuideLanguage = savedGuideLanguage
            showsLanguagePicker = true
        } label: {
            cardContent
        }
        .buttonStyle(IumrahDashboardPressStyle())
        .accessibilityLabel(copy.title)
        .accessibilityHint(copy.subtitle)
        .sheet(isPresented: $showsLanguagePicker) {
            UmrahLanguagesSheet(selection: $selectedGuideLanguage) { language in
                savedGuideLanguageCode = language.rawValue
                showsLanguagePicker = false

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                    startsFlow = true
                }
            }
            .environmentObject(settings)
        }
        .navigationDestination(isPresented: $startsFlow) {
            UmrahFlowRootView(initialStage: .start, guideLanguage: selectedGuideLanguage)
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: IumrahDesign.pagePadding) {
            IumrahTravelRow(title: IumrahServiceLabels.advisor(settings.language),
                            subtitle: copy.voiceGuide, symbol: "waveform.badge.mic", navigates: false)
            Color.iumrahLine.frame(height: 1)
            Text(copy.title).font(IumrahType.sectionTitle)
            Text(copy.subtitle).font(.body).foregroundStyle(Color.iumrahMuted)
            Label(copy.languages, systemImage: "globe")
                .font(.subheadline).foregroundStyle(Color.iumrahMuted)
            Text(copy.button)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: IumrahDesign.controlHeight)
                .foregroundStyle(Color.iumrahPrimaryButtonText)
                .background(Color.iumrahPrimaryButtonBackground, in: Capsule())
        }
        .foregroundStyle(Color.iumrahInk)
        .iumrahCard()
    }

    private var savedGuideLanguage: UmrahGuideLanguage {
        if let stored = UmrahGuideLanguage(rawValue: savedGuideLanguageCode) {
            return stored
        }
        return UmrahGuideLanguage.preferred(for: settings.language)
    }

    private var copy: (title: String, subtitle: String, button: String, languages: String, voiceGuide: String) {
        switch settings.language {
        case .russian:
            return (
                "Начать Умру",
                "Голосовой гид проведёт Вас голосом через Таваф, Сафа и Марва и завершение Умры.",
                "Начать",
                "10 языков",
                "Голосовой гид для Умры"
            )
        case .turkish:
            return (
                "Umreye başla",
                "Sesli rehber, tavaftan Safa ile Merve arasındaki sa'ye ve umrenin tamamlanmasına kadar size sesli rehberlik eder.",
                "Başla",
                "10 dil",
                "Umre için sesli rehber"
            )
        case .arabic:
            return ("ابدأ العمرة", "يرافقك الدليل الصوتي في الطواف والسعي بين الصفا والمروة حتى إتمام العمرة.", "ابدأ", "10 لغات", "دليل صوتي للعمرة")
        case .indonesian:
            return ("Mulai umrah", "Panduan audio menemani Anda saat tawaf, sai, dan menyelesaikan umrah.", "Mulai", "10 bahasa", "Panduan audio umrah")
        case .malay:
            return ("Mulakan umrah", "Panduan audio menemani anda ketika tawaf, sai dan menyelesaikan umrah.", "Mula", "10 bahasa", "Panduan audio umrah")
        case .english:
            return (
                "Start Umrah",
                "The audio guide accompanies you by voice through Tawaf, Safa & Marwa and the completion of Umrah.",
                "Start",
                "10 languages",
                "Voice guide for Umrah"
            )
        case .uzbek:
            return (
                "Umrani boshlash",
                "Ovozli gid Tavof, Safo va Marva hamda Umrani yakunlashgacha ovoz bilan kuzatadi.",
                "Boshlash",
                "10 til",
                "Umra uchun ovozli gid"
            )
        case .uzbekCyrillic:
            return (
                "Умрани бошлаш",
                "Овозли гид Тавоф, Сафо ва Марва ҳамда Умрани якунлашгача овоз билан кузатади.",
                "Бошлаш",
                "10 тил",
                "Умра учун овозли гид"
            )
        }
    }
}
