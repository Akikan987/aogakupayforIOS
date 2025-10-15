import SwiftUI
import WebKit
import MapKit
import FirebaseFirestore

// MARK: - FestivalWebView (青山祭/相模原祭 情報ページ表示)
struct FestivalWebView: View {
    let urlString: String
    @State private var isLoading = true
    @State private var loadError: String? = nil

    init(urlString: String = "https://www.aoyamafes.com") {
        self.urlString = urlString
    }

    var body: some View {
        ZStack {
            if let url = URL(string: urlString) {
                WebContainer(url: url, isLoading: $isLoading, loadError: $loadError)
                    .edgesIgnoringSafeArea(.bottom)
            } else {
                Text("URLが不正です: \(urlString)")
                    .foregroundColor(.red)
            }

            if isLoading {
                ProgressView().progressViewStyle(.circular)
            }
        }
        .navigationTitle("青山祭の情報")
        .navigationBarTitleDisplayMode(.inline)
        .alert("読み込みエラー", isPresented: Binding(get: { loadError != nil }, set: { _ in loadError = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(loadError ?? "")
        }
    }

    private struct WebContainer: UIViewRepresentable {
        let url: URL
        @Binding var isLoading: Bool
        @Binding var loadError: String?

        func makeUIView(context: Context) -> WKWebView {
            let config = WKWebViewConfiguration()
            let webView = WKWebView(frame: .zero, configuration: config)
            webView.navigationDelegate = context.coordinator
            webView.allowsBackForwardNavigationGestures = true
            return webView
        }

        func updateUIView(_ uiView: WKWebView, context: Context) {
            if uiView.url == nil {
                uiView.load(URLRequest(url: url))
            }
        }

        func makeCoordinator() -> Coordinator {
            Coordinator(self)
        }

        final class Coordinator: NSObject, WKNavigationDelegate {
            let parent: WebContainer
            init(_ parent: WebContainer) { self.parent = parent }

            func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
                parent.isLoading = true
                parent.loadError = nil
            }
            func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
                parent.isLoading = false
            }
            func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
                parent.isLoading = false
                parent.loadError = error.localizedDescription
            }
            func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
                parent.isLoading = false
                parent.loadError = error.localizedDescription
            }
        }
    }
}

#Preview("FestivalWebView") {
    NavigationStack { FestivalWebView() }
}

// MARK: - MerchantDirectoryView (加盟店一覧)
struct MerchantDirectoryView: View {
    struct MerchantItem: Identifiable {
        let id: String
        let name: String
        let userID: String?
    }

    @State private var merchants: [MerchantItem] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var searchText: String = ""

    var body: some View {
        Group {
            if isLoading {
                ProgressView().progressViewStyle(.circular)
            } else if let errorMessage {
                Text(errorMessage).foregroundColor(.red)
            } else {
                List(filteredMerchants) { m in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.name).font(.headline)
                        if let uid = m.userID, !uid.isEmpty {
                            Text("@\(uid)").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("加盟店一覧")
        .searchable(text: $searchText, placement: .automatic, prompt: Text("店舗名またはIDで検索"))
        .onAppear(perform: fetchMerchants)
    }

    private var filteredMerchants: [MerchantItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return merchants }
        return merchants.filter { m in
            m.name.lowercased().contains(q) || (m.userID?.lowercased().contains(q) ?? false)
        }
    }

    private func fetchMerchants() {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        let db = Firestore.firestore()
        db.collection("users")
            .whereField("userType", isEqualTo: "merchant")
            .whereField("isActive", isEqualTo: true)
            .order(by: "storeName")
            .getDocuments { snap, err in
                if let err = err {
                    self.errorMessage = err.localizedDescription
                    self.isLoading = false
                    return
                }
                let items: [MerchantItem] = snap?.documents.compactMap { doc in
                    let data = doc.data()
                    let name = (data["storeName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let userID = (data["userID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    return MerchantItem(id: doc.documentID, name: (name?.isEmpty == false ? name! : "名称未設定"), userID: userID)
                } ?? []
                self.merchants = items
                self.isLoading = false
            }
    }
}

#Preview("MerchantDirectoryView") {
    NavigationStack { MerchantDirectoryView() }
}

// MARK: - FestivalMapView (青山祭マップ)
struct FestivalMapView: View {
    private let pdfURL = URL(string: "https://www.aoyamafes.com/_files/ugd/6a12a9_35b28f505c1a448b996d638cc9142b52.pdf")!

    var body: some View {
        PDFWebView(url: pdfURL)
            .navigationTitle("青山祭マップ")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PDFWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // No-op
    }
}

#Preview("FestivalMapView") {
    NavigationStack { FestivalMapView() }
}

// MARK: - SagamiharaMapView (相模原祭マップ)
struct SagamiharaMapView: View {
    @State private var position: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 35.5726, longitude: 139.3867),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
    )

    var body: some View {
        if #available(iOS 17.0, *) {
            Map(position: $position) {
                Marker("相模原祭 会場", coordinate: CLLocationCoordinate2D(latitude: 35.5726, longitude: 139.3867))
            }
            .navigationTitle("相模原祭マップ")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            Text("このマップは現在のOSバージョンでは表示できません。")
        }
    }
}

#Preview("SagamiharaMapView") {
    NavigationStack { SagamiharaMapView() }
}

// MARK: - FestivalHubView (統合)
struct FestivalHubView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hubLinkCard(
                    title: "青山祭の情報",
                    subtitle: "青山キャンパスの最新情報はこちら",
                    systemImage: "info.circle.fill"
                ) {
                    FestivalWebView(urlString: "https://www.aoyamafes.com")
                }

                hubLinkCard(
                    title: "加盟店一覧",
                    subtitle: "青山祭に参加する加盟店をチェック",
                    systemImage: "person.3.fill"
                ) {
                    VendorsView()
                }

                hubLinkCard(
                    title: "青山祭マップ",
                    subtitle: "青山キャンパスの会場マップ",
                    systemImage: "map.fill"
                ) {
                    FestivalMapView()
                }

                hubLinkCard(
                    title: "相模原祭の情報",
                    subtitle: "相模原キャンパスの最新情報はこちら",
                    systemImage: "info.circle.fill"
                ) {
                    FestivalWebView(urlString: "https://www.aoyamafes.com")
                }

                hubLinkCard(
                    title: "相模原祭マップ",
                    subtitle: "相模原キャンパスの会場マップ",
                    systemImage: "map.fill"
                ) {
                    SagamiharaMapView()
                }

                Text("情報は変更される場合があります。最新情報は公式サイトをご確認ください。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding(.top, 8)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("青山祭ハブ")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func hubLinkCard<Destination: View>(title: String, subtitle: String, systemImage: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 16) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundColor(.accentColor)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(.systemBackground))
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview("FestivalHubView") {
    NavigationStack { FestivalHubView() }
}
