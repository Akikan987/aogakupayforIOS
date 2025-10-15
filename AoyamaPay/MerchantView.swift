import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import MessageUI
import Foundation

// --- Move these types and Views to file top ---

struct MerchantPendingSettlement: Identifiable {
    enum Method: String, Codable, CaseIterable {
        case bankTransfer = "振込"
        case cash = "現金"
        case qr = "QRコード"
    }
    let id = UUID()
    let receiptNumber: String
    let method: Method
    let amount: Int
    let qrUID: String?
}

extension MerchantPendingSettlement.Method {
    static func fromFirestoreValue(_ value: Any?) -> MerchantPendingSettlement.Method? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        switch s {
        case "bankTransfer", "振込":
            return .bankTransfer
        case "cash", "現金":
            return .cash
        case "qr", "qrCode", "QR", "QRコード":
            return .qr
        default:
            return nil
        }
    }
}

struct SettlementCompletionData: Identifiable {
    let id = UUID()
    let message: String
}

struct SettlementRequestSheet: View {
    let totalAmount: Int
    @Binding var isPresented: Bool
    let onComplete: (SettlementCompletionData) -> Void
    
    @State private var selectedMethod: MerchantPendingSettlement.Method = .bankTransfer
    @State private var inputAmount: String = ""
    @State private var isLoading = false
    @State private var alertMessage: String? = nil
    @Environment(\.dismiss) private var dismiss
    
    private var alertPresentedBinding: Binding<Bool> {
        Binding(
            get: { alertMessage != nil },
            set: { newValue in if !newValue { alertMessage = nil } }
        )
    }
    
    @ViewBuilder
    private var loadingOverlay: some View {
        if isLoading {
            ProgressView()
                .progressViewStyle(.circular)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.ultraThinMaterial)
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("精算方法")) {
                    Picker("方法", selection: $selectedMethod) {
                        ForEach(MerchantPendingSettlement.Method.allCases, id: \.self) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section(header: Text("精算金額")) {
                    TextField("金額を入力", text: $inputAmount)
                        .keyboardType(.numberPad)
                }
                if let alertMessage {
                    Section {
                        Text(alertMessage)
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("売上金精算依頼")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        isPresented = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("送信") {
                        submitRequest()
                    }
                    .disabled(isLoading)
                }
            }
            .alert("エラー", isPresented: alertPresentedBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .overlay(loadingOverlay)
        }
    }
    
    private func submitRequest() {
        guard let amount = Int(inputAmount), amount > 0 else {
            alertMessage = "有効な金額を入力してください。"
            return
        }
        if amount > totalAmount {
            alertMessage = "金額が総売上金額を超えています。"
            return
        }
        isLoading = true
        // Here you would call your backend or Firebase Function to submit the request
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            isLoading = false
            let completionData = SettlementCompletionData(message: "精算依頼が送信されました。")
            onComplete(completionData)
            isPresented = false
        }
    }
}

struct SettlementCompletionSheet: View {
    let completionData: SettlementCompletionData
    @Binding var isPresented: Bool
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text(completionData.message)
                    .font(.title2)
                    .multilineTextAlignment(.center)
                    .padding()
                Button("閉じる") {
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .navigationTitle("精算完了")
        }
    }
}

struct SettlementQRSheet: View {
    let uid: String
    @Binding var isPresented: Bool
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("精算用QRコード")
                    .font(.title)
                Image(uiImage: QRCodeGenerator.generateQRCode(from: uid, isDarkMode: false))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 250, height: 250)
                    .padding()
                Button("閉じる") {
                    isPresented = false
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
            .navigationTitle("QRコード")
        }
    }
}

struct EnlargedQRWindow: View {
    let qrString: String
    let onClose: () -> Void
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }
            VStack(spacing: 16) {
                Image(uiImage: QRCodeGenerator.generateQRCode(from: qrString, isDarkMode: false))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 300, height: 300)
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(radius: 10)
                Button("閉じる") {
                    onClose()
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
            }
            .padding()
        }
    }
}

struct MerchantSettlementHistoryView: View {
    let pendingSettlements: [MerchantPendingSettlement]
    
    var body: some View {
        NavigationStack {
            List(pendingSettlements) { settlement in
                VStack(alignment: .leading, spacing: 4) {
                    Text("領収番号: \(settlement.receiptNumber)")
                        .font(.headline)
                    Text("方法: \(settlement.method.rawValue)")
                    Text("金額: \(settlement.amount) 円")
                    if let qrUID = settlement.qrUID {
                        Text("QR UID: \(qrUID)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            .navigationTitle("売上金精算履歴")
        }
    }
}

// --- MerchantView and others remain as is, except the requested fix in fetchPendingSettlements ---

struct MerchantView: View {
    // MARK: - ModalType Enum
    enum ModalType: Identifiable {
        case charge
        var id: String { "charge" }
    }
    
    // MARK: - State
    @State private var transactions: [AppTransaction] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var activeModal: ModalType?
    @State private var alertMessage = ""
    @State private var isShowingAlert = false
    @State private var isSettlementAlertPresented = false
    
    @State private var isEnlargedQRPresented = false
    @State private var enlargedQRString: String? = nil
    
    // Settlement sheet states
    @State private var isSettlementSheetPresented = false
    @State private var settlementCompletedData: SettlementCompletionData? = nil
    
    // Pending settlement requests list
    @State private var pendingSettlements: [MerchantPendingSettlement] = []
    @State private var isShowingSettlementQRSheet = false
    @State private var selectedSettlementQRUID: String? = nil
    
    @State private var showSettlementHistory: Bool = false // added state for settlement history sheet
    
    // New states for transaction history sheet and detail sheet
    @State private var showTransactionHistorySheet = false
    @State private var selectedTransaction: AppTransaction? = nil
    
    // MARK: - Environment
    @Environment(\.colorScheme) private var colorScheme
    
    // Computed Bindings to reduce type-check complexity
    private var chargePresentedBinding: Binding<Bool> {
        Binding(
            get: { activeModal == .charge },
            set: { newValue in if !newValue { activeModal = nil } }
        )
    }
    private var settlementCompletedPresentedBinding: Binding<Bool> {
        Binding(
            get: { settlementCompletedData != nil },
            set: { newValue in if !newValue { settlementCompletedData = nil } }
        )
    }
    
    private var transactionHistorySheetContent: some View {
        TransactionHistorySheetContainerView(
            transactions: transactions,
            onSelect: { transaction in
                selectedTransaction = transaction
            },
            numberFormatter: FinanceFormatting.yenCurrency
        )
        .presentationDetents([.fraction(0.18), .medium, .large])
        .presentationDragIndicator(.visible)
    }
    
    // MARK: - Properties
    private let db = Firestore.firestore()
    let user: AppUser?
    @Binding var showQRScanner: Bool
    
    // MARK: - Computed
    private var totalReceivedAmount: Int {
        let filteredTransactions: [AppTransaction] = transactions.filter { (t: AppTransaction) -> Bool in
            !(t.isRefunded ?? false)
        }
        let amounts: [Int] = filteredTransactions.compactMap { (t: AppTransaction) -> Int? in
            FinanceFormatting.parseYenAmountInt(t.amount)
        }
        var total: Int = 0
        for amount in amounts {
            total += amount
        }
        return total
    }
    
    // MARK: - Init
    init(user: AppUser?, showQRScanner: Binding<Bool>) {
        self.user = user
        self._showQRScanner = showQRScanner
    }
    
    // MARK: - Body
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    userSection
                }
                .padding(.vertical, 20)
                .frame(maxWidth: 600)
                .padding(.horizontal)
                .padding(.bottom, 300) // 下部の余白確保（履歴シート削除後も残しておく）
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("青学ペイ for 加盟店")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(destination: SettingsView()) {
                        Image(systemName: "gearshape.fill")
                            .imageScale(.large)
                            .foregroundColor(.accentColor)
                    }
                    .accessibilityLabel("設定")
                }
            }
            .sheet(isPresented: $showTransactionHistorySheet) {
                transactionHistorySheetContent
            }
            // Active Modals
            .sheet(item: $activeModal) { modal in
                switch modal {
                case .charge:
                    ChargeView(isPresented: chargePresentedBinding)
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRScannerView { _ in
                    showQRScanner = false
                }
            }
            // Settlement sheets
            .fullScreenCover(isPresented: $isSettlementSheetPresented) {
                SettlementRequestSheet(
                    totalAmount: totalReceivedAmount,
                    isPresented: $isSettlementSheetPresented,
                    onComplete: { completionData in
                        settlementCompletedData = completionData
                    }
                )
            }
            .fullScreenCover(item: $settlementCompletedData) { data in
                SettlementCompletionSheet(
                    completionData: data,
                    isPresented: settlementCompletedPresentedBinding
                )
            }
            .sheet(isPresented: $isShowingSettlementQRSheet, onDismiss: {
                selectedSettlementQRUID = nil
            }) {
                if let uid = selectedSettlementQRUID {
                    SettlementQRSheet(uid: uid, isPresented: $isShowingSettlementQRSheet)
                }
            }
            // Settlement history sheet
            .sheet(isPresented: $showSettlementHistory) {
                MerchantSettlementHistoryView(pendingSettlements: pendingSettlements)
            }
            // Error alert
            .alert("エラー", isPresented: $isShowingAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            // Settlement request accepted alert
            .alert("精算依頼", isPresented: $isSettlementAlertPresented) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("精算依頼を受付けました。")
            }
            // On appear
            .onAppear(perform: handleOnAppear)
            // Enlarged QR overlay
            .overlay(enlargedQROverlay)
            // Transaction detail sheet for any iOS with selectedTransaction binding
            .sheet(item: $selectedTransaction) { transaction in
                MerchantTransactionDetailSheet(transaction: transaction)
                    .interactiveDismissDisabled()
            }
        }
    }
    
    // MARK: - Refactored Subviews

    // Main section that switches content based on login state
    @ViewBuilder
    private var userSection: some View {
        if let user {
            StoreInfoCardView(user: user, totalReceivedAmount: totalReceivedAmount, colorScheme: colorScheme) { uid in
                enlargedQRString = uid
                isEnlargedQRPresented = true
            }
            OperationCardView(colorScheme: colorScheme, showQRScanner: $showQRScanner, activeModal: $activeModal)
            SettlementActionsCardView(colorScheme: colorScheme, showSettlementHistory: $showSettlementHistory, isSettlementSheetPresented: $isSettlementSheetPresented)
        } else {
            notLoggedInCard
        }
    }
    
    // Extracted overlay content to simplify type-checking
    @ViewBuilder
    private var enlargedQROverlay: some View {
        if isEnlargedQRPresented, let qr = enlargedQRString {
            EnlargedQRWindow(qrString: qr) {
                isEnlargedQRPresented = false
                enlargedQRString = nil
            }
        }
    }
    
    @ViewBuilder
    private var notLoggedInCard: some View {
        VStack {
            Text("ログインしていません。")
                .foregroundColor(.red)
                .padding()
        }
        .frame(maxWidth: 600)
        .padding()
        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
        .cornerRadius(18)
        .shadow(radius: 8)
    }
    
    // MARK: - Data
    
    private func handleOnAppear() {
        fetchReceiveTransactions()
        fetchPendingSettlements()
        showTransactionHistorySheet = true
    }
    
    private func fetchReceiveTransactions() {
        guard let uid = Auth.auth().currentUser?.uid else {
            errorMessage = "ログインしていません。"
            transactions = []
            return
        }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                let results = try await Function.fetchMerchantSales(for: uid, limit: 20)
                await MainActor.run {
                    self.transactions = results
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    let message = ErrorMapper.userMessage(from: error)
                    self.errorMessage = message
                    self.alertMessage = message
                    self.transactions = []
                    self.isShowingAlert = true
                }
            }
        }
    }
    
    private func fetchPendingSettlements() {
        // Firestoreから pending の精算依頼を取得
        guard Auth.auth().currentUser?.uid != nil else {
            // 未ログイン時は空にする
            self.pendingSettlements = []
            return
        }

        db.collection("settlementRequests")
            .whereField("status", isEqualTo: "pending")
            .getDocuments { snapshot, error in
                if let error = error {
                    DispatchQueue.main.async {
                        let message = ErrorMapper.userMessage(from: error)
                        self.alertMessage = message
                        self.isShowingAlert = true
                        self.pendingSettlements = []
                    }
                    return
                }

                let settlements: [MerchantPendingSettlement] = snapshot?.documents.compactMap { doc in
                    let data = doc.data()
                    let receiptNumber: String = (data["receiptNumber"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? doc.documentID

                    // method は日本語/英語どちらでも解釈できるようにする
                    let method: MerchantPendingSettlement.Method = MerchantPendingSettlement.Method.fromFirestoreValue(data["method"]) ?? .bankTransfer

                    // amount は Int/Double/NSNumber/String どれでも安全に解釈
                    let amount: Int = {
                        if let i = data["amount"] as? Int { return i }
                        if let d = data["amount"] as? Double { return Int(d) }
                        if let n = data["amount"] as? NSNumber { return n.intValue }
                        if let s = data["amount"] as? String, let v = Int(s) { return v }
                        return 0
                    }()

                    // キー表記ゆれ対策
                    let qrUID: String? = (data["qrUID"] as? String) ?? (data["qrUid"] as? String)

                    return MerchantPendingSettlement(
                        receiptNumber: receiptNumber,
                        method: method,
                        amount: amount,
                        qrUID: qrUID
                    )
                } ?? []

                DispatchQueue.main.async {
                    self.pendingSettlements = settlements
                }
            }
    }
    
    private func refundTransaction(_ transaction: AppTransaction) {
        alertMessage = "返金処理を実行しました（仮実装）"
        isShowingAlert = true
        
        if let index = transactions.firstIndex(where: { $0.id == transaction.id }) {
            let updated = AppTransaction(
                id: transaction.id,
                title: transaction.title,
                subtitle: transaction.subtitle,
                amount: transaction.amount,
                date: transaction.date,
                note: transaction.note,
                counterpartyUserId: transaction.counterpartyUserId,
                counterpartyNickname: transaction.counterpartyNickname,
                counterpartyStoreName: transaction.counterpartyStoreName,
                requestId: transaction.requestId,
                senderId: transaction.senderId,
                isRefunded: true
            )
            transactions[index] = updated
        }
    }
}

// MARK: - StoreInfoCardView

private struct StoreInfoCardView: View {
    let user: AppUser
    let totalReceivedAmount: Int
    let colorScheme: ColorScheme
    let onQRTap: (String) -> Void
    
    var body: some View {
        if #available(iOS 26, *) {
            StoreInfoCardViewBody(user: user, totalReceivedAmount: totalReceivedAmount, colorScheme: colorScheme, onQRTap: onQRTap)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            StoreInfoCardViewBody(user: user, totalReceivedAmount: totalReceivedAmount, colorScheme: colorScheme, onQRTap: onQRTap)
        }
    }
}

private struct StoreInfoCardViewBody: View {
    let user: AppUser
    let totalReceivedAmount: Int
    let colorScheme: ColorScheme
    let onQRTap: (String) -> Void
    
    var body: some View {
        let isVerified: Bool = user.isVerified ?? false
        let uid: String = user.uid
        
        VStack(alignment: .leading, spacing: 12) {
            Text(user.storeName ?? "店舗名なし")
                .font(.largeTitle).bold()
                .lineLimit(1)
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(isVerified ? .green : .gray)
                Text(isVerified ? "クラブ・サークル（確認済み）" : "クラブ・サークル（確認待ち）")
                    .font(.title3.weight(.medium))
                    .foregroundColor(.secondary)
            }
            Divider()
                .background(Color(.separator))
            HStack {
                Text("取引金額")
                    .font(.headline)
                Spacer()
                Text("\(totalReceivedAmount) 円")
                    .font(.title2.weight(.semibold))
                    .foregroundColor(Color.accentColor)
            }
            if !uid.isEmpty {
                Divider()
                    .background(Color(.separator))
                MerchantQRCodeView(
                    uid: uid,
                    colorScheme: colorScheme,
                    onTap: {
                        onQRTap(uid)
                    }
                )
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
        .cornerRadius(18)
    }
}

// MARK: - MerchantQRCodeView

private struct MerchantQRCodeView: View {
    let uid: String
    let colorScheme: ColorScheme
    let onTap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            Text("店舗用QR (UID)")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .center)
            Image(uiImage: QRCodeGenerator.generateQRCode(from: uid, isDarkMode: colorScheme == .dark))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 150, height: 150)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
                .onTapGesture {
                    onTap()
                }
                .accessibilityLabel("QRコードを拡大表示")
        }
    }
}

// MARK: - OperationCardView

private struct OperationCardView: View {
    let colorScheme: ColorScheme
    @Binding var showQRScanner: Bool
    @Binding var activeModal: MerchantView.ModalType?
    
    var body: some View {
        if #available(iOS 26, *) {
            OperationCardViewBody(colorScheme: colorScheme, showQRScanner: $showQRScanner, activeModal: $activeModal)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            OperationCardViewBody(colorScheme: colorScheme, showQRScanner: $showQRScanner, activeModal: $activeModal)
        }
    }
}

private struct OperationCardViewBody: View {
    let colorScheme: ColorScheme
    @Binding var showQRScanner: Bool
    @Binding var activeModal: MerchantView.ModalType?
    
    var body: some View {
        VStack(spacing: 16) {
            Button(action: {
                showQRScanner = true
            }) {
                HStack {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title2)
                    Text("QRコードスキャン")
                        .fontWeight(.semibold)
                        .font(.title3)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(Color.accentColor)
                .cornerRadius(18)
                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
            }
            
            Button(action: {
                activeModal = .charge
            }) {
                HStack {
                    Image(systemName: "arrow.up.right.circle")
                        .font(.title2)
                    Text("送金依頼")
                        .fontWeight(.semibold)
                        .font(.title3)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(Color.accentColor)
                .cornerRadius(18)
                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
        .cornerRadius(18)
        .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
    }
}

// MARK: - SettlementActionsCardView

private struct SettlementActionsCardView: View {
    let colorScheme: ColorScheme
    @Binding var showSettlementHistory: Bool
    @Binding var isSettlementSheetPresented: Bool
    
    var body: some View {
        if #available(iOS 26, *) {
            SettlementActionsCardViewBody(colorScheme: colorScheme, showSettlementHistory: $showSettlementHistory, isSettlementSheetPresented: $isSettlementSheetPresented)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            SettlementActionsCardViewBody(colorScheme: colorScheme, showSettlementHistory: $showSettlementHistory, isSettlementSheetPresented: $isSettlementSheetPresented)
        }
    }
}

private struct SettlementActionsCardViewBody: View {
    let colorScheme: ColorScheme
    @Binding var showSettlementHistory: Bool
    @Binding var isSettlementSheetPresented: Bool
    
    var body: some View {
        VStack(spacing: 16) {
            Button(action: {
                isSettlementSheetPresented = true
            }) {
                HStack {
                    Image(systemName: "creditcard.fill")
                        .font(.title2)
                    Text("売上金精算依頼")
                        .fontWeight(.semibold)
                        .font(.title3)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(Color.accentColor)
                .cornerRadius(18)
                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
            }

            Button(action: {
                showSettlementHistory = true
            }) {
                HStack {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.title2)
                    Text("売上金精算履歴")
                        .fontWeight(.semibold)
                        .font(.title3)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(Color.accentColor)
                .cornerRadius(18)
                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
        .cornerRadius(18)
        .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
    }
}

// MARK: - TransactionHistorySheetContainerView

private struct TransactionHistorySheetContainerView: View {
    let transactions: [AppTransaction]
    let onSelect: (AppTransaction) -> Void
    let numberFormatter: NumberFormatter

    var body: some View {
        if #available(iOS 26, *) {
            MerchantTransactionHistoryList(
                transactions: transactions,
                onSelect: onSelect,
                numberFormatter: numberFormatter
            )
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            MerchantTransactionHistoryList(
                transactions: transactions,
                onSelect: onSelect,
                numberFormatter: numberFormatter
            )
        }
    }
}

private struct MerchantTransactionHistoryList: View {
    let transactions: [AppTransaction]
    let onSelect: (AppTransaction) -> Void
    let numberFormatter: NumberFormatter
    
    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .frame(width: 40, height: 5)
                .foregroundColor(.secondary.opacity(0.4))
                .padding(8)
                .padding(.top, 6)
            
            Text("取引履歴")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
                .padding(.bottom, 6)
            
            Divider()
            
            if transactions.isEmpty {
                Spacer()
                Text("取引履歴はありません。")
                    .foregroundColor(.secondary)
                Spacer()
            } else {
                List(transactions, id: \.id) { transaction in
                    Button {
                        onSelect(transaction)
                    } label: {
                        MerchantTransactionRow(transaction: transaction, numberFormatter: numberFormatter)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 10)
    }
}

private struct MerchantTransactionRow: View {
    let transaction: AppTransaction
    let numberFormatter: NumberFormatter
    
    var body: some View {
        let amountInt = FinanceFormatting.parseYenAmountInt(transaction.amount) ?? 0
        let isRefunded = transaction.isRefunded ?? false
        let amountText = numberFormatter.string(from: NSNumber(value: amountInt)) ?? String(amountInt)
        
        HStack(spacing: 12) {
            Image(systemName: isRefunded ? "arrow.uturn.backward.circle.fill" : "creditcard.fill")
                .foregroundColor(isRefunded ? .red : .accentColor)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text(transaction.counterpartyStoreName ?? transaction.counterpartyNickname ?? "不明な相手")
                    .font(.headline)
                    .lineLimit(1)
                Text(transaction.title)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text(formattedDate(transaction.date))
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text("\(amountText) 円")
                .fontWeight(.semibold)
                .foregroundColor(isRefunded ? .gray : .accentColor)
        }
        .contentShape(Rectangle())
    }
    
    private func formattedDate(_ iso: String) -> String {
        return FinanceFormatting.formatISO(iso, pattern: "yyyy/MM/dd HH:mm")
    }
}

// MARK: - View cornerRadius extension for specific corners
fileprivate extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

fileprivate struct RoundedCorner: Shape {
    var radius: CGFloat = 0
    var corners: UIRectCorner = .allCorners
    
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

// MARK: - Mail compose view wrapper (UIKit integration)

struct MailView: UIViewControllerRepresentable {
    let subject: String
    let body: String
    @Binding var isPresented: Bool
    
    class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        var parent: MailView
        
        init(_ parent: MailView) {
            self.parent = parent
        }
        
        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            parent.isPresented = false
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.setSubject(subject)
        vc.setMessageBody(body, isHTML: false)
        vc.mailComposeDelegate = context.coordinator
        return vc
    }
    
    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {
    }
}

// --- 追加 ---

private struct MerchantTransactionDetailSheet: View {
    let transaction: AppTransaction
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    
    @State private var refundError: String? = nil
    
    private var refundAlertBinding: Binding<Bool> {
        Binding(
            get: { refundError != nil },
            set: { newValue in if !newValue { refundError = nil } }
        )
    }
    
    @ViewBuilder
    private var detailCardBackground: some View {
        if #available(iOS 26, *) {
            Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 18))
        } else {
            Color(.secondarySystemGroupedBackground)
        }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 30) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .center, spacing: 18) {
                            Image(systemName: transaction.isRefunded == true ? "arrow.uturn.backward.circle.fill" : "creditcard.fill")
                                .font(.system(size: 38))
                                .foregroundColor(transaction.isRefunded == true ? .red : .accentColor)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(transaction.title)
                                    .font(.title2.bold())
                                Text(displayName)
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Divider()
                        detailRow(title: "金額", value: formattedAmount)
                        detailRow(title: "日付", value: dateFormatted)
                        if let note = transaction.note, !note.isEmpty {
                            detailRow(title: "メモ", value: note)
                        }
                        detailRow(title: "取引ID", value: transaction.id)
                        if transaction.isRefunded == true {
                            Text("返金済み")
                                .font(.callout.bold())
                                .foregroundColor(.red)
                        }
                    }
                    .padding()
                    .background(detailCardBackground)
                    .cornerRadius(18)
                    .padding(.top, 8)

                    if transaction.isRefunded != true {
                        Button(role: .destructive) {
                            Task {
                                let requestId = UUID().uuidString
                                let groupId = transaction.id
                                if groupId.isEmpty {
                                    refundError = "取引のグループIDが不明です。返金できません。"
                                    return
                                }
                                do {
                                    try await Function.refundPurchase(groupId: groupId, note: "返金", requestId: requestId)
                                    dismiss()
                                } catch {
                                    refundError = ErrorMapper.userMessage(from: error)
                                }
                            }
                        } label: {
                            Text("返金処理")
                                .fontWeight(.bold)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.red.opacity(0.85))
                                .foregroundColor(.white)
                                .cornerRadius(18)
                        }
                        .padding(.horizontal)
                    }
                    Spacer(minLength: 0)
                }
            }
            .navigationTitle("取引詳細")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            .alert("エラー", isPresented: refundAlertBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(refundError ?? "")
            }
        }
    }
    // サブ関数
    private var displayName: String {
        if let s = transaction.counterpartyStoreName, !s.isEmpty { return s }
        if let n = transaction.counterpartyNickname, !n.isEmpty { return n }
        return "不明な相手"
    }
    private var formattedAmount: String {
        let intVal = FinanceFormatting.parseYenAmountInt(transaction.amount) ?? 0
        let nf = FinanceFormatting.yenCurrency
        return "\(nf.string(from: NSNumber(value: intVal)) ?? transaction.amount) 円"
    }
    private var dateFormatted: String {
        return FinanceFormatting.formatISO(transaction.date, pattern: "yyyy/MM/dd HH:mm:ss")
    }
    @ViewBuilder
    private func detailRow(title: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .fontWeight(.semibold)
                .frame(width: 90, alignment: .leading)
            Text(value)
                .multilineTextAlignment(.leading)
            Spacer()
        }
        .font(.body)
    }
}

