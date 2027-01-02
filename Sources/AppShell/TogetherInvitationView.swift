import SwiftUI
import PhotosUI
import Vision
import ImageIO

/// In-app camera, saved image and direct link all end at the same preview.
struct TogetherInvitationView: View {
    private enum Step {
        case show(String), camera, photo, invalid, confirm(TogetherTicket)
    }
    @EnvironmentObject private var together: TogetherStore
    @EnvironmentObject private var settings: AppSettingsStore
    @Environment(\.scenePhase) private var scene
    @State private var step: Step
    @State private var selection: PhotosPickerItem?
    @State private var busy = false
    @State private var reading = false
    @State private var presentPhotos = false
    private let sheetID: String
    private var copy: FamilyObserverCopy { .init(language: settings.language) }

    init(sheet: TogetherSheet) {
        sheetID = sheet.id
        switch sheet {
        case .invite(let booking): _step = State(initialValue: .show(booking))
        case .join(let ticket): _step = State(initialValue: .confirm(ticket))
        default: _step = State(initialValue: .camera)
        }
    }

    var body: some View {
        Group {
            switch step {
            case .camera:
                #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit)
                FamilyQRScanner(fallback: copy.chooseQR) { result in
                    guard together.sheet?.id == sheetID, scene == .active else { return }
                    switch result {
                    case .together(let ticket): step = .confirm(ticket)
                    case .valid(let invite): observer(invite)
                    case .manual:
                        step = .photo
                        presentPhotos = true
                    case .invalid: step = .invalid
                    case .cancel: together.sheet = nil
                    }
                }
                #else
                panel { photoPicker(invalid: false) }
                #endif
            case .confirm(let ticket):
                panel { TogetherJoinPanel(ticket: ticket, busy: $busy, scan: scan) }
            case .show(let booking):
                panel { TogetherCodePanel(booking: booking, scan: scan) }
            case .invalid:
                panel { photoPicker(invalid: true) }
            case .photo:
                panel { photoPicker(invalid: false) }
            }
        }
        .interactiveDismissDisabled(busy)
        .privacySensitive()
        .accessibilityHidden(scene != .active)
        .onChange(of: scene) { _, phase in
            if phase == .background { selection = nil; presentPhotos = false }
        }
    }

    private func scan() {
        guard together.sheet?.id == sheetID, !busy else { return }
        // Stop the issuer's status loop and resume roster refreshes.
        if case .scan = together.sheet { step = .camera }
        else { together.scan() }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ScrollView {
                content()
                    .frame(maxWidth: 500)
                    .padding(IumrahFoundation.Space.page)
                    .frame(maxWidth: .infinity)
                    .opacity(scene == .active ? 1 : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.iumrahPageBackground.ignoresSafeArea())
            .navigationTitle(TogetherHomeCopy(language: settings.language).party)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if together.sheet?.id == sheetID { together.sheet = nil }
                    } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .disabled(busy)
                        .accessibilityLabel(IumrahNavigationCopy.close(settings.language))
                }
            }
        }
    }

    private func photoPicker(invalid: Bool) -> some View {
        VStack(spacing: IumrahFoundation.Space.lg) {
            Image(systemName: invalid ? "exclamationmark.circle" : "photo")
                .font(.largeTitle).accessibilityHidden(true)
            if invalid { Text(copy.invalid).multilineTextAlignment(.center) }
            if reading { ProgressView().accessibilityLabel(copy.scan) }
            Button { presentPhotos = true } label: {
                Label(copy.chooseQR, systemImage: "photo")
            }
            .buttonStyle(IumrahPrimaryButtonStyle()).disabled(reading)
            .accessibilityIdentifier("together.scan.image")
            .photosPicker(isPresented: $presentPhotos, selection: $selection, matching: .images)
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit)
            if FamilyQRScanner.supported {
                Button(copy.scan, action: scan)
                    .buttonStyle(IumrahSecondaryButtonStyle()).disabled(reading)
            }
            #endif
        }.iumrahCard()
        .task(id: scene == .active ? selection : nil) {
            guard let selection, scene == .active, !Task.isCancelled else { return }
            reading = true
            defer { reading = false }
            let data = try? await selection.loadTransferable(type: Data.self)
            let raw = await TogetherImageReader.payload(data)
            guard !Task.isCancelled, self.selection == selection, together.sheet?.id == sheetID else { return }
            self.selection = nil
            if let raw, let ticket = TogetherTicket(scanned: raw) { step = .confirm(ticket) }
            else if let raw, let link = FamilyInvitation.parse(raw) { observer(link) }
            else { step = .invalid }
        }
    }

    private func observer(_ invite: FamilyInvitation) {
        together.sheet = nil
        together.observerInvite = invite
    }
}

private enum TogetherImageReader {
    nonisolated static func payload(_ data: Data?) async -> String? {
        guard let data, data.count <= 24 * 1024 * 1024, !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([request]) }
        catch { return nil }
        guard !Task.isCancelled, let results = request.results, results.count == 1,
              let value = results.first?.payloadStringValue, value.utf8.count <= 512 else { return nil }
        return value
    }
}
