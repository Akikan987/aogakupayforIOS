//
//  IDSendView.swift
//  VWallet
//
//  Created by うーたん on 2025/03/26.
//

import SwiftUI
import FirebaseFirestore

struct IDSendView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recipientNickname: String = ""
    @State private var transactionRecipientID: String? = nil
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isLoading = false

    let suggestions = ["bank", "dealer"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("誰に送金しますか？")
                    .font(.title2)
                    .fontWeight(.semibold)

                TextField("送金先のニックネームを入力", text: $recipientNickname)
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.gray.opacity(0.5), lineWidth: 1)
                    )
                    .font(.title3)
                    .frame(height: 50)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(suggestions, id: \.self) { nickname in
                            Button(action: {
                                recipientNickname = nickname
                            }) {
                                Text(nickname)
                                    .font(.body)
                                    .frame(minWidth: 60)
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.2)))
                            }
                        }
                    }
                }

                Button(action: {
                    guard !recipientNickname.isEmpty else { return }
                    isLoading = true
                    Task {
                        await checkRecipientExists(withNickname: recipientNickname)
                    }
                }) {
                    ZStack {
                        Text("次へ")
                            .bold()
                            .frame(minWidth: 200)
                            .frame(height: 50)
                            .opacity(isLoading ? 0 : 1)
                        if isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(UIColor { $0.userInterfaceStyle == .dark ? .black : .white })))
                        }
                    }
                    .background(Color(UIColor { $0.userInterfaceStyle == .dark ? .white : .black }))
                    .foregroundColor(Color(UIColor { $0.userInterfaceStyle == .dark ? .black : .white }))
                    .cornerRadius(30)
                }
                .opacity(recipientNickname.isEmpty || isLoading ? 0.5 : 1.0)
                .disabled(recipientNickname.isEmpty || isLoading)

                Spacer()
            }
            .navigationDestination(isPresented: Binding(
                get: { transactionRecipientID != nil },
                set: { newValue in if !newValue { transactionRecipientID = nil } }
            )) {
                if let rid = transactionRecipientID {
                    TransactionView(recipientID: rid)
                }
            }
            .padding()
            .navigationTitle("ニックネームで送金")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
            .alert(isPresented: $showAlert) {
                Alert(title: Text("お知らせ"), message: Text(alertMessage), dismissButton: .default(Text("OK")))
            }
        }
    }

    @MainActor
    private func checkRecipientExists(withNickname nickname: String) async {
        let db = Firestore.firestore()
        do {
            // Lookup user by nickname instead of userID.
            let snapshot = try await db.collection("users").whereField("nickname", isEqualTo: nickname).getDocuments()
            if let doc = snapshot.documents.first, let userID = doc.data()["userID"] as? String {
                // Use canonical userID from found document for downstream.
                transactionRecipientID = userID
            } else {
                alertMessage = "該当ユーザーが見つかりません"
                showAlert = true
            }
        } catch {
            alertMessage = "通信エラー: \(error.localizedDescription)"
            showAlert = true
        }
        isLoading = false
    }
}

