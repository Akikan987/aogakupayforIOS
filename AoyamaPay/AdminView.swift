import SwiftUI
import FirebaseFirestore
import FirebaseAuth
import FirebaseFunctions
import Foundation

private var AdminViewBackgroundColor: Color {
    if UITraitCollection.current.userInterfaceStyle == .dark {
        return Color(red: 0.08, green: 0.09, blue: 0.11)
    } else {
        return Color(UIColor.systemGroupedBackground)
    }
}

typealias UserManager = AppUser

// PendingSettlement構造体を共通定義として配置（MerchantViewからコピー）
// 管理者が全加盟店の精算申請履歴を表示するのに使用
struct PendingSettlement: Identifiable, Equatable {
    var id: String
    var userID: String
    var storeName: String
    var email: String
    var amount: Int
    var method: String
    var requestedAt: Timestamp
    var status: String
    var acceptNumber: String
    
    init?(from doc: QueryDocumentSnapshot) {
        let data = doc.data()
        guard let userID = data["userID"] as? String,
              let storeName = data["storeName"] as? String,
              let email = data["email"] as? String,
              let amount = data["amount"] as? Int,
              let method = data["method"] as? String,
              let requestedAt = data["requestedAt"] as? Timestamp,
              let status = data["status"] as? String,
              let acceptNumber = data["acceptNumber"] as? String
        else { return nil }
        self.id = doc.documentID
        self.userID = userID
        self.storeName = storeName
        self.email = email
        self.amount = amount
        self.method = method
        self.requestedAt = requestedAt
        self.status = status
        self.acceptNumber = acceptNumber
    }

    init?(from dict: [String: Any]) {
        guard let id = dict["id"] as? String,
              let userID = dict["userID"] as? String,
              let storeName = dict["storeName"] as? String,
              let email = dict["email"] as? String,
              let amount = dict["amount"] as? Int,
              let method = dict["method"] as? String,
              let status = dict["status"] as? String,
              let acceptNumber = dict["acceptNumber"] as? String
        else { return nil }
        // requestedAt can be Timestamp or seconds since epoch
        var ts: Timestamp?
        if let t = dict["requestedAt"] as? Timestamp {
            ts = t
        } else if let seconds = dict["requestedAt"] as? TimeInterval {
            ts = Timestamp(date: Date(timeIntervalSince1970: seconds))
        } else if let secondsInt = dict["requestedAt"] as? Int {
            ts = Timestamp(date: Date(timeIntervalSince1970: TimeInterval(secondsInt)))
        }
        guard let requestedAt = ts else { return nil }
        self.id = id
        self.userID = userID
        self.storeName = storeName
        self.email = email
        self.amount = amount
        self.method = method
        self.requestedAt = requestedAt
        self.status = status
        self.acceptNumber = acceptNumber
    }
}

struct AdminView: View {
    let user: UserManager
    @Binding var showQRScanner: Bool

    @State private var showPrepaidIssue: Bool = false
    @State private var showFeeRate: Bool = false
    @State private var showMerchantApprovalSheet: Bool = false
    @State private var showSettlementHistory: Bool = false

    @State private var scannedUID: String? = nil
    @State private var scannedAmount: Int? = nil
    @State private var fetchedUserName: String? = nil
    @State private var isFetchingUser = false
    @State private var fetchError: String? = nil
    @State private var showConfirm = false
    @State private var isCharging = false
    @State private var showComplete = false
    @State private var chargeError: String? = nil

    @State private var totalBalance: Int = 0
    @State private var functionUsageCount: Int = 1378
    @State private var functionUsageHistory: [Int] = [900, 1050, 1230, 1010, 1178, 1292, 1378]

    // 管理者専用機能：全加盟店の精算申請履歴一覧
    @State private var settlementRequests: [PendingSettlement] = []
    
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 警告カード（最上位）
                    HStack(alignment: .center, spacing: 16) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.red)
                            .clipShape(Circle())
                        Text("運営業務はすべてモニタリングされています。")
                            .foregroundColor(.white)
                            .font(.callout.weight(.semibold))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(Color.red)
                    .cornerRadius(18)
                    .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: 600, alignment: .center)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)

                    // ヒーローカード
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 16) {
                            Image(systemName: "person.crop.circle.fill")
                                .resizable()
                                .frame(width: 54, height: 54)
                                .foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: 6) {
                                let safeNickname = user.nickname ?? ""
                                let displayName = safeNickname.isEmpty ? "UBoard Admin" : "UBoard Admin / \(safeNickname)"
                                Text(displayName)
                                    .font(.title.bold())
                                    .foregroundColor(.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Spacer()
                        }
                        .frame(minHeight: 54)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("権限: [\(user.userType)]")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text("総ユーザー残高")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Text("¥\(totalBalance)")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 28)
                    .padding(.horizontal, 18)
                    .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                    .cornerRadius(18)
                    .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: 600, alignment: .center)
                    .padding(.horizontal, 18)

                    // Cloud Function利用推移（週間）グラフカード
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Cloud Function利用推移（週間）")
                            .font(.callout.weight(.semibold))
                            .foregroundColor(.secondary)
                        ZStack {
                            GeometryReader { geo in
                                let w = geo.size.width
                                let h = geo.size.height
                                let points = functionUsageHistory
                                let maxValue = (points.max() ?? 1)
                                let minValue = (points.min() ?? 0)
                                let yRange = maxValue - minValue == 0 ? 1 : maxValue - minValue
                                Path { path in
                                    for (i, v) in points.enumerated() {
                                        let x = CGFloat(i) / CGFloat(max(points.count - 1, 1)) * w
                                        let y = h - ((CGFloat(v - minValue) / CGFloat(yRange)) * (h - 10)) - 5
                                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                                    }
                                }
                                .stroke(Color.accentColor, lineWidth: 3)
                                .shadow(color: Color.accentColor.opacity(0.18), radius: 4, x: 0, y: 2)
                            }
                            .frame(height: 56)
                        }
                        HStack {
                            Spacer()
                            Text("\(functionUsageHistory.last ?? 0) 回")
                                .font(.headline.weight(.semibold))
                                .foregroundColor(.primary)
                                .padding(.trailing, 8)
                        }
                    }
                    .padding(18)
                    .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                    .cornerRadius(18)
                    .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                    .frame(maxWidth: 600)
                    .padding(.horizontal, 18)

                    // メイン操作カード群（縦積み）
                    VStack(spacing: 16) {
                        Button(action: { showQRScanner = true }) {
                            HStack(spacing: 16) {
                                Image(systemName: "qrcode.viewfinder")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                    .padding(14)
                                    .background(Color.accentColor)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("チャージ業務")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("QRコードを読み取りチャージ")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.gray)
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 20)
                            .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                            .cornerRadius(18)
                            .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        }
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)

                        Button(action: { showPrepaidIssue = true }) {
                            HStack(spacing: 16) {
                                Image(systemName: "barcode.viewfinder")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                    .padding(14)
                                    .background(Color.blue)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("プリペイド発行")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("コードを即時発行")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.gray)
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 20)
                            .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                            .cornerRadius(18)
                            .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        }
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)

                        if user.userType == .owner {
                            Button(action: { showFeeRate = true }) {
                                HStack(spacing: 16) {
                                    Image(systemName: "percent")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 32, height: 32)
                                        .foregroundColor(.white)
                                        .padding(14)
                                        .background(Color.orange)
                                        .clipShape(Circle())
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("手数料率")
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Text("レートを変更")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(.gray)
                                }
                                .padding(.vertical, 14)
                                .padding(.horizontal, 20)
                                .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                                .cornerRadius(18)
                                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                            }
                            .frame(maxWidth: 600)
                            .padding(.horizontal, 18)
                        }

                        Button(action: { showMerchantApprovalSheet = true }) {
                            HStack(spacing: 16) {
                                Image(systemName: "checkmark.shield.fill")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                    .padding(14)
                                    .background(Color.purple)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("加盟店承認業務")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("加盟店の承認処理")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.gray)
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 20)
                            .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                            .cornerRadius(18)
                            .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        }
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)

                        Button(action: { showSettlementHistory = true }) {
                            HStack(spacing: 16) {
                                Image(systemName: "doc.text.fill")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .foregroundColor(.white)
                                    .padding(14)
                                    .background(Color.green)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("売上金精算")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("精算申請履歴・管理")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.gray)
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 20)
                            .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                            .cornerRadius(18)
                            .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        }
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)
                    }
                    .padding(.horizontal, 18)

                    // スキャン結果カード（確認フロー）
                    if isFetchingUser {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("ユーザー情報を取得中...")
                                .foregroundColor(.secondary)
                                .font(.subheadline)
                            Spacer()
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 20)
                        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                        .cornerRadius(18)
                        .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)
                    } else if let error = fetchError {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.white)
                                    .padding(10)
                                    .background(Color.red)
                                    .clipShape(Circle())
                                Text("読み取りエラー")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            HStack {
                                Spacer()
                                Button("クリア") { clearAll() }
                                    .font(.subheadline.bold())
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 14)
                                    .background(Color(.secondarySystemBackground))
                                    .cornerRadius(12)
                                Spacer()
                            }
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 20)
                        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                        .cornerRadius(18)
                        .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)
                    } else if let uid = scannedUID, let amount = scannedAmount, let name = fetchedUserName {
                        VStack(spacing: 12) {
                            UserChargeInfoView(uid: uid, amount: amount, name: name) {
                                // 確認アラートを表示
                                showConfirm = true
                            }
                            Button("クリア") { clearAll() }
                                .font(.subheadline.bold())
                                .padding(.vertical, 8)
                                .padding(.horizontal, 14)
                                .background(Color(.secondarySystemBackground))
                                .cornerRadius(12)
                        }
                        .padding(.vertical, 14)
                        .padding(.horizontal, 20)
                        .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                        .cornerRadius(18)
                        .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 3)
                        .frame(maxWidth: 600)
                        .padding(.horizontal, 18)
                    }

                    Spacer(minLength: 48)
                }
                .padding(.vertical, 16)
                .background(AdminViewBackgroundColor)
            }
            .background(AdminViewBackgroundColor.ignoresSafeArea())
            .navigationTitle("UBoard")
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
            // QRScannerView modal presentation removed here.
            // It should now be handled by the parent view using the binding showQRScanner.
            .sheet(isPresented: $showPrepaidIssue) {
                AdminPrepaidIssueView()
                    .background(Color(.systemBackground).ignoresSafeArea())
            }
            .sheet(isPresented: $showFeeRate) {
                FeeRateChangeView()
                    .background(Color(.systemBackground).ignoresSafeArea())
            }
            .sheet(isPresented: $showMerchantApprovalSheet) {
                MerchantApprovalView()
                    .background(Color(.systemBackground).ignoresSafeArea())
            }
            .sheet(isPresented: $showSettlementHistory) {
                SettlementHistoryView(settlementRequests: settlementRequests)
                    .background(Color(.systemBackground).ignoresSafeArea())
            }
            .alert(isPresented: Binding(get: { showConfirm || showComplete || chargeError != nil }, set: { _ in showConfirm = false; showComplete = false; chargeError = nil })) {
                if let error = chargeError {
                    return Alert(title: Text("エラー"), message: Text(error), dismissButton: .default(Text("OK")))
                } else if showComplete {
                    return Alert(title: Text("チャージ完了"), message: Text("チャージ処理が完了しました"), dismissButton: .default(Text("OK"), action: { clearAll() }))
                } else {
                    return Alert(title: Text("確認"), message: Text("本当にチャージしますか？"), primaryButton: .destructive(Text("チャージ")) {
                        Task {
                            await performCharge()
                        }
                    }, secondaryButton: .cancel { showConfirm = false })
                }
            }
            .task {
                await fetchTotalBalance()
                await fetchAllMerchantSettlements()
                await fetchFunctionUsageHistory()
            }
        }
        .background(AdminViewBackgroundColor.ignoresSafeArea())
    }

    @ViewBuilder
    private func UserChargeInfoView(uid: String?, amount: Int?, name: String?, onConfirm: @escaping () -> Void) -> some View {
        if let uid = uid, let amount = amount, let name = name {
            VStack(spacing: 16) {
                Text("ユーザー名: \(name)")
                    .font(.title2.bold())
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(10)
                    .padding(.bottom, 6)
                    .foregroundColor(.primary)
                Text("金額: ¥\(amount)")
                    .font(.largeTitle.bold())
                    .foregroundColor(.green)
                    .padding(.bottom, 10)
                Button("\(name) に ¥\(amount) チャージしますか？") {
                    onConfirm()
                }
                .font(.title3.bold())
                .padding(.vertical, 12)
                .padding(.horizontal, 24)
                .background(Color.accentColor)
                .foregroundColor(.white)
                .cornerRadius(18)
            }
            .padding(.horizontal, 20)
        }
    }

    func handleScannedCode(_ code: String) {
        // Expecting "UID,amount"
        let parts = code.components(separatedBy: ",")
        let uid = parts.count > 0 ? parts[0].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let amount = parts.count > 1 ? Int(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) : nil
        if !uid.isEmpty, let amt = amount, amt > 0 {
            scannedUID = uid
            scannedAmount = amt
            fetchError = nil
            fetchedUserName = nil
            fetchUserDisplayName(uid: uid)
        } else {
            fetchError = "QRコード内容が不正です（UID,金額の形式）"
            scannedUID = nil
            scannedAmount = nil
            fetchedUserName = nil
        }
        showQRScanner = false
    }

    private func fetchUserDisplayName(uid: String) {
        isFetchingUser = true
        fetchError = nil
        fetchedUserName = nil
        let db = Firestore.firestore()
        db.collection("users").document(uid).getDocument { snapshot, error in
            DispatchQueue.main.async {
                isFetchingUser = false
                if let error = error {
                    fetchError = "ユーザー情報取得中にエラーが発生しました: \(error.localizedDescription)"
                    return
                }
                guard let data = snapshot?.data() else {
                    fetchError = "ユーザーが見つかりません (UID: \(uid))"
                    return
                }
                if let nickname = data["nickname"] as? String, !nickname.isEmpty {
                    fetchedUserName = nickname
                } else if let lastName = data["lastNameKanji"] as? String,
                          let firstName = data["firstNameKanji"] as? String,
                          !lastName.isEmpty && !firstName.isEmpty {
                    fetchedUserName = "\(lastName) \(firstName)"
                } else {
                    fetchError = "ユーザー名情報がありません"
                }
            }
        }
    }

    private func performCharge() async {
        guard let uid = scannedUID, let amount = scannedAmount else { return }
        await MainActor.run { showConfirm = false }
        isCharging = true
        chargeError = nil
        let functions = Functions.functions(region: "asia-northeast1")
        do {
            _ = try await functions.httpsCallable("adminCharge").call([
                "targetUid": uid,
                "amount": amount
            ])
            DispatchQueue.main.async {
                isCharging = false
                showComplete = true
                // 成功後にダッシュボードの合計残高を更新
                Task { await fetchTotalBalance() }
            }
        } catch {
            DispatchQueue.main.async {
                isCharging = false
                chargeError = error.localizedDescription
            }
        }
    }

    private func clearAll() {
        scannedUID = nil
        scannedAmount = nil
        fetchedUserName = nil
        fetchError = nil
    }

    private func fetchTotalBalance() async {
        let functions = Functions.functions(region: "asia-northeast1")
        do {
            let result = try await functions.httpsCallable("sumTotalBalance").call([])
            if let data = result.data as? [String: Any], let total = data["totalBalance"] as? Int {
                await MainActor.run { totalBalance = total }
            }
        } catch {
            // Optionally log or handle error
        }
    }

    /// 管理者専用機能：全加盟店の精算申請履歴をCloud Functionsから取得しsettlementRequestsに格納
    private func fetchAllMerchantSettlements() async {
        let functions = Functions.functions(region: "asia-northeast1")
        do {
            let result = try await functions.httpsCallable("getSettlementRequests").call(["limit": 100])
            var items: [PendingSettlement] = []
            if let data = result.data as? [String: Any], let arr = data["requests"] as? [[String: Any]] {
                items = arr.compactMap { PendingSettlement(from: $0) }
            }
            await MainActor.run { settlementRequests = items }
        } catch {
            await MainActor.run { settlementRequests = [] }
        }
    }

    private func fetchFunctionUsageHistory() async {
        let functions = Functions.functions(region: "asia-northeast1")
        do {
            let result = try await functions.httpsCallable("getFunctionUsageHistory").call([:])
            if let data = result.data as? [String: Any], let history = data["history"] as? [Int] {
                await MainActor.run {
                    functionUsageHistory = history
                    if let last = history.last { functionUsageCount = last }
                }
            }
        } catch {
            // keep defaults on error
        }
    }
    
    private func dateString(from timestamp: Timestamp) -> String {
        let date = timestamp.dateValue()
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func statusColor(for status: String) -> Color {
        switch status.lowercased() {
        case "pending":
            return .orange
        case "complete":
            return .green
        case "rejected":
            return .red
        default:
            return .gray
        }
    }
    
    private func statusText(for status: String) -> String {
        switch status.lowercased() {
        case "pending":
            return "未処理"
        case "complete":
            return "完了"
        case "rejected":
            return "却下"
        default:
            return status
        }
    }
    
    private struct SettlementHistoryView: View {
        let settlementRequests: [PendingSettlement]
        
        @Environment(\.dismiss) private var dismiss
        @Environment(\.colorScheme) private var colorScheme
        
        var body: some View {
            NavigationStack {
                VStack(alignment: .leading, spacing: 14) {
                    Text("加盟店の精算申請履歴")
                        .font(.callout.weight(.semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 18)
                        .padding(.top, 10)

                    if settlementRequests.isEmpty {
                        Text("精算申請履歴がありません")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    } else {
                        ScrollView {
                            VStack(spacing: 12) {
                                ForEach(settlementRequests) { req in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text(req.storeName.isEmpty ? req.userID : req.storeName)
                                                .font(.headline)
                                                .foregroundColor(.primary)
                                            Spacer()
                                            Text(statusText(for: req.status))
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(statusColor(for: req.status).opacity(0.15))
                                                .foregroundColor(statusColor(for: req.status))
                                                .cornerRadius(12)
                                        }
                                        Text(req.email)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        HStack(spacing: 12) {
                                            Label("¥\(req.amount)", systemImage: "creditcard")
                                                .font(.caption)
                                                .foregroundColor(.green)
                                            Label(req.method, systemImage: "dollarsign.circle")
                                                .font(.caption)
                                                .foregroundColor(.primary)
                                            Label("申請日: \(dateString(from: req.requestedAt))", systemImage: "calendar")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        Text("受付番号: \(req.acceptNumber)")
                                            .font(.caption2.monospaced())
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(16)
                                    .background(colorScheme == .dark ? Color(.systemGray6) : Color(.systemBackground))
                                    .cornerRadius(14)
                                    .shadow(color: Color(.black).opacity(0.04), radius: 4, x: 0, y: 2)
                                    .padding(.horizontal, 18)
                                }
                            }
                            .padding(.bottom, 20)
                        }
                    }
                }
                .navigationTitle("売上金精算")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("閉じる") {
                            // dismiss sheet
                            // This view is presented as a sheet, so dismiss via environment:
                            dismiss()
                        }
                    }
                }
                .background(AdminViewBackgroundColor.ignoresSafeArea())
            }
        }
        
        private func dateString(from timestamp: Timestamp) -> String {
            let date = timestamp.dateValue()
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }
        
        private func statusColor(for status: String) -> Color {
            switch status.lowercased() {
            case "pending":
                return .orange
            case "complete":
                return .green
            case "rejected":
                return .red
            default:
                return .gray
            }
        }
        
        private func statusText(for status: String) -> String {
            switch status.lowercased() {
            case "pending":
                return "未処理"
            case "complete":
                return "完了"
            case "rejected":
                return "却下"
            default:
                return status
            }
        }
    }
}


// Helper extension for cornerRadius on specific corners
fileprivate extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape( RoundedCorner(radius: radius, corners: corners) )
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

struct AdminPrepaidIssueView: View {
    @State private var amountText: String = ""
    @State private var countText: String = "1"
    @State private var isProcessing = false
    @State private var codes: [String] = []
    @State private var errorMessage: String?
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss

    private enum Field: Hashable { case amount, count }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("発行内容").font(.caption.weight(.medium))) {
                    TextField("金額 (円)", text: $amountText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .amount)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .count }
                    TextField("枚数", text: $countText)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .count)
                        .submitLabel(.done)
                }
                if isProcessing {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                }
                if let error = errorMessage {
                    Section {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                    }
                }
                if !codes.isEmpty {
                    Section(header: Text("発行されたコード").font(.caption)) {
                        ForEach(codes, id: \.self) { code in
                            HStack {
                                Text(code)
                                    .font(.system(.body, design: .monospaced))
                                Spacer()
                                Button(action: { UIPasteboard.general.string = code }) {
                                    Image(systemName: "doc.on.doc")
                                }
                                .accessibilityLabel("コードをコピー")
                            }
                        }
                    }
                }
            }
            .navigationTitle("プリペイドコード発行")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("発行") {
                        issueCodes()
                        hideKeyboard()
                    }
                    .disabled(isProcessing || (Int(amountText) ?? 0) <= 0 || (Int(countText) ?? 0) <= 0)
                }
            }
        }
    }

    private func hideKeyboard() {
        focusedField = nil
    }

    private func issueCodes() {
        guard let amount = Int(amountText), amount > 0, let count = Int(countText), count > 0 else {
            self.errorMessage = "正しい金額・枚数を入力してください"
            return
        }
        isProcessing = true
        errorMessage = nil
        codes = []
        let functions = Functions.functions(region: "asia-northeast1")
        functions.httpsCallable("issuePrepaidCodes").call(["amount": amount, "count": count]) { result, error in
            DispatchQueue.main.async {
                isProcessing = false
                if let error = error {
                    errorMessage = error.localizedDescription
                } else if let data = result?.data as? [String: Any], let codeArr = data["codes"] as? [String] {
                    codes = codeArr
                } else {
                    errorMessage = "不明なエラー"
                }
            }
        }
    }
}

struct FeeRateChangeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var merchantUid: String = ""
    @State private var feeRateText: String = "3.0"
    @State private var isSubmitting = false
    @State private var showSuccess = false
    @FocusState private var isSliderFocused: Bool

    private var parsedRate: Double? {
        let raw = feeRateText.replacingOccurrences(of: ",", with: ".")
        if let v = Double(raw), v >= 0, v <= 100 { return v }
        return nil
    }
    private var isRateValid: Bool { parsedRate != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("対象加盟店UID")) {
                    TextField("merchantUid", text: $merchantUid)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                }
                Section(header: Text("手数料率を選択")) {
                    HStack {
                        TextField("0.0〜100.0", text: $feeRateText)
                            .keyboardType(.decimalPad)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .multilineTextAlignment(.trailing)
                        Text("%")
                    }
                    if !isRateValid {
                        Text("0.0〜100.0% の範囲で入力してください")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                if isSubmitting {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                }
            }
            .navigationTitle("手数料率変更")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完了") {
                        submit()
                    }
                    .disabled(isSubmitting || merchantUid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !isRateValid)
                }
            }
            .alert("完了", isPresented: $showSuccess) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("手数料率を更新しました: " + String(format: "%.1f%%", parsedRate ?? 0.0) + " (UID: \(merchantUid))")
            }
        }
    }

    private func submit() {
        isSubmitting = true
        let functions = Functions.functions(region: "asia-northeast1")
        let targetUid = merchantUid.trimmingCharacters(in: .whitespacesAndNewlines)
        let rate = parsedRate ?? 0.0
        let bps = Int(round(rate * 100)) // 1% = 100 bps
        Task {
            do {
                _ = try await functions.httpsCallable("adminSetMerchantFee").call([
                    "merchantUid": targetUid,
                    "feeBps": bps
                ])
                await MainActor.run {
                    isSubmitting = false
                    showSuccess = true
                }
            } catch {
                await MainActor.run {
                    isSubmitting = false
                    showSuccess = false
                }
            }
        }
    }
}

struct MerchantApprovalView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var merchants: [MerchantAccount] = []
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    @State private var selectedMerchant: MerchantAccount? = nil
    @State private var showingDetail = false
    @State private var isUpdating = false
    @State private var updateError: String? = nil

    var body: some View {
        NavigationStack {
            VStack {
                if isLoading {
                    ProgressView().padding()
                    Spacer()
                } else if let error = errorMessage {
                    VStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundColor(.red)
                        Text("読み込みエラー: \(error)")
                            .font(.headline)
                            .foregroundColor(.primary)
                        Button("再読み込み") { fetchMerchants() }
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if merchants.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.largeTitle)
                            .foregroundColor(.gray)
                        Text("加盟店アカウントがありません")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(merchants) { merchant in
                            Button(action: {
                                selectedMerchant = merchant
                                showingDetail = true
                            }) {
                                HStack(spacing: 16) {
                                    Image(systemName: merchant.isApproved ? "checkmark.circle.fill" : "hourglass.circle")
                                        .font(.title2)
                                        .foregroundColor(merchant.isApproved ? .green : .orange)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(merchant.storeName.isEmpty ? merchant.userID : merchant.storeName)
                                            .font(.headline)
                                            .foregroundColor(.primary)
                                        Text(merchant.email)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if merchant.isApproved {
                                        Text("承認済み")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.green)
                                    } else {
                                        Text("未承認")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.orange)
                                    }
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(.gray)
                                }
                                .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("加盟店承認業務")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("閉じる") { dismiss() }
                        .font(.body.bold())
                }
            }
            .onAppear { fetchMerchants() }
            .sheet(isPresented: $showingDetail, onDismiss: { selectedMerchant = nil }) {
                if let merchant = selectedMerchant {
                    MerchantDetailSheet(
                        merchant: merchant,
                        onApproveChange: { newValue in
                            Task { await updateApproval(for: merchant, to: newValue) }
                        },
                        isUpdating: $isUpdating,
                        updateError: $updateError,
                        onClose: { showingDetail = false }
                    )
                }
            }
            .alert(isPresented: Binding(get: { updateError != nil }, set: { _ in updateError = nil })) {
                Alert(title: Text("更新エラー"), message: Text(updateError ?? ""), dismissButton: .default(Text("OK")))
            }
        }
        .background(AdminViewBackgroundColor.ignoresSafeArea())
    }

    private func fetchMerchants() {
        isLoading = true
        errorMessage = nil
        merchants = []
        let functions = Functions.functions(region: "asia-northeast1")
        functions.httpsCallable("getMerchants").call([:]) { result, error in
            DispatchQueue.main.async {
                isLoading = false
                if let error = error {
                    errorMessage = error.localizedDescription
                    return
                }
                guard let data = result?.data as? [String: Any], let arr = data["merchants"] as? [[String: Any]] else {
                    merchants = []
                    return
                }
                let accounts: [MerchantAccount] = arr.compactMap { d in
                    guard let id = d["id"] as? String else { return nil }
                    return MerchantAccount(
                        id: id,
                        userID: d["userID"] as? String ?? "",
                        email: d["email"] as? String ?? "",
                        storeName: d["storeName"] as? String ?? "",
                        phoneNumber: d["phoneNumber"] as? String ?? "",
                        bankName: d["bankName"] as? String ?? "",
                        bankAccountType: d["bankAccountType"] as? String ?? "",
                        bankAccountNumber: d["bankAccountNumber"] as? String ?? "",
                        bankAccountHolder: d["bankAccountHolder"] as? String ?? "",
                        isApproved: d["isApproved"] as? Bool ?? false
                    )
                }
                merchants = accounts.sorted(by: { ($0.isApproved ? 1 : 0, $0.storeName) > ($1.isApproved ? 1 : 0, $1.storeName) })
            }
        }
    }

    private func updateApproval(for merchant: MerchantAccount, to newValue: Bool) async {
        guard !isUpdating else { return }
        await MainActor.run { isUpdating = true; updateError = nil }
        let functions = Functions.functions(region: "asia-northeast1")
        do {
            _ = try await functions.httpsCallable("updateMerchantApproval").call(["merchantId": merchant.id, "isApproved": newValue])
            await MainActor.run {
                if let idx = merchants.firstIndex(where: { $0.id == merchant.id }) {
                    merchants[idx].isApproved = newValue
                    selectedMerchant = merchants[idx]
                }
                isUpdating = false
            }
        } catch {
            await MainActor.run {
                updateError = error.localizedDescription
                isUpdating = false
            }
        }
    }

    private struct MerchantAccount: Identifiable, Equatable {
        let id: String
        let userID: String
        let email: String
        let storeName: String
        let phoneNumber: String
        let bankName: String
        let bankAccountType: String
        let bankAccountNumber: String
        let bankAccountHolder: String
        var isApproved: Bool
    }

    private struct MerchantDetailSheet: View {
        let merchant: MerchantAccount
        let onApproveChange: (Bool) -> Void
        @Binding var isUpdating: Bool
        @Binding var updateError: String?
        let onClose: () -> Void
        @Environment(\.dismiss) private var envDismiss
        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack {
                            Image(systemName: merchant.isApproved ? "checkmark.circle.fill" : "hourglass.circle")
                                .font(.system(size: 44))
                                .foregroundColor(merchant.isApproved ? .green : .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(merchant.storeName.isEmpty ? merchant.userID : merchant.storeName)
                                    .font(.title.weight(.bold))
                                Text(merchant.email)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Divider()
                        Group {
                            Label(merchant.phoneNumber.isEmpty ? "-" : merchant.phoneNumber, systemImage: "phone")
                            Label(merchant.bankName.isEmpty ? "-" : merchant.bankName, systemImage: "building.columns")
                            Label(merchant.bankAccountType.isEmpty ? "-" : merchant.bankAccountType, systemImage: "rectangle.split.3x1")
                            Label(merchant.bankAccountNumber.isEmpty ? "-" : merchant.bankAccountNumber, systemImage: "number")
                            Label(merchant.bankAccountHolder.isEmpty ? "-" : merchant.bankAccountHolder, systemImage: "person")
                        }
                        .font(.body)
                        .foregroundColor(.primary)
                        Divider()
                        if isUpdating {
                            ProgressView().padding(.vertical, 24)
                        } else {
                            if merchant.isApproved {
                                Button {
                                    onApproveChange(false)
                                } label: {
                                    Text("承認を取り消す")
                                        .font(.headline.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color.pink)
                                        .foregroundColor(.white)
                                        .cornerRadius(18)
                                }
                            } else {
                                Button {
                                    onApproveChange(true)
                                } label: {
                                    Text("この加盟店を承認する")
                                        .font(.headline.bold())
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color.accentColor)
                                        .foregroundColor(.white)
                                        .cornerRadius(18)
                                }
                            }
                        }
                        if let updateError = updateError {
                            Text(updateError)
                                .foregroundColor(.red)
                                .font(.caption)
                                .padding(.top, 6)
                        }
                        Spacer(minLength: 10)
                    }
                    .padding(24)
                }
                .background(AdminViewBackgroundColor.ignoresSafeArea())
                .navigationTitle("加盟店詳細")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("閉じる") { onClose(); envDismiss() }
                            .font(.body.bold())
                    }
                }
            }
        }
    }
}

