import Foundation
import CoreLocation

/// الموقع والبوصلة (لأوقات الصلاة والقبلة)
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    @Published var heading: Double?            // اتجاه الجهاز من الشمال
    @Published var headingAccuracy: Double = -1
    @Published var location: CLLocation?
    @Published var placeName: String?
    @Published var authorization: CLAuthorizationStatus
    @Published var errorMessage: String?

    private var pendingLocationRequest = false

    var headingAvailable: Bool { CLLocationManager.headingAvailable() }

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.headingFilter = 1
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation() {
        errorMessage = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            pendingLocationRequest = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            errorMessage = "إذن الموقع مرفوض. فعّله من إعدادات الآيفون ← كل شي ← الموقع."
        default:
            manager.requestLocation()
        }
    }

    func startHeading() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stopHeading() {
        manager.stopUpdatingHeading()
    }

    // MARK: - Delegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async { self.authorization = manager.authorizationStatus }
        let status = manager.authorizationStatus
        if pendingLocationRequest && (status == .authorizedWhenInUse || status == .authorizedAlways) {
            pendingLocationRequest = false
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            self.heading = value
            self.headingAccuracy = newHeading.headingAccuracy
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        DispatchQueue.main.async { self.location = loc }
        // اسم المدينة (يحتاج إنترنت؛ إذا فشل نتجاهله)
        CLGeocoder().reverseGeocodeLocation(loc, preferredLocale: Locale(identifier: "ar")) { places, _ in
            let name = places?.first?.locality ?? places?.first?.administrativeArea
            DispatchQueue.main.async { self.placeName = name }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.errorMessage = "تعذر تحديد الموقع: \(error.localizedDescription)" }
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { true }
}
