import SwiftUI

public struct FestivalHubView: View {
    public init() {}
    
    public var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                NavigationLink(destination: FestivalWebView()) {
                    HStack(spacing: 16) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentColor)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("青山祭の情報")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("イベントの最新情報や詳細を確認できます")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(18)
                }
                
                NavigationLink(destination: MerchantDirectoryView()) {
                    HStack(spacing: 16) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentColor)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("加盟店一覧")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("参加している店舗やサービスの情報を掲載")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(18)
                }
                
                NavigationLink(destination: FestivalMapView()) {
                    HStack(spacing: 16) {
                        Image(systemName: "map.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentColor)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("青山祭マップ")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("会場内の位置やルートを地図で確認できます")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(18)
                }
                
                NavigationLink(destination: FestivalWebView(urlString: "https://www.aoyamafes.com")) {
                    HStack(spacing: 16) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentColor)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("相模原祭の情報")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("相模原キャンパスの最新情報はこちら")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(18)
                }
                
                NavigationLink(destination: SagamiharaMapView()) {
                    HStack(spacing: 16) {
                        Image(systemName: "map.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.accentColor)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("相模原祭マップ")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Text("相模原キャンパスの会場マップ")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color(.systemGroupedBackground))
                    .cornerRadius(18)
                }
                
                Spacer()
                
                Text("情報は変更される場合があります。最新情報は公式サイトをご確認ください。")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding()
            .navigationTitle("青山祭ハブ")
        }
    }
}

#if DEBUG
struct FestivalHubView_Previews: PreviewProvider {
    static var previews: some View {
        FestivalHubView()
    }
}
#endif
