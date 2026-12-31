import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import PassKit

/// Kept outside the root's view tree. A switch of account invalidates the
/// presentation, its public link, generated QR and any in-flight Wallet pass.
struct IumrahIdentityCardScreen: View {
    let owner: String
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var back = false
    @State private var qr: CGImage?
    @State private var qrFailed = false
    @State private var copied = false
    @State private var pass: PKPass?
    @State private var showPass = false
    @State private var preparingPass = false
    @State private var walletAlertMessage: String?

    private var identifier: String {
        let digits = owner.filter(\.isNumber)
        guard !digits.isEmpty else { return owner }
        return String(repeating: "0", count: max(0, 8 - digits.count)) + digits
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let profile = account.account, profile.iumrahID == owner {
                    VStack(spacing: 22) {
                        Button {
                            IumrahHaptics.selection()
                            back.toggle()
                        } label: {
                            ZStack {
                                front(profile).opacity(back ? 0 : 1).accessibilityHidden(back)
                                reverse
                                    .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                                    .opacity(back ? 1 : 0).accessibilityHidden(!back)
                            }
                            .frame(maxWidth: .infinity, minHeight: 248)
                            .padding(18)
                            .iumrahSurface()
                            .rotation3DEffect(.degrees(back && !reduceMotion ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                            .animation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.82), value: back)
                        }
                        .buttonStyle(.plain)
                        Text(copied ? tr("ID copied", "ID скопирован", "ID nusxalandi", "ID нусхаланди")
                             : tr("Tap the card to flip it", "Нажмите на карту, чтобы перевернуть", "Kartani aylantirish uchun bosing", "Картани айлантириш учун босинг"))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        if PKPassLibrary.isPassLibraryAvailable() && PKAddPassesViewController.canAddPasses() {
                            IumrahAddToWalletButton { preparingPass = true }
                                .frame(height: IumrahDesign.controlHeight)
                                .fixedSize(horizontal: true, vertical: false)
                                .disabled(preparingPass)
                            if preparingPass { ProgressView() }
                        }
                    }
                    .frame(maxWidth: 480)
                    .padding(IumrahDesign.pagePadding)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("iumrah ID")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        UIPasteboard.general.string = identifier
                        IumrahHaptics.success()
                        copied = true
                    } label: { Image(systemName: "doc.on.doc") }
                    .accessibilityLabel(tr("Copy ID", "Скопировать ID", "ID ni nusxalash", "ID ни нусхалаш"))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(IumrahNavigationCopy.close(settings.language)) { dismiss() }
                }
            }
        }
        .task(id: account.bearerToken) { await prepareCode() }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(1.8)); copied = false } catch { return }
        }
        .task(id: preparingPass) { if preparingPass { await addIdentityToWallet() } }
        .sheet(isPresented: $showPass, onDismiss: { pass = nil }) {
            if let pass, account.iumrahID == owner {
                IumrahAddPassesView(pass: pass, isPresented: $showPass).ignoresSafeArea()
            }
        }
        .alert("Apple Wallet", isPresented: Binding(get: { walletAlertMessage != nil },
                                                  set: { if !$0 { walletAlertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(walletAlertMessage ?? "") }
    }

    private func front(_ profile: IumrahAccountProfile) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("iumrah ID").font(.title2.bold())
            Text(IumrahProfileSummary.name(profile) ?? "—").font(.title3.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text("UMR ID").font(.caption).foregroundStyle(.secondary)
                Text(verbatim: identifier).font(.title.monospacedDigit().bold())
            }
            Text("iumrah.app").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var reverse: some View {
        VStack(spacing: 12) {
            if let qr {
                Image(decorative: qr, scale: 1)
                    .interpolation(.none).resizable().scaledToFit()
                    .frame(width: 184, height: 184).padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if qrFailed {
                Text(tr("QR code unavailable", "QR-код недоступен", "QR kod mavjud emas", "QR код мавжуд эмас"))
            } else { ProgressView() }
            Text(verbatim: identifier).font(.headline.monospacedDigit())
        }
    }

    @MainActor private func prepareCode() async {
        qr = nil
        qrFailed = false
        guard let token = account.bearerToken, account.iumrahID == owner else { dismiss(); return }
        let signed = try? await account.publicIdentityLink()
        guard !Task.isCancelled, account.bearerToken == token, account.iumrahID == owner else { return }
        // Preserve the original public, non-privileged URL when offline.
        let image = await IumrahIdentityQR.render(signed?.url ?? "https://iumrah.app/id/\(identifier)")
        guard !Task.isCancelled, account.bearerToken == token, account.iumrahID == owner else { return }
        qr = image
        qrFailed = image == nil
    }

    @MainActor private func addIdentityToWallet() async {
        guard let token = account.bearerToken, account.iumrahID == owner else { dismiss(); return }
        defer { preparingPass = false }
        do {
            let data = try await account.walletPassData()
            guard !Task.isCancelled, token == account.bearerToken, account.iumrahID == owner else { return }
            pass = try PKPass(data: data)
            showPass = true
            IumrahHaptics.soft()
        } catch {
            guard !Task.isCancelled, token == account.bearerToken, account.iumrahID == owner else { return }
            walletAlertMessage = walletErrorText(error)
            IumrahHaptics.error()
        }
    }
    private func walletErrorText(_ error: Error) -> String {
        if case APIError.server(_, let message) = error,
           message == "WALLET_PASS_NOT_CONFIGURED" {
            return tr(
                "iumrah ID for Apple Wallet is being activated on the server. Please try again later.",
                "iumrah ID для Apple Wallet ещё активируется на сервере. Попробуйте немного позже.",
                "Apple Wallet uchun iumrah ID serverda faollashtirilmoqda. Birozdan keyin qayta urinib ko‘ring.",
                "Apple Wallet учун iumrah ID серверда фаоллаштирилмоқда. Бироздан кейин қайта уриниб кўринг."
            )
        }
        return tr(
            "We could not prepare the Wallet pass right now. Please try again.",
            "Сейчас не удалось подготовить карту для Wallet. Попробуйте ещё раз.",
            "Hozir Wallet kartasini tayyorlab bo‘lmadi. Qayta urinib ko‘ring.",
            "Ҳозир Wallet картасини тайёрлаб бўлмади. Қайта уриниб кўринг."
        )
    }

    private func tr(_ en: String, _ ru: String, _ uz: String, _ cy: String) -> String {
        IumrahServiceLabels.text(settings.language, ru, en, uz, cy)
    }
}

private enum IumrahIdentityQR {
    private static let context = CIContext()

    static func render(_ text: String) async -> CGImage? {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(text.utf8)
        generator.correctionLevel = "M"
        guard let output = generator.outputImage else { return nil }
        return context.createCGImage(output, from: output.extent)
    }
}
