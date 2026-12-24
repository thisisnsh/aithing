import AIThingCore
import CoreLocation
import WeatherKit

/// Apple Weather. It gets a rounded place and a time, and nothing about the user.
enum Forecast {
    struct Mark: Sendable {
        let light, dark, legal: URL
    }

    static func hours(_ commute: Commute, from start: Date, to end: Date) async throws -> [ForecastHour] {
        try await WeatherService.shared.weather(
            for: CLLocation(latitude: commute.latitude, longitude: commute.longitude), including: .hourly(startDate: start, endDate: end)
        ).map { ForecastHour(start: $0.date, chance: $0.precipitationChance, isSnow: $0.precipitation == .snow) }
    }

    static func mark() async -> Mark? {
        guard let source = try? await WeatherService.shared.attribution else { return nil }
        return Mark(light: source.combinedMarkLightURL, dark: source.combinedMarkDarkURL, legal: source.legalPageURL)
    }
}
