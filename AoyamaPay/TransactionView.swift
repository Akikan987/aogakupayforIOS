import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import FirebaseFunctions
import Foundation

struct TransactionView: View {
    @State private var recipientID: String = ""
    @State private var initialRecipientName: String = ""
    
    // 以下、Cloud FunctionsのfindUser（userID→uid, nickname, storeName変換）API利用イメージ
    // let functions = Functions.functions(region: "asia-northeast1")
    // functions.httpsCallable("findUser").call(["userID": someUserID]) { result, error in
    //     if let data = result?.data as? [String: Any] {
    //         let uid = data["uid"] as? String
    //         let nickname = data["nickname"] as? String
    //         let storeName = data["storeName"] as? String
    //         // ここで受け取った値を使う
    //     }
    // }
    
    let onComplete: () -> Void
    
    init(recipientID: String, recipientName: String = "", onComplete: @escaping () -> Void = {}) {
        _recipientID = State(initialValue: recipientID)
        _initialRecipientName = State(initialValue: recipientName)
        self.onComplete = onComplete
        print("💡 TransactionView init: recipientID = \(recipientID), recipientName = \(recipientName)")
    }
    
    @State private var amountText: String = ""
    @State private var memoText: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var recipientName: String? = nil
    @State private var actualRecipientUID: String? = nil
    @State private var isPaying: Bool = false
    @State private var senderBalance: Double = 0.0

    @State private var isFavorite: Bool = false
    @State private var isProcessingFavorite: Bool = false
    @State private var favoriteError: String? = nil
    
    @State private var navigateToRoot: Bool = false
    @State private var lastTransactionId: String? = nil
    @State private var lastNote: String? = nil
    
    @Environment(\.presentationMode) var presentationMode
    private let sendLimit: Int = 50_000

    private func isUIDFormat(_ value: String) -> Bool {
        // UID: 28 chars, [A-Za-z0-9_-]
        let pattern = "^[A-Za-z0-9_-]{28}$"
        return (value.range(of: pattern, options: .regularExpression) != nil)
    }

    private func normalizeUserIDInput(_ raw: String) -> String {
        // Trim whitespaces/newlines and convert full-width to half-width where possible
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let half = trimmed.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? trimmed
        return half
    }
    
    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if let name = recipientName {
                        Text("送金先: \(name)")
                            .font(.headline)
                    } else {
                        Text("送金先: \(recipientID)")
                            .font(.headline)
                    }
                    Text("ID: \(actualRecipientUID ?? recipientID)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                // 金額入力（カンマ区切りはリアルタイムに行わず、入力は数字のみ許可）
                TextField("送金金額を入力してください", text: $amountText)
                    .keyboardType(.numberPad)
                    .font(.title2)
                    .padding(10)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.4)))
                    .onChange(of: amountText) { newValue in
                        // 数字以外を除去
                        let filtered = newValue.filter { "0123456789".contains($0) }
                        if filtered != newValue {
                            amountText = filtered
                        }
                    }
                    .disabled(isLoading || recipientName == nil || isPaying)
                
                // メモ入力欄
                TextField("メモ (任意)", text: $memoText)
                    .font(.body)
                    .padding(10)
                    .background(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.4))
                    )
                    .disabled(isLoading || recipientName == nil || isPaying)
                HStack {
                    Spacer()
                    Text("\(min(memoText.count, 140))/140")
                        .font(.caption)
                        .foregroundColor(memoText.count > 140 ? .red : .secondary)
                }
                
                if let error = errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                
                HStack {
                    Text("あなたの残高: ¥\(formattedAmount(senderBalance))")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                
                if isPaying {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("送金中...")
                            .foregroundColor(.gray)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)
                } else {
                    Button(action: pay) {
                        Text("支払う")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(isAmountValid ? Color.accentColor : Color.gray.opacity(0.5))
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .disabled(!isAmountValid || recipientName == nil || isPaying)
                    .padding(.vertical, 4)
                }
                
                Button(action: toggleFavorite) {
                    HStack(spacing: 8) {
                        Image(systemName: isFavorite ? "star.fill" : "star")
                            .foregroundColor(isFavorite ? .yellow : .gray)
                        Text(isFavorite ? "お気に入りから削除" : "お気に入りに追加")
                            .foregroundColor(.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(Color(UIColor.systemGray5))
                    .cornerRadius(10)
                }
                .disabled(isProcessingFavorite)
            }
            .padding(24)
            Spacer()
        }
        .padding()
        .onAppear(perform: fetchRecipientInfoAndBalance)
        .navigationBarTitle("送金", displayMode: .inline)
        .navigationBarBackButtonHidden(false)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: {
                    onComplete()
                    presentationMode.wrappedValue.dismiss()
                }) {
                    Image(systemName: "chevron.left")
                        .foregroundColor(.blue)
                }
            }
        }
        .alert(isPresented: Binding(get: { favoriteError != nil }, set: { _ in favoriteError = nil })) {
            Alert(title: Text("エラー"), message: Text(favoriteError ?? ""), dismissButton: .default(Text("OK")))
        }
        .navigationDestination(isPresented: $navigateToRoot) {
            TransactionSuccessView(
                amount: Double(amountText) ?? 0,
                recipient: recipientName ?? (initialRecipientName.isEmpty ? recipientID : initialRecipientName),
                transactionId: lastTransactionId,
                note: memoText.isEmpty ? nil : memoText,
                navigateToRoot: $navigateToRoot
            )
        }
    }
    
    private var isAmountValid: Bool {
        if let amount = Int(amountText), amount > 0, amount <= sendLimit, Double(amount) <= senderBalance {
            return true
        }
        return false
    }
    
    private func fetchRecipientInfoAndBalance() {
        isLoading = true
        errorMessage = nil
        
        // Auth guard: avoid calling Cloud Functions when unauthenticated
        guard Auth.auth().currentUser != nil else {
            self.isLoading = false
            self.errorMessage = "ログインが必要です。再度ログインしてからお試しください。"
            return
        }

        Task {
            // Normalize the incoming identifier once
            let input = normalizeUserIDInput(recipientID)
            print("[TransactionView] Start resolve recipient. input=\(input)")
            do {
                if isUIDFormat(input) {
                    // If input looks like UID, fetch directly by UID
                    if let user = try await Function.fetchUser(uid: input) {
                        print("[TransactionView] Resolved by UID successfully")
                        await MainActor.run {
                            self.actualRecipientUID = user.uid
                            if let nick = user.nickname, !nick.isEmpty {
                                self.recipientName = nick
                            } else if let store = user.storeName, !store.isEmpty {
                                self.recipientName = store
                            } else {
                                // Fallback to userID for display if nickname/storeName not set
                                self.recipientName = user.userID
                            }
                        }
                    } else {
                        await MainActor.run {
                            self.errorMessage = "送金先ユーザーが見つかりません。"
                            self.recipientName = nil
                            self.actualRecipientUID = nil
                        }
                    }
                } else {
                    // Treat as userID: lowercased lookup via Cloud Function
                    let normalizedUserID = input
                    let userInfo = try await Function.findUser(userID: normalizedUserID)
                    print("[TransactionView] Resolved by userID successfully: uid=\(userInfo.uid)")
                    await MainActor.run {
                        self.actualRecipientUID = userInfo.uid
                        self.recipientName = (userInfo.nickname?.isEmpty == false)
                            ? userInfo.nickname
                            : (userInfo.storeName?.isEmpty == false ? userInfo.storeName : userInfo.userID)
                    }
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = ErrorMapper.userMessage(from: error)
                    self.recipientName = nil
                    self.actualRecipientUID = nil
                }
            }

            print("[TransactionView] Start load balance...")
            // 残高取得もFunction.swiftのstaticメソッド呼び出しに変更
            if let senderID = Auth.auth().currentUser?.uid {
                do {
                    let balance = try await Function.getBalance(uid: senderID)
                    print("[TransactionView] Balance loaded: \(balance)")
                    await MainActor.run { self.senderBalance = balance }
                } catch {
                    await MainActor.run { self.senderBalance = 0.0 }
                }
            }
            await MainActor.run { self.isLoading = false; self.fetchFavoriteStatus() }
        }
    }
    
    private func fetchFavoriteStatus() {
        guard let myUID = Auth.auth().currentUser?.uid else {
            // ログインしてなければお気に入り扱いなし
            isFavorite = false
            return
        }
        let targetUID = actualRecipientUID ?? recipientID
        
        Task {
            do {
                let favorites = try await Function.getFavorites(for: myUID)
                await MainActor.run {
                    self.isFavorite = favorites.contains(where: { $0.userID == targetUID })
                }
            } catch {
                // Firestore通信エラー時にお気に入り状態を正しく取得できなかった場合のメッセージは表示しないが、状態はfalseに
                await MainActor.run {
                    self.isFavorite = false
                }
            }
        }
    }
    
    private func toggleFavorite() {
        guard let myUID = Auth.auth().currentUser?.uid else {
            favoriteError = "ログイン状態を確認してください。再度ログインしてからお試しください。"
            return
        }
        guard !isProcessingFavorite else {
            return
        }
        isProcessingFavorite = true
        favoriteError = nil
        let targetUID = actualRecipientUID ?? recipientID
        
        Task {
            do {
                if !isFavorite {
                    try await Function.addFavorite(myUID: myUID, targetUID: targetUID, nickname: recipientName)
                    await MainActor.run {
                        self.isFavorite = true
                    }
                } else {
                    try await Function.removeFavorite(myUID: myUID, targetUID: targetUID)
                    await MainActor.run {
                        self.isFavorite = false
                    }
                }
            } catch {
                await MainActor.run {
                    favoriteError = isFavorite
                        ? "お気に入りの削除に失敗しました。通信環境をご確認の上、再度お試しください。"
                        : "お気に入りの追加に失敗しました。通信環境をご確認の上、再度お試しください。"
                }
            }
            await MainActor.run {
                isProcessingFavorite = false
            }
        }
    }
    
    private func pay() {
        guard !isPaying else { return }
        guard let amount = Int(amountText), amount > 0 else {
            errorMessage = "有効な送金金額を入力してください。半角数字で正しい金額を入力してください。"
            return
        }
        if amount > sendLimit {
            errorMessage = "1回の送金上限は¥50,000です。"
            return
        }
        guard Double(amount) <= senderBalance else {
            errorMessage = "残高が不足しています。チャージまたは入金を行ってから再度お試しください。"
            return
        }
        guard let senderID = Auth.auth().currentUser?.uid else {
            errorMessage = "ログイン状態を確認してください。再度ログインしてからお試しください。"
            return
        }
        guard let _ = recipientName else {
            errorMessage = "送金先情報が取得できません。再度やり直してください。"
            return
        }
        guard let actualUID = actualRecipientUID else {
            errorMessage = "送金先のユーザーIDが取得できません。通信環境をご確認の上、再度お試しください。"
            return
        }
        if actualUID == senderID {
            errorMessage = "自分自身へは送金できません。"
            return
        }
        if memoText.count > 140 {
            errorMessage = "メモは140文字以内で入力してください。"
            return
        }
        isPaying = true
        errorMessage = nil

        let requestId = UUID().uuidString
        Task {
            do {
                let txResult = try await Function.processPurchase(
                    merchantUid: actualUID,
                    amount: amount,
                    note: memoText.isEmpty ? nil : memoText,
                    requestId: requestId
                )
                await MainActor.run {
                    self.lastTransactionId = txResult.transactionId
                    self.lastNote = memoText.isEmpty ? nil : memoText
                    self.isPaying = false
                    self.navigateToRoot = true
                }
            } catch {
                await MainActor.run {
                    self.isPaying = false
                    self.errorMessage = ErrorMapper.userMessage(from: error)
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

