import Combine
import Foundation
import Network

enum IumrahConnectivityStatus: Hashable {
    case checking
    case online
    case offline

    var title: String {
        switch self {
        case .checking: return "Checking"
        case .online: return "Online"
        case .offline: return "Offline"
        }
    }

    var systemImage: String {
        switch self {
        case .checking: return "globe"
        case .online: return "globe"
        case .offline: return "wifi.slash"
        }
    }
}

/// Small app-level reachability monitor used only for presentation state.
/// NWPathMonitor reacts immediately to radio/Wi-Fi changes, while the short
/// HTTPS probe prevents a connected-but-unusable network from being shown as online.
final class IumrahConnectivityMonitor: ObservableObject {
    static let shared = IumrahConnectivityMonitor()
    @Published private(set) var status: IumrahConnectivityStatus = .checking

    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "com.iumrah.app.connectivity-path", qos: .utility)
    // URLSession must outlive any queued network probe. SwiftUI may destroy
    // and recreate the @StateObject while a Task has been scheduled but has not
    // called data(for:) yet. Invalidating an instance-owned URLSession in deinit
    // can then throw an Objective-C exception in taskForClassInfo: (SIGABRT).
    // A process-lifetime session avoids this race; individual Tasks are still
    // cancelled when the monitor is released.
    private static let probeSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 4
        configuration.timeoutIntervalForResource = 5
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()
    private var probeTask: Task<Void, Never>?
    private var lastProbe = Date.distantPast

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let pathStatus = path.status
            Task { @MainActor [weak self] in
                self?.apply(pathStatus: pathStatus)
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    deinit {
        probeTask?.cancel()
        pathMonitor.cancel()
    }

    @MainActor
    func refresh() {
        guard Date().timeIntervalSince(lastProbe) >= 20 else { return }
        apply(pathStatus: pathMonitor.currentPath.status)
    }

    @MainActor
    private func apply(pathStatus: NWPath.Status) {
        guard pathStatus == .satisfied else {
            probeTask?.cancel()
            if status != .offline { status = .offline }
            return
        }

        #if IUMRAH_AI_PILOT
        // The closed pilot has no public probe route. Only real user requests
        // can establish service availability and authorization.
        if status != .online { status = .online }
        #else
        if status == .offline {
            status = .checking
        }
        startProbe()
        #endif
    }

    #if !IUMRAH_AI_PILOT
    @MainActor
    private func startProbe() {
        probeTask?.cancel()
        lastProbe = Date()

        var request = URLRequest(url: AppConfig.apiBaseURL)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 4
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("iumrah-ios-beta/connectivity", forHTTPHeaderField: "User-Agent")

        // Recheck cancellation before creating the NSURLSession task.
        let session = Self.probeSession
        probeTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            do {
                let (_, response) = try await session.data(for: request)
                guard !Task.isCancelled else { return }
                let hasInternetResponse = response is HTTPURLResponse

                await MainActor.run {
                    guard let self else { return }
                    let next: IumrahConnectivityStatus = hasInternetResponse ? .online : .offline
                    if self.status != next { self.status = next }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self else { return }
                    if self.status != .offline { self.status = .offline }
                }
            }
        }
    }
    #endif
}
