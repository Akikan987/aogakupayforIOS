import SwiftUI
import FirebaseFirestore

struct AdminView: View {
    let user: AppUser

    @State private var showScanner = false
    @State private var scannedUID: String? = nil
    @State private var scannedAmount: Int? = nil
    @State private var fetchedUserName: String? = nil
    @State private var isFetchingUser = false
    @State private var fetchError: String? = nil
    @State private var showConfirm = false
    @State private var isCharging = false
    @State private var showComplete = false
    @State private var chargeError: String? = nil

    var body: some View {
        VStack(spacing: 32) {
            Text("チャージ管理画面")
                .font(.largeTitle.bold())
                .padding(.top, 40)
                .accessibilityAddTraits(.isHeader)

            Button(action: { showScanner = true }) {
                Text("QRコードをスキャン")
                    .font(.title2)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(18)
            }
            .padding(.horizontal, 24)
            .accessibilityIdentifier("scanButton")

            if let error = fetchError {
                Text(error)
                    .foregroundColor(.red)
                    .font(.body)
                    .padding(.horizontal, 24)
            }

            if isFetchingUser {
                ProgressView("ユーザー情報を取得中...")
                    .padding()
            }

            if let uid = scannedUID, let amount = scannedAmount, let name = fetchedUserName {
                VStack(spacing: 16) {
                    Text("ユーザー名: \(name)")
                        .font(.title2.bold())
                        .padding(6)
                        .frame(maxWidth: .infinity)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(10)
                        .padding(.bottom, 6)
                    Text("金額: ¥\(amount)")
                        .font(.largeTitle)
                        .bold()
                        .foregroundColor(.green)
                        .padding(.bottom, 10)
                    Button("\(name) に ¥\(amount) チャージしますか？") {
                        showConfirm = true
                    }
                    .font(.title3)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 24)
                    .background(Color.secondary.opacity(0.12))
                    .cornerRadius(12)
                }
                .padding(.horizontal, 20)
            }
            Spacer()
        }
        .sheet(isPresented: $showScanner) {
            QRScannerView { code in
                let parts = code.components(separatedBy: ",")
                if parts.count == 2, let amount = Int(parts[1].trimmingCharacters(in: .whitespaces)) {
                    _ = parts[0].trimmingCharacters(in: .whitespaces)
                    scannedUID = parts[0].trimmingCharacters(in: .whitespaces)
                    scannedAmount = amount
                    fetchError = nil
                    fetchedUserName = nil
                    fetchUserDisplayName(uid: scannedUID!)
                } else {
                    fetchError = "QRコード内容が不正です（UID,金額の形式）"
                    scannedUID = nil
                    scannedAmount = nil
                    fetchedUserName = nil
                }
                showScanner = false
            }
        }
        .alert(isPresented: Binding<Bool>(
            get: { showConfirm || showComplete || chargeError != nil },
            set: { _ in showConfirm = false; showComplete = false; chargeError = nil }
        )) {
            if let error = chargeError {
                return Alert(title: Text("エラー"), message: Text(error), dismissButton: .default(Text("OK")))
            } else if showComplete {
                return Alert(title: Text("チャージ完了"), message: Text("チャージ処理が完了しました"), dismissButton: .default(Text("OK"), action: { clearAll() }))
            } else {
                return Alert(
                    title: Text("確認"),
                    message: Text("本当にチャージしますか？"),
                    primaryButton: .destructive(Text("チャージ")) {
                        performCharge()
                    },
                    secondaryButton: .cancel {
                        showConfirm = false
                    }
                )
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
    }

    private func fetchUserDisplayName(uid: String) {
        isFetchingUser = true
        fetchError = nil
        fetchedUserName = nil
        let db = Firestore.firestore()
        db.collection("users").document(uid).getDocument { snap, err in
            DispatchQueue.main.async {
                isFetchingUser = false
                if let d = snap?.data() {
                    if let name = d["nickname"] as? String, !name.isEmpty {
                        fetchedUserName = name
                    } else if let last = d["lastNameKanji"] as? String, let first = d["firstNameKanji"] as? String {
                        fetchedUserName = "\(last) \(first)"
                    } else {
                        fetchError = "ユーザー名情報がありません"
                    }
                } else {
                    fetchError = "ユーザーが見つかりません (UID: \(uid))"
                }
            }
        }
    }

    private func performCharge() {
        guard let uid = scannedUID, let amount = scannedAmount else { return }
        isCharging = true
        chargeError = nil
        let db = Firestore.firestore()
        let userRef = db.collection("users").document(uid)
        let txnRef = userRef.collection("transactions").document()
        let now = ISO8601DateFormatter().string(from: Date())
        let transactionData: [String: Any] = [
            "title": "チャージ",
            "subtitle": "現金チャージ",
            "amount": "+\(amount)",
            "date": now,
            "note": NSNull()
        ]
        db.runTransaction({ txn, errorPtr in
            guard let userDoc = try? txn.getDocument(userRef), let beforeBalance = userDoc.data()?["balance"] as? Double else {
                errorPtr?.pointee = NSError(domain: "AdminView", code: 1, userInfo: [NSLocalizedDescriptionKey: "ユーザー情報取得エラー"])
                return nil
            }
            if beforeBalance + Double(amount) > 100_000 {
                errorPtr?.pointee = NSError(domain: "AdminView", code: 2, userInfo: [NSLocalizedDescriptionKey: "残高は10万円以内にしてください"])
                return nil
            }
            txn.updateData(["balance": FieldValue.increment(Double(amount))], forDocument: userRef)
            txn.setData(transactionData, forDocument: txnRef)
            return nil
        }) { _, error in
            DispatchQueue.main.async {
                isCharging = false
                if let error = error {
                    chargeError = error.localizedDescription
                } else {
                    showComplete = true
                }
            }
        }
    }

    private func clearAll() {
        scannedUID = nil
        scannedAmount = nil
        fetchedUserName = nil
        fetchError = nil
    }
}

