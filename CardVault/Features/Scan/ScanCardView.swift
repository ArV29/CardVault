import PhotosUI
import SwiftUI
import UIKit
import VisionKit

/// Point the camera at a card, or pick a photo of one. Nothing leaves the phone.
struct ScanCardView: View {
    let onResult: (ScannedCard) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var result = ScannedCard()
    @State private var photo: PhotosPickerItem?
    @State private var working = false
    @State private var message: String?

    private var liveAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    if liveAvailable {
                        LiveTextScanner { lines in
                            merge(CardTextParser.parse(lines))
                        }
                    } else {
                        Color.black
                        Text("The live camera isn't available. Choose a photo instead.")
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                    RoundedRectangle(cornerRadius: Theme.cardRadius)
                        .strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                        .aspectRatio(1.586, contentMode: .fit)
                        .padding(28)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipShape(.rect(cornerRadius: Theme.panelRadius))

                GlassPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        found("Number", result.number.map { CardNumber.formatted($0, network: CardNumber.network(for: $0)) })
                        found("Expiry", result.expiryText)
                        found("Name", result.holderName)
                        if let message {
                            Text(message).font(.caption).foregroundStyle(Theme.warning)
                        }
                    }
                }

                PhotosPicker(selection: $photo, matching: .images) {
                    Label(working ? "Reading photo\u{2026}" : "Choose a photo", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .disabled(working)

                Spacer(minLength: 0)
            }
            .padding(Theme.screenPadding)
            .background { AmbientBackground() }
            .navigationTitle("Scan card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use") {
                        onResult(result)
                        dismiss()
                    }
                    .disabled(result.isEmpty)
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task { await read(item) }
            }
            .sensoryFeedback(.success, trigger: result.number) { old, new in old == nil && new != nil }
        }
    }

    private func found(_ label: String, _ value: String?) -> some View {
        HStack {
            Image(systemName: value == nil ? "circle.dotted" : "checkmark.circle.fill")
                .foregroundStyle(value == nil ? Theme.ink3 : Theme.positive)
            Text(label).foregroundStyle(Theme.ink2)
            Spacer()
            Text(value ?? "Looking\u{2026}")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(value == nil ? Theme.ink3 : Theme.ink)
        }
    }

    /// Keep the first good value for each field so a blurry frame can't overwrite it.
    private func merge(_ scan: ScannedCard) {
        var next = result
        if next.number == nil { next.number = scan.number }
        if next.expiryMonth == nil, scan.expiryMonth != nil {
            next.expiryMonth = scan.expiryMonth
            next.expiryYear = scan.expiryYear
        }
        if next.holderName == nil { next.holderName = scan.holderName }
        if next != result { withAnimation(.snappy) { result = next } }
    }

    private func read(_ item: PhotosPickerItem) async {
        working = true
        defer { working = false }
        message = nil
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)?.cgImage else {
            message = "Couldn't open that photo."
            return
        }
        do {
            let scan = try await CardScanner.scan(image)
            if scan.isEmpty { message = "No card details found in that photo." }
            result = ScannedCard()
            merge(scan)
        } catch {
            message = "Couldn't read that photo."
        }
    }
}

/// VisionKit's live text scanner, reporting every line it currently sees.
private struct LiveTextScanner: UIViewControllerRepresentable {
    let onLines: ([String]) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text()],
            qualityLevel: .accurate,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.onLines = onLines
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onLines: onLines) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onLines: ([String]) -> Void

        init(onLines: @escaping ([String]) -> Void) {
            self.onLines = onLines
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems)
        }

        private func report(_ items: [RecognizedItem]) {
            let lines = items.compactMap { item -> String? in
                if case .text(let text) = item { return text.transcript }
                return nil
            }
            onLines(lines.flatMap { $0.components(separatedBy: .newlines) })
        }
    }
}
