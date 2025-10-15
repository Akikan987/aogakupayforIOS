import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// プロジェクト専用トランザクション型（必要なプロパティを追加）
// noteは任意で補足情報やメモを保持するためのプロパティ
struct AppTransaction: Identifiable, Codable {
    let id: String
    let title: String
    let subtitle: String
    let amount: String
    let date: String
    let note: String?
}

// MARK: - トランザクション表示情報のユーティリティ
func transactionDisplayInfo(for transaction: AppTransaction) -> (title: String, icon: String, background: Color) {
    let title = transaction.title

    let icon = [
        "送金": "paperplane.fill",
        "受け取り": "tray.and.arrow.down.fill",
        "チャージ": "banknote.fill"
    ][transaction.title] ?? "questionmark.circle"

    let background = [
        "送金": Color.blue,
        "受け取り": Color.green,
        "チャージ": Color.black
    ][transaction.title] ?? Color.gray

    return (title, icon, background)
}

// MARK: - 金額表示用スタイル
struct AmountTextStyle: ViewModifier {
    let transaction: AppTransaction

    func body(content: Content) -> some View {
        content
            .font(.body)
            .foregroundColor(
                transaction.amount.contains("-") ? .red :
                (transaction.amount.contains("+") ? .green : .primary)
            )
    }
}

// MARK: - 共通アクションボタンスタイル
struct PrimaryActionButtonStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(colorScheme == .dark ? Color.white : Color.black)
            .cornerRadius(25)
    }
}

// MARK: - QRコード生成
struct QRCodeGenerator {
    static let sharedContext = CIContext()

    static func generate(from string: String, isDarkMode: Bool) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(string.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")

        guard let outputImage = filter.outputImage else { return nil }
        let transformedImage = outputImage.transformed(by: CGAffineTransform(scaleX: 8, y: 8))

        guard let cgImage = sharedContext.createCGImage(transformedImage, from: transformedImage.extent) else { return nil }

        if isDarkMode, let invertedFilter = CIFilter(name: "CIColorInvert") {
            invertedFilter.setValue(CIImage(cgImage: cgImage), forKey: kCIInputImageKey)
            if let invertedImage = invertedFilter.outputImage,
               let invertedCGImage = sharedContext.createCGImage(invertedImage, from: invertedImage.extent) {
                return UIImage(cgImage: invertedCGImage)
            }
        }

        return UIImage(cgImage: cgImage)
    }
}

// MARK: - 挨拶メッセージ（時間帯による）
func getGreetingMessage() -> String {
    let hour = Calendar.current.component(.hour, from: Date())
    let messages: [String] = {
        switch hour {
        case 0..<5: return ["こんな時間まで起きているのですね！", "夜更かしはほどほどに…", "おやすみ前の確認ですか？"]
        case 5..<12: return ["おはようございます！", "素敵な朝ですね！", "今日も一日頑張りましょう！"]
        case 12..<18: return ["こんにちは！", "良い午後をお過ごしください！", "ちょっと休憩しませんか？"]
        case 18..<24: return ["こんばんは！", "お疲れ様です！", "夜のひとときをお楽しみください！"]
        default: return ["こんにちは！"]
        }
    }()
    return messages.randomElement() ?? "こんにちは！"
}

// MARK: - Shared Formatters for reusability and performance
fileprivate extension NumberFormatter {
    static let sharedAmountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter
    }()
}

extension DateFormatter {
    static let withSeconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        return formatter
    }()
}

extension ISO8601DateFormatter {
    static let shared: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        return formatter
    }()
}

// MARK: - Amount Formatting
func formattedAmount(for transaction: AppTransaction, using formatter: NumberFormatter = NumberFormatter.sharedAmountFormatter) -> (prefix: String, amount: String) {
    // 入力文字列から"+"と"¥"を除去して数値変換を試みる
    let rawAmount = transaction.amount
        .replacingOccurrences(of: "+", with: "")
        .replacingOccurrences(of: "¥", with: "")
    // 3桁区切りカンマを除去しDouble型へ変換（変換失敗時は0を返す）
    let amountValue = Double(rawAmount.replacingOccurrences(of: ",", with: "")) ?? 0
    // 小数点以下が0なら最大桁数0、そうでなければ2桁に調整
    formatter.maximumFractionDigits = amountValue.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
    let absoluteAmount = abs(amountValue)
    let formatted = formatter.string(from: NSNumber(value: absoluteAmount)) ?? "\(absoluteAmount)"
    // 金額の符号。マイナスなら"-"、それ以外は"+"
    let prefix: String = amountValue < 0 ? "-" : "+"
    return (prefix, formatted)
}

// MARK: - NavigationBar
struct NavigationBar: View {
    var user: AppUser?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack {
            Text(LocalizedStringKey(getGreetingMessage()))
                .font(.headline)
                .foregroundColor(.primary)

            Spacer()

            NavigationLink(destination: SettingsView()) {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - TopLayer
struct TopLayer: View {
    var user: AppUser?
    @Environment(\.colorScheme) private var colorScheme
    @Binding var isChargeViewPresented: Bool
    
    var balanceFormatter: NumberFormatter {
        NumberFormatter.sharedAmountFormatter
    }

    var body: some View {
        let balance = user?.balance ?? 0
        let formattedBalance = balanceFormatter.string(from: NSNumber(value: balance)) ?? "\(balance)"
        VStack {
            if let userID = user?.userID,
               let qrCodeImage = QRCodeGenerator.generate(from: userID, isDarkMode: colorScheme == .dark) {
                Image(uiImage: qrCodeImage)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .padding(.vertical, 5)
            } else {
                Text(LocalizedStringKey("qr_generation_failed"))
                    .foregroundColor(.red)
            }

            HStack {
                VStack(alignment: .leading) {
                    Text(LocalizedStringKey("balance"))
                        .font(.subheadline)
                        .foregroundColor(.primary)
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("¥")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                        Text(formattedBalance)
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                    }
                }
                Spacer()
                Button(action: {
                    NotificationCenter.default.post(name: Notification.Name("DismissOtherModalsBeforeCharge"), object: nil)
                    isChargeViewPresented = true
                }) {
                    Text(LocalizedStringKey("charge"))
                        .font(.headline)
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(colorScheme == .dark ? Color.white : Color.black)
                        .cornerRadius(20)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
        }
        .padding(.bottom, 0)
    }
}

// MARK: - MiddleLayer
struct MiddleLayer: View {
    var numberFormatter: NumberFormatter {
        NumberFormatter.sharedAmountFormatter
    }
    var transactions: [AppTransaction]
    var user: AppUser?

    var body: some View {
        let displayedTransactions = transactions.sorted(by: { $0.date > $1.date })
        List {
            Section(header: Text(LocalizedStringKey("transaction_history"))
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                        .padding(.leading, -10)) {
                if transactions.isEmpty {
                    Text(LocalizedStringKey("no_transactions"))
                        .foregroundColor(.gray)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding()
                } else {
                    ForEach(displayedTransactions) { transaction in
                        TransactionRowView(transaction: transaction, numberFormatter: numberFormatter)
                            .padding(.vertical, 2)
                    }
                    .padding(.vertical, 2) // Reduce spacing
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
    }
}

// MARK: - BottomLayer
struct BottomLayer: View {
    @Binding var showScanner: Bool
    @Binding var isShowingAlert: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack {
            HStack(spacing: 15) {
                Button(action: {
                    isShowingAlert = true
                }) {
                    Text("IDで送金")
                        .font(.headline)
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(colorScheme == .dark ? Color.white : Color.black)
                        .cornerRadius(25)
                }
                .alert(isPresented: $isShowingAlert) {
                    Alert(title: Text("有料版限定機能"), message: Text("この機能は有料版でのみ利用可能です。"), dismissButton: .default(Text("OK")))
                }

                Button(action: { showScanner = true }) {
                    Text("QRスキャン")
                        .font(.headline)
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(colorScheme == .dark ? Color.white : Color.black)
                        .cornerRadius(25)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 0)
        .background(Color(.systemBackground))
    }
}

// MARK: - ContentView
struct ContentView: View {
    @Environment(\.colorScheme) var colorScheme
    @AppStorage("hasLaunchedBefore") private var hasLaunchedBefore: Bool = false

    @State private var firebaseUser: AppUser? = nil // Firestoreから取得したユーザーデータ
    @State private var transactions: [AppTransaction] = [] // Firestore 取引履歴
    @State private var isLoadingUser: Bool = false

    @State private var showScanner: Bool = false
    @State private var isChargeViewPresented = false
    @State private var isShowingAlert = false
    @State private var isOnboardingPresented = false
    @State private var showBanner: Bool = false
    @State private var bannerMessage: String = ""
    @State private var showBannerIsError: Bool = false
    @State private var showAppLockScreen = false
    // --- QRスキャン sheet state
    @State private var showQRScanner: Bool = false

    // Add states for scanned ID and transaction view presentation
    @State private var scannedUserID: String? = nil
    @State private var showTransaction: Bool = false

    // Added state as per instruction
    @State private var showIDSendView = false

    var body: some View {
        NavigationStack {
            if isLoadingUser {
                VStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(1.5)
                    Text(LocalizedStringKey("loading_user_data"))
                        .font(.headline)
                        .padding(.top, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemBackground))
            } else if firebaseUser?.isActive != true {
                OnboardingView()
            } else {
                // Refactor account type view selection for reduced redundancy
                let user = firebaseUser
                switch user?.accountType {
                case .merchant:
                    if let user = user {
                        MerchantView(user: user)
                    }
                case .admin:
                    if let user = user {
                        AdminView(user: user)
                    }
                case .consumer, .none:
                    mainUserView
                }
            }
        }
        .onAppear(perform: handleInitialLaunch)
        // Listen for TopLayer charge button's request to dismiss other modals (only AppLock related now)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("DismissOtherModalsBeforeCharge"))) { _ in
            showAppLockScreen = false
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("BluetoothReceivedBanner"))) { notification in
            if let message = notification.object as? String {
                self.bannerMessage = message
                if let userInfo = notification.userInfo, let isError = userInfo["isError"] as? Bool {
                    self.showBannerIsError = isError
                } else {
                    self.showBannerIsError = false
                }
                self.showBanner = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self.showBanner = false
                }
            }
        }
        // サインイン・新規登録後にOnboardingViewを閉じてユーザーデータ再取得
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("UserDidSignIn"))) { _ in
            Task {
                await fetchFirebaseUserAndTransactionsAsync()
            }
        }
        .fullScreenCover(isPresented: $isOnboardingPresented) {
            OnboardingView()
        }
        .onChange(of: isOnboardingPresented) { oldValue, newValue in
            if !newValue {
                hasLaunchedBefore = true
                if Auth.auth().currentUser == nil || firebaseUser == nil || firebaseUser?.isActive == false {
                    showAppLockScreen = false
                }
                Task {
                    await fetchFirebaseUserAndTransactionsAsync()
                }
            }
        }
        .sheet(isPresented: $isChargeViewPresented) {
            ChargeView(isPresented: $isChargeViewPresented)
        }
        // Added sheet for showIDSendView as per instruction
        .sheet(isPresented: $showIDSendView) {
            IDSendView()
        }
        // --- QRスキャン sheet presentation with onScan closure to handle scanned ID
        .sheet(isPresented: $showQRScanner) {
            // 遷移タイミングを調整（sheet閉鎖後にTransaction遷移）
            QRScannerView(onScan: { scannedID in
                showQRScanner = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    scannedUserID = scannedID
                    showTransaction = true
                }
            })
        }
        // QRスキャン→取引画面遷移対応
        .navigationDestination(isPresented: $showTransaction) {
            if let id = scannedUserID {
                TransactionView(recipientID: id)
            }
        }
        .onChange(of: firebaseUser) { oldValue, newValue in
            if newValue == nil || newValue?.isActive == false {
                showAppLockScreen = false
            }
        }
        .fullScreenCover(isPresented: $showAppLockScreen) {
            if Auth.auth().currentUser == nil || firebaseUser == nil || firebaseUser?.isActive == false {
                EmptyView()
            } else {
                AppLockEnterView(isPresented: $showAppLockScreen)
            }
        }
        .onAppear {
            if Auth.auth().currentUser == nil || firebaseUser == nil || firebaseUser?.isActive == false {
                showAppLockScreen = false
            }
        }
    }

    // MARK: - メインのユーザインターフェースビュー（consumer用）
    var mainUserView: some View {
        VStack {
            NavigationBar(user: firebaseUser)
            TopLayer(user: firebaseUser, isChargeViewPresented: $isChargeViewPresented)
            MiddleLayer(transactions: transactions, user: firebaseUser)
            // --- QRスキャン Button only (AirPay removed)
            HStack(spacing: 16) {
                Button(action: {
                    // Changed action as per instruction
                    showIDSendView = true
                }) {
                    Text("送金する")
                        .font(.headline)
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(colorScheme == .dark ? Color.white : Color.black)
                        .cornerRadius(25)
                }
                Button(action: {
                    showQRScanner = true
                }) {
                    Text("支払う")
                        .font(.headline)
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(colorScheme == .dark ? Color.white : Color.black)
                        .cornerRadius(25)
                }
            }
            .padding(.horizontal)
            if showBanner {
                GeometryReader { geometry in
                    VStack {
                        HStack {
                            Spacer()
                            Text(bannerMessage)
                                .foregroundColor(.white)
                                .padding()
                                .background(Color.green)
                                .cornerRadius(10)
                                .frame(maxWidth: geometry.size.width * 0.9)
                            Spacer()
                        }
                        .padding(.top, 20)
                        Spacer()
                    }
                }
                .transition(.move(edge: .top))
                .animation(.spring, value: showBanner)
            }
        }
    }

    // MARK: - 起動時処理とデータ取得
    private func handleInitialLaunch() {
        if Auth.auth().currentUser == nil {
            showAppLockScreen = false
        }
        if !hasLaunchedBefore {
            isOnboardingPresented = true
        } else if Auth.auth().currentUser == nil {
            isOnboardingPresented = true
        } else {
            Task {
                await fetchFirebaseUserAndTransactionsAsync()
            }
        }
        if UserDefaults.standard.bool(forKey: "isAppLockEnabled"),
           UserDefaults.standard.string(forKey: "appLockPassword") != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showAppLockScreen = true
            }
        }
    }

    // 新規 async版 Firestoreユーザー＆トランザクション取得並列化メソッド
    private func fetchFirebaseUserAndTransactionsAsync() async {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        isLoadingUser = true
        let db = Firestore.firestore()

        async let userDocTask: DocumentSnapshot? = {
            try await withCheckedThrowingContinuation { continuation in
                db.collection("users").document(uid).getDocument { snapshot, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: snapshot)
                    }
                }
            }
        }()

        async let transactionsTask: QuerySnapshot? = {
            try await withCheckedThrowingContinuation { continuation in
                db.collection("users").document(uid).collection("transactions").order(by: "date", descending: true).getDocuments { snapshot, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: snapshot)
                    }
                }
            }
        }()

        do {
            let userDoc = try await userDocTask
            if let userDoc = userDoc,
               let data = userDoc.data() {
                let birthDateTimestamp = data["birthDate"] as? Timestamp
                let createdAtTimestamp = data["createdAt"] as? Timestamp
                let deleteAtTimestamp = data["deleteAt"] as? Timestamp

                let birthDate = birthDateTimestamp?.dateValue()
                let createdAt = createdAtTimestamp?.dateValue()
                let deleteAt = deleteAtTimestamp?.dateValue()

                let accountTypeString = data["accountType"] as? String ?? "consumer"
                let accountType = AccountType(rawValue: accountTypeString) ?? .consumer

                let user = AppUser(
                    id: userDoc.documentID,
                    userID: data["userID"] as? String ?? "",
                    email: data["email"] as? String ?? "",
                    nickname: data["nickname"] as? String ?? "",
                    lastNameKanji: data["lastNameKanji"] as? String,
                    firstNameKanji: data["firstNameKanji"] as? String,
                    lastNameKana: data["lastNameKana"] as? String,
                    firstNameKana: data["firstNameKana"] as? String,
                    birthDate: birthDate,
                    studentID: data["studentID"] as? String,
                    phoneNumber: data["phoneNumber"] as? String,
                    createdAt: createdAt,
                    balance: data["balance"] as? Double ?? 0,
                    appLockEnabled: data["appLockEnabled"] as? Bool,
                    deleteAt: deleteAt,
                    isActive: true,
                    accountType: accountType
                )
                DispatchQueue.main.async {
                    firebaseUser = user
                    isLoadingUser = false
                    isOnboardingPresented = false
                }
            } else {
                // ユーザー情報が存在しない場合はnilにセット
                DispatchQueue.main.async {
                    firebaseUser = nil
                    isLoadingUser = false
                    isOnboardingPresented = true
                }
            }
        } catch {
            // ネットワークエラーやデータ取得エラー発生時のハンドリング
            DispatchQueue.main.async {
                firebaseUser = nil
                isLoadingUser = false
                isOnboardingPresented = true
            }
        }

        do {
            let transactionDocs = try await transactionsTask
            if let transactionDocs = transactionDocs {
                let fetchedTransactions = transactionDocs.documents.compactMap { doc -> AppTransaction? in
                    let d = doc.data()
                    return AppTransaction(
                        id: doc.documentID,
                        title: d["title"] as? String ?? "",
                        subtitle: d["subtitle"] as? String ?? "",
                        amount: d["amount"] as? String ?? "",
                        date: d["date"] as? String ?? "",
                        note: d["note"] as? String
                    )
                }
                DispatchQueue.main.async {
                    transactions = fetchedTransactions
                }
            } else {
                DispatchQueue.main.async {
                    transactions = []
                }
            }
        } catch {
            DispatchQueue.main.async {
                transactions = []
            }
        }
    }

    // 既存の同期的fetchFirebaseUserAndTransactionsは残すが使わない (Optional: Remove if desired)
    private func fetchFirebaseUserAndTransactions() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        isLoadingUser = true
        let db = Firestore.firestore()
        db.collection("users").document(uid).getDocument { snapshot, error in
            if let data = snapshot?.data() {
                let birthDateTimestamp = data["birthDate"] as? Timestamp
                let createdAtTimestamp = data["createdAt"] as? Timestamp
                let deleteAtTimestamp = data["deleteAt"] as? Timestamp

                let birthDate = birthDateTimestamp?.dateValue()
                let createdAt = createdAtTimestamp?.dateValue()
                let deleteAt = deleteAtTimestamp?.dateValue()

                let accountTypeString = data["accountType"] as? String ?? "consumer"
                let accountType = AccountType(rawValue: accountTypeString) ?? .consumer

                let user = AppUser(
                    id: snapshot?.documentID ?? "",
                    userID: data["userID"] as? String ?? "",
                    email: data["email"] as? String ?? "",
                    nickname: data["nickname"] as? String ?? "",
                    lastNameKanji: data["lastNameKanji"] as? String,
                    firstNameKanji: data["firstNameKanji"] as? String,
                    lastNameKana: data["lastNameKana"] as? String,
                    firstNameKana: data["firstNameKana"] as? String,
                    birthDate: birthDate,
                    studentID: data["studentID"] as? String,
                    phoneNumber: data["phoneNumber"] as? String,
                    createdAt: createdAt,
                    balance: data["balance"] as? Double ?? 0,
                    appLockEnabled: data["appLockEnabled"] as? Bool,
                    deleteAt: deleteAt,
                    isActive: true,
                    accountType: accountType
                )
                firebaseUser = user
            } else {
                firebaseUser = nil
            }
            isLoadingUser = false
        }
        db.collection("users").document(uid).collection("transactions").order(by: "date", descending: true).getDocuments { snapshot, error in
            if let docs = snapshot?.documents {
                transactions = docs.compactMap { doc in
                    let d = doc.data()
                    return AppTransaction(
                        id: doc.documentID,
                        title: d["title"] as? String ?? "",
                        subtitle: d["subtitle"] as? String ?? "",
                        amount: d["amount"] as? String ?? "",
                        date: d["date"] as? String ?? "",
                        note: d["note"] as? String
                    )
                }
            } else {
                transactions = []
            }
        }
    }
}

struct TransactionRowView: View {
    let transaction: AppTransaction
    let numberFormatter: NumberFormatter

    var body: some View {
        let info = transactionDisplayInfo(for: transaction)
        let result = formattedAmount(for: transaction, using: numberFormatter)

        // amountColorをcomputed property化し、スコープを整理
        var amountColor: Color {
            if result.amount == "0" || result.amount == "0.00" {
                return .primary
            } else {
                return result.prefix == "+" ? .green : .red
            }
        }

        HStack(spacing: 12) {
            Image(systemName: info.icon)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .padding(8)
                .background(info.background)
                .foregroundColor(.white)
                .cornerRadius(6)

            VStack(alignment: .leading, spacing: 0) {
                Text(info.title)
                    .font(.headline)
                    .fontWeight(.bold)

                // Unified subtitle for all transaction types
                if transaction.title == "チャージ" {
                    Text("残高のチャージ")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                } else if transaction.title == "送金" || transaction.title == "受け取り" {
                    Text(transaction.subtitle)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                } else if let note = transaction.note, !note.isEmpty {
                    Text(note)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                } else {
                    Text(transaction.subtitle)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }

                // Date with seconds
                if let dateObj = ISO8601DateFormatter.shared.date(from: transaction.date) {
                    Text(DateFormatter.withSeconds.string(from: dateObj))
                        .font(.subheadline)
                        .foregroundColor(.gray)
                } else {
                    Text(transaction.date)
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
            }

            Spacer()

            Text("\(result.prefix)¥\(result.amount)")
                .font(.body)
                .foregroundColor(amountColor)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - MerchantView Placeholder
struct MerchantView: View {
    let user: AppUser
    var body: some View {
        Text("加盟店向け画面（MerchantView）\n\(user.nickname)")
            .font(.title)
            .multilineTextAlignment(.center)
            .padding()
    }
}
