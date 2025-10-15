import SwiftUI
import MapKit

struct FestivalMapView: View {
    @State private var position = MapCameraPosition(center: CLLocationCoordinate2D(latitude: 35.6647, longitude: 139.7066), distance: 1000, heading: 0, pitch: 0)
    
    var body: some View {
        if #available(iOS 17.0, *) {
            Map(position: $position, interactionModes: .all, showsUserLocation: false, userTrackingMode: .none) {
                Marker("青山祭 会場", coordinate: CLLocationCoordinate2D(latitude: 35.6647, longitude: 139.7066))
            }
            .navigationTitle("青山祭マップ")
        } else {
            Text("マップはiOS 17以降でご利用いただけます。")
                .multilineTextAlignment(.center)
                .padding()
        }
    }
}

#Preview {
    NavigationStack {
        FestivalMapView()
    }
}
