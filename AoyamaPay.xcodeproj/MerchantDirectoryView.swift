import SwiftUI
import FirebaseFirestore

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
    
    private var filteredMerchants: [MerchantItem] {
        if searchText.isEmpty {
            return merchants
        } else {
            return merchants.filter { $0.name.localizedCaseInsensitiveContains(searchText) || ($0.userID?.localizedCaseInsensitiveContains(searchText) ?? false) }
        }
    }
    
    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView()
                } else if let errorMessage = errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    List(filteredMerchants) { merchant in
                        VStack(alignment: .leading) {
                            Text(merchant.name)
                                .font(.headline)
                            if let userID = merchant.userID, !userID.isEmpty {
                                Text("@\(userID)")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
#if swift(>=5.5)
                    .searchable(text: $searchText)
#endif
                }
            }
            .navigationTitle("加盟店一覧")
            .onAppear(perform: fetchMerchants)
        }
    }
    
    private func fetchMerchants() {
        isLoading = true
        errorMessage = nil
        
        let db = Firestore.firestore()
        
        db.collection("users")
            .whereField("userType", isEqualTo: "merchant")
            .whereField("isActive", isEqualTo: true)
            .order(by: "storeName")
            .getDocuments { snapshot, error in
                isLoading = false
                if let error = error {
                    errorMessage = "読み込み中にエラーが発生しました: \(error.localizedDescription)"
                    return
                }
                
                guard let documents = snapshot?.documents else {
                    errorMessage = "データが存在しません。"
                    return
                }
                
                merchants = documents.map { doc in
                    let data = doc.data()
                    let storeName = data["storeName"] as? String
                    let userID = data["userID"] as? String
                    return MerchantItem(id: doc.documentID, name: storeName ?? "名称未設定", userID: userID)
                }
            }
    }
}

struct MerchantDirectoryView_Previews: PreviewProvider {
    static var previews: some View {
        MerchantDirectoryView(merchants: [
            .init(id: "1", name: "サンプル商店", userID: "sampleuser"),
            .init(id: "2", name: "テストショップ", userID: nil),
            .init(id: "3", name: "もう一つの店", userID: "anotheruser")
        ])
    }
}
