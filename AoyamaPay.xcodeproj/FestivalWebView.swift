import SwiftUI
import WebKit

struct FestivalWebView: View {
    let urlString: String = "https://www.aoyamafes.com"
    @State private var isLoading: Bool = true

    var body: some View {
        if let url = URL(string: urlString) {
            ZStack {
                WebContainer(url: url, isLoading: $isLoading)
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(1.5)
                        .zIndex(1)
                }
            }
            .navigationTitle("青山祭の情報")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            Text("無効なURLです。")
                .foregroundColor(.red)
                .multilineTextAlignment(.center)
                .padding()
                .navigationTitle("青山祭の情報")
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private struct WebContainer: UIViewRepresentable {
        let url: URL
        @Binding var isLoading: Bool

        func makeCoordinator() -> Coordinator {
            Coordinator(isLoading: $isLoading)
        }

        func makeUIView(context: Context) -> WKWebView {
            let webView = WKWebView()
            webView.navigationDelegate = context.coordinator
            let request = URLRequest(url: url)
            webView.load(request)
            return webView
        }

        func updateUIView(_ uiView: WKWebView, context: Context) {
            // No update needed
        }

        class Coordinator: NSObject, WKNavigationDelegate {
            @Binding var isLoading: Bool

            init(isLoading: Binding<Bool>) {
                _isLoading = isLoading
            }

            func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
                isLoading = true
            }

            func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
                isLoading = false
            }

            func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
                isLoading = false
            }

            func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
                isLoading = false
            }
        }
    }
}

#Preview {
    NavigationView {
        FestivalWebView()
    }
}
