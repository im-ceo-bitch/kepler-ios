import SwiftUI
struct BookingRefundPreview: Decodable {
    struct Item: Decodable, Identifiable { let code: String; let label: String; let amountCents: Int; let refundCents: Int?; let reason: String; var id: String { code } }
    let available: Bool; let items: [Item]; let estimateCents: Int?; let supportCents: Int?; let paidCents: Int?; let refundedCents: Int?
}
struct BookingRefundView: View {
    let bookingID: String; let bookingToken: String
    @EnvironmentObject private var settings: AppSettingsStore
    @EnvironmentObject private var account: IumrahAccountStore
    @State private var preview: BookingRefundPreview?; @State private var busy=false; @State private var sent=false; @State private var confirm=false; @State private var error:String?
    private func t(_ r:String,_ e:String,_ u:String,_ c:String)->String { IumrahFlightCopy.text(settings.language,r,e,u,c) }
    private func money(_ cents:Int)->String { (Double(cents)/100).formatted(.currency(code:"USD")) }
    private var headers:[String:String] { var h:[String:String]=[:]; if !bookingToken.isEmpty { h["x-booking-token"]=bookingToken }; if let token=account.bearerToken { h["Authorization"]="Bearer "+token }; return h }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IumrahFoundation.Space.md) {
                if let preview {
                    if preview.available {
                        VStack(alignment: .leading, spacing: IumrahFoundation.Space.sm) {
                            IumrahFoundationSectionTitle(title: t("Предварительный расчёт", "Refund estimate", "Dastlabki hisob", "Дастлабки ҳисоб"))
                            ForEach(preview.items) { item in
                                VStack(alignment: .leading, spacing: IumrahFoundation.Space.xs) {
                                    Text(item.label).font(IumrahType.cardTitle)
                                    IumrahTravelFact(title: t("Стоимость", "Cost", "Narx", "Нарх"), value: money(item.amountCents))
                                    IumrahTravelFact(title: t("Возврат", "Refund", "Qaytarish", "Қайтариш"), value: item.refundCents.map(money) ?? t("Уточняется", "Review required", "Aniqlanadi", "Аниқланади"))
                                }
                                Divider()
                            }
                            if let support = preview.supportCents { IumrahTravelFact(title: t("Комиссия · предварительно", "Fee · estimated", "Komissiya · taxminiy", "Комиссия · тахминий"), value: money(support)) }
                            if let estimate = preview.estimateCents {
                                Text(t("Предварительно к возврату", "Estimated refund", "Taxminiy qaytarish", "Тахминий қайтариш")).font(IumrahType.caption).foregroundStyle(.secondary)
                                Text(money(estimate)).font(.title.bold().monospacedDigit())
                            }
                            Text(t("Итог проверит менеджер. Комиссия оплаты и тарифы поставщиков уточняются отдельно.", "A manager will verify the final amount, payment fee and supplier rules.", "Yakuniy summani menejer tekshiradi.", "Якуний суммани менежер текширади."))
                                .font(IumrahType.secondary).foregroundStyle(.secondary)
                        }.iumrahLiveInformationCard()
                    } else {
                        IumrahDiscoveryStatus(kind: .empty, title: t("Расчёт подготовит менеджер.", "A manager will calculate the refund.", "Menejer qaytarishni hisoblaydi.", "Менежер қайтаришни ҳисоблайди."), symbol: "doc.text")
                    }
                    if sent {
                        IumrahTravelRow(title: t("Запрос отправлен", "Request sent", "So‘rov yuborildi", "Сўров юборилди"), symbol: "checkmark.circle.fill", tint: .green, navigates: false).iumrahLiveInformationCard()
                    }
                    Text(t("Запрос не отменяет поездку автоматически и не переводит деньги.", "The request does not automatically cancel the trip or transfer money.", "So‘rov safarni avtomatik bekor qilmaydi.", "Сўров сафарни автоматик бекор қилмайди.")).font(IumrahType.secondary).foregroundStyle(.secondary)
                } else if error == nil {
                    IumrahDiscoveryStatus(kind: .loading, title: t("Загружаем расчёт", "Loading estimate", "Hisob yuklanmoqda", "Ҳисоб юкланмоқда"))
                }
                if let error {
                    IumrahDiscoveryStatus(kind: .failed, title: t("Не удалось обновить данные", "Could not refresh", "Yangilab bo‘lmadi", "Янгилаб бўлмади"), detail: error, symbol: "exclamationmark.triangle", actionTitle: t("Повторить", "Retry", "Qayta urinish", "Қайта уриниш"), action: { Task { await load() } })
                }
            }.padding(IumrahDesign.pagePadding)
        }
        .background(Color.iumrahPageBackground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if preview != nil && !sent {
                Button { confirm = true } label: {
                    HStack {
                        if busy { ProgressView().tint(Color.iumrahPrimaryButtonText) }
                        Text(t("Запросить отмену поездки", "Request trip cancellation", "Safarni bekor qilishni so‘rash", "Сафарни бекор қилишни сўраш"))
                    }
                }.buttonStyle(IumrahPrimaryButtonStyle()).disabled(busy)
                    .padding(IumrahDesign.pagePadding).background(Color.iumrahPageBackground)
            }
        }
        .navigationTitle(t("Отмена и возврат", "Cancellation and refund", "Bekor qilish va qaytarish", "Бекор қилиш ва қайтариш"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog(t("Отправить запрос на отмену всей поездки?", "Request cancellation of the entire trip?", "Safarni bekor qilish so‘rovi?", "Сафарни бекор қилиш сўрови?"), isPresented: $confirm, titleVisibility: .visible) {
            Button(t("Отправить запрос", "Send request", "So‘rov yuborish", "Сўров юбориш"), role: .destructive) { Task { await submit() } }
        }
    }
    @MainActor private func load() async { error=nil; do { preview=try await APIClient.shared.get("/api/catalog/hotels/client/bookings/\(bookingID)/refund-preview",headers:headers) } catch { self.error=error.localizedDescription } }
    @MainActor private func submit() async { busy=true; defer{busy=false}; do { let result=try await BookingService().requestCancellation(id:bookingID,headers:headers); sent=result.ok==true; if !sent { self.error=t("Запрос не подтверждён","Request not confirmed","So‘rov tasdiqlanmadi","Сўров тасдиқланмади") } } catch {self.error=error.localizedDescription} }
}
