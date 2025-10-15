import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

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
    @State private var stopUserObservation: (() -> Void)? = nil

    private var canProceedToNext: Bool {
        guard let amount = Double(chargeAmount), amount > 0, !isProcessing else { return false }
        if amount > freeUserChargeLimit { return false }
        if let bal = balance, bal + amount > totalBalanceLimit { return false }
        return true
    }

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    var body: some View {
        NavigationStack {
            ChargeMainView
                .navigationTitle("チャージ")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("キャンセル") {
                            stopDeleting()
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            isPresented = false
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("次へ") {
                            showChargeMethodSelection = true
                        }
                        .disabled(!canProceedToNext)
                    }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .alert(isPresented: $showError) {
                    Alert(title: Text("チャージエラー"), message: Text(errorMessage), dismissButton: .default(Text("OK")))
                }
                .onAppear {
                    fetchUserData()
                    startObservingUser()
                }
                .onDisappear {
                    stopUserObservation?()
                    stopUserObservation = nil
                }
                .navigationDestination(isPresented: $showChargeMethodSelection) {
                    ChargeMethodSelectionView(
                        chargeAmount: chargeAmount,
                        onPerformCharge: {
                            processCharge()
                        },
                        onSelectCash: {
                            showCashQRCode = true
                        }
                    )
                }
                .navigationDestination(isPresented: $showCashQRCode) {
                    CashQRCodeView()
                }
                .fullScreenCover(isPresented: $showSuccessScreen) {
                    ChargeSuccessView(amount: formattedAmount(chargeAmount), isPresented: $isPresented)
                }
        }
    }

    private var ChargeMainView: some View {
        VStack(spacing: 12) {
            headerView
            (
              Text("¥")
                .font(.system(size: 30, weight: .bold)) +
              Text(formattedAmount(chargeAmount))
                .font(.system(size: 50, weight: .bold))
            )
            .padding([.top, .bottom], 5)
            
            VStack(spacing: 0) {
                if let balance = balance {
                    Text("新しい残高 ¥\(formattedAmount(String(Int(balance) + (Int(chargeAmount) ?? 0))))")
                        .foregroundColor(.gray)
                        .font(.title3)
                } else {
                    Text("新しい残高 ¥-")
                        .foregroundColor(.gray)
                        .font(.title3)
                }
                
                if let amount = Double(chargeAmount), amount > 0 {
                    if amount > freeUserChargeLimit {
                        Text("1回のチャージ上限は¥\(formattedAmount(String(Int(freeUserChargeLimit))))です。")
                            .foregroundColor(.red)
                            .font(.footnote)
                            .padding(.top, 4)
                    } else if let bal = balance, bal + amount > totalBalanceLimit {
                        Text("残高は¥\(formattedAmount(String(Int(totalBalanceLimit))))以内にしてください。")
                            .foregroundColor(.red)
                            .font(.footnote)
                            .padding(.top, 4)
                    }
                }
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
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .padding(.top, 12)
        .padding(.horizontal)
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
        Task {
            do {
                let userRepo = UserRepository()
                let user = try await userRepo.fetchUser(uid: uid)
                await MainActor.run {
                    self.nickname = user?.nickname
                    if let bal = user?.balance {
                        self.balance = Double(bal)
                    } else {
                        self.balance = 0
                    }
                }
            } catch {
                await MainActor.run {
                    self.nickname = nil
                    self.balance = nil
                }
            }
        }
    }

    private func startObservingUser() {
        guard let uid = Auth.auth().currentUser?.uid else {
            return
        }
        let repo = UserRepository()
        stopUserObservation = repo.observeUser(uid: uid) { user in
            Task { @MainActor in
                self.nickname = user?.nickname
                if let bal = user?.balance {
                    self.balance = Double(bal)
                } else {
                    self.balance = 0
                }
            }
        }
    }

    func processCharge() {
        // Client-side direct charge is not supported for security. Use supported methods instead.
        showError(with: "このチャージ方法は現在サポートされていません。プリペイドコードまたは現金チャージをご利用ください。")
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

// ====== ダミーエラー変換 ======
struct ErrorMapper {
    static func userMessage(from error: Error) -> String {
        return error.localizedDescription
    }
}

// ====== ダミーユーザーリポジトリ ======
struct UserRepository {
    func fetchUser(uid: String) async throws -> UserModel? {
        return UserModel(nickname: "ゲスト", balance: 0)
    }
    func observeUser(uid: String, handler: @escaping (UserModel?) -> Void) -> (() -> Void) {
        handler(UserModel(nickname: "ゲスト", balance: 0))
        return {}
    }
}

struct UserModel {
    var nickname: String?
    var balance: Int?
}
