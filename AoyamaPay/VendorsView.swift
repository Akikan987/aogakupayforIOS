import SwiftUI

struct Vendor: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let englishName: String
    let zone: String
    let building: String
    let remarks: String
    let aogakuPaySupported: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case englishName = "english_name"
        case zone
        case building
        case remarks
        case aogakuPaySupported = "aogaku_pay_supported"
    }
}

enum VendorsLoader {
    static private var cached: [Vendor]? = nil

    static func load() throws -> [Vendor] {
        if let cached { return cached }
        guard let url = Bundle.main.url(forResource: "vendors", withExtension: "json") else {
            throw NSError(domain: "VendorsLoader", code: 1, userInfo: [NSLocalizedDescriptionKey: "vendors.json が見つかりません。Bundle リソースに追加してください。"])
        }
        let data = try Data(contentsOf: url)
        let vendors = try JSONDecoder().decode([Vendor].self, from: data)
        cached = vendors
        return vendors
    }
}

struct VendorsFilters {
    let zones: [String]
    let buildingsByZone: [String: [String]]

    init(vendors: [Vendor]) {
        let zonesSet = Set(vendors.map { $0.zone })
        self.zones = ["すべて"] + zonesSet.sorted()
        var dict: [String: Set<String>] = [:]
        for v in vendors {
            dict[v.zone, default: []].insert(v.building)
        }
        var map: [String: [String]] = [:]
        for (k, set) in dict { map[k] = ["すべて"] + set.sorted() }
        self.buildingsByZone = map
    }
}

struct VendorsView: View {
    @State private var vendors: [Vendor] = []
    @State private var searchText: String = ""
    @State private var selectedZone: String = "すべて"
    @State private var selectedBuilding: String = "すべて"
    @State private var payOnly: Bool = false
    @State private var errorMessage: String? = nil

    private var filters: VendorsFilters { VendorsFilters(vendors: vendors) }

    private var filtered: [Vendor] {
        vendors.filter { v in
            // Zone filter
            (selectedZone == "すべて" || v.zone == selectedZone)
            // Building filter (only applies when a specific zone is selected)
            && (selectedBuilding == "すべて" || v.building == selectedBuilding)
            // Pay support filter
            && (!payOnly || v.aogakuPaySupported)
            // Search filter across name/english/building/remarks
            && matchesSearch(v)
        }
        .sorted { lhs, rhs in
            if lhs.zone != rhs.zone { return lhs.zone < rhs.zone }
            if lhs.building != rhs.building { return lhs.building < rhs.building }
            return lhs.name < rhs.name
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("加盟店一覧")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu {
                            Toggle(isOn: $payOnly) {
                                Label("青学ペイ対応のみ", systemImage: "banknote")
                            }
                        } label: {
                            Image(systemName: payOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        }
                    }
                }
        }
        .onAppear(perform: load)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text("検索（名称・英名・建物・備考）"))
    }

    @ViewBuilder
    private var content: some View {
        if let message = errorMessage {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text(message).multilineTextAlignment(.center)
            }
            .padding()
        } else {
            VStack(spacing: 8) {
                filterBar
                List(filtered, id: \.self) { vendor in
                    NavigationLink(value: vendor) {
                        VendorRow(vendor: vendor)
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationDestination(for: Vendor.self) { vendor in
                VendorDetailView(vendor: vendor)
            }
        }
    }

    private func load() {
        do {
            vendors = try VendorsLoader.load()
            // Reset building when zone changes on appear
            selectedBuilding = "すべて"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func matchesSearch(_ v: Vendor) -> Bool {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        let haystack = [v.name, v.englishName, v.building, v.remarks].joined(separator: "\n").lowercased()
        return haystack.contains(q.lowercased())
    }

    private var filterBar: some View {
        VStack(spacing: 8) {
            // Zone picker
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters.zones, id: \.self) { zone in
                        let isSel = (zone == selectedZone)
                        Button(action: {
                            selectedZone = zone
                            selectedBuilding = "すべて"
                        }) {
                            Text(zone)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(isSel ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12))
                                .foregroundColor(isSel ? .accentColor : .primary)
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
            // Building picker (only when a specific zone is selected)
            if selectedZone != "すべて", let buildings = filters.buildingsByZone[selectedZone] {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(buildings, id: \.self) { b in
                            let isSel = (b == selectedBuilding)
                            Button(action: { selectedBuilding = b }) {
                                Text(b)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(isSel ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12))
                                    .foregroundColor(isSel ? .accentColor : .primary)
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

private struct VendorRow: View {
    let vendor: Vendor
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: vendor.aogakuPaySupported ? "banknote.fill" : "building.2")
                .foregroundColor(vendor.aogakuPaySupported ? .green : .secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(vendor.name)
                    .font(.headline)
                if !vendor.englishName.isEmpty {
                    Text(vendor.englishName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text("ゾーン: \(vendor.zone) ・ \(vendor.building)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if vendor.aogakuPaySupported {
                Text("Aogaku Pay")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.15))
                    .foregroundColor(.green)
                    .cornerRadius(6)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct VendorDetailView: View {
    let vendor: Vendor
    var body: some View {
        List {
            Section(header: Text("名称")) {
                Text(vendor.name)
                if !vendor.englishName.isEmpty {
                    Text(vendor.englishName).foregroundColor(.secondary)
                }
            }
            Section(header: Text("場所")) {
                LabeledContent("ゾーン", value: vendor.zone)
                LabeledContent("建物", value: vendor.building)
            }
            if !vendor.remarks.isEmpty {
                Section(header: Text("備考")) {
                    Text(vendor.remarks)
                }
            }
            Section(header: Text("決済")) {
                HStack {
                    Image(systemName: vendor.aogakuPaySupported ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundColor(vendor.aogakuPaySupported ? .green : .red)
                    Text(vendor.aogakuPaySupported ? "青学ペイ対応" : "未対応")
                }
            }
        }
        .navigationTitle("詳細")
    }
}

#Preview {
    VendorsView()
}
