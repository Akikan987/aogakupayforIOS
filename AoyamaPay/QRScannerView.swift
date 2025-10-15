import SwiftUI
import AVFoundation
import FirebaseFirestore
import FirebaseFunctions
import UIKit

struct QRScannerView: View {
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showSettingsPrompt = false
    @State private var isLoading = false

    var onScan: (String) -> Void

    var body: some View {
        ZStack {
            QRScannerViewRepresentable(
                showError: $showError,
                errorMessage: $errorMessage,
                showSettingsPrompt: $showSettingsPrompt,
                isLoading: $isLoading,
                onScan: onScan
            )
            .alert(isPresented: $showError) {
                Alert(
                    title: Text("エラー"),
                    message: Text(errorMessage),
                    dismissButton: .default(Text("OK"))
                )
            }
            .alert(isPresented: $showSettingsPrompt) {
                Alert(
                    title: Text("カメラアクセスが許可されていません"),
                    message: Text("カメラの使用許可が必要です。設定画面で許可してください。"),
                    primaryButton: .default(Text("設定を開く"), action: {
                        if let url = URL(string: UIApplication.openSettingsURLString),
                           UIApplication.shared.canOpenURL(url) {
                            UIApplication.shared.open(url)
                        }
                    }),
                    secondaryButton: .cancel(Text("キャンセル"))
                )
            }

            if isLoading {
                Color.black.opacity(0.4)
                    .edgesIgnoringSafeArea(.all)
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .scaleEffect(1.5)
                    .accessibilityLabel(Text("読み込み中"))
            }
        }
    }
}

private struct QRScannerViewRepresentable: UIViewControllerRepresentable {
    @Binding var showError: Bool
    @Binding var errorMessage: String
    @Binding var showSettingsPrompt: Bool
    @Binding var isLoading: Bool
    var onScan: (String) -> Void

    init(showError: Binding<Bool>, errorMessage: Binding<String>, showSettingsPrompt: Binding<Bool>, isLoading: Binding<Bool>, onScan: @escaping (String) -> Void) {
        self._showError = showError
        self._errorMessage = errorMessage
        self._showSettingsPrompt = showSettingsPrompt
        self._isLoading = isLoading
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
            DispatchQueue.main.async {
                self.showSettingsPrompt = true
                self.errorMessage = "カメラへのアクセスに失敗しました。設定を確認し、アプリのカメラ使用許可を許可してください。"
                self.showError = true
            }
            return viewController
        }
        captureSession.addInput(videoInput)

        let metadataOutput = AVCaptureMetadataOutput()
        if captureSession.canAddOutput(metadataOutput) {
            captureSession.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(context.coordinator, queue: .main)
            metadataOutput.metadataObjectTypes = [.qr]
        } else {
            DispatchQueue.main.async {
                self.showError = true
                self.errorMessage = "QRコードの読み取り機能を初期化できませんでした。アプリを再起動してお試しください。"
            }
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

        UIAccessibility.post(notification: .layoutChanged, argument: cancelButton)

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

        // トーチ非搭載の場合はフラッシュボタン非表示または無効化
        if let device = AVCaptureDevice.default(for: .video), device.hasTorch == false {
            flashButton.isEnabled = false
            flashButton.isHidden = true
        }

        // --- Instruction Label ---
        let instructionLabel = UILabel()
        instructionLabel.translatesAutoresizingMaskIntoConstraints = false
        instructionLabel.text = "QRコードをかざしてください"
        instructionLabel.textColor = .white
        instructionLabel.backgroundColor = .clear
        instructionLabel.font = UIFont.preferredFont(forTextStyle: .title2)
        instructionLabel.adjustsFontForContentSizeCategory = true
        instructionLabel.textAlignment = .center
        instructionLabel.accessibilityLabel = "QRコードをかざしてください"
        viewController.view.addSubview(instructionLabel)

        // scanSize is used for layout of instructionLabel
        let scanSize: CGFloat = min(viewController.view.bounds.width, viewController.view.bounds.height) * 0.64

        NSLayoutConstraint.activate([
            instructionLabel.bottomAnchor.constraint(equalTo: viewController.view.centerYAnchor, constant: -(scanSize/2) - 28),
            instructionLabel.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 32),
            instructionLabel.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -32),
            instructionLabel.heightAnchor.constraint(equalToConstant: 40)
        ])

        UIAccessibility.post(notification: .layoutChanged, argument: instructionLabel)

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
        var parent: QRScannerViewRepresentable
        var captureSession: AVCaptureSession?
        weak var parentVC: UIViewController?
        var overlayLayer: CAShapeLayer?  // 追加
        var flashButton: UIButton?       // フラッシュボタン参照保持

        // Firebase Functions
        let functions = Functions.functions(region: "asia-northeast1")

        // スキャン済みフラグ。変更時にログ出力
        var hasScanned: Bool = false {
            didSet {
                print("hasScanned changed to \(hasScanned)")
            }
        }

        init(parent: QRScannerViewRepresentable) {
            self.parent = parent
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !hasScanned else { return }
            guard let metadataObject = metadataObjects.first as? AVMetadataMachineReadableCodeObject else { return }
            let scannedValue = metadataObject.stringValue ?? ""

            if scannedValue.isEmpty {
                // invalid scanned value
                DispatchQueue.main.async {
                    self.parent.showError = true
                    self.parent.errorMessage = "QRコードの内容が不正です。正しいQRコードを使用して再度お試しください。"
                    self.overlayLayer?.fillColor = UIColor.black.withAlphaComponent(0.7).cgColor
                    self.hasScanned = false
                }
                return
            }

            parent.isLoading = true

            // UIロック中を明示的に表示（オーバーレイ色を変更）
            DispatchQueue.main.async {
                self.overlayLayer?.fillColor = UIColor.black.withAlphaComponent(0.4).cgColor
            }

            if isUIDFormat(scannedValue) {
                // UID形式の場合はそのままonScan
                DispatchQueue.main.async {
                    self.hasScanned = true
                    self.overlayLayer?.fillColor = UIColor.green.withAlphaComponent(0.3).cgColor
                    self.captureSession?.stopRunning()
                    self.parent.isLoading = false
                    self.parent.onScan(scannedValue)
                }
            } else {
                // UID形式でなければUserRepositoryでuserID→uid変換を試みる (async/await)
                Task {
                    do {
                        let uid = try await DummyUserRepository().fetchUID(forUserID: scannedValue)
                        DispatchQueue.main.async {
                            self.parent.isLoading = false
                            guard !uid.isEmpty else {
                                self.parent.showError = true
                                self.parent.errorMessage = "該当のユーザーが見つかりません。QRコードとネットワーク接続を確認し、もう一度お試しください。"
                                self.hasScanned = false
                                self.overlayLayer?.fillColor = UIColor.black.withAlphaComponent(0.7).cgColor
                                return
                            }
                            self.hasScanned = true
                            self.overlayLayer?.fillColor = UIColor.green.withAlphaComponent(0.3).cgColor
                            self.captureSession?.stopRunning()
                            self.parent.onScan(uid)
                        }
                    } catch {
                        DispatchQueue.main.async {
                            self.parent.isLoading = false
                            print("❌ fetchUID error: \(error)")
                            self.parent.showError = true
                            self.parent.errorMessage = "ユーザー情報の取得に失敗しました。ネットワーク接続をご確認ください。"
                            self.hasScanned = false
                            self.overlayLayer?.fillColor = UIColor.black.withAlphaComponent(0.7).cgColor
                        }
                    }
                }
            }
        }

        /// UID形式かどうか判定（28文字、英数字＋_- のみ許容）
        func isUIDFormat(_ value: String) -> Bool {
            let pattern = "^[A-Za-z0-9_-]{28}$"
            return (value.range(of: pattern, options: .regularExpression) != nil)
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
                DispatchQueue.main.async {
                    self.parent.showError = true
                    self.parent.errorMessage = "フラッシュの切り替え中にエラーが発生しました。"
                }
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
        let safeAreaInsets = view.safeAreaInsets
        let availableWidth = view.bounds.width - safeAreaInsets.left - safeAreaInsets.right
        let availableHeight = view.bounds.height - safeAreaInsets.top - safeAreaInsets.bottom
        let size = min(availableWidth, availableHeight) * 0.64
        return CGRect(
            x: safeAreaInsets.left + (availableWidth - size) / 2,
            y: safeAreaInsets.top + (availableHeight - size) / 2,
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

// ====== DummyUserRepository.dummy ======
struct DummyUserRepository {
    func fetchUID(forUserID userID: String) async throws -> String {
        if userID.count == 28 {
            return userID
        }
        return "DEMOUID0123456789ABCDEFGHXYZ"
    }
}
