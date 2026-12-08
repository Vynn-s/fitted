import CoreLocation

/// Today's "feels like" high in °C from Open-Meteo (free, no key), fetched once per day and city.
enum Weather {
    /// `city` empty means use the phone's location. Nil when there is no location, city or network.
    static func todayHigh(city: String) async -> Double? {
        let city = city.trimmingCharacters(in: .whitespaces)
        let key = "\(Date.now.formatted(.iso8601.year().month().day()))|\(city)"
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "weatherKey") == key { return defaults.double(forKey: "weatherHigh") }

        guard let place = city.isEmpty ? await currentPlace() : await place(named: city) else { return nil }
        struct Forecast: Decodable {
            struct Daily: Decodable { let apparent_temperature_max: [Double?] }
            let daily: Daily
        }
        // Rounded to about 10 km: enough for weather, without sending an exact position.
        let forecast: Forecast? = await get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(format: "%.1f", place.latitude),
            "longitude": String(format: "%.1f", place.longitude),
            "daily": "apparent_temperature_max", "timezone": "auto", "forecast_days": "1",
        ])
        guard let high = forecast?.daily.apparent_temperature_max.first ?? nil else { return nil }
        defaults.set(key, forKey: "weatherKey")
        defaults.set(high, forKey: "weatherHigh")
        return high
    }

    private static func currentPlace() async -> CLLocationCoordinate2D? {
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location.coordinate }
                if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                    return nil
                }
            }
        } catch {}
        return nil
    }

    private static func place(named city: String) async -> CLLocationCoordinate2D? {
        struct Search: Decodable {
            struct Match: Decodable { let latitude, longitude: Double }
            let results: [Match]?
        }
        let search: Search? = await get("https://geocoding-api.open-meteo.com/v1/search", ["name": city, "count": "1"])
        return search?.results?.first.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private static func get<T: Decodable>(_ url: String, _ query: [String: String]) async -> T? {
        var parts = URLComponents(string: url)!
        parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let (data, _) = try? await URLSession.shared.data(from: parts.url!) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
