import CoreLocation

/// "Feels like" highs in °C from Open-Meteo (free, no key), fetched once per day and city.
enum Weather {
    /// `city` empty means use the phone's location. Nil when there is no location, city or network.
    static func todayHigh(city: String) async -> Double? {
        await weekHighs(city: city)[TodaySnapshot.today()]
    }

    /// The next 7 days' highs, keyed by local date ("2026-12-15"). Empty without location, city or network.
    static func weekHighs(city: String) async -> [String: Double] {
        let city = city.trimmingCharacters(in: .whitespaces)
        let key = "\(TodaySnapshot.today())|\(city)"
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "weekWeatherKey") == key,
           let saved = defaults.dictionary(forKey: "weekWeather") as? [String: Double] { return saved }

        guard let place = city.isEmpty ? await currentPlace() : await place(named: city) else { return [:] }
        struct Forecast: Decodable {
            struct Daily: Decodable { let time: [String]; let apparent_temperature_max: [Double?] }
            let daily: Daily
        }
        // Rounded to about 10 km: enough for weather, without sending an exact position.
        let forecast: Forecast? = await get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(format: "%.1f", place.latitude),
            "longitude": String(format: "%.1f", place.longitude),
            "daily": "apparent_temperature_max", "timezone": "auto", "forecast_days": "7",
        ])
        guard let daily = forecast?.daily else { return [:] }
        var highs: [String: Double] = [:]
        for (day, high) in zip(daily.time, daily.apparent_temperature_max) { highs[day] = high }
        defaults.set(key, forKey: "weekWeatherKey")
        defaults.set(highs, forKey: "weekWeather")
        return highs
    }

    /// A city as the weather service knows it: its name ("Tokyo") and full name ("Tokyo, Japan"),
    /// to confirm a trip's destination. Nil when nothing matches or there's no network.
    static func findCity(_ city: String) async -> (name: String, fullName: String)? {
        let city = city.trimmingCharacters(in: .whitespaces)
        guard !city.isEmpty, let match = await search(city) else { return nil }
        return (match.name, [match.name, match.country].compactMap(\.self).joined(separator: ", "))
    }

    /// Highs for a trip's days at its destination, keyed by local date. A trip past the 16-day forecast
    /// gets the same dates last year instead, as a guide; `lastYear` says which.
    static func tripHighs(city: String, dates: [Date]) async -> (highs: [String: Double], lastYear: Bool) {
        guard let first = dates.first, let last = dates.last, let place = await place(named: city) else { return ([:], false) }
        let lastYear = !forecastReaches(last)
        let shift = lastYear ? -1 : 0
        func day(_ date: Date) -> String {
            TodaySnapshot.today(Calendar.current.date(byAdding: .year, value: shift, to: date)!)
        }
        struct Daily: Decodable {
            struct Days: Decodable { let time: [String]; let apparent_temperature_max: [Double?] }
            let daily: Days
        }
        let url = lastYear ? "https://archive-api.open-meteo.com/v1/archive" : "https://api.open-meteo.com/v1/forecast"
        let result: Daily? = await get(url, [
            "latitude": String(format: "%.1f", place.latitude),
            "longitude": String(format: "%.1f", place.longitude),
            "daily": "apparent_temperature_max", "timezone": "auto",
            "start_date": day(first), "end_date": day(last),
        ])
        guard let daily = result?.daily else { return ([:], lastYear) }
        let byDay = Dictionary(zip(daily.time, daily.apparent_temperature_max), uniquingKeysWith: { a, _ in a })
        var highs: [String: Double] = [:]
        for date in dates { highs[TodaySnapshot.today(date)] = byDay[day(date)] ?? nil }
        return (highs, lastYear)
    }

    /// Open-Meteo forecasts 16 days, today included.
    static func forecastReaches(_ date: Date, now: Date = .now) -> Bool {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return days <= 15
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

    private struct Match: Decodable { let name: String; let country: String?; let latitude, longitude: Double }

    private static func search(_ city: String) async -> Match? {
        struct Search: Decodable { let results: [Match]? }
        let search: Search? = await get("https://geocoding-api.open-meteo.com/v1/search", ["name": city, "count": "1"])
        return search?.results?.first
    }

    private static func place(named city: String) async -> CLLocationCoordinate2D? {
        await search(city).map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private static func get<T: Decodable>(_ url: String, _ query: [String: String]) async -> T? {
        var parts = URLComponents(string: url)!
        parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let (data, _) = try? await URLSession.shared.data(from: parts.url!) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
