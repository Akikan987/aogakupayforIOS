import SwiftUI
import AudioToolbox
import CoreGraphics

struct TransactionSuccessView: View {
    let amount: Double
    let recipient: String
    let transactionId: String?
    let note: String?
    let soundID: SystemSoundID = 1001
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) var colorScheme
    @Binding var navigateToRoot: Bool
    @AppStorage("selectedSendSound") private var selectedSendSound: String = "チャリーン"
    @State private var isDismissing: Bool = false

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                Image(systemName: "checkmark.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .foregroundColor(.green)
            }

            Text("送金完了")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("\(recipient) に \(formattedAmountString) を支払いました")
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                if let note, !note.isEmpty {
                    HStack(alignment: .top) {
                        Text("メモ:")
                            .font(.subheadline).bold()
                        Text(note)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                }
                if let transactionId, !transactionId.isEmpty {
                    HStack(alignment: .top) {
                        Text("取引ID:")
                            .font(.caption).bold()
                        Text(transactionId)
                            .font(.caption).monospaced()
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(action: { UIPasteboard.general.string = transactionId }) {
                            Image(systemName: "doc.on.doc")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("取引IDをコピー")
                    }
                }
            }
            .padding(.horizontal)

            Button(action: {
                guard !isDismissing else { return }
                isDismissing = true
                navigateToRoot = true
                dismiss()
            }) {
                Text("ホームに戻る")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(colorScheme == .dark ? Color.white : Color.black)
                    .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                    .cornerRadius(16)
            }
            .accessibilityLabel(Text("ホームに戻る"))
            .disabled(isDismissing)
            .padding(.horizontal, 40)
        }
        .padding()
        .navigationBarBackButtonHidden(true)
        .onAppear {
            let soundName = selectedSendSound
            let soundMap: [String: SystemSoundID] = [
                "チャリーン": SystemSoundID(1001),
                "コイン": SystemSoundID(1002),
                "ビープ音": SystemSoundID(1003)
            ]
            let soundId = soundMap[soundName] ?? soundID
            AudioServicesPlaySystemSound(soundId)
        }
    }
}

private extension TransactionSuccessView {
    var formattedAmountString: String {
        let currencySymbol = "¥"
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.maximumFractionDigits = 2
        let formatted = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return "\(currencySymbol)\(formatted)"
    }
}

#if DEBUG
struct TransactionSuccessView_Previews: PreviewProvider {
    @State static var navigateToRoot = false

    static var previews: some View {
        Group {
            TransactionSuccessView(amount: 1234, recipient: "テストユーザー", transactionId: "TX-123", note: "ありがとう！", navigateToRoot: $navigateToRoot)
                .preferredColorScheme(.light)
            TransactionSuccessView(amount: 1234, recipient: "テストユーザー", transactionId: "TX-123", note: "ありがとう！", navigateToRoot: $navigateToRoot)
                .preferredColorScheme(.dark)
        }
    }
}
#endif

