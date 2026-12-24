import SwiftUI
import VisionKit

/// Live camera view that reads rating-plate text and barcodes on the device.
struct LabelScanner: UIViewControllerRepresentable {
    @MainActor static var isUsable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    let onCapture: (_ textLines: [String], _ codes: [String]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text(), .barcode()], qualityLevel: .accurate, recognizesMultipleItems: true,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onCapture: ([String], [String]) -> Void
        init(onCapture: @escaping ([String], [String]) -> Void) { self.onCapture = onCapture }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(allItems)
        }

        private func report(_ items: [RecognizedItem]) {
            var lines: [String] = [], codes: [String] = []
            // Top to bottom, so a label is followed by its value.
            for item in items.sorted(by: { $0.bounds.topLeft.y < $1.bounds.topLeft.y }) {
                switch item {
                case .text(let text): lines += text.transcript.split(whereSeparator: \.isNewline).map(String.init)
                case .barcode(let barcode): if let value = barcode.payloadStringValue { codes.append(value) }
                @unknown default: break
                }
            }
            onCapture(lines, codes)
        }
    }
}

/// Takes one photo with the system camera.
struct CameraPicker: UIViewControllerRepresentable {
    @MainActor static var isUsable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    let onPhoto: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                parent.onPhoto(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
