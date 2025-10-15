import SwiftUI
import SafariServices

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .done
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {
        // no-op
    }
}

struct TermsLinkButton: View {
    let title: String
    let urlString: String
    @State private var present = false

    var body: some View {
        Button(action: { present = true }) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
        }
        .sheet(isPresented: $present) {
            if let url = URL(string: urlString) {
                SafariView(url: url)
            } else {
                Text("URLが不正です")
            }
        }
    }
}

#Preview {
    TermsLinkButton(title: "利用規約", urlString: "https://aogakupay.com/terms.html")
        .padding()
}
