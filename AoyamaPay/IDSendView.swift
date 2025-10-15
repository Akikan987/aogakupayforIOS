//
//  IDSendView.swift
//  VWallet
//
//  Created by うーたん on 2025/03/26.
//

import SwiftUI
import FirebaseAuth
import Foundation

struct IDSendView: View {
    let onRecipientSelected: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var recipientUserID: String = ""
    @State private var transactionRecipientDocID: String? = nil
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isLoading = false
    @State private var favoriteRecipients: [(nickname: String, userID: String)] = []

    init(onRecipientSelected: @escaping (String?) -> Void) {
        self.onRecipientSelected = onRecipientSelected
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("誰に送金しますか？")
                    .font(.title2)
                    .fontWeight(.semibold)

                TextField("相手のユーザーIDを入力", text: $recipientUserID)
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.gray.opacity(0.5), lineWidth: 1)
                    )
                    .font(.title3)
                    .frame(height: 50)
                    .disableAutocorrection(true)
                    .autocapitalization(.none)

                if !favoriteRecipients.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(favoriteRecipients, id: \.userID) { favorite in
                                Text(favorite.nickname)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color.blue, lineWidth: 1)
                                    )
                                    .onTapGesture {
                                        recipientUserID = favorite.userID
                                    }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }

                Button(action: {
                    guard !recipientUserID.isEmpty else { return }
                    isLoading = true
                    Task {
                        await checkRecipientExists(withUserID: recipientUserID)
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
                .opacity(recipientUserID.isEmpty || isLoading ? 0.5 : 1.0)
                .disabled(recipientUserID.isEmpty || isLoading)

                Spacer()
            }
            .navigationDestination(isPresented: Binding(
                get: { transactionRecipientDocID != nil },
                set: { newValue in
                    if !newValue {
                        transactionRecipientDocID = nil
                    }
                }
            )) {
                if let rid = transactionRecipientDocID {
                    TransactionView(recipientID: rid)
                        .onDisappear {
                            onRecipientSelected(rid)
                            dismiss()
                        }
                }
            }
            .padding()
            .navigationTitle("IDで送金")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる") {
                        onRecipientSelected(nil)
                        dismiss()
                    }
                }
            }
            .alert(isPresented: $showAlert) {
                Alert(title: Text("お知らせ"), message: Text(alertMessage), dismissButton: .default(Text("OK")))
            }
            .onAppear {
                fetchFavoriteRecipients()
            }
        }
    }

    private func fetchFavoriteRecipients() {
        guard let currentUserUID = Auth.auth().currentUser?.uid else { return }
        Task {
            do {
                let items = try await Function.getFavorites(for: currentUserUID)
                await MainActor.run {
                    self.favoriteRecipients = items.map { ($0.nickname, $0.userID) }
                }
            } catch {
                // Optional: silently ignore or add banner/alert if needed
            }
        }
    }

    @MainActor
    private func checkRecipientExists(withUserID userID: String) async {
        do {
            let userInfo = try await Function.findUser(userID: userID)
            transactionRecipientDocID = userInfo.uid
        } catch {
            alertMessage = (error as NSError).localizedDescription.isEmpty ? "ユーザー情報の取得に失敗しました" : (error as NSError).localizedDescription
            showAlert = true
        }
        isLoading = false
    }
}
