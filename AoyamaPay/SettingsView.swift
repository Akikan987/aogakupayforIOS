import SwiftUI
import UIKit
import Combine
import PhotosUI
import AVFoundation
import LocalAuthentication
import FirebaseAuth
import FirebaseFirestore
import SafariServices

class SoundPreviewer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var previewingSound: String?
    @Published var isPlaying: Bool = false
    private var audioPlayer: AVAudioPlayer?
    var playSoundInSilentMode: Bool = false

    func playSound(named soundName: String, silentMode: Bool) {
        guard let url = Bundle.main.url(forResource: soundName, withExtension: "wav") else {
            print("❌ サウンドファイルが見つかりません: \(soundName)")
            previewingSound = nil
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            if silentMode {
                try session.setCategory(.playback)
            } else {
                try session.setCategory(.ambient)
            }
            try session.setActive(true)
            if let player = audioPlayer, player.isPlaying {
                player.stop()
                player.currentTime = 0
            }
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.play()
            previewingSound = soundName
            isPlaying = true
        } catch {
            print("❌ サウンド再生に失敗しました: \(error.localizedDescription)")
            previewingSound = nil
            isPlaying = false
        }
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
        previewingSound = nil
    }
}

struct UserBackup: Codable {
    var userID: String
    var nickname: String
    var currencySymbol: String
}

struct TransactionBackup: Codable {
    var id: UUID
    var date: Date
    var amount: Double
    var note: String
    var recipientID: UUID
}

struct SettingsView: View {
    @State private var selectedLanguage: String = "日本語"
    
    @State private var versionTapCount = 0 // バージョンタップカウント
    @State private var showEasterEgg = false // イースターエッグ表示フラグ
    @AppStorage("appLockEnabled") private var isAppLockEnabled = false // アプリロック機能の状態管理
    @AppStorage("useFaceIDUnlock") private var useFaceIDUnlock: Bool = false
    @State private var showAppLockSetup = false
    @State private var isSettingNewPassword = true

    // 新規追加
    @State private var showShareApp = false // 「アプリを共有」表示用
    @State private var showFeedbackSheet = false // フィードバックシート表示用

    // --- AirPay settings ---
    @AppStorage("airPayAutoScan") private var airPayAutoScan: Bool = true
    @AppStorage("airPayAutoAccept") private var airPayAutoAccept: Bool = false
    // -----------------------

    @Environment(\.dismiss) var dismiss

    @AppStorage("playSoundInSilentMode") private var playSoundInSilentMode: Bool = false // マナーモード時も支払い音を鳴らす

    @AppStorage("selectedSendSound") private var selectedSendSound: String = "bundle" // デフォルトはビューン（bundle）
    let languages = ["日本語", "English", "한국어"]
    
    // Added mapping for language display names
    let languageDisplayNames: [String: String] = ["日本語": "日本語", "English": "English", "한국어": "한국어"]

    // ここでサウンドファイル名と表示名マッピングを追加
    let soundDisplayNames: [String: String] = [
        "bundle": "ビューン",
        "チャリーン": "チャリーン",
        "コイン": "コイン"
    ]
    
    @AppStorage("appTheme") private var appTheme: String = "システム設定"
    let themes = ["システム設定", "ライト", "ダーク"]
    
    @ObservedObject private var soundPreviewer = SoundPreviewer()

    // Added state for biometric error message
    @State private var biometricErrorMessage: String? = nil
    @State private var showBiometricError: Bool = false

    private var selectedLanguageLabel: String {
        switch selectedLanguage {
        case "日本語": return "日本語"
        case "English": return "English"
        case "한국어": return "한국어"
        default: return selectedLanguage
        }
    }
    
    var body: some View {
        // Fetch app version and build number from Info.plist
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
        
        return NavigationStack {
            Form {
                // 1. Section (no header): 使い方, アプリを共有, フィードバックを送信
                Section {
                    NavigationLink(destination: HowToUseView()) {
                        HStack(spacing: 12) {
                            Image(systemName: "questionmark.circle")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .foregroundColor(.accentColor)
                            Text("使い方")
                        }
                        .contentShape(Rectangle())
                    }
                    Button(action: { showShareApp = true }) {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .foregroundColor(.accentColor)
                            Text("アプリを共有")
                                .foregroundColor(.primary)
                        }
                    }
                    Button(action: { showFeedbackSheet = true }) {
                        HStack(spacing: 12) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .foregroundColor(.accentColor)
                            Text("フィードバックを送信")
                                .foregroundColor(.primary)
                        }
                    }
                }
                
                // 2. Section(header: "個人情報"): アカウントへ遷移
                Section(header: Text("個人情報").font(.caption).foregroundColor(.secondary)) {
                    NavigationLink(destination: AccountInfoView()) {
                        HStack {
                            Image(systemName: "person.crop.circle")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                                .foregroundColor(.accentColor)
                            Text("アカウント")
                                .foregroundColor(.primary)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                }
                
                // 3. Section(header: "一般"):
                // Reordered: 支払い音 first, then テーマ, then 言語
                Section(header: Text("一般").font(.caption).foregroundColor(.secondary)) {
                    NavigationLink(destination: SoundSettingsScreen(selectedSound: $selectedSendSound, playSoundInSilentMode: $playSoundInSilentMode, soundPreviewer: soundPreviewer, soundDisplayNames: soundDisplayNames)) {
                        HStack {
                            Text("支払い音")
                            Spacer()
                            Text(soundDisplayNames[selectedSendSound] ?? soundDisplayNames["bundle"]!)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    NavigationLink(destination: ThemeSelectionView(appTheme: $appTheme, applyTheme: applyTheme)) {
                        HStack {
                            Text("テーマ")
                                .foregroundColor(.primary)
                            Spacer()
                            Text(appTheme)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Button(action: {
                        if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(settingsURL)
                        }
                    }) {
                        HStack {
                            Text("言語")
                                .foregroundColor(.primary)
                                .font(.body)
                            Spacer()
                            Text(selectedLanguageLabel)
                                .foregroundColor(.gray)
                                .font(.body)
                            Image(systemName: "chevron.right")
                                .foregroundColor(.gray)
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }
                }
                
                // 4. Section(header: "セキュリティ"): アプリをロック トグル, Face IDトグル, パスワード変更ボタン
                Section(header: Text("セキュリティ").font(.caption).foregroundColor(.secondary)) {
                    Toggle("アプリをロック", isOn: $isAppLockEnabled)
                        .font(.body)
                        .animation(.easeInOut, value: isAppLockEnabled)
                        .onChange(of: isAppLockEnabled) { _, newValue in
                            withAnimation {
                                if newValue {
                                    useFaceIDUnlock = false
                                    showAppLockSetup = true
                                    isSettingNewPassword = true
                                } else {
                                    UserDefaults.standard.removeObject(forKey: "appLockPassword")
                                }
                                DispatchQueue.main.async {
                                    // Firebaseから取得したユーザーデータの保存処理などを書く場所
                                }
                            }
                        }
                    // Face IDで解除はパスワードが設定済みの場合のみ表示
                    if isAppLockEnabled && isFaceIDAvailable() {
                        Toggle("Face IDで解除", isOn: $useFaceIDUnlock)
                            .font(.body)
                            .onChange(of: useFaceIDUnlock) { _, enabled in
                                if enabled {
                                    let context = LAContext()
                                    context.localizedFallbackTitle = "" // Disable passcode fallback button label if desired
                                    var error: NSError?
                                    if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error), context.biometryType == .faceID {
                                        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Face IDでアプリロックを解除") { success, evalError in
                                            DispatchQueue.main.async {
                                                if success {
                                                    // Keep the toggle ON; Face ID is now active for unlock flow
                                                } else {
                                                    useFaceIDUnlock = false
                                                    biometricErrorMessage = (evalError as NSError?)?.localizedDescription ?? "Face IDの認証に失敗しました。"
                                                    showBiometricError = true
                                                }
                                            }
                                        }
                                    } else {
                                        DispatchQueue.main.async {
                                            useFaceIDUnlock = false
                                            biometricErrorMessage = error?.localizedDescription ?? "このデバイスではFace IDが使用できません。"
                                            showBiometricError = true
                                        }
                                    }
                                }
                            }
                    }
                    if isAppLockEnabled {
                        Button("パスワードを変更") {
                            showAppLockSetup = true
                            isSettingNewPassword = false
                        }
                        .font(.body)
                    }
                }
                
                // 5. Section(header: "青学ペイ"): バージョン, ビルド, 開発者, 応援するボタン
                Section(header: Text("青学ペイ").font(.caption).foregroundColor(.secondary)) {
                    HStack {
                        Text("バージョン")
                            .font(.body)
                        Spacer()
                        Text(appVersion)
                            .font(.body)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        versionTapCount += 1
                        if versionTapCount >= 10 {
                            showEasterEgg = true
                            versionTapCount = 0
                        }
                    }
                    HStack {
                        Text("ビルド")
                            .font(.body)
                        Spacer()
                        Text(buildNumber)
                            .font(.body)
                    }
                    NavigationLink(destination: DeveloperDetailView()) {
                        HStack {
                            Text("開発者")
                                .font(.body)
                            Spacer()
                            Text("Azul")
                                .foregroundColor(.gray)
                                .font(.body)
                        }
                    }
                    Button(action: {
                        if let url = URL(string: "https://buymeacoffee.com/azki") {
                            UIApplication.shared.open(url)
                        }
                    }) {
                        HStack {
                            Image(systemName: "heart.fill")
                                .foregroundColor(.red)
                            Text("開発者を応援する")
                                .font(.body)
                        }
                    }
                }
                
                // Bottom buttons for Sign Out and Delete Account
                // REMOVED per instructions
            }
            .navigationTitle("設定")
            .onAppear {
                selectedLanguage = UserDefaults.standard.string(forKey: "preferredLanguage") ?? "日本語"
                applyTheme(appTheme)
                // 起動時の処理が重い場合はここで非同期化検討
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("languageChanged"))) { _ in
                selectedLanguage = UserDefaults.standard.string(forKey: "preferredLanguage") ?? "日本語"
            }
            .alert("ありがとう！", isPresented: $showEasterEgg) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("エウンギじゃないよ、ウンギだよ！")
            }
            .alert("Face ID", isPresented: $showBiometricError) {
                Button("OK", role: .cancel) {
                    biometricErrorMessage = nil
                }
            } message: {
                Text(biometricErrorMessage ?? "")
            }
            .sheet(isPresented: $showAppLockSetup, onDismiss: {
                if UserDefaults.standard.string(forKey: "appLockPassword") == nil {
                    isAppLockEnabled = false
                }
            }) {
                AppLockSetupView(isPresented: $showAppLockSetup, isSettingNewPassword: $isSettingNewPassword)
            }
            .sheet(isPresented: $showShareApp) {
                ShareAppSheet(showShareApp: $showShareApp)
            }
            .sheet(isPresented: $showFeedbackSheet) {
                FeedbackWebSheet(showFeedbackSheet: $showFeedbackSheet)
            }
            .alert("本当にサインアウトしますか？", isPresented: $showSignOutConfirmation) {
                Button("キャンセル", role: .cancel) {}
                Button("サインアウト", role: .destructive) {
                    Task {
                        await signOut()
                    }
                }
            }
            .alert("本当に退会しますか？", isPresented: $showDeleteConfirmation) {
                Button("キャンセル", role: .cancel) {}
                Button("退会", role: .destructive) {
                    Task {
                        await deleteAccount()
                        NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
                    }
                }
            }
        }
    }
    
    private func applyTheme(_ theme: String) {
        DispatchQueue.main.async {
            guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
            guard let window = windowScene.windows.first else { return }
            switch theme {
            case "ライト":
                window.overrideUserInterfaceStyle = .light
            case "ダーク":
                window.overrideUserInterfaceStyle = .dark
            default:
                window.overrideUserInterfaceStyle = .unspecified
            }
        }
    }
    
    // Added helper function to check Face ID availability with a single context instance
    private func isFaceIDAvailable() -> Bool {
        let context = LAContext()
        var error: NSError?
        let can = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        return can && context.biometryType == .faceID
    }

    // 各種アクションの処理（空のまま残す）
    private func changeProfileImage() {
        // Removed per instructions
    }

    private func changeQRBackground() {
        // Removed per instructions
    }

    private func customizeGreetings() {
        // Removed per instructions
    }
    
    // MARK: - Sign Out and Delete Account States and Functions
    
    @State private var isPerformingSignOut = false
    @State private var isPerformingDelete = false
    @State private var showDeleteConfirmation = false
    @State private var showSignOutConfirmation = false
    
    private func signOut() async {
        isPerformingSignOut = true
        do {
            try Auth.auth().signOut()
            DispatchQueue.main.async {
                dismiss()
                NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
            }
        } catch {
            DispatchQueue.main.async {
                // You can add error alert here if needed
            }
        }
        isPerformingSignOut = false
    }
    
    private func deleteAccount() async {
        isPerformingDelete = true
        guard let user = Auth.auth().currentUser else {
            // Handle error if needed
            isPerformingDelete = false
            return
        }
        
        do {
            // Delete Firestore user document first
            let db = Firestore.firestore()
            try await db.collection("users").document(user.uid).delete()
            
            // Delete Firebase Auth user
            try await user.delete()
            
            DispatchQueue.main.async {
                dismiss()
                NotificationCenter.default.post(name: Notification.Name("UserDidSignOut"), object: nil)
            }
        } catch {
            DispatchQueue.main.async {
                // Handle error if needed
            }
        }
        isPerformingDelete = false
    }
}

// 新規追加：AccountInfoViewをSettingsView内に定義（Firebaseから取得前提のコメント記載）
extension SettingsView {
    struct AccountInfoView: View {
        // Firebaseからユーザーデータを取得し表示する前提

        @Environment(\.dismiss) private var dismiss
        
        // User fields
        @State private var nickname: String = "-"
        @State private var userID: String = "-"
        @State private var email: String = "-"
        @State private var kanjiLastName: String = "-"
        @State private var kanjiFirstName: String = "-"
        @State private var kanaLastName: String = "-"
        @State private var kanaFirstName: String = "-"
        @State private var birthDateString: String = "-"
        @State private var birthDate: Date = Date()
        @State private var faculty: String = "-"
        @State private var department: String = "-"
        @State private var studentID: String = "-"
        @State private var phoneNumber: String = "-"
        
        // Merchant (club/circle) specific fields
        @State private var storeName: String = "-"
        @State private var bankName: String = "-"
        @State private var bankBranch: String = "-"
        @State private var bankAccountType: String = "-"
        @State private var bankAccountNumber: String = "-"
        @State private var bankAccountHolder: String = "-"
        @State private var merchantPhoneNumber: String = "-"
        
        // Account type: "consumer" or "merchant"
        @State private var userType: String = ""
        
        // UIDを保持（FirestoreのdocumentIDを主IDとして管理）
        @State private var uid: String = "-"
        
        // Loading and error states
        @State private var isLoading: Bool = true
        @State private var errorMessage: String?
        
        // 新たに追加するリロード用フラグ
        @State private var shouldReload: Bool = false
        
        // Sign out and delete account states
        @State private var showDeleteConfirmation = false
        @State private var isPerformingSignOut = false
        @State private var isPerformingDelete = false
        @State private var errorAlertMessage: String?
        @State private var showErrorAlert: Bool = false
        
        // Added sign out confirmation state
        @State private var showSignOutConfirmation = false

        // For presenting AccountEditView fullScreenCover
        @State private var showEditFullScreenCover: Bool = false

        var body: some View {
            NavigationStack {
                Group {
                    if isLoading {
                        VStack(spacing: 8) {
                            ProgressView()
                            Text("ユーザー情報を読み込み中...")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let error = errorMessage {
                        VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.largeTitle)
                                .foregroundColor(.red)
                            Text("ユーザー情報の読み込みに失敗しました。")
                                .font(.headline)
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Button(action: {
                                loadUserData()
                            }) {
                                Text("再試行")
                            }
                            .padding(.top, 8)
                        }
                        .multilineTextAlignment(.center)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        // Use Form with grouped Sections for read-only display
                        Form {
                            if userType == "merchant" {
                                Section(header: Text("基本情報")) {
                                    infoRow(title: "店舗・サークル名", value: storeName)
                                    infoRow(title: "電話番号", value: merchantPhoneNumber)
                                    infoRow(title: "UID", value: uid) // UIDを表示
                                }
                                Section(header: Text("銀行口座情報")) {
                                    infoRow(title: "銀行名", value: bankName)
                                    infoRow(title: "支店名", value: bankBranch)
                                    infoRow(title: "口座種別", value: bankAccountType)
                                    infoRow(title: "口座番号", value: bankAccountNumber)
                                    infoRow(title: "口座名義", value: bankAccountHolder)
                                }
                            } else {
                                Section(header: Text("基本情報")) {
                                    infoRow(title: "ニックネーム", value: nickname)
                                    infoRow(title: "ユーザーID", value: userID)
                                    infoRow(title: "メール", value: email)
                                    infoRow(title: "UID", value: uid) // UIDを表示
                                }
                                Section(header: Text("氏名（漢字）")) {
                                    infoRow(title: "漢字氏名（姓）", value: kanjiLastName)
                                    infoRow(title: "漢字氏名（名）", value: kanjiFirstName)
                                }
                                Section(header: Text("氏名（カナ）")) {
                                    infoRow(title: "カナ氏名（セイ）", value: kanaLastName)
                                    infoRow(title: "カナ氏名（メイ）", value: kanaFirstName)
                                }
                                Section(header: Text("生年月日")) {
                                    infoRow(title: "生年月日", value: birthDateString)
                                }
                                Section(header: Text("学部・学科")) {
                                    infoRow(title: "学部", value: faculty)
                                    infoRow(title: "学科", value: department)
                                }
                                Section(header: Text("その他")) {
                                    infoRow(title: "学生番号", value: studentID)
                                    infoRow(title: "電話番号", value: phoneNumber)
                                }
                            }

                            // Bottom buttons for Sign Out and Delete Account
                            Section {
                                Button("サインアウト") {
                                    showSignOutConfirmation = true
                                }
                                .foregroundColor(.blue)
                                .font(.body)

                                Button("退会") {
                                    showDeleteConfirmation = true
                                }
                                .font(.body)
                                .foregroundColor(.red)
                            }
                        }
                        .navigationTitle("アカウント")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("編集") {
                                    // Present AccountEditView as fullScreenCover with current values
                                    showEditFullScreenCover = true
                                }
                                .disabled(isPerformingSignOut || isPerformingDelete)
                            }
                        }
                        .fullScreenCover(isPresented: $showEditFullScreenCover) {
                            buildAccountEditView()
                        }
                        .onChange(of: shouldReload) { _ in
                            loadUserData()
                        }
                        .alert("本当にサインアウトしますか？", isPresented: $showSignOutConfirmation) {
                            Button("キャンセル", role: .cancel) {}
                            Button("サインアウト", role: .destructive) {
                                Task { await signOut() }
                            }
                        }
                        .alert("本当に退会しますか？", isPresented: $showDeleteConfirmation) {
                            Button("キャンセル", role: .cancel) {}
                            Button("退会", role: .destructive) {
                                Task {
                                    await deleteAccount()
                                    NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
                                }
                            }
                        }
                    }
                }
                .onAppear {
                    loadUserData()
                }
                .alert("エラー", isPresented: $showErrorAlert) {
                    Button("OK", role: .cancel) {
                        errorAlertMessage = nil
                    }
                } message: {
                    Text(errorAlertMessage ?? "")
                }
            }
        }
        
        @ViewBuilder
        private func infoRow(title: String, value: String) -> some View {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(value.isEmpty ? "-" : value)
                    .font(.body)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.trailing)
            }
        }
        
        @ViewBuilder
        private func buildAccountEditView() -> some View {
            AccountEditView(
                initialUserType: userType,
                initialNickname: nickname,
                initialUserID: userID,
                initialEmail: email,
                initialKanjiLastName: kanjiLastName,
                initialKanjiFirstName: kanjiFirstName,
                initialKanaLastName: kanaLastName,
                initialKanaFirstName: kanaFirstName,
                initialBirthDate: birthDate,
                initialFaculty: faculty,
                initialDepartment: department,
                initialStudentID: studentID,
                initialPhoneNumber: phoneNumber,
                initialStoreName: storeName,
                initialBankName: bankName,
                initialBankBranch: bankBranch,
                initialBankAccountType: bankAccountType,
                initialBankAccountNumber: bankAccountNumber,
                initialBankAccountHolder: bankAccountHolder,
                initialMerchantPhoneNumber: merchantPhoneNumber,
                onSaved: {
                    showEditFullScreenCover = false
                    shouldReload.toggle()
                }
            )
        }
        
        private func loadUserData() {
            isLoading = true
            errorMessage = nil
            
            guard let currentUser = Auth.auth().currentUser else {
                errorMessage = "ログイン状態が無効です。"
                isLoading = false
                return
            }
            
            // FirestoreのdocumentIDをuidとして使用（uidを主IDとする）
            uid = currentUser.uid
            
            let db = Firestore.firestore()
            let userDoc = db.collection("users").document(uid)
            
            userDoc.getDocument { document, error in
                DispatchQueue.main.async {
                    if let error = error {
                        self.errorMessage = "データの取得中にエラーが発生しました: \(error.localizedDescription)"
                        self.isLoading = false
                        return
                    }
                    guard let doc = document, doc.exists, let data = doc.data() else {
                        self.errorMessage = "ユーザーデータが存在しません。"
                        self.isLoading = false
                        return
                    }
                    
                    // userTypeで一元管理
                    self.userType = (data["userType"] as? String) ?? "consumer"
                    
                    if self.userType == "merchant" {
                        self.storeName = (data["storeName"] as? String) ?? "-"
                        self.bankName = (data["bankName"] as? String) ?? "-"
                        self.bankBranch = (data["bankBranch"] as? String) ?? "-"
                        self.bankAccountType = (data["bankAccountType"] as? String) ?? "-"
                        self.bankAccountNumber = (data["bankAccountNumber"] as? String) ?? "-"
                        self.bankAccountHolder = (data["bankAccountHolder"] as? String) ?? "-"
                        self.merchantPhoneNumber = (data["phoneNumber"] as? String) ?? "-"
                    } else {
                        self.nickname = (data["nickname"] as? String) ?? "-"
                        self.userID = (data["userID"] as? String) ?? "-"
                        self.email = (data["email"] as? String) ?? "-"
                        self.kanjiLastName = (data["lastNameKanji"] as? String) ?? "-"
                        self.kanjiFirstName = (data["firstNameKanji"] as? String) ?? "-"
                        self.kanaLastName = (data["lastNameKana"] as? String) ?? "-"
                        self.kanaFirstName = (data["firstNameKana"] as? String) ?? "-"
                        if let timestamp = data["birthDate"] as? Timestamp {
                            let date = timestamp.dateValue()
                            let formatter = DateFormatter()
                            formatter.dateStyle = .medium
                            formatter.locale = Locale(identifier: "ja_JP")
                            self.birthDateString = formatter.string(from: date)
                            self.birthDate = date
                        } else {
                            self.birthDateString = "-"
                            self.birthDate = Date()
                        }
                        self.faculty = (data["faculty"] as? String) ?? "-"
                        self.department = (data["department"] as? String) ?? "-"
                        self.studentID = (data["studentID"] as? String) ?? "-"
                        self.phoneNumber = (data["phoneNumber"] as? String) ?? "-"
                    }
                    
                    self.isLoading = false
                }
            }
        }
        
        private func signOut() async {
            isPerformingSignOut = true
            do {
                try Auth.auth().signOut()
                DispatchQueue.main.async {
                    dismiss()
                    NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
                }
            } catch {
                DispatchQueue.main.async {
                    errorAlertMessage = "サインアウトに失敗しました: \(error.localizedDescription)"
                    showErrorAlert = true
                }
            }
            isPerformingSignOut = false
        }
        
        private func deleteAccount() async {
            isPerformingDelete = true
            guard let user = Auth.auth().currentUser else {
                errorAlertMessage = "ユーザーが認証されていません。"
                showErrorAlert = true
                isPerformingDelete = false
                return
            }
            
            do {
                // Delete Firestore user document first
                let db = Firestore.firestore()
                try await db.collection("users").document(user.uid).delete()
                
                // Delete Firebase Auth user
                try await user.delete()
                
                DispatchQueue.main.async {
                    dismiss()
                    NotificationCenter.default.post(name: Notification.Name("UserDidSignOut"), object: nil)
                }
            } catch {
                DispatchQueue.main.async {
                    errorAlertMessage = "アカウントの削除に失敗しました: \(error.localizedDescription)"
                    showErrorAlert = true
                }
            }
            isPerformingDelete = false
        }
    }
    
    // AccountEditModalView → AccountEditViewへ名称変更、モーダルではなく通常のNavigationStack画面に変更
    struct AccountEditView: View {
        // Firebaseからユーザーデータを取得・保存する前提
        
        @Environment(\.dismiss) private var dismiss
        
        let initialUserType: String
        let initialNickname: String
        let initialUserID: String
        let initialEmail: String
        let initialKanjiLastName: String
        let initialKanjiFirstName: String
        let initialKanaLastName: String
        let initialKanaFirstName: String
        let initialBirthDate: Date
        let initialFaculty: String
        let initialDepartment: String
        let initialStudentID: String
        let initialPhoneNumber: String
        
        let initialStoreName: String
        let initialBankName: String
        let initialBankBranch: String
        let initialBankAccountType: String
        let initialBankAccountNumber: String
        let initialBankAccountHolder: String
        let initialMerchantPhoneNumber: String
        
        // onSaved callback to notify parent view of save completion
        var onSaved: (() -> Void)? = nil
        
        // Country code tuples: (display name with code, code only)
        static let countryCodes: [(name: String, code: String)] = [
            ("日本 (+81)", "+81"),
            ("米国 (+1)", "+1"),
            ("韓国 (+82)", "+82"),
            ("中国 (+86)", "+86"),
            ("イギリス (+44)", "+44"),
            ("ドイツ (+49)", "+49"),
            ("フランス (+33)", "+33"),
            ("オーストラリア (+61)", "+61"),
            ("カナダ (+1)", "+1"),
            ("インド (+91)", "+91")
        ]
        
        @State private var userType: String = ""
        @State private var nickname: String = ""
        @State private var userID: String = ""
        @State private var email: String = ""
        @State private var kanjiLastName: String = ""
        @State private var kanjiFirstName: String = ""
        @State private var kanaLastName: String = ""
        @State private var kanaFirstName: String = ""
        @State private var birthDate: Date = Date()
        @State private var faculty: String = ""
        @State private var department: String = ""
        @State private var studentID: String = ""
        @State private var phoneNumber: String = ""
        @State private var selectedCountryCode: String = "+81" // default Japan
        
        @State private var storeName: String = ""
        @State private var bankName: String = ""
        @State private var bankBranch: String = ""
        @State private var bankAccountType: String = ""
        @State private var bankAccountNumber: String = ""
        @State private var bankAccountHolder: String = ""
        @State private var merchantPhoneNumber: String = ""
        @State private var selectedMerchantCountryCode: String = "+81" // default Japan
        
        @State private var errorMessage: String = ""
        @State private var showError: Bool = false
        @State private var isSaving: Bool = false

        // Added userID-specific error state
        @State private var userIDError: String? = nil
        
        var body: some View {
            NavigationStack {
                Form {
                    if userType == "merchant" {
                        Section(header: Text("基本情報")) {
                            TextField("クラブ・サークル名", text: $storeName)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            HStack {
                                Picker("国番号", selection: $selectedMerchantCountryCode) {
                                    ForEach(Self.countryCodes, id: \.code) { code in
                                        Text(code.name).tag(code.code)
                                    }
                                }
                                .pickerStyle(MenuPickerStyle())
                                .frame(width: 120)
                                TextField("電話番号", text: $merchantPhoneNumber)
                                    .keyboardType(.phonePad)
                                    .disableAutocorrection(true)
                                    .autocapitalization(.none)
                            }
                        }
                        Section(header: Text("銀行口座情報")) {
                            TextField("銀行名", text: $bankName)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            TextField("支店名", text: $bankBranch)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            TextField("口座種別", text: $bankAccountType)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            TextField("口座番号", text: $bankAccountNumber)
                                .keyboardType(.numberPad)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                            TextField("口座名義", text: $bankAccountHolder)
                                .disableAutocorrection(true)
                                .autocapitalization(.none)
                        }
                    } else {
                        Section(header: Text("基本情報")) {
                            TextField("ニックネーム", text: $nickname)
                            TextField("ユーザーID", text: $userID)
                                .keyboardType(.asciiCapable)
                                .autocorrectionDisabled(true)
                                .autocapitalization(.none)
                                // Added .onChange to validate userID asynchronously
                                .onChange(of: userID) { newValue in
                                    Task {
                                        await validateUserID()
                                    }
                                }
                            // Show userID error if any
                            if let userIDError = userIDError {
                                Text(userIDError)
                                    .foregroundColor(.red)
                                    .font(.caption)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal)
                            }
                            TextField("メール", text: $email)
                                .keyboardType(.emailAddress)
                                .autocorrectionDisabled(true)
                                .autocapitalization(.none)
                        }
                        Section(header: Text("氏名（漢字）")) {
                            TextField("姓", text: $kanjiLastName)
                            TextField("名", text: $kanjiFirstName)
                        }
                        Section(header: Text("氏名（カナ）")) {
                            TextField("セイ", text: $kanaLastName)
                            TextField("メイ", text: $kanaFirstName)
                        }
                        Section(header: Text("生年月日")) {
                            DatePicker("生年月日を選択", selection: $birthDate, displayedComponents: [.date])
                                .datePickerStyle(.compact)
                                .environment(\.locale, Locale(identifier: "ja_JP"))
                        }
                        Section(header: Text("学部・学科")) {
                            TextField("学部", text: $faculty)
                            TextField("学科", text: $department)
                        }
                        Section(header: Text("その他")) {
                            HStack {
                                Picker("国番号", selection: $selectedCountryCode) {
                                    ForEach(Self.countryCodes, id: \.code) { code in
                                        Text(code.name).tag(code.code)
                                    }
                                }
                                .pickerStyle(MenuPickerStyle())
                                .frame(width: 120)
                                TextField("電話番号", text: $phoneNumber)
                                    .keyboardType(.phonePad)
                                    .autocorrectionDisabled(true)
                                    .autocapitalization(.none)
                            }
                            TextField("学生番号", text: $studentID)
                                .keyboardType(.asciiCapable)
                                .autocorrectionDisabled(true)
                                .autocapitalization(.none)
                        }
                    }
                    if showError && !errorMessage.isEmpty {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    if isSaving {
                        ProgressView()
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .navigationTitle("アカウント編集")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("キャンセル") {
                            dismiss()
                        }
                        .disabled(isSaving)
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("保存") {
                            guard !isSaving else { return }
                            Task {
                                // Await validateUserID before saving
                                await validateUserID()
                                if userIDError != nil {
                                    errorMessage = userIDError ?? "ユーザーIDに問題があります"
                                    showError = true
                                    return
                                }
                                if validate() {
                                    await saveWithFirestore()
                                }
                            }
                        }
                        .disabled(isSaving)
                        .tint(.blue)
                    }
                }
                .onAppear {
                    userType = initialUserType
                    nickname = initialNickname
                    userID = initialUserID
                    email = initialEmail
                    kanjiLastName = initialKanjiLastName
                    kanjiFirstName = initialKanjiFirstName
                    kanaLastName = initialKanaLastName
                    kanaFirstName = initialKanaFirstName
                    birthDate = initialBirthDate
                    faculty = initialFaculty
                    department = initialDepartment
                    studentID = initialStudentID

                    let phone = initialPhoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !phone.isEmpty {
                        var foundCode: String? = nil
                        for country in Self.countryCodes.sorted(by: { $0.code.count > $1.code.count }) {
                            if phone.hasPrefix(country.code) {
                                foundCode = country.code
                                var trimmedNumber = phone
                                trimmedNumber.removeFirst(country.code.count)
                                phoneNumber = trimmedNumber
                                selectedCountryCode = foundCode!
                                break
                            }
                        }
                        if foundCode == nil {
                            selectedCountryCode = "+81"
                            phoneNumber = phone
                        }
                    } else {
                        phoneNumber = ""
                        selectedCountryCode = "+81"
                    }

                    let merchantPhone = initialMerchantPhoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !merchantPhone.isEmpty {
                        var foundCode: String? = nil
                        for country in Self.countryCodes.sorted(by: { $0.code.count > $1.code.count }) {
                            if merchantPhone.hasPrefix(country.code) {
                                foundCode = country.code
                                var trimmedNumber = merchantPhone
                                trimmedNumber.removeFirst(country.code.count)
                                merchantPhoneNumber = trimmedNumber
                                selectedMerchantCountryCode = foundCode!
                                break
                            }
                        }
                        if foundCode == nil {
                            selectedMerchantCountryCode = "+81"
                            merchantPhoneNumber = merchantPhone
                        }
                    } else {
                        merchantPhoneNumber = ""
                        selectedMerchantCountryCode = "+81"
                    }

                    showError = false
                    errorMessage = ""
                    isSaving = false
                    userIDError = nil
                }
            }
        }
        
        private func validate() -> Bool {
            var isValid = true
            errorMessage = ""
            showError = false
            
            if userType == "merchant" {
                // 店舗・口座関連の最低限のバリデーションは任意（ここでは省略）
            } else {
                if nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "ニックネームを入力してください"
                    isValid = false
                }
                else if userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "ユーザーIDを入力してください"
                    isValid = false
                }
                else if userIDError != nil {
                    // Added check for userIDError to prevent saving if invalid
                    isValid = false
                }
                else if !isValidEmail(email) {
                    errorMessage = "有効なメールアドレスを入力してください"
                    isValid = false
                }
                else if kanjiLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "漢字氏名（姓）を入力してください"
                    isValid = false
                }
                else if kanjiFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "漢字氏名（名）を入力してください"
                    isValid = false
                }
                else if kanaLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "カナ氏名（セイ）を入力してください"
                    isValid = false
                }
                else if kanaFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "カナ氏名（メイ）を入力してください"
                    isValid = false
                }
                else if studentID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "学生番号を入力してください"
                    isValid = false
                }
                else if !phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isValidPhoneNumber(phoneNumber) {
                    errorMessage = "有効な電話番号を入力してください"
                    isValid = false
                }
            }
            
            showError = !isValid
            return isValid
        }
        
        private func isValidEmail(_ email: String) -> Bool {
            let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
            let predicate = NSPredicate(format:"SELF MATCHES %@", emailRegex)
            return predicate.evaluate(with: email)
        }
        
        private func isValidPhoneNumber(_ phone: String) -> Bool {
            let phoneRegex = "^[0-9\\-\\(\\)\\s]{10,15}$"
            let predicate = NSPredicate(format: "SELF MATCHES %@", phoneRegex)
            return predicate.evaluate(with: phone)
        }
        
        private func save() {
            // Firestoreに保存前にローカルなどに保存する処理があればここに実装
        }
        
        private func formatPhoneNumberToE164(phoneNumber: String, countryCode: String) -> String {
            var number = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            if number.hasPrefix("0") {
                number.removeFirst()
            }
            return countryCode + number
        }
        
        // Added async userID validation function
        private func validateUserID() async {
            // Trim userID before validation
            let trimmedUserID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Check empty
            if trimmedUserID.isEmpty {
                DispatchQueue.main.async {
                    self.userIDError = "ユーザーIDを入力してください"
                }
                return
            }
            // Length check 3-20
            if trimmedUserID.count < 3 || trimmedUserID.count > 20 {
                DispatchQueue.main.async {
                    self.userIDError = "ユーザーIDは3～20文字で入力してください"
                }
                return
            }
            // Allowed characters check: only alphanumeric, underscore, hyphen
            let allowedChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
            if trimmedUserID.rangeOfCharacter(from: allowedChars.inverted) != nil {
                DispatchQueue.main.async {
                    self.userIDError = "ユーザーIDには英数字、アンダースコア、ハイフンのみ使用可能です"
                }
                return
            }
            
            // Call Cloud Function 'findUser' to check uniqueness
            do {
                let url = URL(string: "https://us-central1-yourproject.cloudfunctions.net/findUser")! // Replace with actual URL
                
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                
                let body = ["userID": trimmedUserID]
                request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
                
                let (data, response) = try await URLSession.shared.data(for: request)
                
                guard let httpResponse = response as? HTTPURLResponse,
                      httpResponse.statusCode == 200 else {
                    DispatchQueue.main.async {
                        self.userIDError = "ユーザーIDの検証に失敗しました"
                    }
                    return
                }
                
                // Parse response JSON expecting { "exists": Bool, "uid": String? }
                if let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                   let exists = json["exists"] as? Bool {
                    if exists {
                        // If exists, check if uid matches current user uid
                        let foundUID = json["uid"] as? String ?? ""
                        if foundUID != Auth.auth().currentUser?.uid {
                            DispatchQueue.main.async {
                                self.userIDError = "このユーザーIDは既に使用されています"
                            }
                        } else {
                            DispatchQueue.main.async {
                                self.userIDError = nil
                            }
                        }
                    } else {
                        DispatchQueue.main.async {
                            self.userIDError = nil
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        self.userIDError = "ユーザーIDの検証に失敗しました"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.userIDError = "ユーザーIDの検証に失敗しました"
                }
            }
        }
        
        private func saveWithFirestore() async {
            isSaving = true
            errorMessage = ""
            showError = false
            
            // Ensure userID is trimmed before validation and saving
            userID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Await userID validation before saving
            await validateUserID()
            if userIDError != nil {
                DispatchQueue.main.async {
                    errorMessage = userIDError ?? "ユーザーIDに問題があります"
                    showError = true
                    isSaving = false
                }
                return
            }
            
            guard let uid = Auth.auth().currentUser?.uid else {
                errorMessage = "ユーザーが認証されていません。"
                showError = true
                isSaving = false
                return
            }
            
            // Construct payload dictionary with nil for empty strings to match backend null handling
            // All user updates now performed via Cloud Functions per backend spec.
            var data: [String: Any?] = [:]
            
            if userType == "merchant" {
                data = [
                    "userType": "merchant",
                    "storeName": storeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : storeName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "phoneNumber": merchantPhoneNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : formatPhoneNumberToE164(phoneNumber: merchantPhoneNumber, countryCode: selectedMerchantCountryCode),
                    "bankName": bankName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : bankName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankBranch": bankBranch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : bankBranch.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountType": bankAccountType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : bankAccountType.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountNumber": bankAccountNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : bankAccountNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountHolder": bankAccountHolder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : bankAccountHolder.trimmingCharacters(in: .whitespacesAndNewlines)
                ]
            } else {
                data = [
                    "userType": "consumer",
                    "nickname": nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                    "userID": userID,
                    "email": email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : email.trimmingCharacters(in: .whitespacesAndNewlines),
                    "lastNameKanji": kanjiLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kanjiLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "firstNameKanji": kanjiFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kanjiFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "lastNameKana": kanaLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kanaLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "firstNameKana": kanaFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : kanaFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "birthDate": birthDate,
                    "faculty": faculty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : faculty.trimmingCharacters(in: .whitespacesAndNewlines),
                    "department": department.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : department.trimmingCharacters(in: .whitespacesAndNewlines),
                    "studentID": studentID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : studentID.trimmingCharacters(in: .whitespacesAndNewlines),
                    "phoneNumber": phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : formatPhoneNumberToE164(phoneNumber: phoneNumber, countryCode: selectedCountryCode)
                ]
            }
            
            // Add UID to data for Cloud Function
            var dataWithUID = data
            dataWithUID["uid"] = uid
            
            do {
                let url = URL(string: "https://us-central1-yourproject.cloudfunctions.net/updateUser")! // Replace with your Cloud Function URL
                
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                
                // Convert [String: Any?] to [String: Any] by filtering out nils (Functions SDK treats missing keys as null automatically)
                let filteredData = dataWithUID.compactMapValues { $0 }
                
                request.httpBody = try JSONSerialization.data(withJSONObject: filteredData, options: [])
                
                let (responseData, response) = try await URLSession.shared.data(for: request)
                
                guard let httpResponse = response as? HTTPURLResponse else {
                    DispatchQueue.main.async {
                        errorMessage = "ユーザーデータの更新に失敗しました"
                        showError = true
                        isSaving = false
                    }
                    return
                }
                
                if httpResponse.statusCode == 200 {
                    // Optionally parse responseData JSON for success confirmation
                    DispatchQueue.main.async {
                        save()
                        isSaving = false
                        dismiss()
                        onSaved?()
                    }
                } else {
                    // Try to decode error from Cloud Function response
                    var errorMsg = "ユーザーデータの更新に失敗しました"
                    if let errorResponse = try? JSONSerialization.jsonObject(with: responseData, options: []) as? [String: Any],
                       let errorDict = errorResponse["error"] as? [String: Any],
                       let status = errorDict["status"] as? String,
                       let message = errorDict["message"] as? String {
                        // Map status to user-friendly messages if needed
                        if status == "INVALID_ARGUMENT" {
                            errorMsg = message
                        }
                    }
                    DispatchQueue.main.async {
                        errorMessage = errorMsg
                        showError = true
                        isSaving = false
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    errorMessage = "ユーザーデータの更新に失敗しました: \(error.localizedDescription)"
                    showError = true
                    isSaving = false
                }
            }
        }
    }
}

struct AppLockSetupView: View {
    @Binding var isPresented: Bool
    @Binding var isSettingNewPassword: Bool

    @State private var pin: String = ""
    @State private var confirmPin: String = ""
    @State private var currentPin: String = ""

    @State private var showConfirmInput = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 48) {
                Spacer()

                // まずパスワード新規・変更を明示的に分岐
                if !isSettingNewPassword {
                    UnifiedPinPadView(
                        pin: $currentPin,
                        maxDigits: 4,
                        errorMessage: errorMessage,
                        instructionText: "現在のパスコードを入力",
                        onComplete: {
                            errorMessage = nil
                            let savedPassword = UserDefaults.standard.string(forKey: "appLockPassword") ?? ""
                            if currentPin != savedPassword {
                                errorMessage = "現在のパスコードが違います"
                                currentPin = ""
                                pin = ""
                                confirmPin = ""
                                showConfirmInput = false
                            } else {
                                // 正しければ新しいPIN設定モードに遷移
                                isSettingNewPassword = true
                                currentPin = ""
                                pin = ""
                                confirmPin = ""
                                showConfirmInput = false
                                errorMessage = nil
                            }
                        }
                    )
                } else {
                    // 新しいパスワード入力→確認の流れ
                    UnifiedPinPadView(
                        pin: showConfirmInput ? $confirmPin : $pin,
                        maxDigits: 4,
                        errorMessage: errorMessage,
                        instructionText: showConfirmInput ? "もう一度入力してください" : "新しいパスコードを入力",
                        onComplete: {
                            errorMessage = nil
                            if showConfirmInput {
                                if pin != confirmPin {
                                    errorMessage = "パスワードが違います"
                                    pin = ""
                                    confirmPin = ""
                                    showConfirmInput = false // 最初からやり直し
                                } else {
                                    UserDefaults.standard.set(pin, forKey: "appLockPassword")
                                    isPresented = false
                                }
                            } else {
                                showConfirmInput = true
                                confirmPin = ""
                            }
                        }
                    )
                }

                Spacer()
            }
            .background(Color(.systemBackground))
            .padding(.horizontal, 32)
            .navigationTitle(isSettingNewPassword ? "パスコード設定" : "パスコード変更")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}

struct SafariWebView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        return SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

private struct FeedbackWebSheet: View {
    @Binding var showFeedbackSheet: Bool
    @Environment(\.dismiss) private var dismiss
    let feedbackURL = URL(string: "https://forms.gle/nyhmEE1jC6WZqUUx9")!
    var body: some View {
        NavigationStack {
            SafariWebView(url: feedbackURL)
                .navigationTitle("フィードバック")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: { dismiss() }) { Image(systemName: "xmark") }
                        .accessibilityLabel("閉じる")
                    }
                }
        }
    }
}

private struct ShareAppSheet: View {
    @Binding var showShareApp: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            WebView(htmlFileName: "share")
                .navigationTitle("アプリ共有")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(action: { dismiss() }) { Image(systemName: "xmark") }
                        .accessibilityLabel("閉じる")
                    }
                }
        }
    }
}

import WebKit

struct HowToUseView: View {
    var body: some View {
        // Display the "howto.html" file in the WebView
        WebView(htmlFileName: "howto")
            .navigationTitle("使い方")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct WebView: UIViewRepresentable {
    let htmlFileName: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        if let url = Bundle.main.url(forResource: htmlFileName, withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

extension SettingsView {
    /// 新規追加: SoundSettingsScreen
    struct SoundSettingsScreen: View {
        @Binding var selectedSound: String
        @Binding var playSoundInSilentMode: Bool
        @ObservedObject var soundPreviewer: SoundPreviewer
        let soundDisplayNames: [String: String]
        
        let sounds = ["bundle", "チャリーン", "コイン"]
        
        var body: some View {
            Form {
                Section {
                    Toggle("マナーモード時も支払い音を鳴らす", isOn: $playSoundInSilentMode)
                        .font(.body)
                }
                
                Section(header: Text("支払い音")) {
                    ForEach(sounds, id: \.self) { sound in
                        HStack {
                            if sound == selectedSound {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                            Text(soundDisplayNames[sound] ?? soundDisplayNames["bundle"]!)
                            Spacer()
                            Button(action: {
                                soundPreviewer.playSound(named: sound, silentMode: playSoundInSilentMode)
                            }) {
                                Image(systemName: "play.fill")
                                    .foregroundColor(.accentColor)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedSound = sound
                        }
                    }
                }
            }
            .navigationTitle("支払い音")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// 新規追加: ThemeSelectionView
struct ThemeSelectionView: View {
    @Binding var appTheme: String
    var applyTheme: (String) -> Void
    
    let themes = ["システム設定", "ライト", "ダーク"]
    
    var body: some View {
        List {
            ForEach(themes, id: \.self) { theme in
                HStack {
                    Text(theme)
                    Spacer()
                    if theme == appTheme {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    appTheme = theme
                    applyTheme(theme)
                }
            }
        }
        .navigationTitle("テーマ設定")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DeveloperDetailView: View {
    var body: some View {
        WebView(htmlFileName: "team")
            .navigationTitle("開発者")
            .navigationBarTitleDisplayMode(.inline)
    }
}

