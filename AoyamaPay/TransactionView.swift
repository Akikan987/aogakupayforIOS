import SwiftUI
import FirebaseFirestore
import FirebaseAuth

struct TransactionView: View {
    @State private var recipientID: String = ""
    @State private var initialRecipientName: String = ""
    
    init(recipientID: String, recipientName: String = "") {
        _recipientID = State(initialValue: recipientID)
        _initialRecipientName = State(initialValue: recipientName)
        print("💡 TransactionView init: recipientID = \(recipientID), recipientName = \(recipientName)")
    }
    
    @State private var amountText: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var recipientName: String? = nil
    @State private var isPaying: Bool = false
    @State private var paymentSuccess: Bool = false
    @State private var senderBalance: Double = 0.0
    
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        VStack(spacing: 28) {
            if paymentSuccess {
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.circle.fill")
                        .resizable()
                        .frame(width: 64, height: 64)
                        .foregroundColor(.green)
                    Text("支払いが完了しました！")
                        .font(.title2).bold()
                    if let name = recipientName {
                        Text("送金先: \(name)")
                            .foregroundColor(.secondary)
                    }
                    Button("完了") { presentationMode.wrappedValue.dismiss() }
                        .font(.headline)
                        .padding(.top, 12)
                }
            } else {
                VStack(spacing: 6) {
                    if let name = recipientName {
                        Text("送金先: \(name)")
                            .font(.headline)
                    } else {
                        ProgressView("送金先情報を取得中...")
                            .padding(.top, 16)
                    }
                    Text("ID: \(recipientID)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                TextField("金額を入力", text: $amountText)
                    .keyboardType(.numberPad)
                    .font(.title)
                    .multilineTextAlignment(.center)
                    .padding()
                    .background(Color(.secondarySystemBackground).opacity(0.9))
                    .cornerRadius(14)
                    .disabled(isLoading || recipientName == nil || isPaying)
                if let error = errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                HStack {
                    Text("あなたの残高: ¥\(formattedAmount(senderBalance))")
                        .font(.footnote)
                    Spacer()
                }
                .padding(.horizontal)
                Button(action: pay) {
                    if isPaying {
                        ProgressView()
                    } else {
                        Text("支払う")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Color.accentColor)
                            .foregroundColor(.white)
                            .cornerRadius(16)
                    }
                }
                .disabled(isPaying || recipientName == nil || !isAmountValid)
                .padding(.top, 10)
            }
        }
        .padding(32)
        .onAppear(perform: fetchRecipientNameAndBalance)
    }
    
    private var isAmountValid: Bool {
        // 金額が正の整数かつ残高以内かをチェック
        if let amount = Int(amountText), amount > 0, Double(amount) <= senderBalance {
            return true
        }
        return false
    }
    
    private func fetchRecipientNameAndBalance() {
        isLoading = true
        errorMessage = nil
        let db = Firestore.firestore()
        // 送金先ユーザ情報を取得（nicknameまたはstoreName）
        db.collection("users").document(recipientID).getDocument { snap, err in
            if let d = snap?.data() {
                if let name = d["nickname"] as? String, !name.isEmpty {
                    recipientName = name
                } else if let storeName = d["storeName"] as? String, !storeName.isEmpty {
                    recipientName = storeName
                } else {
                    recipientName = nil
                }
            } else {
                recipientName = nil
            }
            isLoading = false
        }
        // 送信者の残高はFirestoreのusersコレクションのbalanceフィールドを参照する仕様
        if let senderID = Auth.auth().currentUser?.uid {
            db.collection("users").document(senderID).getDocument { snap, err in
                if let d = snap?.data(), let balance = d["balance"] as? Double {
                    senderBalance = balance
                } else {
                    senderBalance = 0.0
                }
            }
        }
    }
    
    private func pay() {
        // 入力金額の妥当性チェック強化
        guard let amount = Int(amountText), amount > 0 else {
            errorMessage = "有効な金額を入力してください"
            return
        }
        guard Double(amount) <= senderBalance else {
            errorMessage = "残高が足りません"
            return
        }
        guard let senderID = Auth.auth().currentUser?.uid else {
            errorMessage = "ログイン状態を確認してください"
            return
        }
        guard let recipientName = recipientName else {
            errorMessage = "送金先情報が必要です"
            return
        }
        isPaying = true
        errorMessage = nil
        
        let db = Firestore.firestore()
        let senderRef = db.collection("users").document(senderID)
        let recipientRef = db.collection("users").document(recipientID)
        let now = Date()
        let formatter = ISO8601DateFormatter()
        let nowStr = formatter.string(from: now) // ISO8601形式で日時を保存
        
        // FirestoreのrunTransaction内はthrow/tryを使わず、エラーはerrorPtr?.pointee = ...; return nilで返すパターンに修正
        db.runTransaction({ txn, errorPtr in
            guard let senderDoc = try? txn.getDocument(senderRef),
                  let _ = try? txn.getDocument(recipientRef),
                  let senderBal = senderDoc["balance"] as? Double else {
                errorPtr?.pointee = NSError(domain: "", code: 1, userInfo: [NSLocalizedDescriptionKey: "送信者の残高が取得できません"])
                return nil
            }
            if Double(amount) > senderBal {
                errorPtr?.pointee = NSError(domain: "", code: 2, userInfo: [NSLocalizedDescriptionKey: "残高が足りません"])
                return nil
            }
            // atomicにbalanceを更新（送信者は減算、受信者は加算）
            txn.updateData(["balance": FieldValue.increment(Double(-amount))], forDocument: senderRef)
            txn.updateData(["balance": FieldValue.increment(Double(amount))], forDocument: recipientRef)
            
            // 取引履歴を双方のtransactionsサブコレクションに記録
            let senderTx: [String:Any] = [
                "title": "送金",
                "subtitle": recipientName,
                "amount": -amount, // 送信はマイナス金額で記録
                "date": nowStr,
                "note": NSNull(),
                "refunded": false,
                "otherID": recipientID
            ]
            let recipientTx: [String:Any] = [
                "title": "受け取り",
                "subtitle": "送信元: \(senderID)",
                "amount": amount,  // 受け取りはプラス金額
                "date": nowStr,
                "note": NSNull(),
                "refunded": false,
                "otherID": senderID
            ]
            txn.setData(senderTx, forDocument: senderRef.collection("transactions").document())
            txn.setData(recipientTx, forDocument: recipientRef.collection("transactions").document())
            return nil
        }) { _, err in
            DispatchQueue.main.async {
                isPaying = false
                if let err = err {
                    errorMessage = err.localizedDescription
                } else {
                    paymentSuccess = true
                }
            }
        }
    }
    
    private func formattedAmount(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: amount)) ?? "0"
    }
}
