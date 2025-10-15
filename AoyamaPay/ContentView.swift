// [AUTO-FIXED] ユーザー混乱・不具合防止系の自動修正を適用
import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import CoreImage
import CoreImage.CIFilterBuiltins
import FirebaseFunctions

struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage("appLockEnabled") private var appLockEnabled: Bool = false
    
    @State private var firebaseUser: AppUser? = nil
    @State private var isLoading: Bool = true
    @State private var showAppLockScreen: Bool = false
    
    // Removed isOnboardingPresented and onboardingIsActive as per instructions
    
    @State private var consumerTransactions: [AppTransaction] = []
    @State private var showBanner: Bool = false
    @State private var bannerMessage: String = ""
    @State private var showBannerIsError: Bool = false
    
    // Added states for ID send and QR scanning flow
    @State private var showIDSendView: Bool = false
    @State private var showQRScanner: Bool = false
    @State private var selectedRecipientID: String? = nil // For remittance process after selection
    @State private var showTransactionView: Bool = false // Sheet for actual money sending

    // Observer for syncing sign-in and sign-out notifications
    @State private var notificationObservers: [NSObjectProtocol] = []

    // New @State to manage onboarding layer overlay.
    @State private var showOnboardingLayer: Bool = false

    // Banner control to prevent redundant re-show
    @State private var lastBannerMessage: String = ""

    var body: some View {
        NavigationStack {
            mainContentView()
                // Attach the new sheets for remittance flow
                .sheet(isPresented: $showIDSendView, onDismiss: {
                    clearBannerIfNeeded()
                }) {
                    idSendSheet()
                }
                .sheet(isPresented: $showQRScanner, onDismiss: {
                    clearBannerIfNeeded()
                }) {
                    qrScannerSheet()
                }
                .sheet(isPresented: $showTransactionView, onDismiss: {
                    clearBannerIfNeeded()
                }) {
                    transactionSheet()
                }
        }
        .overlay {
            if showOnboardingLayer {
                // OnboardingViewはOverlayのみで表示する（冗長性排除）
                OnboardingView()
                    .zIndex(1)
            }
        }
        .overlay {
            if showBanner {
                BannerView(message: bannerMessage, isError: showBannerIsError)
                    .zIndex(2)
            }
        }
        .onAppear {
            // Remove existing observers before adding new to avoid duplicates
            for observer in notificationObservers {
                NotificationCenter.default.removeObserver(observer)
            }
            notificationObservers.removeAll()
            
            if !hasCompletedOnboarding || Auth.auth().currentUser == nil {
                isLoading = false
            } else {
                fetchUserData()
            }
            // Add observers to sync onboarding completion and sign-in notifications
            notificationObservers.append(NotificationCenter.default.addObserver(forName: Notification.Name("OnboardingDidComplete"), object: nil, queue: .main) { _ in
                hasCompletedOnboarding = true
                fetchUserData()
            })
            notificationObservers.append(NotificationCenter.default.addObserver(forName: Notification.Name("UserDidSignIn"), object: nil, queue: .main) { _ in
                fetchUserData()
            })
            // --- 追加: サインアウト・退会時のハンドリング強化 ---
            notificationObservers.append(NotificationCenter.default.addObserver(forName: Notification.Name("UserDidSignOut"), object: nil, queue: .main) { _ in
                firebaseUser = nil
                isLoading = false
                showAppLockScreen = false
                hasCompletedOnboarding = false
                appLockEnabled = false
                updateShowOnboardingLayer()
                clearBannerIfNeeded()
            })
            notificationObservers.append(NotificationCenter.default.addObserver(forName: Notification.Name("ShowOnboardingView"), object: nil, queue: .main) { _ in
                // --- 追加: OnboardingView強制表示時のハンドリング ---
                firebaseUser = nil
                isLoading = false
                showAppLockScreen = false
                hasCompletedOnboarding = false
                appLockEnabled = false
                updateShowOnboardingLayer()
                clearBannerIfNeeded()
            })
        }
        .onDisappear {
            // Remove all observers safely
            for observer in notificationObservers {
                NotificationCenter.default.removeObserver(observer)
            }
            notificationObservers.removeAll()
            clearBannerIfNeeded()
        }
        .onChange(of: isLoading) { _, _ in
            updateShowOnboardingLayer()
        }
        .onChange(of: hasCompletedOnboarding) { _, _ in
            updateShowOnboardingLayer()
        }
        .onChange(of: firebaseUser) { _, _ in
            updateShowOnboardingLayer()
        }
        .onChange(of: Auth.auth().currentUser?.uid) { _, _ in
            updateShowOnboardingLayer()
        }
        // バナー表示はContentViewのみで行う。他のViewからは直接バナー表示しない。
    }
    
    private func clearBannerIfNeeded() {
        if showBanner {
            showBanner = false
            // Do not clear lastBannerMessage here to avoid immediate re-show of same message unintentionally
        }
    }
    
    private func showBannerMessage(_ message: String, isError: Bool) {
        // Prevent redundant banner show with same message
        guard !message.isEmpty else { return }
        if showBanner && bannerMessage == message {
            // Already showing same message, do nothing
            return
        }
        // If banner already showing with different message, reset to trigger animation
        if showBanner && bannerMessage != message {
            showBanner = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                bannerMessage = message
                showBannerIsError = isError
                showBanner = true
                lastBannerMessage = message
            }
        } else {
            bannerMessage = message
            showBannerIsError = isError
            showBanner = true
            lastBannerMessage = message
        }
    }
    
    @ViewBuilder
    private func mainContentView() -> some View {
        // 1. AppLockViewはappLockEnabledがtrueの時に優先表示（isLoadingよりも優先）
        if appLockEnabled && showAppLockScreen {
            AppLockView(isPresented: $showAppLockScreen)
        } else if !hasCompletedOnboarding || Auth.auth().currentUser == nil {
            // 2. 初回起動または未ログイン→ProgressViewに説明をOverlayで出す
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    Text("はじめにOnboardingを完了させてください")
                        .foregroundColor(.gray)
                        .padding(),
                    alignment: .center
                )
        } else if isLoading {
            // 3. Firestoreユーザー取得中→ローディング
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if firebaseUser?.isActive != true {
            // 4. firebaseUserが非アクティブ→ProgressViewにエラーメッセージOverlay
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    VStack(spacing: 4) {
                        Text("アカウントが無効です。再度ログインしてください。")
                            .foregroundColor(.red)
                        Text("問題が解決しない場合は、お手数ですがサポートまでご連絡ください。")
                            .foregroundColor(.red)
                            .font(.caption)
                    }
                    .padding(),
                    alignment: .center
                )
        } else {
            // 5. ユーザータイプ判定
            switch firebaseUser?.userType {
            case .consumer:
                ConsumerView(
                    user: firebaseUser!,
                    transactions: consumerTransactions,
                    showBanner: false,      // バナーはContentViewのみで制御
                    bannerMessage: "",
                    showBannerIsError: false,
                    showIDSendView: $showIDSendView,
                    showQRScanner: $showQRScanner
                )
                // ボタンは各Viewで個別管理
            case .merchant:
                MerchantView(
                    user: firebaseUser!,
                    showQRScanner: $showQRScanner
                )
                // ボタンは各Viewで個別管理
            case .admin, .owner:
                AdminView(
                    user: firebaseUser!,
                    showQRScanner: $showQRScanner
                )
                // ボタンは各Viewで個別管理
            default:
                EmptyView()
            }
        }
    }
    
    private func updateShowOnboardingLayer() {
        // Set showOnboardingLayer according to onboarding and user state.
        // This ensures onboarding UI appears as overlay without rebuilding NavigationStack.
        showOnboardingLayer = !isLoading && (
            !hasCompletedOnboarding ||
            Auth.auth().currentUser == nil ||
            firebaseUser?.isActive != true ||
            firebaseUser?.userType == nil
        )
    }
    
    private func fetchUserData() {
        guard let uid = Auth.auth().currentUser?.uid else {
            // No logged in user
            firebaseUser = nil
            isLoading = false
            showAppLockScreen = false
            appLockEnabled = false
            updateShowOnboardingLayer()
            clearBannerIfNeeded()
            return
        }
        isLoading = true
        let db = Firestore.firestore()
        db.collection("users").document(uid).getDocument { snapshot, error in
            DispatchQueue.main.async {
                if let data = snapshot?.data(), error == nil {
                    if let user = AppUser(firestoreData: data, documentID: uid) {
                        self.firebaseUser = user
                        // New: fetch consumer transactions for this user
                        fetchConsumerTransactions(for: uid)
                    } else {
                        self.firebaseUser = nil
                        self.showAppLockScreen = false
                        self.appLockEnabled = false
                    }
                    self.isLoading = false
                    // Show app lock screen if enabled
                    if appLockEnabled {
                        showAppLockScreen = true
                    }
                } else {
                    // Failed to fetch user data, show onboarding and banner
                    self.firebaseUser = nil
                    self.isLoading = false
                    showBannerMessage("ユーザー情報の取得に失敗しました。通信環境をご確認のうえ、再度ログインしてください。問題が解決しない場合はサポートまでご連絡ください。", isError: true)
                    self.showAppLockScreen = false
                    self.appLockEnabled = false
                }
                updateShowOnboardingLayer()
            }
        }
    }
    
    private func fetchConsumerTransactions(for uid: String) {
        let db = Firestore.firestore()
        db.collection("users").document(uid).collection("transactions")
            .order(by: "date", descending: true)
            .limit(to: 20)
            .getDocuments { snapshot, error in
                if let error = error {
                    // エラーハンドリングは省略/必要ならバナー等
                    return
                }
                let transactions = snapshot?.documents.compactMap { doc in
                    AppTransaction(firestoreData: doc.data(), documentID: doc.documentID)
                } ?? []
                DispatchQueue.main.async {
                    consumerTransactions = transactions
                }
            }
    }
    
    private func fetchUID(forUserID userID: String, completion: @escaping (String?) -> Void) {
        let functions = Functions.functions(region: "asia-northeast1")
        functions.httpsCallable("findUser").call(["userID": userID]) { result, error in
            if let data = result?.data as? [String: Any], let uid = data["uid"] as? String {
                completion(uid)
            } else {
                // Show banner for failure
                DispatchQueue.main.async {
                    showBannerMessage("ユーザーID取得に失敗しました。通信状況をご確認のうえ、再試行してください。", isError: true)
                }
                completion(nil)
            }
        }
    }

    // MARK: - Sheet Views moved into private @ViewBuilder methods

    /// Sheet view for IDSendView with recipient selection handling
    @ViewBuilder
    private func idSendSheet() -> some View {
        IDSendView(onRecipientSelected: { id in
            selectedRecipientID = id
            showIDSendView = false
            if let id = id, !id.isEmpty {
                showTransactionView = true
                showBannerMessage("受け取り処理が完了しました。", isError: false)
            } else {
                // Invalid ID selected or cancelled
                showBannerMessage("送金先IDが不正です。もう一度お試しください。", isError: true)
            }
        })
    }

    /// Sheet view for QRScannerView with scanning result handling
    @ViewBuilder
    private func qrScannerSheet() -> some View {
        QRScannerView { scannedUID in
            showQRScanner = false
            // scannedUIDはString型（Optionalではない）なのでguard letは不要
            if !scannedUID.isEmpty {
                selectedRecipientID = scannedUID
                showTransactionView = true
                showBannerMessage("受け取り処理が完了しました。", isError: false)
            } else {
                // Invalid scan result
                showBannerMessage("送金先IDが不正です。もう一度お試しください。", isError: true)
            }
        }
    }

    /// Sheet view for TransactionView with recipient ID validation
    @ViewBuilder
    private func transactionSheet() -> some View {
        if let recipientID = selectedRecipientID, !recipientID.isEmpty {
            TransactionView(recipientID: recipientID, onComplete: {
                showTransactionView = false
                showBannerMessage("送金が完了しました。", isError: false)
            })
            .onDisappear {
                clearBannerIfNeeded()
            }
        } else {
            // recipientID nil or empty: show banner and dismiss sheet immediately
            // This should rarely happen as we already check before showing sheet, but safe guard
            VStack {
                EmptyView()
            }
            .onAppear {
                showBannerMessage("送金先IDが不正です。もう一度お試しください。", isError: true)
                DispatchQueue.main.async {
                    showTransactionView = false
                }
            }
        }
    }
}

// --- 以下既存コード維持 ---

// Shared utilities and views for ConsumerView, MerchantView, AdminView.
// This file contains central shared utilities, subviews, and common types among main user views.

// MARK: - Shared for all main user views

/// Provides display information for a transaction type.
/// Returns a tuple with (title, icon name, background color).
public func transactionDisplayInfo(for transaction: AppTransaction) -> (title: String, icon: String, background: Color) {
    // 管理者チャージは窓口チャージ扱い
    if transaction.title == "チャージ" && (transaction.subtitle == "管理者チャージ" || transaction.subtitle == "窓口チャージ") {
        return ("チャージ", "banknote.fill", Color.black)
    }
    let map: [String: (String, String, Color)] = [
        "送金":    ("送金", "paperplane.fill", Color.blue),
        "受け取り": ("受け取り", "tray.and.arrow.down.fill", Color.green),
        "チャージ": ("チャージ", "banknote.fill", Color.black),
        "支払い":  ("支払い", "creditcard.fill", Color.orange) // merchantへの支払い用
    ]
    // If title not defined, fallback
    return map[transaction.title] ?? (transaction.title, "questionmark.circle", Color.gray)
}

/// Modifier for primary action buttons with consistent styling.
public struct PrimaryActionButtonStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(colorScheme == .dark ? Color.white : Color.black)
            .cornerRadius(25)
    }
}

/// ChargeButtonStyle専用スタイル
public struct ChargeButtonStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(colorScheme == .dark ? Color.white : Color.black)
            .cornerRadius(25)
    }
}

/// 新規: 共通アクションボタンスタイル（背景色引数削除、モードによって色を切り替え）
public struct ActionButtonStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public init() {
        // No parameters needed
    }

    public func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(colorScheme == .dark ? Color.white : Color.black)
            .cornerRadius(25)
    }
}

/// ChargeButton struct added as per instructions
struct ChargeButton: View {
    var action: () -> Void
    var isEnabled: Bool = true
    var body: some View {
        Button(action: action) {
            Text(LocalizedStringKey("charge"))
                .frame(maxWidth: .infinity)
        }
        .modifier(ChargeButtonStyle())
        .frame(width: 100)
        .disabled(!isEnabled)
    }
}

/// Returns a greeting message based on current time and optional nickname.
/// - Parameter nickname: Optional user nickname to include in greeting.
/// - Returns: Greeting message string.
public func getGreetingMessage(nickname: String?) -> String {
    let hour = Calendar.current.component(.hour, from: Date())
    let messages: [String] = {
        switch hour {
        case 0..<5:
            if let name = nickname, !name.isEmpty {
                return ["こんばんは？おはよう？どっちなんだろ…", "\(name)！もう寝なさい！", "\(name)さん、明日遅刻しますよ？"]
            } else {
                return ["こんばんは？おはよう？どっちなんだろ…", "もう寝なさい！", "明日遅刻しますよ？"]
            }
        case 5..<12:
            if let name = nickname, !name.isEmpty {
                return ["\(name)さん、おはようございます！", "\(name)さん、勉強頑張ってくださいね〜", "\(name)さん、いい一日を！"]
            } else {
                return ["おはようございます！", "勉強頑張ってくださいね〜", "いい一日を！"]
            }
        case 12..<18:
            if let name = nickname, !name.isEmpty {
                return ["\(name)さん、こんにちは！", "\(name)さん、お昼は食べましたか？", "ひまですね〜"]
            } else {
                return ["こんにちは！", "お昼は食べましたか？", "ひまですね〜"]
            }
        case 18..<24:
            if let name = nickname, !name.isEmpty {
                return ["\(name)さん、こんばんは！", "\(name)さん、今日一日もお疲れ様です！", "\(name)さん、おやすみなさい〜"]
            } else {
                return ["こんばんは！", "今日一日もお疲れ様です！", "おやすみなさい〜"]
            }
        default:
            if let name = nickname, !name.isEmpty {
                return ["\(name)さん、こんにちは！"]
            } else {
                return ["こんにちは！"]
            }
        }
    }()
    return messages.randomElement() ?? "こんにちは！"
}

/// Formats the amount string of a transaction into prefix and formatted string.
/// - Parameters:
///   - transaction: The transaction to format.
///   - formatter: NumberFormatter instance to use.
/// - Returns: Tuple with prefix ("+" or "-") and formatted amount string.
public func formattedAmount(for transaction: AppTransaction, using formatter: NumberFormatter = NumberFormatter.sharedAmountFormatter) -> (prefix: String, amount: String) {
    let rawAmount = transaction.amount.replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "¥", with: "")
    let cleanAmountString = rawAmount.replacingOccurrences(of: ",", with: "")
    let amountValue = Double(cleanAmountString) ?? 0
    formatter.maximumFractionDigits = amountValue.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
    let absoluteAmount = abs(amountValue)
    let formattedAmount = formatter.string(from: NSNumber(value: absoluteAmount)) ?? "\(absoluteAmount)"
    let prefix = amountValue < 0 ? "-" : "+"
    return (prefix, formattedAmount)
}

/// Converts ISO8601 date string to user-friendly Japanese date string.
/// - Parameter iso: ISO8601 date string.
/// - Returns: Formatted Japanese date string or original if parsing fails.
public func formattedJpDate(_ iso: String) -> String {
    let isoFormatter = ISO8601DateFormatter()
    guard let date = isoFormatter.date(from: iso) else { return iso } // 変換できなければ元表示
    let displayFormatter = DateFormatter()
    displayFormatter.locale = Locale(identifier: "ja_JP")
    displayFormatter.dateStyle = .medium
    displayFormatter.timeStyle = .short
    return displayFormatter.string(from: date)
}

/// Shared subview for all main user flows (Consumer, Merchant, Admin)
struct NavigationBar: View {
    var user: AppUser?
    @Environment(\.colorScheme) private var colorScheme

    init(user: AppUser?) {
        self.user = user
    }
    
    var body: some View {
        HStack {
            let greeting = getGreetingMessage(nickname: user?.nickname)
            Text(greeting)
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

/// Shared subview for all main user flows (Consumer, Merchant, Admin)
struct TopLayer: View {
    var user: AppUser?
    @Environment(\.colorScheme) private var colorScheme
    @Binding var isChargeViewPresented: Bool

    init(user: AppUser?, isChargeViewPresented: Binding<Bool>) {
        self.user = user
        self._isChargeViewPresented = isChargeViewPresented
    }

    var balanceFormatter: NumberFormatter {
        NumberFormatter.sharedAmountFormatter
    }

    @ViewBuilder
    private var qrCodeImage: some View {
        if let userID = user?.userID {
            Image(uiImage: AppQRCodeGenerator.generateQRCode(from: userID, isDarkMode: colorScheme == .dark))
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 150, height: 150)
                .padding(.vertical, 5)
        } else {
            Text(LocalizedStringKey("qr_generation_failed"))
                .foregroundColor(.red)
        }
    }

    var body: some View {
        let balance = user?.balance ?? 0
        let formattedBalance = balanceFormatter.string(from: NSNumber(value: balance)) ?? "\(balance)"
        VStack {
            qrCodeImage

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
                ChargeButton(action: {
                    NotificationCenter.default.post(name: Notification.Name("DismissOtherModalsBeforeCharge"), object: nil)
                    isChargeViewPresented = true
                })
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
        }
        .padding(.bottom, 0)
    }
}

/// Shared subview for all main user flows (Consumer, Merchant, Admin)
struct MiddleLayer: View {
    var numberFormatter: NumberFormatter {
        NumberFormatter.sharedAmountFormatter
    }
    var transactions: [AppTransaction]
    var user: AppUser?

    init(transactions: [AppTransaction], user: AppUser?) {
        // 取引履歴取得時にsenderIdがnilや空のトランザクションは除外する運用を想定（AppTransactionのイニシャライザでnilになるため通常起こらない想定）
        self.transactions = transactions.filter { !$0.senderId.isEmpty }
        self.user = user
    }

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
                    ForEach(displayedTransactions) { txn in
                        TransactionRowView(transaction: txn, numberFormatter: numberFormatter)
                            .padding(.vertical, 2)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
    }
}

/// 新たに追加: BottomLayer構造体
struct BottomLayer: View {
    var onSendByID: () -> Void
    var onQRScan: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onSendByID) {
                Text("IDで送信")
                    .frame(maxWidth: .infinity)
            }
            .modifier(ActionButtonStyle())

            Button(action: onQRScan) {
                Text("QRスキャン")
                    .frame(maxWidth: .infinity)
            }
            .modifier(ActionButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
    }
}

/// Shared subview for all main user flows (Consumer, Merchant, Admin)
struct BannerView: View {
    let message: String
    let isError: Bool

    init(message: String, isError: Bool) {
        self.message = message
        self.isError = isError
    }

    var body: some View {
        GeometryReader { geometry in
            VStack {
                HStack {
                    Spacer()
                    Text(message)
                        .foregroundColor(.white)
                        .padding()
                        .background(isError ? Color.red : Color.green)
                        .cornerRadius(10)
                        .frame(maxWidth: geometry.size.width * 0.9)
                    Spacer()
                }
                .padding(.top, 20)
                Spacer()
            }
        }
        .transition(.move(edge: .top))
        .animation(.spring, value: message)
        .frame(height: 80)
    }
}

/// Shared subview for all main user flows (Consumer, Merchant, Admin)
struct TransactionRowView: View {
    let transaction: AppTransaction
    let numberFormatter: NumberFormatter

    init(transaction: AppTransaction, numberFormatter: NumberFormatter) {
        self.transaction = transaction
        self.numberFormatter = numberFormatter
    }

    var body: some View {
        let info = transactionDisplayInfo(for: transaction)
        let result = formattedAmount(for: transaction, using: numberFormatter)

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

                Text(subtitleText)
                    .font(.subheadline)
                    .foregroundColor(.gray)

                Text(formattedJpDate(transaction.date))
                    .font(.subheadline)
                    .foregroundColor(.gray)
            }

            Spacer()

            Text("\(result.prefix)¥\(result.amount)")
                .font(.body)
                .foregroundColor(amountColor)
        }
        .padding(.vertical, 2)
    }

    private var amountColor: Color {
        let res = formattedAmount(for: transaction, using: numberFormatter)
        if res.amount == "0" || res.amount == "0.00" {
            return .primary
        }
        return res.prefix == "+" ? .green : .red
    }

    private var subtitleText: String {
        switch transaction.title {
        case "チャージ":
            return "残高のチャージ"
        case "送金":
            if let nickname = transaction.counterpartyNickname, !nickname.isEmpty {
                return "送金先: \(nickname)"
            } else {
                return transaction.subtitle
            }
        case "受け取り":
            if let storeName = transaction.counterpartyStoreName, !storeName.isEmpty {
                return "受け取り元: \(storeName)"
            } else {
                return transaction.subtitle
            }
        default:
            if let note = transaction.note, !note.isEmpty {
                return note
            } else {
                return transaction.subtitle
            }
        }
    }
}

/// QR code generation utility for user IDs, adapted to dark mode.
public struct AppQRCodeGenerator {
    public static func generateQRCode(from string: String, isDarkMode: Bool = false) -> UIImage {
        guard let data = string.data(using: .utf8) else { return UIImage() }
        let filter = CIFilter.qrCodeGenerator()
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("Q", forKey: "inputCorrectionLevel")
        guard let ciImage = filter.outputImage else { return UIImage() }
        let transformed = ciImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let fg = isDarkMode ? CIColor.white : CIColor.black
        let bg = isDarkMode ? CIColor.black : CIColor.white
        let falseColor = CIFilter.falseColor()
        falseColor.inputImage = transformed
        falseColor.color0 = fg
        falseColor.color1 = bg
        guard let colored = falseColor.outputImage else { return UIImage() }
        let context = CIContext()
        guard let cgImage = context.createCGImage(colored, from: colored.extent) else { return UIImage() }
        return UIImage(cgImage: cgImage)
    }
}

/// The following views should support the corresponding closures:
/// - IDSendView: should accept a closure `onRecipientSelected: (String?) -> Void` that is called when a recipient ID is selected (or nil if cancelled).
/// - QRScannerView: should accept a closure `onScan: (String?) -> Void` that is called with the scanned ID (or nil if cancelled).
/// - TransactionView: should accept a recipientID: String and a closure `onComplete: () -> Void` called when sending is completed or cancelled.


/// 以下、MerchantView/struct 修正例（showScannerのState削除し、@BindingでshowQRScannerを受け取る）
/// 例示コード（実際の実装ファイルに合わせて修正してください）
///
/// struct MerchantView: View {
///     var user: AppUser
///     @Binding var showQRScanner: Bool
///
///     var body: some View {
///         VStack {
///             // ... 既存UI ...
///
///             // ボタンは各Viewで個別管理
///
///             // (以前の .sheet(isPresented: $showScanner) でのQRScannerView表示コードは削除)
///         }
///     }
/// }
///
///
/// 以下、AdminView/struct 同様に修正例:
///
/// struct AdminView: View {
///     var user: AppUser
///     @Binding var showQRScanner: Bool
///
///     var body: some View {
///         VStack {
///             // ... 既存UI ...
///
///             // ボタンは各Viewで個別管理
///
///             // (以前の .sheet(isPresented: $showScanner) でのQRScannerView表示コードは削除)
///         }
///     }
/// }
///

