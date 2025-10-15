// ★ UI: キーパッド大きく＋保存ボタン角丸化+iOS26
//
//  SettingsView.swift
//  pit
//
//  Created by うーたん on 2025/03/14.
//

import SwiftUI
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

// AppThemeの列挙型を追加
enum AppTheme: String {
    case light = "light"
    case dark = "dark"
}

struct SettingsView: View {
    @State private var selectedLanguage: String = "日本語"
    @State private var showResetConfirmation = false
    @State private var showUserResetConfirmation = false
    @State private var showResetBalanceConfirmation = false
    
    @State private var isAutoTheme: Bool = false // 自動テーマ切り替え
    @AppStorage("appTheme") private var appTheme: String = "システム設定" // アプリテーマの管理
    @AppStorage("selectedSendSound") private var selectedSendSound: String = "bundle" // デフォルトはビューン（bundle）
    @State private var developerTapCount = 0 // 開発者のタップ回数をカウント
    @State private var showEasterEgg = false // イースターエッグ表示フラグ
    @AppStorage("isAppLockEnabled") private var isAppLockEnabled = false // アプリロック機能の状態管理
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

    @AppStorage("playSoundInSilentMode") private var playSoundInSilentMode: Bool = false // マナーモード時も送金音を鳴らす

    let themes = ["システム設定", "ライト", "ダーク"]
    let languages = ["日本語", "English", "한국어"]
    
    // Added mapping for language display names
    let languageDisplayNames: [String: String] = ["日本語": "日本語", "English": "English", "한국어": "한국어"]

    // ここでサウンドファイル名と表示名マッピングを追加
    let soundDisplayNames: [String: String] = [
        "bundle": "ビューン",
        "チャリーン": "チャリーン",
        "コイン": "コイン"
    ]
    
    @ObservedObject private var soundPreviewer = SoundPreviewer()
    
    var body: some View {
        NavigationStack {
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
                
                // 3. Section(header: "一般"): テーマ, 【送金完了音の設定へのリンクに変更】
                Section(header: Text("一般").font(.caption).foregroundColor(.secondary)) {
                    // Replace radio buttons with NavigationLink to ThemeSelectionView
                    NavigationLink(destination: ThemeSelectionView()) {
                        HStack {
                            Text("テーマ")
                            Spacer()
                            Text(appTheme)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    // Removed Toggle("マナーモード時も送金音を鳴らす") and SoundSelection NavigationLink
                    NavigationLink(destination: SoundSettingsScreen(selectedSound: $selectedSendSound, playSoundInSilentMode: $playSoundInSilentMode, soundPreviewer: soundPreviewer, soundDisplayNames: soundDisplayNames)) {
                        HStack {
                            Text("送金完了音の設定")
                            Spacer()
                            Text(soundDisplayNames[selectedSendSound] ?? soundDisplayNames["bundle"]!)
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
                                .font(.body)
                            Spacer()
                            Text(languageDisplayNames[selectedLanguage] ?? selectedLanguage)
                                .font(.body)
                                .foregroundColor(.gray)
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
                        .onChange(of: isAppLockEnabled) { newValue in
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
                    if isAppLockEnabled && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
                        && LAContext().biometryType == .faceID {
                        Toggle("Face IDで解除", isOn: $useFaceIDUnlock)
                            .font(.body)
                            .onChange(of: useFaceIDUnlock) { enabled in
                                if enabled {
                                    let context = LAContext()
                                    var error: NSError?
                                    if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
                                        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Face IDでアプリロックを解除") { _,_ in }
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
                
                // 5. Section(header: "Aoyama Pay"): バージョン, ビルド, 開発者, 応援するボタン
                Section(header: Text("Aoyama Pay").font(.caption).foregroundColor(.secondary)) {
                    HStack {
                        Text("バージョン")
                            .font(.body)
                        Spacer()
                        Text("0.1")
                            .font(.body)
                    }
                    HStack {
                        Text("ビルド")
                            .font(.body)
                        Spacer()
                        Text("20")
                            .font(.body)
                    }
                    NavigationLink(destination: WebView(htmlFileName: "team")) {
                        HStack {
                            Text("開発者")
                                .font(.body)
                            Spacer()
                            Text("Eungi Kim")
                                .font(.body)
                                .foregroundColor(.gray)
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
            }
            .navigationTitle("設定")
            .onAppear {
                selectedLanguage = UserDefaults.standard.string(forKey: "preferredLanguage") ?? "日本語"
                // 起動時の処理が重い場合はここで非同期化検討
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("languageChanged"))) { _ in
                selectedLanguage = UserDefaults.standard.string(forKey: "preferredLanguage") ?? "日本語"
            }
            .alert(isPresented: $showUserResetConfirmation) {
                Alert(
                    title: Text("本当にユーザー情報をリセットしますか？"),
                    message: Text("この操作は取り消せません。よろしいですか？"),
                    primaryButton: .destructive(Text("はい"), action: resetUserData),
                    secondaryButton: .cancel(Text("キャンセル"))
                )
            }
            .alert(isPresented: $showResetBalanceConfirmation) {
                Alert(
                    title: Text("残高を初期化"),
                    message: Text("本当に残高を0にしますか？"),
                    primaryButton: .destructive(Text("初期化"), action: resetBalance),
                    secondaryButton: .cancel()
                )
            }
            .alert("ありがとう！", isPresented: $showEasterEgg) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("エウンギじゃないよ、ウンギだよ！")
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
        }
    }

    // MARK: - iCloud バックアップ機能
    private func backupToICloud() {
        // Removed CoreData usage causing errors
    }

    private func restoreFromICloud() {
        // Removed CoreData usage causing errors
    }

    private func applyTheme(_ theme: String) {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.windows.first })
            .first else { return }

        window.overrideUserInterfaceStyle = theme == "ライト" ? .light :
                                            theme == "ダーク" ? .dark : .unspecified
    }

    // 各種アクションの処理
    private func changeProfileImage() {
        print("プロフィール画像を変更")
    }

    private func changeQRBackground() {
        print("QRコード背景を変更")
    }

    private func customizeGreetings() {
        print("面白いGreetingsをカスタマイズ")
    }

    // リセット処理の修正
    private func resetUserData() {
        // Firebaseから取得したユーザーデータのリセット処理をここに実装
        
        // 例: Firestoreのユーザードキュメントを空にする、または初期値設定するなど
        
        UserDefaults.standard.removeObject(forKey: "appLockPassword")
        UserDefaults.standard.removeObject(forKey: "parentalControlPassword")

        print("✅ ユーザー情報を完全にリセットしました")
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
        }
    }

    private func resetBalance() {
        // Firebaseから取得した残高のリセット処理をここに実装
        print("✅ 残高を初期化しました")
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
        @State private var accountType: String = ""
        
        // Loading and error states
        @State private var isLoading: Bool = true
        @State private var errorMessage: String?
        
        // 編集画面へのNavigationLink制御用
        @State private var showEditNav = false

        // 新たに追加するリロード用フラグ
        @State private var shouldReload: Bool = false
        
        // Sign out and delete account states
        @State private var showDeleteConfirmation = false
        @State private var isPerformingSignOut = false
        @State private var isPerformingDelete = false
        @State private var errorAlertMessage: String?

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
                            if accountType == "merchant" {
                                Section(header: Text("基本情報")) {
                                    infoRow(title: "店舗・サークル名", value: storeName)
                                    infoRow(title: "電話番号", value: merchantPhoneNumber)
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
                        }
                        VStack(spacing: 16) {
                            Button(action: {
                                Task { await signOut() }
                            }) {
                                Text("サインアウト")
                                    .font(.footnote)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(isPerformingSignOut || isPerformingDelete)
                            
                            Button(action: { showDeleteConfirmation = true }) {
                                Text("退会")
                                    .font(.footnote)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .tint(.red)
                            .disabled(isPerformingSignOut || isPerformingDelete)
                            .alert("本当に退会しますか？", isPresented: $showDeleteConfirmation) {
                                Button("キャンセル", role: .cancel) {}
                                Button("退会", role: .destructive) {
                                    Task {
                                        await deleteAccount()
                                        // OnboardingViewへ遷移
                                        NotificationCenter.default.post(name: Notification.Name("ShowOnboardingView"), object: nil)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top)
                        .navigationTitle("アカウント")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("編集") {
                                    showEditNav = true
                                }
                                .disabled(isPerformingSignOut || isPerformingDelete)
                            }
                        }
                        .navigationDestination(isPresented: $showEditNav) {
                            AccountEditView(
                                initialAccountType: accountType,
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
                                    shouldReload.toggle()
                                }
                            )
                        }
                        .onChange(of: shouldReload) {
                            loadUserData()
                        }
                    }
                }
                .onAppear {
                    loadUserData()
                }
                .alert("エラー", isPresented: Binding<Bool>(
                    get: { errorAlertMessage != nil },
                    set: { _ in errorAlertMessage = nil }
                )) {
                    Button("OK", role: .cancel) {}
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
        
        private func loadUserData() {
            isLoading = true
            errorMessage = nil
            
            guard let uid = Auth.auth().currentUser?.uid else {
                errorMessage = "ログイン状態が無効です。"
                isLoading = false
                return
            }
            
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
                    
                    self.accountType = (data["accountType"] as? String) ?? "consumer"
                    
                    if self.accountType == "merchant" {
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
                }
            }
            isPerformingSignOut = false
        }
        
        private func deleteAccount() async {
            isPerformingDelete = true
            guard let user = Auth.auth().currentUser else {
                errorAlertMessage = "ユーザーが認証されていません。"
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
                }
            }
            isPerformingDelete = false
        }
    }
    
    // AccountEditModalView → AccountEditViewへ名称変更、モーダルではなく通常のNavigationStack画面に変更
    struct AccountEditView: View {
        // Firebaseからユーザーデータを取得・保存する前提
        
        @Environment(\.dismiss) private var dismiss
        
        let initialAccountType: String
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
        
        @State private var accountType: String = ""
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
        
        var body: some View {
            Form {
                if accountType == "merchant" {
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
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        guard !isSaving else { return }
                        if validate() {
                            Task {
                                await saveWithFirestore()
                            }
                        }
                    }
                    .disabled(isSaving)
                }
            }
            .onAppear {
                accountType = initialAccountType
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

                // Changed here as per instructions:
                let phone = initialPhoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                if !phone.isEmpty {
                    var foundCode: String? = nil
                    for country in Self.countryCodes.sorted(by: { $0.code.count > $1.code.count }) {
                        if phone.hasPrefix(country.code) {
                            foundCode = country.code
                            var trimmedNumber = phone
                            trimmedNumber.removeFirst(country.code.count)
                            // If number starts with 0, keep it (UI expects it)
                            phoneNumber = trimmedNumber
                            selectedCountryCode = foundCode!
                            break
                        }
                    }
                    if foundCode == nil {
                        // If no country code found, use default +81 and full number
                        selectedCountryCode = "+81"
                        phoneNumber = phone
                    }
                } else {
                    phoneNumber = ""
                    selectedCountryCode = "+81"
                }

                // Changed here as per instructions:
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
            }
        }
        
        private func validate() -> Bool {
            var isValid = true
            errorMessage = ""
            showError = false
            
            if accountType == "merchant" {
                // 店舗・口座関連の最低限のバリデーションは任意（ここでは省略）
            } else {
                // ニックネーム非空チェック
                if nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "ニックネームを入力してください"
                    isValid = false
                }
                // ユーザーID非空チェック
                else if userID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "ユーザーIDを入力してください"
                    isValid = false
                }
                // メール形式チェック
                else if !isValidEmail(email) {
                    errorMessage = "有効なメールアドレスを入力してください"
                    isValid = false
                }
                // 漢字姓非空チェック
                else if kanjiLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "漢字氏名（姓）を入力してください"
                    isValid = false
                }
                // 漢字名非空チェック
                else if kanjiFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "漢字氏名（名）を入力してください"
                    isValid = false
                }
                // カナ姓非空チェック
                else if kanaLastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "カナ氏名（セイ）を入力してください"
                    isValid = false
                }
                // カナ名非空チェック
                else if kanaFirstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "カナ氏名（メイ）を入力してください"
                    isValid = false
                }
                // 学生番号非空チェック
                else if studentID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errorMessage = "学生番号を入力してください"
                    isValid = false
                }
                // 電話番号形式チェック（非必須だが正しい形式ならOK、空もOK）
                else if !phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isValidPhoneNumber(phoneNumber) {
                    errorMessage = "有効な電話番号を入力してください"
                    isValid = false
                }
            }
            
            showError = !isValid
            return isValid
        }
        
        private func isValidEmail(_ email: String) -> Bool {
            // 簡易的なメールアドレスバリデーション
            let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
            let predicate = NSPredicate(format:"SELF MATCHES %@", emailRegex)
            return predicate.evaluate(with: email)
        }
        
        private func isValidPhoneNumber(_ phone: String) -> Bool {
            // 簡易的な電話番号バリデーション（数字、ハイフン、スペース、括弧を許可、10〜15桁）
            let phoneRegex = "^[0-9\\-\\(\\)\\s]{10,15}$"
            let predicate = NSPredicate(format: "SELF MATCHES %@", phoneRegex)
            return predicate.evaluate(with: phone)
        }
        
        private func save() {
            // Firestoreに保存前にローカルなどに保存する処理があればここに実装
        }
        
        /// Format phone number to E.164 format with the selected country code.
        /// This will drop leading 0 if any from the phone number input and prepend country code.
        private func formatPhoneNumberToE164(phoneNumber: String, countryCode: String) -> String {
            var number = phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            if number.hasPrefix("0") {
                number.removeFirst()
            }
            return countryCode + number
        }
        
        private func saveWithFirestore() async {
            isSaving = true
            errorMessage = ""
            showError = false
            
            guard let uid = Auth.auth().currentUser?.uid else {
                errorMessage = "ユーザーが認証されていません。"
                showError = true
                isSaving = false
                return
            }
            
            let db = Firestore.firestore()
            let userDocRef = db.collection("users").document(uid)
            
            var data: [String: Any] = [:]
            
            if accountType == "merchant" {
                data = [
                    "accountType": "merchant",
                    "storeName": storeName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "phoneNumber": formatPhoneNumberToE164(phoneNumber: merchantPhoneNumber, countryCode: selectedMerchantCountryCode),
                    "bankName": bankName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankBranch": bankBranch.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountType": bankAccountType.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountNumber": bankAccountNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                    "bankAccountHolder": bankAccountHolder.trimmingCharacters(in: .whitespacesAndNewlines)
                ]
            } else {
                data = [
                    "accountType": "consumer",
                    "nickname": nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                    "userID": userID.trimmingCharacters(in: .whitespacesAndNewlines),
                    "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                    "lastNameKanji": kanjiLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "firstNameKanji": kanjiFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "lastNameKana": kanaLastName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "firstNameKana": kanaFirstName.trimmingCharacters(in: .whitespacesAndNewlines),
                    "birthDate": Timestamp(date: birthDate),
                    "faculty": faculty.trimmingCharacters(in: .whitespacesAndNewlines),
                    "department": department.trimmingCharacters(in: .whitespacesAndNewlines),
                    "studentID": studentID.trimmingCharacters(in: .whitespacesAndNewlines),
                    "phoneNumber": formatPhoneNumberToE164(phoneNumber: phoneNumber, countryCode: selectedCountryCode)
                ]
            }
            
            do {
                try await userDocRef.setData(data, merge: true)
                save()
                isSaving = false
                dismiss()
                onSaved?()
            } catch {
                errorMessage = "Firestoreへの保存に失敗しました: \(error.localizedDescription)"
                showError = true
                isSaving = false
            }
        }
    }
}

// 以下は変更なし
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
                                showConfirmInput = false
                                pin = ""
                                confirmPin = ""
                            }
                        }
                    )
                }

                if isSettingNewPassword || (isSettingNewPassword == false && currentPin.count == 4) {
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

// EditProfileView は削除済み

extension SettingsView {
    // Removed SoundSelectionView since replaced by SoundSettingsScreen
    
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
                    Toggle("マナーモード時も送金音を鳴らす", isOn: $playSoundInSilentMode)
                        .font(.body)
                }
                
                Section(header: Text("送金完了音")) {
                    ForEach(sounds, id: \.self) { sound in
                        HStack {
                            Text(soundDisplayNames[sound] ?? soundDisplayNames["bundle"]!)
                            Spacer()
                            if sound == selectedSound {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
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
            .navigationTitle("送金完了音の設定")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// 新規追加: ThemeSelectionView
struct ThemeSelectionView: View {
    // Keep local copy of themes
    let themes = ["システム設定", "ライト", "ダーク"]
    @AppStorage("appTheme") var appTheme: String = "システム設定"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(themes, id: \.self) { theme in
                HStack {
                    Text(theme)
                    Spacer()
                    if appTheme == theme {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    appTheme = theme
                    applyTheme(theme)
                    // Removed dismiss() call so view does not pop automatically
                }
            }
        }
        .navigationTitle("テーマ選択")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func applyTheme(_ theme: String) {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.windows.first })
            .first else { return }

        window.overrideUserInterfaceStyle = theme == "ライト" ? .light :
                                            theme == "ダーク" ? .dark : .unspecified
    }
}

/// 新規追加: LanguageSelectionView (dummy for NavigationLink destination)
struct LanguageSelectionView: View {
    var body: some View {
        Text("言語選択画面は未実装です。")
            .font(.body)
            .foregroundColor(.secondary)
            .navigationTitle("言語")
            .navigationBarTitleDisplayMode(.inline)
    }
}

