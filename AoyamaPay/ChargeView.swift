import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct ChargeView: View {
    // Charge limits
    private let freeUserChargeLimit: Double = 50_000
    private let totalBalanceLimit: Double = 100_000

    @Binding var isPresented: Bool
    @State private var chargeAmount: String = ""
    @State private var showError: Bool = false
    @State private var errorMessage: String = ""
    @State private var deleteTimer: Timer?
    @State private var isDeleting = false
    @State private var showSuccessScreen = false
    @State private var nickname: String? = nil
    @State private var balance: Double? = nil
    @State private var isProcessing: Bool = false
    @State private var showChargeMethodSelection = false
    @State private var showCashQRCode = false
    @State private var showPrepaidCodeCharge = false

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    var body: some View {
        NavigationStack {
            ChargeMainView
                .navigationTitle("チャージ")
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarItems(leading: Button("キャンセル") {
                    stopDeleting()
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    isPresented = false
                }, trailing: Button("次へ") {
                    showChargeMethodSelection = true
                }
                .disabled(chargeAmount.isEmpty || Double(chargeAmount) == 0 || isProcessing)
                .opacity((chargeAmount.isEmpty || Double(chargeAmount) == 0 || isProcessing) ? 0.5 : 1.0))
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .alert(isPresented: $showError) {
                    Alert(title: Text("チャージエラー"), message: Text(errorMessage), dismissButton: .default(Text("OK")))
                }
                .onAppear {
                    fetchUserData()
                }
                .navigationDestination(isPresented: $showChargeMethodSelection) {
                    ChargeMethodSelectionView(
                        chargeAmount: chargeAmount,
                        onPerformCharge: {
                            processCharge()
                        },
                        onSelectCash: {
                            showCashQRCode = true
                        },
                        onSelectPrepaid: {
                            showPrepaidCodeCharge = true
                        }
                    )
                }
                .navigationDestination(isPresented: $showCashQRCode) {
                    CashQRCodeView()
                }
                .navigationDestination(isPresented: $showPrepaidCodeCharge) {
                    PrepaidCodeChargeView { successAmount in
                        // On success, show success screen and dismiss prepaid code view
                        showPrepaidCodeCharge = false
                        chargeAmount = String(successAmount)
                        showSuccessScreen = true
                    }
                }
                .fullScreenCover(isPresented: $showSuccessScreen) {
                    ChargeSuccessView(amount: formattedAmount(chargeAmount), isPresented: $isPresented)
                }
        }
    }

    private var ChargeMainView: some View {
        VStack(spacing: 20) {
            headerView
            (
              Text("¥")
                .font(.system(size: 30, weight: .bold)) +
              Text(formattedAmount(chargeAmount))
                .font(.system(size: 50, weight: .bold))
            )
            .padding([.top, .bottom], 5)
            if let balance = balance {
                Text("新しい残高 ¥\(formattedAmount(String(Int(balance) + (Int(chargeAmount) ?? 0))))")
                    .foregroundColor(.gray)
                    .font(.title3)
            } else {
                Text("新しい残高 ¥-")
                    .foregroundColor(.gray)
                    .font(.title3)
            }
            Spacer()
            if isProcessing {
                ProgressView()
                    .scaleEffect(1.5)
                    .padding(.bottom, 20)
            }
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 0),
                GridItem(.flexible(), spacing: 0),
                GridItem(.flexible(), spacing: 0)
            ], spacing: 0) {
                ForEach(["1000", "2000", "5000", "1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"], id: \.self) { key in
                    createKeyboardButton(for: key)
                }
            }
            .padding(.top, 20)
            .padding(.bottom, 30)
        }
        .padding(.top, 20)
    }

    private var headerView: some View {
        VStack {
            if let nickname = nickname {
                Text(nickname)
                    .font(.headline)
                    .padding(.top, 10)
            }
        }
        .padding(.top)
    }

    @ViewBuilder
    private func createKeyboardButton(for key: String) -> some View {
        Button(action: { handleKeyPress(key) }) {
            Text(formatDisplayKey(key))
                .font(key == "1000" || key == "2000" || key == "5000" ? .body : .title)
                .foregroundColor(.myDynamicText)
                .frame(maxWidth: .infinity, minHeight: key == "1000" || key == "2000" || key == "5000" ? 60 : 80)
                .background(Color.clear)
                .cornerRadius(10)
        }
        .simultaneousGesture(
            key == "⌫" ? LongPressGesture(minimumDuration: 0.5).onEnded { _ in startDeleting() } : nil
        )
    }

    func handleKeyPress(_ key: String) {
        stopDeleting()
        guard key != "⌫" else {
            if !chargeAmount.isEmpty { chargeAmount.removeLast() }
            return
        }
        if chargeAmount == "0" {
            chargeAmount = key
        } else {
            chargeAmount += key
        }
    }

    func startDeleting() {
        isDeleting = true
        DispatchQueue.global(qos: .userInitiated).async {
            Thread.sleep(forTimeInterval: 0.5)
            while self.isDeleting, !self.chargeAmount.isEmpty {
                DispatchQueue.main.async {
                    self.chargeAmount.removeLast()
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
    }

    func stopDeleting() {
        isDeleting = false
    }

    private func fetchUserData() {
        guard let uid = Auth.auth().currentUser?.uid else {
            nickname = nil
            balance = nil
            return
        }
        let db = Firestore.firestore()
        let userRef = db.collection("users").document(uid)
        userRef.getDocument { document, error in
            if let document = document, document.exists {
                let data = document.data()
                nickname = data?["nickname"] as? String
                if let bal = data?["balance"] as? Double {
                    balance = bal
                } else {
                    balance = 0
                }
            } else {
                nickname = nil
                balance = nil
            }
        }
    }

    func processCharge() {
        guard let amount = Double(chargeAmount), amount > 0 else {
            showError(with: "無効なチャージ金額です。")
            return
        }
        guard let uid = Auth.auth().currentUser?.uid else {
            showError(with: "ログイン状態を確認してください。再度ログインしてください。")
            return
        }
        isProcessing = true
        isDeleting = false
        self.showError = false

        let db = Firestore.firestore()
        let userRef = db.collection("users").document(uid)
        let txnRef = userRef.collection("transactions").document()
        let now = ISO8601DateFormatter().string(from: Date())
        let transactionData: [String: Any] = [
            "title": "チャージ",
            "subtitle": "残高チャージ",
            "amount": "+\(Int(amount))",
            "date": now,
            "note": NSNull()
        ]

        db.runTransaction({ (txn, errorPtr) -> Any? in
            guard let userDoc = try? txn.getDocument(userRef), let beforeBalance = userDoc.data()? ["balance"] as? Double else {
                errorPtr?.pointee = NSError(domain: "ChargeView", code: 1, userInfo: [NSLocalizedDescriptionKey: "ユーザー情報取得エラー"])
                return nil
            }
            if beforeBalance + amount > totalBalanceLimit {
                errorPtr?.pointee = NSError(domain: "ChargeView", code: 2, userInfo: [NSLocalizedDescriptionKey: "残高は10万円以内にしてください"])
                return nil
            }
            txn.updateData(["balance": FieldValue.increment(amount)], forDocument: userRef)
            txn.setData(transactionData, forDocument: txnRef)
            return nil
        }) { (_, error) in
            DispatchQueue.main.async {
                self.isProcessing = false
                if let error = error {
                    self.showError(with: error.localizedDescription)
                } else {
                    self.fetchUserData()
                    self.showSuccessScreen = true
                    self.chargeAmount = ""
                }
            }
        }
    }

    private func showError(with message: String) {
        errorMessage = message
        showError = true
    }

    private static let numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    func formattedAmount(_ amount: String) -> String {
        if let amountDouble = Double(amount) {
            return ChargeView.numberFormatter.string(from: NSNumber(value: amountDouble)) ?? amount
        }
        return amount
    }
    
    private func formatDisplayKey(_ key: String) -> String {
        if let number = Int(key), key.count >= 4 {
            return ChargeView.numberFormatter.string(from: NSNumber(value: number)) ?? key
        }
        return key
    }
}

extension Color {
    static var myDynamicText: Color {
        Color(UIColor { traitCollection in
            return traitCollection.userInterfaceStyle == .dark ? .white : .black
        })
    }
}

struct ChargeMethodSelectionView: View {
    let chargeAmount: String
    let onPerformCharge: () -> Void
    let onSelectCash: () -> Void
    let onSelectPrepaid: () -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 32) {
            Text("チャージ方法を選択")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.top, 40)
            Text("チャージ金額: ¥\(chargeAmount)")
                .font(.title2)

            VStack(spacing: 20) {
                Button(action: { onSelectCash() }) {
                    HStack(spacing: 16) {
                        Image(systemName: "qrcode.viewfinder")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                            .foregroundColor(.white)
                        Text("現金（窓口でチャージ）")
                            .foregroundColor(.white)
                            .font(.headline)
                        Spacer()
                    }
                    .padding()
                    .frame(height: 90)
                    .background(Color.blue)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { onSelectPrepaid() }) {
                    HStack(spacing: 16) {
                        Image(systemName: "giftcard")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                            .foregroundColor(.white)
                        Text("プリペイドコード")
                            .foregroundColor(.white)
                            .font(.headline)
                        Spacer()
                    }
                    .padding()
                    .frame(height: 90)
                    .background(Color.green)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: { onPerformCharge() }) {
                    HStack(spacing: 16) {
                        Image(systemName: "wrench.and.screwdriver")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 40, height: 40)
                            .foregroundColor(.white)
                        Text("デモチャージ")
                            .foregroundColor(.white)
                            .font(.headline)
                        Spacer()
                    }
                    .padding()
                    .frame(height: 90)
                    .background(Color.gray)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.1), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 20)
            Spacer()
        }
        .navigationTitle("チャージ方法")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ChargeSuccessView: View {
    let amount: String
    @Binding var isPresented: Bool

    var body: some View {
        VStack(spacing: 40) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 150, height: 150)
                .foregroundColor(.green)
            Text("チャージ完了")
                .font(.largeTitle)
                .fontWeight(.bold)
            Text("¥\(amount) チャージが完了しました。")
                .font(.title2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            
            // New ad-like banner area
            VStack {
                Text("広告スペース（サンプル）")
                    .font(.headline)
                    .foregroundColor(.secondary)
            }
            .frame(height: 80)
            .frame(maxWidth: .infinity)
            .background(Color(UIColor.secondarySystemBackground))
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
            .padding(.horizontal, 30)
            
            Spacer()
            Button(action: {
                isPresented = false
            }) {
                Text("閉じる")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(12)
                    .padding(.horizontal, 40)
            }
            Spacer()
        }
    }
}

struct CashQRCodeView: View {
    var body: some View {
        VStack {
            Text("あなたのQRコード")
                .font(.title)
                .padding(.top, 40)
            Spacer()
            Image(systemName: "qrcode")
                .resizable()
                .scaledToFit()
                .frame(width: 200, height: 200)
                .padding()
            Text("このQRコードをスタッフに提示してください")
                .font(.headline)
                .padding()
            Spacer()
        }
    }
}

struct PrepaidCodeChargeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var code: String = ""
    @State private var isProcessing = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showSuccess = false
    let onSuccess: (Int) -> Void

    var body: some View {
        VStack(spacing: 40) {
            Text("プリペイドコードを入力")
                .font(.largeTitle)
                .fontWeight(.bold)
                .padding(.top, 40)

            TextField("16桁英数字コード", text: $code)
                .textInputAutocapitalization(.characters)
                .disableAutocorrection(true)
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(12)
                .multilineTextAlignment(.center)
                .font(.title2.monospacedDigit())
                .frame(width: 280)

            Button(action: { performPrepaidCharge() }) {
                if isProcessing {
                    ProgressView()
                } else {
                    Text("チャージ")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(code.count == 16 ? Color.blue : Color.gray.opacity(0.3))
                        .foregroundColor(.white)
                        .cornerRadius(12)
                }
            }
            .disabled(isProcessing || code.count != 16)
            .frame(width: 220)
            Spacer()
        }
        .alert(isPresented: $showError) {
            Alert(title: Text("プリペイドコードエラー"), message: Text(errorMessage), dismissButton: .default(Text("OK")))
        }
    }
    
    func performPrepaidCharge() {
        guard !code.isEmpty else { return }
        isProcessing = true
        
        let db = Firestore.firestore()
        let codeRef = db.collection("prepaidCodes").document(code)
        
        codeRef.getDocument { snapshot, error in
            DispatchQueue.main.async {
                if let error = error {
                    self.errorMessage = "エラーが発生しました: \(error.localizedDescription)"
                    self.showError = true
                    self.isProcessing = false
                    return
                }
                guard let data = snapshot?.data() else {
                    self.errorMessage = "コードが存在しません。"
                    self.showError = true
                    self.isProcessing = false
                    return
                }
                let used = data["used"] as? Bool ?? false
                guard !used else {
                    self.errorMessage = "このコードは既に使用されています。"
                    self.showError = true
                    self.isProcessing = false
                    return
                }
                guard let amount = data["amount"] as? Int, amount > 0 else {
                    self.errorMessage = "無効なコード情報です。"
                    self.showError = true
                    self.isProcessing = false
                    return
                }
                guard let uid = Auth.auth().currentUser?.uid else {
                    self.errorMessage = "ログイン状態を確認してください。"
                    self.showError = true
                    self.isProcessing = false
                    return
                }
                
                let userRef = db.collection("users").document(uid)
                
                db.runTransaction({ txn, errPtr in
                    // Get current user balance for validation if you want (optional)
                    if let userDoc = try? txn.getDocument(userRef), let beforeBalance = userDoc.data()?["balance"] as? Double {
                        if beforeBalance + Double(amount) > 100_000 {
                            errPtr?.pointee = NSError(domain: "PrepaidCodeCharge", code: 1, userInfo: [NSLocalizedDescriptionKey: "残高は10万円以内にしてください"])
                            return nil
                        }
                    }
                    // Update user balance
                    txn.updateData(["balance": FieldValue.increment(Double(amount))], forDocument: userRef)
                    // Mark code as used
                    txn.updateData([
                        "used": true,
                        "usedBy": uid,
                        "usedAt": FieldValue.serverTimestamp()
                    ], forDocument: codeRef)
                    return nil
                }, completion: { (_, txnError) in
                    DispatchQueue.main.async {
                        self.isProcessing = false
                        if let txnError = txnError {
                            self.errorMessage = txnError.localizedDescription
                            self.showError = true
                        } else {
                            self.onSuccess(amount)
                        }
                    }
                })
            }
        }
    }
}
