import Foundation
import CoreLocation
import Combine

@MainActor
final class DepartureAirportLocationResolver: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var isLocating = false
    @Published private(set) var errorMessage: String?

    private let manager = CLLocationManager()
    private let airportService = AirportSearchService()
    private var completion: ((Airport) -> Void)?
    private var hasRequestedLocation = false
    private var resolutionTask: Task<Void, Never>?
    private var requestID = UUID()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locateNearestAirport(onResolved: @escaping (Airport) -> Void) {
        guard !isLocating else { return }
        requestID = UUID()
        completion = onResolved
        errorMessage = nil

        guard CLLocationManager.locationServicesEnabled() else {
            finish(error: "Службы геолокации отключены.")
            return
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            isLocating = true
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            requestLocationIfNeeded()
        case .denied, .restricted:
            finish(error: "Геолокация недоступна. Выберите аэропорт вручную.")
        @unknown default:
            finish(error: "Геолокация недоступна. Выберите аэропорт вручную.")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard completion != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            requestLocationIfNeeded()
        case .denied, .restricted:
            finish(error: "Геолокация недоступна. Выберите аэропорт вручную.")
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard completion != nil, hasRequestedLocation else { return }
        hasRequestedLocation = false
        guard let location = locations.last else { finish(error: "Не удалось определить местоположение."); return }
        let id = requestID
        resolutionTask?.cancel()
        resolutionTask = Task { [weak self] in
            guard let self else { return }
            let airport = await self.resolveNearestAirport(to: location)
            guard !Task.isCancelled, self.requestID == id, self.completion != nil else { return }
            let callback = self.completion
            self.finish(error: airport == nil ? "Ближайший аэропорт не найден. Выберите город вручную." : nil)
            if let airport { callback?(airport) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard completion != nil, hasRequestedLocation else { return }
        finish(error: "Не удалось определить аэропорт. Выберите город вручную.")
    }

    func cancel() { finish(error: nil) }

    private func finish(error: String?) {
        requestID = UUID()
        resolutionTask?.cancel(); resolutionTask = nil
        completion = nil
        hasRequestedLocation = false
        isLocating = false
        errorMessage = error
    }

    private func requestLocationIfNeeded() {
        guard completion != nil, !hasRequestedLocation, resolutionTask == nil else { return }
        hasRequestedLocation = true
        isLocating = true
        manager.requestLocation()
    }

    private func resolveNearestAirport(to location: CLLocation) async -> Airport? {
        var queries: [String] = []

        if let placemark = try? await CLGeocoder().reverseGeocodeLocation(
            location,
            preferredLocale: Locale(identifier: "en_US")
        ).first {
            if let locality = placemark.locality, !locality.isEmpty { queries.append(locality) }
            if let subAdministrativeArea = placemark.subAdministrativeArea, !subAdministrativeArea.isEmpty {
                queries.append(subAdministrativeArea)
            }
            if let administrativeArea = placemark.administrativeArea, !administrativeArea.isEmpty {
                queries.append(administrativeArea)
            }
            if let country = placemark.country, !country.isEmpty { queries.append(country) }
        }

        var seen = Set<String>()
        let uniqueQueries = queries.filter { value in
            let key = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { return false }
            return true
        }

        var candidates: [Airport] = []
        for query in uniqueQueries {
            guard !Task.isCancelled else { return nil }
            if let values = try? await airportService.search(query, limit: 12) {
                candidates.append(contentsOf: values)
            }
        }

        var airportByCode: [String: Airport] = [:]
        for airport in candidates where !["JED", "MED"].contains(airport.iata.uppercased()) {
            airportByCode[airport.iata.uppercased()] = airport
        }

        return airportByCode.values
            .map { airport in
                let airportLocation = CLLocation(latitude: airport.lat, longitude: airport.lon)
                return (airport, location.distance(from: airportLocation))
            }
            .filter { $0.1 <= 250_000 }
            .min { $0.1 < $1.1 }?
            .0
    }
}
