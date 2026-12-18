#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreBluetooth)
import SwiftUI
import CoreBluetooth

@MainActor struct IumrahFamilyBluetoothView: View {
    let linkID: String
    let token: String
    @EnvironmentObject private var account: IumrahAccountStore
    @EnvironmentObject private var bookings: BookingStore
    @Environment(\.scenePhase) private var phase
    @StateObject private var bluetooth = IumrahFamilyBluetoothSession()
    private var allowed: Bool { phase == .active && account.bearerToken == token && account.isAuthenticated && !bookings.journeySnapshot.presentation.isPreview }
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 84, weight: .thin))
            if let rssi = bluetooth.rssi {
                Text("Устройство обнаружено").font(.title2.bold())
                Text("\(rssi) дБм").font(.system(.largeTitle, design: .default).monospacedDigit())
                Text(rssi >= -60 ? "Сильный сигнал" : rssi >= -80 ? "Умеренный сигнал" : "Слабый сигнал").font(.headline)
            } else { Text("Сигнал не обнаружен").font(.headline) }
            Text(bluetooth.message).foregroundStyle(.secondary)
            Text("Оба участника должны открыть Bluetooth-поиск и разрешить обмен. Сила сигнала не является расстоянием или направлением. Не используйте её как доказательство личности или безопасности.").font(.footnote)
        }.multilineTextAlignment(.center).padding(24).navigationTitle("Bluetooth-поиск")
        .task(id: allowed) {
            guard allowed else { bluetooth.stop(); return }
            let own = bluetooth.start()
            defer { bluetooth.stop() }
            while !Task.isCancelled && allowed {
                do {
                    _ = try await IumrahFamilyService.send(.init(action: "peer", id: linkID, peer: own), token: token)
                    let links = try await IumrahFamilyService.list(token: token)
                    guard allowed, !Task.isCancelled, let link = links.first(where: { $0.id == linkID }), link.sharing(), link.mySharing() else { break }
                    bluetooth.connect(link.peer); bluetooth.expire()
                } catch { break }
                try? await Task.sleep(for: .seconds(4))
            }
            bluetooth.stop()
            _ = try? await IumrahFamilyService.send(.init(action: "endPeer", id: linkID, peer: own), token: token)
        }
        .task(id: allowed) {
            guard allowed else { return }
            while !Task.isCancelled && allowed { bluetooth.expire(); try? await Task.sleep(for: .seconds(1)) }
        }
        .onDisappear { bluetooth.stop() }
        .onChange(of: allowed) { _, value in if !value { bluetooth.stop() } }
    }
}
#endif
