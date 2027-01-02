#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit)
import AVFoundation
import SwiftUI
import UIKit
import Vision
import VisionKit

/// Only an explicitly scanned, locally parsed invitation reaches the preview.
/// Unrelated QR codes and camera frames never leave the scanner.
struct FamilyQRScanner: View {
    enum Result { case valid(FamilyInvitation), together(TogetherTicket), invalid, manual, cancel }
    private enum Stage { case requesting, ready, unavailable }
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var stage: Stage = .requesting
    @State private var finished = false
    var fallback: String? = nil
    let finish: (Result) -> Void

    private var copy: FamilyObserverCopy { .init(language: settings.language) }
    @MainActor static var supported: Bool { DataScannerViewController.isSupported }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .requesting:
                    ProgressView().accessibilityLabel(copy.scan)
                case .ready:
                    if scenePhase == .active {
                        FamilyQRPreview(
                            result: { value in
                                guard UIApplication.shared.applicationState == .active else { return }
                                guard let value else { complete(.invalid); return }
                                if let ticket = TogetherTicket(scanned: value) { complete(.together(ticket)) }
                                else { complete(FamilyInvitation.parse(value).map(Result.valid) ?? .invalid) }
                            },
                            unavailable: { stage = .unavailable }
                        )
                        .privacySensitive()
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if let fallback {
                                Button { complete(.manual) } label: {
                                    Label(fallback, systemImage: "photo")
                                }
                                .buttonStyle(IumrahSecondaryButtonStyle())
                                .accessibilityIdentifier("together.scan.photos")
                                .frame(maxWidth: 460)
                                .padding(IumrahDesign.pagePadding)
                                .frame(maxWidth: .infinity)
                                .background(.regularMaterial)
                            }
                        }
                    } else {
                        Color.black
                    }
                case .unavailable:
                    ScrollView {
                        VStack(spacing: IumrahFoundation.Space.lg) {
                            Image(systemName: "camera").font(.largeTitle).accessibilityHidden(true)
                            let denied = AVCaptureDevice.authorizationStatus(for: .video) == .denied
                            if denied || fallback == nil {
                                Text(fallback != nil ? copy.scanHelp : copy.cameraUnavailable)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button(fallback ?? copy.enterCode) { complete(.manual) }
                                .buttonStyle(IumrahPrimaryButtonStyle())
                            if denied, let url = URL(string: UIApplication.openSettingsURLString) {
                                Button(FamilyLocationCopy(language: settings.language).settings) { openURL(url) }
                                    .buttonStyle(IumrahSecondaryButtonStyle())
                            }
                        }
                        .iumrahCard()
                        .frame(maxWidth: 460)
                        .frame(maxWidth: .infinity)
                        .padding(IumrahDesign.pagePadding)
                    }
                    .background(Color.iumrahPageBackground.ignoresSafeArea())
                }
            }
            .navigationTitle(copy.scan)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { complete(.cancel) } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active, !finished else { return }
                await requestAccess()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { stage = .requesting }
            }
        }
    }

    @MainActor private func requestAccess() async {
        guard Self.supported else { stage = .unavailable; return }
        let allowed: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: allowed = true
        case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
        default: allowed = false
        }
        guard !Task.isCancelled, !finished else { return }
        stage = allowed && DataScannerViewController.isAvailable ? .ready : .unavailable
    }

    private func complete(_ result: Result) {
        guard !finished else { return }
        finished = true
        finish(result)
    }
}

private struct FamilyQRPreview: UIViewControllerRepresentable {
    let result: (String?) -> Void
    let unavailable: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced, recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true,
            isGuidanceEnabled: true, isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        let coordinator = context.coordinator
        Task { @MainActor [weak scanner, weak coordinator] in
            guard let scanner, let coordinator, !coordinator.finished else { return }
            do { try scanner.startScanning() }
            catch { coordinator.fail(scanner) }
        }
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        coordinator.finished = true
        scanner.delegate = nil
        scanner.stopScanning()
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: FamilyQRPreview
        var finished = false

        init(parent: FamilyQRPreview) { self.parent = parent }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !finished else { return }
            for item in addedItems {
                guard case .barcode(let barcode) = item, let raw = barcode.payloadStringValue else { continue }
                finished = true
                dataScanner.stopScanning()
                parent.result(raw.utf8.count <= 512 ? raw : nil)
                return
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            fail(dataScanner)
        }

        func fail(_ scanner: DataScannerViewController) {
            guard !finished else { return }
            finished = true
            scanner.stopScanning()
            parent.unavailable()
        }
    }
}
#endif
