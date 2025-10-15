import SwiftUI
import AVFoundation
import Vision
import FirebaseFunctions
import Combine

struct TextCodeScannerView: UIViewControllerRepresentable {
    var onRecognize: (String) -> Void
    var codeLength: Int = 16
    
    @Environment(\.dismiss) private var dismiss
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    func makeUIViewController(context: Context) -> ScannerViewController {
        let vc = ScannerViewController()
        vc.coordinator = context.coordinator

        // Wire coordinator references
        context.coordinator.parentVC = vc

        // Create overlay SwiftUI view
        let overlay = ScannerOverlayView(
            dismiss: { dismiss() },
            isTorchOn: context.coordinator.isTorchOn,
            onToggleTorch: {
                context.coordinator.toggleTorch()
            }
        )

        let hosting = UIHostingController(rootView: overlay)
        hosting.view.backgroundColor = .clear

        // Add as child VC properly to avoid duplicate overlays
        vc.addChild(hosting)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        vc.view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: vc.view.topAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor)
        ])
        hosting.didMove(toParent: vc)

        // Keep a reference on the coordinator
        context.coordinator.hostingController = hosting

        return vc
    }
    
    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
    
    class Coordinator: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        let parent: TextCodeScannerView
        private var lastRecognized: String? = nil
        
        // References to embed UIKit + SwiftUI overlay
        var parentVC: ScannerViewController?
        var hostingController: UIHostingController<ScannerOverlayView>?
        
        @Published var isTorchOn: Bool = false
        
        private lazy var functions = Functions.functions()
        
        init(parent: TextCodeScannerView) {
            self.parent = parent
        }
        
        func toggleTorch() {
            guard let parentVC = parentVC else { return }
            isTorchOn.toggle()
            parentVC.setTorch(on: isTorchOn)
        }
        
        func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

            let request = VNRecognizeTextRequest { [weak self] request, _ in
                guard let self = self else { return }
                guard let results = request.results as? [VNRecognizedTextObservation] else { return }
                for observation in results {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")
                    if text.count == self.parent.codeLength && text.range(of: "^[A-Z0-9]+$", options: .regularExpression) != nil {
                        if self.lastRecognized != text {
                            self.lastRecognized = text
                            DispatchQueue.main.async {
                                self.parent.onRecognize(text)
                                // Call Firebase Cloud Function "redeemPrepaidCode" with code parameter
                                self.functions.httpsCallable("redeemPrepaidCode").call(["code": text]) { result, error in
                                    DispatchQueue.main.async {
                                        if let error = error {
                                            print("Cloud Function redeemPrepaidCode failed: \(error.localizedDescription)")
                                            // TODO: Provide user feedback on failure (e.g., alert or UI update)
                                        } else {
                                            print("Cloud Function redeemPrepaidCode succeeded with result: \(String(describing: result?.data))")
                                            // TODO: Provide user feedback on success if needed
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = false
            request.recognitionLanguages = ["en-US"]
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
            try? handler.perform([request])
        }
    }
}

struct ScannerOverlayView: View {
    let dismiss: () -> Void
    let isTorchOn: Bool
    let onToggleTorch: () -> Void
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background dimming with clear cutout
                Color.black.opacity(0.6)
                    .mask(
                        Rectangle()
                            .fill(style: FillStyle(eoFill: true))
                            .overlay(
                                RoundedRectangle(cornerRadius: 32)
                                    .frame(width: geometry.size.width * 0.8, height: 80)
                                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                                    .blendMode(.destinationOut)
                            )
                    )
                    .compositingGroup()
                    .ignoresSafeArea()
                
                // Top buttons area
                VStack(spacing: 0) {
                    HStack {
                        Button(action: {
                            onToggleTorch()
                        }) {
                            Image(systemName: isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                .resizable()
                                .frame(width: 32, height: 32)
                                .foregroundColor(.white)
                                .shadow(radius: 2)
                        }
                        .padding(.leading, 16)
                        
                        Spacer()
                        
                        Button(action: {
                            dismiss()
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .resizable()
                                .frame(width: 32, height: 32)
                                .foregroundColor(.white)
                                .shadow(radius: 2)
                        }
                        .padding(.trailing, 16)
                    }
                    .padding(.top, geometry.safeAreaInsets.top + 12)
                    .padding(.bottom, 12)
                    
                    Spacer()
                }
                
                // Rounded rectangle border around scanning area
                RoundedRectangle(cornerRadius: 32)
                    .stroke(Color.white, lineWidth: 3)
                    .frame(width: geometry.size.width * 0.8, height: 80)
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                
                // Bottom center text
                VStack {
                    Spacer()
                    Text("ギフトカードのコードを枠内に合わせてください")
                        .foregroundColor(.white)
                        .font(.system(size: 17, weight: .medium))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: geometry.size.width * 0.8)
                        .padding(.bottom, geometry.safeAreaInsets.bottom + 16)
                }
            }
        }
    }
}

class ScannerViewController: UIViewController {
    var coordinator: TextCodeScannerView.Coordinator?
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupCamera()
    }
    
    private func setupCamera() {
        let session = AVCaptureSession()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.setSampleBufferDelegate(coordinator, queue: DispatchQueue(label: "ocr.camera"))
        if session.canAddOutput(output) {
            session.addOutput(output)
        }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.insertSublayer(layer, at: 0)
        self.previewLayer = layer
        self.previewLayer?.frame = view.bounds
        session.startRunning()
        captureSession = session
    }
    
    func setTorch(on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        captureSession?.stopRunning()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }
}
