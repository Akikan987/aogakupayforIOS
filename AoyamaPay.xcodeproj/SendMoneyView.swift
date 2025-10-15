import SwiftUI

struct SendMoneyView: View {
    @State private var viewModel = SendMoneyViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("送金先")) {
                    TextField("ユーザーID (英数字4文字以上)", text: $viewModel.recipientUserID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    if let name = viewModel.recipientDisplayName, !name.isEmpty {
                        HStack {
                            Text("相手")
                            Spacer()
                            Text(name)
                                .foregroundColor(.secondary)
                        }
                    }

                    Button {
                        Task { await viewModel.findRecipient() }
                    } label: {
                        if viewModel.isFinding {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("送金先を検索").frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(viewModel.isFinding)
                }

                Section(header: Text("金額"), footer: Text("1回の上限は¥50,000です。")) {
                    TextField("金額 (半角数字)", text: $viewModel.amountString)
                        .keyboardType(.numberPad)
                }

                Section(header: Text("メモ (任意)"), footer: Text("140文字以内")) {
                    TextField("メモを入力", text: $viewModel.note)
                }

                if let error = viewModel.errorMessage, !error.isEmpty {
                    Section {
                        Text(error)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }

                if let tx = viewModel.successTransactionId {
                    Section {
                        HStack {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            Text("送金完了: ")
                            Text(tx).font(.footnote).foregroundColor(.secondary)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await viewModel.send() }
                    } label: {
                        if viewModel.isSending {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Text("送金する").frame(maxWidth: .infinity)
                        }
                    }
                    .disabled(viewModel.isSending)
                }
            }
            .navigationTitle("送金")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    SendMoneyView()
}
