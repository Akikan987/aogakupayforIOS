import SwiftUI
#if os(iOS)
import UIKit
#endif
import FirebaseFirestore
import FirebaseFunctions

private enum Design {
    static let cardCorner: CGFloat = 20
    static let cardInnerPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 20
    static let controlMinHeight: CGFloat = 48
    static let accentRed: Color = Color(red: 0.0, green: 0.43, blue: 0.33) // Aogaku Green
    static let headerHeight: CGFloat = 180
    static let payButtonSize: CGFloat = 72
}

// バナーUIはContentViewでのみ表示・管理されます。ここで直接バナーを表示しません。
struct ConsumerView: View {
    var user: AppUser?
    var transactions: [AppTransaction]
    var showBanner: Bool
    var bannerMessage: String
    var showBannerIsError: Bool
    @Binding var showIDSendView: Bool
    @Binding var showQRScanner: Bool
    // サーバー提供のポイント残高と付与率(BPS)。クライアントは計算しない。
    var points: Int? = nil
    var pointRateBps: Int? = nil

    @Environment(\.colorScheme) private var colorScheme

    // 受け取り用QR表示シート
    @State private var showReceiveQR: Bool = false
    // チャージシート
    @State private var isChargeViewPresented: Bool = false
    @State private var incomingPaymentId: String? = nil
    @State private var showPaymentDetail: Bool = false
    @State private var showCodeFullScreen: Bool = false
    @State private var showPrepaidCodeRedeem: Bool = false

    // Cloud Functions: 最近の履歴取得用状態
    @State private var recentRemote: [RemoteTxn] = []
    @State private var isLoadingRecent: Bool = false
    @State private var recentError: String? = nil

    private let functions = Functions.functions()

    private var amountFormatter: NumberFormatter { NumberFormatter.sharedAmountFormatter }

    private var pointsText: String {
        if let p = points, p >= 0 { return "\(p) pt" }
        return "—"
    }
    private var pointsAccessibilityLabel: String {
        if let p = points, p >= 0 {
            if let rateBps = pointRateBps {
                let percent = Double(rateBps) / 100.0
                let percentText = String(format: "%.1f", percent)
                return "ポイント \(p) ポイント 付与率 \(percentText) パーセント"
            }
            return "ポイント \(p) ポイント"
        }
        return "ポイント 未取得"
    }
    private var redeemIconName: String {
        if #available(iOS 17.0, *) {
            return "giftcard.fill"
        } else {
            return "creditcard"
        }
    }
    private func hapticTap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
        #endif
    }

    // Cloud Functions から取得する最近の履歴の簡易モデル
    struct RemoteTxn: Identifiable {
        let id: String
        let title: String
        let amount: Int
        let createdAt: Date
        let isIncome: Bool
    }

    @MainActor
    private func fetchRecentTransactions(for uid: String, limit: Int = 5) async {
        guard !uid.isEmpty else { return }
        isLoadingRecent = true
        recentError = nil
        do {
            let result = try await functions.httpsCallable("getRecentTransactions").call(["uid": uid, "limit": limit])
            guard let array = result.data as? [[String: Any]] else {
                throw NSError(domain: "ConsumerView", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response"])
            }
            let mapped: [RemoteTxn] = array.compactMap { dict in
                // id
                let id = (dict["id"] as? String) ?? UUID().uuidString
                // title
                let title = (dict["title"] as? String) ?? "取引"
                // amount (supports Int/Double/NSNumber)
                var amountValue: Int = 0
                if let i = dict["amount"] as? Int { amountValue = i }
                else if let d = dict["amount"] as? Double { amountValue = Int(d) }
                else if let n = dict["amount"] as? NSNumber { amountValue = n.intValue }
                // createdAt (supports seconds or milliseconds)
                var date = Date()
                if let ts = dict["createdAt"] as? TimeInterval {
                    let seconds = ts > 1_000_000_000_000 ? ts / 1000.0 : ts
                    date = Date(timeIntervalSince1970: seconds)
                } else if let seconds = dict["createdAt"] as? Int {
                    date = Date(timeIntervalSince1970: TimeInterval(seconds))
                }
                // income flag or infer by sign
                let isIncome = (dict["isIncome"] as? Bool) ?? (amountValue < 0 ? false : true)
                return RemoteTxn(id: id, title: title, amount: amountValue, createdAt: date, isIncome: isIncome)
            }
            // 並び替え: 新しい順
            self.recentRemote = mapped.sorted(by: { $0.createdAt > $1.createdAt }).prefix(limit).map { $0 }
            self.isLoadingRecent = false
        } catch {
            self.recentError = error.localizedDescription
            self.isLoadingRecent = false
        }
    }

    var body: some View {
        Group {
            if let user = user {
                TabView {
                    homeTab(user: user)
                        .tabItem { Image(systemName: "creditcard.fill"); Text("支払い") }

                    festivalTab()
                        .tabItem { Image(systemName: "sparkles"); Text("青学祭") }
                }
                .sheet(isPresented: $isChargeViewPresented) {
                    ChargeView(isPresented: $isChargeViewPresented)
                }
                .onReceive(NotificationCenter.default.publisher(for: Notification.Name("OpenPaymentDetail"))) { note in
                    if let userInfo = (note as Notification).userInfo,
                       let pid = userInfo["paymentId"] as? String {
                        incomingPaymentId = pid
                        showPaymentDetail = true
                    }
                }
                .sheet(isPresented: $showPaymentDetail) {
                    PaymentDetailView(paymentId: incomingPaymentId ?? "")
                }
                .sheet(isPresented: $showCodeFullScreen) {
                    QRCodeSheetView(userID: user.userID)
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
                .sheet(isPresented: $showPrepaidCodeRedeem) {
                    ConsumerPrepaidCodeRedeemView(isPresented: $showPrepaidCodeRedeem)
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }
            } else {
                EmptyView()
            }
        }
    }

    // MARK: - ホームタブ
    @ViewBuilder
    private func homeTab(user: AppUser) -> some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // トップバー（設定） + 次の行に挨拶（LINE風）
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Spacer()
                            NavigationLink(destination: SettingsView()) {
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .accessibilityLabel("設定")
                        }
                        Text(getGreetingMessage(nickname: user.nickname))
                            .font(.title3.bold())
                            .foregroundColor(.primary)
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // 残高 + 支払いコード 統合カード
                    AccountCard(
                        userID: user.userID,
                        balanceText: {
                            let value = user.balance
                            let formatted = amountFormatter.string(from: NSNumber(value: value)) ?? String(value)
                            return "¥" + formatted
                        }(),
                        pointsText: pointsText,
                        pointRateBps: pointRateBps,
                        pointsAccessibilityLabel: pointsAccessibilityLabel,
                        useWhitePointsStyle: false,
                        onCharge: { hapticTap(); isChargeViewPresented = true },
                        onTapQR: { hapticTap(); showCodeFullScreen = true }
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)

                    // Quick actions grid
                    VStack(spacing: 12) {
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
                        LazyVGrid(columns: columns, spacing: 12) {
                            QuickActionButton(title: "スキャン", systemName: "qrcode.viewfinder", tint: Design.accentRed) {
                                hapticTap(); showQRScanner = true
                            }
                            QuickActionButton(title: "送る", systemName: "paperplane.fill", tint: Design.accentRed) {
                                hapticTap(); showIDSendView = true
                            }
                            QuickActionButton(title: "引き換え", systemName: redeemIconName, tint: Design.accentRed) {
                                hapticTap(); showPrepaidCodeRedeem = true
                            }
                            QuickActionButton(title: "チャージ", systemName: "plus.circle.fill", tint: Design.accentRed) {
                                hapticTap(); isChargeViewPresented = true
                            }
                        }
                    }
                    .padding(Design.cardInnerPadding)
                    .cardGlassOrFallback(cornerRadius: Design.cardCorner)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)

                    // 最近の履歴（最大5件）
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "clock.fill")
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.secondary)
                            Text("最近のご利用")
                        }
                        .font(.headline)
                        .fontDesign(.rounded)
                        .foregroundColor(.primary)
                        .accessibilityAddTraits(.isHeader)

                        // Card container for rows
                        VStack(spacing: 0) {
                            if isLoadingRecent {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("読み込み中...")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                                .padding(16)
                            } else if !recentRemote.isEmpty {
                                ForEach(recentRemote.indices, id: \.self) { index in
                                    let r = recentRemote[index]
                                    NavigationLink(value: r.id) {
                                        HStack(spacing: 12) {
                                            Image(systemName: r.isIncome ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                                                .foregroundStyle(r.isIncome ? .green : .red)
                                                .font(.system(size: 20, weight: .semibold))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(r.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(.primary)
                                                Text(RemoteTransactionDetailView.formattedDateStatic(r.createdAt))
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                            }
                                            Spacer()
                                            Text(RemoteTransactionDetailView.formattedAmountStatic(r.amount))
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(r.amount < 0 ? .red : .primary)
                                                .monospacedDigit()
                                            Image(systemName: "chevron.right")
                                                .foregroundColor(Color(.tertiaryLabel))
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    if index < recentRemote.count - 1 {
                                        Divider().padding(.leading, 56)
                                    }
                                }
                            } else {
                                let recent = transactions.sorted(by: { $0.date > $1.date }).prefix(5)
                                if recent.isEmpty {
                                    HStack {
                                        Text("履歴がありません")
                                            .foregroundColor(.secondary)
                                            .font(.footnote)
                                        Spacer()
                                    }
                                    .padding(16)
                                } else {
                                    ForEach(Array(recent).indices, id: \.self) { index in
                                        let txn = Array(recent)[index]
                                        NavigationLink(value: txn.id) {
                                            HStack(spacing: 12) {
                                                let info = transactionDisplayInfo(for: txn)
                                                Image(systemName: info.icon)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(width: 20, height: 20)
                                                    .padding(6)
                                                    .background(info.background)
                                                    .foregroundColor(.white)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(info.title)
                                                        .font(.subheadline.weight(.semibold))
                                                    Text(formattedJpDate(txn.date))
                                                        .font(.caption)
                                                        .foregroundColor(.secondary)
                                                }
                                                Spacer()
                                                let amt = formattedAmount(for: txn)
                                                Text("\(amt.prefix)¥\(amt.amount)")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(amt.prefix == "+" ? .green : .red)
                                                    .monospacedDigit()
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(Color(.tertiaryLabel))
                                                    .font(.system(size: 13, weight: .semibold))
                                            }
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 12)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        if index < Array(recent).count - 1 {
                                            Divider().padding(.leading, 56)
                                        }
                                    }
                                }
                            }
                        }
                        .cardGlassOrFallback(cornerRadius: 16)
                    }
                    .padding(.horizontal)
                }
            }
            .refreshable {
                hapticTap(.light)
                await fetchRecentTransactions(for: user.userID)
            }
            .task {
                await fetchRecentTransactions(for: user.userID)
            }
            .navigationTitle("支払い")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: String.self) { value in
                // Try to match with remote recent id first
                if let remote = recentRemote.first(where: { $0.id == value }) {
                    RemoteTransactionDetailView(txn: remote)
                } else if let local = transactions.first(where: { $0.id == value }) {
                    LocalTransactionDetailView(txn: local)
                } else {
                    // Fallback to PaymentDetailView assuming value is paymentId
                    PaymentDetailView(paymentId: value)
                }
            }
            .safeAreaInset(edge: .bottom) {
                FloatingPayBar(
                    onPay: { hapticTap(.rigid); showQRScanner = true },
                    onSend: { hapticTap(); showIDSendView = true },
                    onReceive: { hapticTap(); showReceiveQR = true }
                )
                .padding(.horizontal)
                .padding(.bottom)
            }
        }
        .sheet(isPresented: $showReceiveQR) {
            ReceiveQRSheet(user: user)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 青学祭タブ
    @ViewBuilder
    private func festivalTab() -> some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    FestivalBannerView(imageName: "aoyamafes")
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 4)
                        .padding(.horizontal)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                        .accessibilityLabel("青学祭バナー")

                    VStack(alignment: .leading, spacing: 12) {
                        Text("青山祭")
                            .font(.title3.bold())
                            .foregroundColor(.primary)
                        NavigationLink(destination: ParticipantsAoyamaView()) {
                            Label("参加団体", systemImage: "person.3.fill")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .roundedRectButton(prominent: true)

                        if let url = URL(string: "https://www.aoyamasai.com") {
                            Link(destination: url) {
                                Label("公式ホームページ", systemImage: "globe")
                                    .font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .roundedRectButton()
                        }

                        NavigationLink(destination: FestivalMapView()) {
                            Label("マップ", systemImage: "map.fill")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .roundedRectButton()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.bottom, 8)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("相模原祭")
                            .font(.title3.bold())
                            .foregroundColor(.primary)
                        NavigationLink(destination: ParticipantsSagamiharaView()) {
                            Label("参加団体", systemImage: "person.3.fill")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .roundedRectButton(prominent: true)

                        if let url = URL(string: "https://www.sagamiharasai.com") {
                            Link(destination: url) {
                                Label("公式ホームページ", systemImage: "globe")
                                    .font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .roundedRectButton()
                        }

                        NavigationLink(destination: SagamiharaMapView()) {
                            Label("マップ", systemImage: "map.fill")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .roundedRectButton()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                }
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Pay風ヘッダーとフローティングバー

private struct FestivalBannerView: View {
    let imageName: String

    var body: some View {
        Group {
            #if os(iOS)
            if let uiImage = UIImage(named: imageName) {
                Image(uiImage: uiImage)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else if let url = Bundle.main.url(forResource: imageName, withExtension: "png"),
                      let data = try? Data(contentsOf: url),
                      let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                // Placeholder when not found
                ZStack {
                    Rectangle()
                        .fill(Color(.secondarySystemBackground))
                    VStack(spacing: 8) {
                        Image(systemName: "photo")
                            .font(.system(size: 28, weight: .regular))
                            .foregroundColor(.secondary)
                        Text("バナー画像が見つかりません")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            }
            #else
            // Non-iOS platforms: try SwiftUI Image by name
            if let _ = Bundle.main.url(forResource: imageName, withExtension: "png") {
                Image(imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ZStack {
                    Rectangle()
                        .fill(Color(.secondarySystemBackground))
                    Text("バナー画像が見つかりません")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 120)
            }
            #endif
        }
    }
}

private struct PayHeaderView<Footer: View>: View {
    var title: String
    var balanceText: String
    var onShowCode: () -> Void
    var onCharge: () -> Void
    var footer: () -> Footer

    init(title: String, balanceText: String, onShowCode: @escaping () -> Void, onCharge: @escaping () -> Void, footer: @escaping () -> Footer) {
        self.title = title
        self.balanceText = balanceText
        self.onShowCode = onShowCode
        self.onCharge = onCharge
        self.footer = footer
    }
    init(title: String, balanceText: String, onShowCode: @escaping () -> Void, onCharge: @escaping () -> Void) where Footer == EmptyView {
        self.init(title: title, balanceText: balanceText, onShowCode: onShowCode, onCharge: onCharge, footer: { EmptyView() })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("残高")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(balanceText)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundColor(.primary)
                    .monospacedDigit()

                HStack(spacing: 8) {
                    Button(action: onShowCode) {
                        Label("コード表示", systemImage: "qrcode")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(.thinMaterial)
                            .foregroundColor(.primary)
                            .clipShape(Capsule())
                    }
                    Button(action: onCharge) {
                        Label("チャージ", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(.ultraThinMaterial)
                            .foregroundColor(.primary)
                            .clipShape(Capsule())
                    }
                }
            }

            footer()
        }
        .padding(Design.cardInnerPadding)
        .cardGlassOrFallback(cornerRadius: Design.cardCorner)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top)
    }
}

private struct AccountCard: View {
    let userID: String
    let balanceText: String
    let pointsText: String
    let pointRateBps: Int?
    let pointsAccessibilityLabel: String
    let useWhitePointsStyle: Bool
    let onCharge: () -> Void
    let onTapQR: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                if !userID.isEmpty {
                    Button(action: onTapQR) {
                        VStack(spacing: 8) {
                            Image(uiImage: QRCodeGenerator.generateQRCode(from: userID, isDarkMode: colorScheme == .dark))
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 120, height: 120)
                                .padding(8)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                                )
                                .accessibilityLabel("支払い用QRコード")
                            Text("タップで拡大表示")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("残高")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(balanceText)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(.primary)
                        .monospacedDigit()

                    Button(action: onCharge) {
                        Label("チャージ", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(.ultraThinMaterial)
                            .foregroundColor(.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            // ポイント情報
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "star.fill").foregroundColor(.yellow)
                    Text("ポイント: \(pointsText)")
                        .font(.subheadline)
                        .fontDesign(.rounded)
                        .foregroundColor(useWhitePointsStyle ? .white : .primary)
                }
                if let rateBps = pointRateBps {
                    let percent = Double(rateBps) / 100.0
                    let percentText = String(format: "%.1f", percent)
                    Text("付与率: \(percentText)%")
                        .font(.caption)
                        .fontDesign(.rounded)
                        .foregroundColor(useWhitePointsStyle ? Color.white.opacity(0.9) : .secondary)
                }
            }
            .accessibilityLabel(pointsAccessibilityLabel)
        }
        .padding(Design.cardInnerPadding)
        .cardGlassOrFallback(cornerRadius: Design.cardCorner)
    }
}

private struct FloatingPayBar: View {
    var onPay: () -> Void
    var onSend: () -> Void
    var onReceive: () -> Void

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                HStack(alignment: .center, spacing: 16) {
                    // Left: Send (no inner background)
                    Button(action: onSend) {
                        VStack(spacing: 4) {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("送る")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityLabel("送る")
                    }
                    .buttonStyle(.plain)

                    // Center: Pay (prominent capsule button)
                    Button(action: onPay) {
                        VStack(spacing: 6) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 22, weight: .bold))
                            Text("支払う")
                                .font(.footnote.weight(.bold))
                        }
                        .foregroundColor(.white)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 28)
                        .frame(minWidth: 160)
                        .background(Design.accentRed)
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 8)
                        .accessibilityLabel("支払う")
                    }
                    .buttonStyle(.plain)

                    // Right: Receive (no inner background)
                    Button(action: onReceive) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("受け取る")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityLabel("受け取る")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
            } else {
                HStack(alignment: .center, spacing: 16) {
                    // Left: Send (no inner background)
                    Button(action: onSend) {
                        VStack(spacing: 4) {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("送る")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityLabel("送る")
                    }
                    .buttonStyle(.plain)

                    // Center: Pay (prominent capsule button)
                    Button(action: onPay) {
                        VStack(spacing: 6) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 20, weight: .bold))
                            Text("支払う")
                                .font(.footnote.weight(.bold))
                        }
                        .foregroundColor(.white)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 28)
                        .frame(minWidth: 160)
                        .background(Design.accentRed)
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 8)
                        .accessibilityLabel("支払う")
                    }
                    .buttonStyle(.plain)

                    // Right: Receive (no inner background)
                    Button(action: onReceive) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.primary)
                            Text("受け取る")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityLabel("受け取る")
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 6)
            }
        }
    }
}

// MARK: - 受け取り用QRシート
private struct ReceiveQRSheet: View {
    let user: AppUser
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            // Drag indicator
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 36, height: 4)
                .padding(.top, 4)

            Text("受け取り用QR")
                .font(.headline)
                .foregroundColor(.primary)

            if !user.userID.isEmpty {
                VStack(spacing: 24) {
                    Image(uiImage: QRCodeGenerator.generateQRCode(from: user.userID, isDarkMode: colorScheme == .dark))
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(24)
                }
                .padding(Design.cardInnerPadding)
                .cardGlassOrFallback(cornerRadius: Design.cardCorner)
                .frame(maxWidth: .infinity)
                .padding(.horizontal)

                let last4 = String(user.userID.suffix(4))
                Text("ユーザーID: •••• \(last4)")
                    .font(.footnote)
                    .monospaced()
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 0)

            Text("このコードを相手に読み取ってもらってください")
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

private struct QRCodeSheetView: View {
    let userID: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(uiColor: .systemGray6).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("支払い用QR")
                    .font(.headline)
                    .foregroundColor(.primary)
                    .padding(.top, 8)

                Image(uiImage: QRCodeGenerator.generateQRCode(from: userID, isDarkMode: colorScheme == .dark))
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(width: 240, height: 240)
                    .padding(24)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                Text(userID)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .padding(.bottom, 8)

                Spacer(minLength: 0)
            }
            .padding()
        }
    }
}

private struct ConsumerPrepaidCodeRedeemView: View {
    @Binding var isPresented: Bool
    @State private var code: String = ""
    @State private var isRedeeming: Bool = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("プリペイドコードを入力")
                    .font(.headline)
                    .foregroundColor(.primary)

                TextField("XXXX-XXXX-XXXX", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .textFieldStyle(.roundedBorder)

                if let error = errorMessage, !error.isEmpty {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Button {
                    Task { await redeem() }
                } label: {
                    if isRedeeming {
                        ProgressView()
                            .progressViewStyle(.circular)
                    } else {
                        Text("コードを使う")
                            .font(.body.weight(.semibold))
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRedeeming)

                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("コードを使う")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("閉じる") { isPresented = false }
                }
            }
        }
    }

    @MainActor
    private func redeem() async {
        errorMessage = nil
        isRedeeming = true
        defer { isRedeeming = false }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if trimmed.count < 8 {
            errorMessage = "コードが短すぎます"
            return
        }
        isPresented = false
    }
}


private struct QuickActionButton: View {
    let title: String
    let systemName: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 68, height: 68)
                        .overlay(
                            Circle().stroke(tint.opacity(0.25), lineWidth: 1)
                        )
                    Image(systemName: systemName)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(tint)
                }
                Text(title)
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

private struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption2.weight(.bold))
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .chipCapsulePlain()
            .overlay(
                Capsule().stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: 1)
            )
            .foregroundColor(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

private struct RemoteTransactionRow: View {
    let txn: ConsumerView.RemoteTxn
    let numberFormatter: NumberFormatter

    private func formattedAmount(_ value: Int) -> String {
        let absValue = abs(value)
        let s = numberFormatter.string(from: NSNumber(value: absValue)) ?? String(absValue)
        return (value < 0 ? "-¥" : "¥") + s
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.locale = Locale(identifier: "ja_JP")
        return f.string(from: date)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Leading icon by type
            Image(systemName: txn.isIncome ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                .foregroundStyle(txn.isIncome ? .green : .red)
                .font(.system(size: 20, weight: .semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text(txn.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)
                Text(formattedDate(txn.createdAt))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(formattedAmount(txn.amount))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(txn.amount < 0 ? .red : .primary)
                .monospacedDigit()
        }
        .padding(.vertical, 6)
    }
}

private struct ParticipantsListView: View {
    let filename: String
    let title: String
    @State private var vendors: [FestivalVendor] = []
    @State private var queryText: String = ""

    @State private var selectedTags: Set<String> = []
    @State private var selectedProducts: Set<String> = []
    @State private var payOnly: Bool = false

    @State private var selectedSimpleTags: Set<SimpleTag> = []

    private enum SimpleTag: String, CaseIterable, Hashable, Identifiable {
        case sweets = "スイーツ"
        case drinks = "ドリンク"
        case western = "洋食"
        case japanese = "和食"
        case grill = "グリル/焼き物"
        case noodles = "麺類"

        var id: String { rawValue }
        var displayName: String { rawValue }

        // Lowercased keyword sets used for matching
        var keywords: [String] {
            switch self {
            case .sweets:
                return ["スイーツ", "デザート", "ケーキ", "クレープ", "ワッフル", "たい焼き", "お菓子", "ice", "アイス", "sweet"]
            case .drinks:
                return ["ドリンク", "飲み物", "ジュース", "コーヒー", "カフェ", "お茶", "ティー", "ソーダ", "drink"]
            case .western:
                return ["洋食", "バーガー", "パスタ", "ピザ", "ステーキ", "サンド", "カレー", "western"]
            case .japanese:
                return ["和食", "うどん", "そば", "寿司", "丼", "たこ焼き", "おにぎり", "やきとり", "japanese"]
            case .grill:
                return ["grill", "grilled", "bbq", "barbecue", "yakitori", "焼き", "グリル"]
            case .noodles:
                return ["noodles", "noodle", "ramen", "udon", "soba", "麺", "ラーメン", "うどん", "そば"]
            }
        }
    }

    private var filteredVendors: [FestivalVendor] {
        var result = vendors

        // Aogaku Pay supported filter
        if payOnly {
            result = result.filter { $0.aogakuPaySupported == true }
        }

        // Tag filter (categories + keywords) OR match
        if !selectedTags.isEmpty {
            result = result.filter { vendor in
                let tags = Set((vendor.categories ?? []) + (vendor.keywords ?? []))
                return !tags.isDisjoint(with: selectedTags)
            }
        }

        // Product filter OR match
        if !selectedProducts.isEmpty {
            result = result.filter { vendor in
                let prods = Set(vendor.products ?? [])
                return !prods.isDisjoint(with: selectedProducts)
            }
        }

        // Simple tag filter (OR match among selected)
        if !selectedSimpleTags.isEmpty {
            result = result.filter { vendor in
                !simpleTags(for: vendor).isDisjoint(with: selectedSimpleTags)
            }
        }

        // Keyword search (case-insensitive)
        let q = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            let query = q.lowercased()
            result = result.filter { vendor in
                func containsCI(_ s: String?) -> Bool {
                    guard let s = s else { return false }
                    return s.lowercased().contains(query)
                }
                let nameHit = containsCI(vendor.name) || containsCI(vendor.englishName)
                let placeHit = containsCI(vendor.zone) || containsCI(vendor.building)
                let tagHit = (vendor.keywords ?? []).contains { $0.lowercased().contains(query) } ||
                             (vendor.categories ?? []).contains { $0.lowercased().contains(query) }
                let productHit = (vendor.products ?? []).contains { $0.lowercased().contains(query) }
                return nameHit || placeHit || tagHit || productHit
            }
        }

        return result
    }

    private var allTags: [String] {
        let tags = vendors.flatMap { ( ($0.categories ?? []) + ($0.keywords ?? []) ) }
        return Array(Set(tags)).sorted()
    }

    private var allProducts: [String] {
        let prods = vendors.flatMap { $0.products ?? [] }
        return Array(Set(prods)).sorted()
    }

    private func simpleTags(for vendor: FestivalVendor) -> Set<SimpleTag> {
        let pool = (
            (vendor.products ?? []) +
            (vendor.categories ?? []) +
            (vendor.keywords ?? [])
        ).map { $0.lowercased() }
        var result: Set<SimpleTag> = []
        for tag in SimpleTag.allCases {
            if tag.keywords.contains(where: { kw in pool.contains(where: { $0.contains(kw.lowercased()) }) }) {
                result.insert(tag)
            }
        }
        return result
    }

    private var availableSimpleTags: [SimpleTag] {
        let tags = vendors.reduce(into: Set<SimpleTag>()) { acc, v in
            acc.formUnion(simpleTags(for: v))
        }
        // Keep only the defined order
        return SimpleTag.allCases.filter { tags.contains($0) }
    }

    var body: some View {
        VStack(spacing: 8) {
            if !vendors.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        // Aogaku Pay filter chip (unified size)
                        Button(action: { payOnly.toggle() }) {
                            HStack(spacing: 6) {
                                Image(systemName: payOnly ? "checkmark.seal.fill" : "checkmark.seal")
                                    .font(.caption2.weight(.bold))
                                Text("青学ペイ対応")
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundColor(.primary)
                            .chipCapsulePlain()
                            .overlay(
                                Capsule().stroke(payOnly ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)

                        // Simplified tag chips (selectable)
                        ForEach(availableSimpleTags, id: \.id) { tag in
                            FilterChip(title: tag.displayName, isSelected: selectedSimpleTags.contains(tag)) {
                                if selectedSimpleTags.contains(tag) { selectedSimpleTags.remove(tag) } else { selectedSimpleTags.insert(tag) }
                            }
                        }

                        // Clear button appears only when any filter is active
                        if payOnly || !selectedSimpleTags.isEmpty || !queryText.isEmpty {
                            Button("クリア") {
                                payOnly = false
                                selectedSimpleTags.removeAll()
                                queryText = ""
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 6)
                }
            }

            // List or empty state
            List {
                if filteredVendors.isEmpty {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "person.3.fill")
                                .font(.largeTitle)
                                .foregroundColor(.secondary)
                            Text("データがありません")
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                } else {
                    ForEach(filteredVendors, id: \._idHash) { vendor in
                        NavigationLink(destination: FestivalVendorDetailView(vendor: vendor)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(vendor.name)
                                    .font(.headline)
                                if let en = vendor.englishName, !en.isEmpty {
                                    Text(en)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                HStack(spacing: 6) {
                                    if vendor.aogakuPaySupported == true {
                                        Label("青学ペイ可", systemImage: "checkmark.seal.fill")
                                            .font(.caption2)
                                            .foregroundColor(.green)
                                    }
                                    if let cats = vendor.categories, !cats.isEmpty {
                                        Text(cats.joined(separator: ", "))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                let inferredTags = Array(simpleTags(for: vendor))
                                    .sorted { a, b in
                                        guard let ia = SimpleTag.allCases.firstIndex(of: a), let ib = SimpleTag.allCases.firstIndex(of: b) else { return false }
                                        return ia < ib
                                    }
                                if !inferredTags.isEmpty {
                                    HStack(spacing: 6) {
                                        ForEach(Array(inferredTags.prefix(8)), id: \.id) { t in
                                            Text(t.displayName)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(.primary)
                                                .chipCapsulePlain()
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await load()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("青学ペイ対応", isOn: $payOnly)
                    if !availableSimpleTags.isEmpty {
                        Section("カテゴリ") {
                            ForEach(availableSimpleTags, id: \.id) { tag in
                                Button(action: {
                                    if selectedSimpleTags.contains(tag) { selectedSimpleTags.remove(tag) } else { selectedSimpleTags.insert(tag) }
                                }) {
                                    HStack {
                                        Text(tag.displayName)
                                        if selectedSimpleTags.contains(tag) {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if payOnly || !selectedSimpleTags.isEmpty || !queryText.isEmpty {
                        Button("クリア") {
                            payOnly = false
                            selectedSimpleTags.removeAll()
                            queryText = ""
                        }
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .imageScale(.large)
                        .accessibilityLabel("フィルタ")
                }
            }
        }
        //.background(Color(.systemGroupedBackground)) // Removed this modifier
    }

    @MainActor
    private func load() async {
        guard let url = Bundle.main.url(forResource: filename, withExtension: "json") else {
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            let decoded = try decoder.decode([FestivalVendor].self, from: data)
            self.vendors = decoded
        } catch {
            // Fallback: try to decode as [String] and map to FestivalVendor with name only
            do {
                let data = try Data(contentsOf: url)
                if let names = try? JSONDecoder().decode([String].self, from: data) {
                    self.vendors = names.enumerated().map { idx, name in
                        FestivalVendor(id: String(idx + 1), name: name, englishName: nil, zone: nil, building: nil, remarks: nil, aogakuPaySupported: nil, code: nil, products: nil, categories: nil, promoted: nil, sns: nil, homepage: nil, keywords: nil, row: nil, col: nil)
                    }
                }
            } catch {
                // Ignore errors; leave vendors empty
            }
        }
    }
}

private struct FestivalVendor: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let englishName: String?
    let zone: String?
    let building: String?
    let remarks: String?
    let aogakuPaySupported: Bool?
    let code: String?
    let products: [String]?
    let categories: [String]?
    let promoted: Bool?
    let sns: String?
    let homepage: String?
    let keywords: [String]?
    let row: String?
    let col: String?

    init(
        id: String,
        name: String,
        englishName: String? = nil,
        zone: String? = nil,
        building: String? = nil,
        remarks: String? = nil,
        aogakuPaySupported: Bool? = nil,
        code: String? = nil,
        products: [String]? = nil,
        categories: [String]? = nil,
        promoted: Bool? = nil,
        sns: String? = nil,
        homepage: String? = nil,
        keywords: [String]? = nil,
        row: String? = nil,
        col: String? = nil
    ) {
        self.id = id
        self.name = name
        self.englishName = englishName
        self.zone = zone
        self.building = building
        self.remarks = remarks
        self.aogakuPaySupported = aogakuPaySupported
        self.code = code
        self.products = products
        self.categories = categories
        self.promoted = promoted
        self.sns = sns
        self.homepage = homepage
        self.keywords = keywords
        self.row = row
        self.col = col
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case englishName = "english_name"
        case zone
        case building
        case remarks
        case aogakuPaySupported = "aogaku_pay_supported"
        case code
        case products
        case categories
        case promoted
        case sns
        case homepage
        case keywords
        case row
        case col
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let intId = try? container.decode(Int.self, forKey: .id) {
            self.id = String(intId)
        } else if let strId = try? container.decode(String.self, forKey: .id) {
            self.id = strId
        } else {
            self.id = UUID().uuidString
        }
        self.name = try container.decode(String.self, forKey: .name)
        self.englishName = try? container.decode(String.self, forKey: .englishName)
        self.zone = try? container.decode(String.self, forKey: .zone)
        self.building = try? container.decode(String.self, forKey: .building)
        self.remarks = try? container.decode(String.self, forKey: .remarks)
        self.aogakuPaySupported = try? container.decode(Bool.self, forKey: .aogakuPaySupported)
        self.code = try? container.decode(String.self, forKey: .code)
        self.products = try? container.decode([String].self, forKey: .products)
        self.categories = try? container.decode([String].self, forKey: .categories)
        self.promoted = try? container.decode(Bool.self, forKey: .promoted)
        self.sns = try? container.decode(String.self, forKey: .sns)
        self.homepage = try? container.decode(String.self, forKey: .homepage)
        self.keywords = try? container.decode([String].self, forKey: .keywords)
        self.row = try? container.decode(String.self, forKey: .row)
        self.col = try? container.decode(String.self, forKey: .col)
    }

    // Provide a stable hash for List(id: \._idHash)
    var _idHash: Int { id.hashValue ^ name.hashValue }
}

// FestivalSectionCard: section container used in festivalTab()
private struct FestivalSectionCard<Content: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let content: () -> Content

    init(title: String, subtitle: String? = nil, systemImage: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                        )
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .fontDesign(.rounded)
                        .foregroundColor(.primary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
            }

            Divider().opacity(0.15)

            content()
        }
        .padding(Design.cardInnerPadding)
        .cardGlassOrFallback(cornerRadius: Design.cardCorner)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ParticipantsAoyamaView: View {
    var body: some View {
        ParticipantsListView(filename: "vendors_aoyama", title: "青山祭 参加団体")
    }
}

private struct ParticipantsSagamiharaView: View {
    var body: some View {
        ParticipantsListView(filename: "vendors_sagamihara", title: "相模原祭 参加団体")
    }
}

// PaymentDetailView used by payment detail sheet in ConsumerView
private struct PaymentDetailView: View {
    let paymentId: String

    @State private var isLoading: Bool = true
    @State private var errorMessage: String? = nil
    @State private var payment: PaymentDetail? = nil

    private let db = Firestore.firestore()

    // Simple yen formatter
    private var yenFormatter: NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.maximumFractionDigits = 0
        return f
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("読み込み中...")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage = errorMessage {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundColor(.red)
                        Text("支払い情報を取得できませんでした")
                            .font(.headline)
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Button("再読み込み") { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                    .padding()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let p = payment {
                    ScrollView {
                        VStack(spacing: 16) {
                            // Amount card
                            VStack(alignment: .leading, spacing: 8) {
                                Text("金額")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(formattedAmount(p.amount))
                                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(.primary)
                            }
                            .padding(Design.cardInnerPadding)
                            .cardGlassOrFallback(cornerRadius: Design.cardCorner)

                            // Meta card
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: "person.fill")
                                        .foregroundColor(.secondary)
                                    Text("送信者 UID")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(p.consumerUid ?? "-")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.trailing)
                                }
                                HStack {
                                    Image(systemName: "building.2.fill")
                                        .foregroundColor(.secondary)
                                    Text("受取者 UID")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(p.merchantUid ?? "-")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                        .multilineTextAlignment(.trailing)
                                }
                                HStack {
                                    Image(systemName: "calendar")
                                        .foregroundColor(.secondary)
                                    Text("日時")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(formattedDate(p.createdAt))
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                }
                                if let note = p.note, !note.isEmpty {
                                    Divider().opacity(0.15)
                                    Text(note)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                }
                            }
                            .padding(Design.cardInnerPadding)
                            .cardGlassOrFallback(cornerRadius: Design.cardCorner)

                            // Payment ID
                            VStack(spacing: 4) {
                                Text("Payment ID")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(paymentId)
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding()
                    }
                } else {
                    // Fallback empty state
                    VStack(spacing: 12) {
                        Image(systemName: "creditcard")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundColor(.accentColor)
                        Text("支払い詳細")
                            .font(.headline)
                        Text("Payment ID: \(paymentId)")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle("支払い")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func formattedAmount(_ amount: Int?) -> String {
        guard let amount = amount, let s = yenFormatter.string(from: NSNumber(value: amount)) else {
            return "¥—"
        }
        return "¥" + s
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date = date else { return "-" }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.locale = Locale(identifier: "ja_JP")
        return f.string(from: date)
    }

    @MainActor
    private func load() async {
        isLoading = true
        errorMessage = nil
        payment = nil
        do {
            let doc = try await db.collection("payments").document(paymentId).getDocument()
            guard let data = doc.data() else {
                errorMessage = "該当の支払いが見つかりませんでした"
                isLoading = false
                return
            }
            payment = PaymentDetail(
                id: doc.documentID,
                amount: parseAmount(data["amount"]),
                consumerUid: data["consumerUid"] as? String,
                merchantUid: data["merchantUid"] as? String,
                createdAt: (data["createdAt"] as? Timestamp)?.dateValue(),
                note: data["note"] as? String
            )
            isLoading = false
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    private func parseAmount(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let d = any as? Double { return Int(d) }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }
}

private struct PaymentDetail: Identifiable {
    let id: String
    let amount: Int?
    let consumerUid: String?
    let merchantUid: String?
    let createdAt: Date?
    let note: String?
}

private struct FestivalVendorDetailView: View {
    let vendor: FestivalVendor

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(vendor.name)
                        .font(.headline)
                    if let en = vendor.englishName, !en.isEmpty {
                        Text(en)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    HStack(spacing: 8) {
                        if vendor.aogakuPaySupported == true {
                            Label("青学ペイ対応", systemImage: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundColor(.green)
                        }
                        if let cats = vendor.categories, !cats.isEmpty {
                            Text(cats.joined(separator: ", "))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            if (vendor.zone?.isEmpty == false) || (vendor.building?.isEmpty == false) {
                Section(header: Text("場所")) {
                    if let zone = vendor.zone, !zone.isEmpty {
                        Text("ゾーン: \(zone)")
                    }
                    if let building = vendor.building, !building.isEmpty {
                        Text("建物: \(building)")
                    }
                }
            }
            if let products = vendor.products, !products.isEmpty {
                Section(header: Text("提供品")) {
                    Text(products.joined(separator: ", "))
                }
            }
            if let remarks = vendor.remarks, !remarks.isEmpty {
                Section(header: Text("備考")) {
                    Text(remarks)
                }
            }
            if (vendor.homepage?.isEmpty == false) || (vendor.sns?.isEmpty == false) {
                Section(header: Text("リンク")) {
                    if let homepage = vendor.homepage, let url = URL(string: homepage) {
                        Link("ホームページ", destination: url)
                    }
                    if let sns = vendor.sns, let url = URL(string: sns) {
                        Link("SNS", destination: url)
                    }
                }
            }
        }
        .navigationTitle("詳細")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct RemoteTransactionDetailView: View {
    let txn: ConsumerView.RemoteTxn

    static func formattedAmountStatic(_ value: Int) -> String {
        let nf = NumberFormatter.sharedAmountFormatter
        let absValue = abs(value)
        let s = nf.string(from: NSNumber(value: absValue)) ?? String(absValue)
        return (value < 0 ? "-¥" : "¥") + s
    }

    static func formattedDateStatic(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.locale = Locale(identifier: "ja_JP")
        return f.string(from: date)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Big amount header
                VStack(alignment: .leading, spacing: 8) {
                    Text(RemoteTransactionDetailView.formattedAmountStatic(txn.amount))
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                    Text(txn.title)
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.secondary)
                    Text(RemoteTransactionDetailView.formattedDateStatic(txn.createdAt))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(20)
                .cardGlassOrFallback(cornerRadius: 20)

                // Summary card
                VStack(alignment: .leading, spacing: 8) {
                    Text(txn.isIncome ? "受け取り" : "支払い")
                        .font(.subheadline.weight(.semibold))
                    Divider().opacity(0.15)
                    HStack {
                        Text("合計")
                        Spacer()
                        Text(RemoteTransactionDetailView.formattedAmountStatic(txn.amount))
                            .monospacedDigit()
                            .fontWeight(.semibold)
                    }
                    .font(.body)
                }
                .padding(20)
                .cardGlassOrFallback(cornerRadius: 20)

                Spacer(minLength: 0)
            }
            .padding()
        }
        .navigationTitle("詳細")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LocalTransactionDetailView: View {
    let txn: AppTransaction

    var body: some View {
        let amt = formattedAmount(for: txn)
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(amt.prefix)¥\(amt.amount)")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                    let info = transactionDisplayInfo(for: txn)
                    Text(info.title)
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.secondary)
                    Text(formattedJpDate(txn.date))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(20)
                .cardGlassOrFallback(cornerRadius: 20)

                VStack(alignment: .leading, spacing: 8) {
                    Text("サマリー")
                        .font(.subheadline.weight(.semibold))
                    Divider().opacity(0.15)
                    if let note = txn.note, !note.isEmpty {
                        Text(note)
                            .font(.body)
                    }
                    HStack {
                        Text("取引ID")
                        Spacer()
                        Text(txn.id)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(20)
                .cardGlassOrFallback(cornerRadius: 20)

                Spacer(minLength: 0)
            }
            .padding()
        }
        .navigationTitle("詳細")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    @ViewBuilder
    func cardGlassOrFallback(cornerRadius: CGFloat) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self
                .background(Color(.secondarySystemBackground))
                .cornerRadius(cornerRadius)
                .shadow(color: Color(.black).opacity(0.08), radius: 8, x: 0, y: 4)
        }
    }

    @ViewBuilder
    func chipGlassOrFallback() -> some View {
        if #available(iOS 26.0, *) {
            self
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .glassEffect(.regular, in: .capsule)
        } else {
            self
                .padding(.vertical, 10)
                .padding(.horizontal, 14)
                .background(Color(.systemBackground))
                .foregroundColor(.primary)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                )
        }
    }
}

extension View {
    @ViewBuilder
    func chipCapsulePlain() -> some View {
        self
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .clipShape(Capsule())
    }
}

extension View {
    @ViewBuilder
    func roundedRectButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                self
                    .font(.body.weight(.semibold))
                    .foregroundColor(Design.accentRed)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Design.accentRed.opacity(0.9), lineWidth: 1.5)
                    )
                    .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
            } else {
                self
                    .font(.body.weight(.semibold))
                    .padding(.vertical, 18)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                    )
            }
        } else {
            if prominent {
                self
                    .font(.body.weight(.semibold))
                    .foregroundColor(Design.accentRed)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Design.accentRed.opacity(0.9), lineWidth: 1.5)
                    )
                    .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 4)
            } else {
                self
                    .font(.body.weight(.semibold))
                    .padding(.vertical, 18)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )
            }
        }
    }
}


