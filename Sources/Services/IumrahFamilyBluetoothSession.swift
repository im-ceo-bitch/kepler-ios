#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreBluetooth)
import Foundation
import CoreBluetooth
import Combine

/// Foreground-only opt-in discovery. Each device advertises an ephemeral random
/// service UUID exchanged via the existing mutually authorized family link.
/// No name, account ID, location or stable device ID is broadcast.
@MainActor final class IumrahFamilyBluetoothSession: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralManagerDelegate {
    @Published private(set) var rssi: Int?
    @Published private(set) var observedAt: Date?
    @Published private(set) var message = "Откройте Bluetooth-поиск на обоих iPhone."
    private var central: CBCentralManager?
    private var peripheral: CBPeripheralManager?
    private var own: CBUUID?
    private var remote: CBUUID?
    private var advertised = false
    var active: Bool { own != nil }
    var unavailable: Bool {
        let failed: [CBManagerState] = [.poweredOff, .unsupported, .unauthorized]
        return failed.contains(central?.state ?? .unknown) ||
            failed.contains(peripheral?.state ?? .unknown) ||
            advertisingError
    }
    private var advertisingError = false
    private var requiresPeer = false
    func start(afterPeer: Bool = false) -> String {
        stop()
        requiresPeer = afterPeer
        let uuid = UUID().uuidString
        own = CBUUID(string: uuid)
        central = CBCentralManager(delegate: self, queue: .main)
        peripheral = CBPeripheralManager(delegate: self, queue: .main)
        return Data(("ble:" + uuid).utf8).base64EncodedString()
    }
    func connect(_ token: String?) {
        guard let token, let data = Data(base64Encoded: token), let raw = String(data: data, encoding: .utf8), raw.hasPrefix("ble:"), let id = UUID(uuidString: String(raw.dropFirst(4))) else {
            if remote != nil { central?.stopScan(); remote = nil; clear() }
            if requiresPeer { peripheral?.stopAdvertising(); advertised = false }
            return
        }
        let target = CBUUID(string: id.uuidString)
        guard target != own else { return }
        if remote != target { central?.stopScan(); remote = target; clear() }
        advertise()
        scan()
    }
    func expire(now: Date = .now) { if let observedAt, now.timeIntervalSince(observedAt) > 8 { clear() } }
    private func clear() { rssi = nil; observedAt = nil }
    func stop() {
        central?.stopScan(); peripheral?.stopAdvertising(); central?.delegate = nil; peripheral?.delegate = nil
        central = nil; peripheral = nil; own = nil; remote = nil; advertised = false; advertisingError = false; clear()
    }
    private func scan() {
        guard let central, central.state == .poweredOn, let remote, !central.isScanning else { return }
        central.scanForPeripherals(withServices: [remote], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }
    private func advertise() {
        guard !requiresPeer || remote != nil, let peripheral, peripheral.state == .poweredOn, let own, !advertised else { return }
        advertisingError = false
        advertised = true
        peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [own]])
    }
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor [weak self] in
            guard let self, self.central === central else { return }
            if central.state == .poweredOn { self.scan() }
            else { self.clear(); self.message = "Bluetooth выключен или недоступен. Проверьте разрешения iOS." }
        }
    }
    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        Task { @MainActor [weak self] in
            guard let self, self.peripheral === peripheral else { return }
            if peripheral.state == .poweredOn { self.advertise() }
            else { self.advertised = false; self.clear(); self.message = "Bluetooth недоступен для передачи сигнала." }
        }
    }
    nonisolated func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        let failed = error != nil
        Task { @MainActor [weak self] in
            guard let self, self.peripheral === peripheral else { return }
            if failed { self.advertised = false; self.advertisingError = true; self.clear(); self.message = "Не удалось начать передачу Bluetooth." }
        }
    }
    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let value = RSSI.intValue
        let advertisedIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID])?.map(\.uuidString) ?? []
        let overflowIDs = (advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID])?.map(\.uuidString) ?? []
        Task { @MainActor [weak self] in
            guard let self, self.central === central, let remote = self.remote, (advertisedIDs + overflowIDs).contains(remote.uuidString), (-110 ... -1).contains(value) else { return }
            self.rssi = value; self.observedAt = .now; self.message = "Получен Bluetooth-сигнал. Его сила зависит от препятствий и положения телефона."
        }
    }
}
#endif
