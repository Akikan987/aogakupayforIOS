import SwiftUI
import AVFoundation

struct QRScannerView: UIViewControllerRepresentable {
    var onScan: (String) -> Void

    init(onScan: @escaping (String) -> Void) {
        self.onScan = onScan
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let viewController = ScannerOverlayViewController()
        viewController.modalPresentationStyle = .fullScreen
        viewController.view.backgroundColor = .black
        context.coordinator.parentVC = viewController

        // --- Camera Setup ---
        let captureSession = AVCaptureSession()
        context.coordinator.captureSession = captureSession

        guard let videoCaptureDevice = AVCaptureDevice.default(for: .video),
              let videoInput = try? AVCaptureDeviceInput(device: videoCaptureDevice),
              captureSession.canAddInput(videoInput) else {
            print("❌ カメラ入力を追加できません")
            return viewController
        }
        captureSession.addInput(videoInput)

        let metadataOutput = AVCaptureMetadataOutput()
        if captureSession.canAddOutput(metadataOutput) {
            captureSession.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(context.coordinator, queue: .main)
            metadataOutput.metadataObjectTypes = [.qr]
        } else {
            print("❌ QRコードの出力を追加できません")
        }

        // --- Camera Preview Layer ---
        let previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.videoGravity = .resizeAspectFill
        viewController.previewLayer = previewLayer

        // --- Overlay Layer ---
        let overlayLayer = CAShapeLayer()
        overlayLayer.fillRule = .evenOdd
        overlayLayer.fillColor = UIColor.black.withAlphaComponent(0.7).cgColor
        context.coordinator.overlayLayer = overlayLayer
        viewController.overlayLayer = overlayLayer
        viewController.view.layer.addSublayer(previewLayer)
        viewController.view.layer.addSublayer(overlayLayer)

        // --- Cancel Button ---
        let cancelButton = UIButton(type: .system)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        cancelButton.tintColor = .white
        cancelButton.backgroundColor = UIColor.black.withAlphaComponent(0.50)
        cancelButton.layer.cornerRadius = 22
        cancelButton.accessibilityLabel = "スキャナーを閉じる"
        cancelButton.addTarget(context.coordinator, action: #selector(Coordinator.dismissScanner), for: .touchUpInside)
        viewController.view.addSubview(cancelButton)

        NSLayoutConstraint.activate([
            cancelButton.topAnchor.constraint(equalTo: viewController.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            cancelButton.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 20),
            cancelButton.widthAnchor.constraint(equalToConstant: 44),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        // --- Flash Button ---
        let flashButton = UIButton(type: .system)
        flashButton.translatesAutoresizingMaskIntoConstraints = false
        flashButton.setImage(UIImage(systemName: "bolt.fill"), for: .normal)
        flashButton.tintColor = .white // 初期はオフなので白
        flashButton.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        flashButton.layer.cornerRadius = 28
        flashButton.accessibilityLabel = "フラッシュの切り替え"
        flashButton.addTarget(context.coordinator, action: #selector(Coordinator.toggleFlash), for: .touchUpInside)
        viewController.view.addSubview(flashButton)

        NSLayoutConstraint.activate([
            flashButton.bottomAnchor.constraint(equalTo: viewController.view.safeAreaLayoutGuide.bottomAnchor, constant: -32),
            flashButton.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -28),
            flashButton.widthAnchor.constraint(equalToConstant: 56),
            flashButton.heightAnchor.constraint(equalToConstant: 56)
        ])
        // CoordinatorにflashButtonを保持
        context.coordinator.flashButton = flashButton

        // --- Instruction Label ---
        let instructionLabel = UILabel()
        instructionLabel.translatesAutoresizingMaskIntoConstraints = false
        instructionLabel.text = "QRコードを枠内にかざしてください"
        instructionLabel.textColor = .white
        instructionLabel.backgroundColor = .clear
        instructionLabel.font = UIFont.systemFont(ofSize: 20, weight: .semibold)
        instructionLabel.textAlignment = .center
        instructionLabel.accessibilityLabel = "QRコードを枠内にかざしてください"
        viewController.view.addSubview(instructionLabel)

        // scanSize is used for layout of instructionLabel
        let scanSize: CGFloat = min(viewController.view.bounds.width, viewController.view.bounds.height) * 0.64

        NSLayoutConstraint.activate([
            instructionLabel.bottomAnchor.constraint(equalTo: viewController.view.centerYAnchor, constant: -(scanSize/2) - 28),
            instructionLabel.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 32),
            instructionLabel.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -32),
            instructionLabel.heightAnchor.constraint(equalToConstant: 40)
        ])

        // --- Start session and reset scanner state ---
        DispatchQueue.global(qos: .userInitiated).async {
            context.coordinator.resetScanner() // hasScannedをfalseにし、overlay色・フラッシュを初期化
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }

        return viewController
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        var parent: QRScannerView
        var captureSession: AVCaptureSession?
        weak var parentVC: UIViewController?
        var overlayLayer: CAShapeLayer?  // 追加
        var flashButton: UIButton?       // フラッシュボタン参照保持

        // スキャン済みフラグ。変更時にログ出力
        var hasScanned: Bool = false {
            didSet {
                print("hasScanned changed to \(hasScanned)")
            }
        }

        init(parent: QRScannerView) {
            self.parent = parent
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !hasScanned,
                  let metadataObject = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let scannedValue = metadataObject.stringValue else { return }
            hasScanned = true

            // スキャン成功時にoverlayLayerの色を半透明の緑に変更
            DispatchQueue.main.async {
                self.overlayLayer?.fillColor = UIColor.green.withAlphaComponent(0.3).cgColor
                self.captureSession?.stopRunning()
                self.parent.onScan(scannedValue)
                // このサンプルではonScanで画面遷移等を担当
            }
        }

        @objc func dismissScanner() {
            DispatchQueue.main.async {
                self.captureSession?.stopRunning()
                self.hasScanned = false // スキャンフラグリセット
                self.parentVC?.dismiss(animated: true)
            }
        }

        @objc func toggleFlash() {
            guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
            do {
                try device.lockForConfiguration()
                if device.torchMode == .on {
                    device.torchMode = .off
                    // フラッシュオフ時はボタンを白に
                    DispatchQueue.main.async {
                        self.flashButton?.tintColor = .white
                    }
                } else {
                    device.torchMode = .on
                    // フラッシュオン時はボタンを黄色に
                    DispatchQueue.main.async {
                        self.flashButton?.tintColor = .systemYellow
                    }
                }
                device.unlockForConfiguration()
            } catch {
                print("❌ Error toggling flash: \(error)")
            }
        }

        /// スキャナーをリセットする
        /// hasScannedをfalseに戻し、overlayLayerの色を初期化し、フラッシュをオフにする
        func resetScanner() {
            hasScanned = false
            DispatchQueue.main.async {
                // overlayLayerの色を初期状態（黒半透明）に戻す
                self.overlayLayer?.fillColor = UIColor.black.withAlphaComponent(0.7).cgColor
                // フラッシュをオフにする
                if let device = AVCaptureDevice.default(for: .video), device.hasTorch {
                    do {
                        try device.lockForConfiguration()
                        if device.torchMode == .on {
                            device.torchMode = .off
                        }
                        device.unlockForConfiguration()
                    } catch {
                        print("❌ Error resetting flash: \(error)")
                    }
                }
                // フラッシュボタンの色も白に戻す
                self.flashButton?.tintColor = .white
            }
        }
    }
}

// MARK: - ScannerOverlayViewController

private class ScannerOverlayViewController: UIViewController {
    var previewLayer: AVCaptureVideoPreviewLayer?
    var overlayLayer: CAShapeLayer?

    private let cornerRadius: CGFloat = 44

    // スキャン枠の矩形。画面中央の64%サイズ
    private var scanRect: CGRect {
        let size = min(view.bounds.width, view.bounds.height) * 0.64
        return CGRect(
            x: (view.bounds.width - size) / 2,
            y: (view.bounds.height - size) / 2,
            width: size,
            height: size
        )
    }

    // スキャン枠の線レイヤー（緑の線）
    private let lineLayer = CAShapeLayer()

    override func viewDidLoad() {
        super.viewDidLoad()
        // lineLayer初期設定
        lineLayer.fillColor = UIColor.clear.cgColor
        lineLayer.strokeColor = UIColor.systemGreen.cgColor
        lineLayer.lineWidth = 2
        lineLayer.lineJoin = .round
        overlayLayer?.addSublayer(lineLayer)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Update previewLayer frame
        if let previewLayer = previewLayer {
            previewLayer.frame = view.bounds
        }

        // Update overlayLayer frame and path
        if let overlayLayer = overlayLayer {
            overlayLayer.frame = view.bounds
            let path = UIBezierPath(rect: view.bounds)
            path.append(UIBezierPath(roundedRect: scanRect, cornerRadius: cornerRadius).reversing())
            overlayLayer.path = path.cgPath
        }

        // Update lineLayer path/frame to visualize scanRect boundary
        lineLayer.frame = view.bounds
        let linePath = UIBezierPath(roundedRect: scanRect, cornerRadius: cornerRadius)
        lineLayer.path = linePath.cgPath
    }
}
