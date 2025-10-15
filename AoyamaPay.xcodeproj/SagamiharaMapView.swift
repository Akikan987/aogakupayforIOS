import SwiftUI
import MapKit

struct SagamiharaMapView: View {
    @State private var position = MapCameraPosition(center: CLLocationCoordinate2D(latitude: 35.5726, longitude: 139.3867), span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))

    var body: some View {
        Map(position: $position, interactionModes: .all, showsUserLocation: false, userTrackingMode: nil, annotationItems: [MarkerItem()]) { item in
            Marker("相模原祭 会場", coordinate: item.coordinate)
        }
        .navigationTitle("相模原祭マップ")
    }

    struct MarkerItem: Identifiable {
        let id = UUID()
        let coordinate = CLLocationCoordinate2D(latitude: 35.5726, longitude: 139.3867)
    }
}

#Preview {
    NavigationStack {
        SagamiharaMapView()
    }
}
