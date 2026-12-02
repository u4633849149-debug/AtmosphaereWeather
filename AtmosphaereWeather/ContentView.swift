import SwiftUI
import CoreLocation
import AVKit

// MARK: - Datenmodelle für Open-Meteo & Orte in der Nähe

struct GeocodingResponse: Decodable {
    let results: [GeocodingPlace]?
}

struct GeocodingPlace: Decodable, Identifiable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let country: String?
    let admin1: String?

    var regionText: String {
        [admin1, country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct NearbyCity: Identifiable, Equatable {
    let id: String
    let name: String
    let region: String
    let latitude: Double
    let longitude: Double
    let distanceKm: Int
}

struct WeatherLocation: Equatable {
    var name: String
    var region: String
    var latitude: Double
    var longitude: Double
}

struct ForecastResponse: Decodable {
    let current: CurrentWeather
    let hourly: HourlyWeather
    let daily: DailyWeather
}

struct CurrentWeather: Decodable {
    let time: String
    let temperature2m: Double
    let relativeHumidity2m: Double
    let apparentTemperature: Double
    let isDay: Int
    let weatherCode: Int
    let surfacePressure: Double
    let windSpeed10m: Double
    let windDirection10m: Double
    let uvIndex: Double?

    enum CodingKeys: String, CodingKey {
        case time
        case temperature2m = "temperature_2m"
        case relativeHumidity2m = "relative_humidity_2m"
        case apparentTemperature = "apparent_temperature"
        case isDay = "is_day"
        case weatherCode = "weather_code"
        case surfacePressure = "surface_pressure"
        case windSpeed10m = "wind_speed_10m"
        case windDirection10m = "wind_direction_10m"
        case uvIndex = "uv_index"
    }
}

struct HourlyWeather: Decodable {
    let time: [String]
    let temperature2m: [Double]
    let weatherCode: [Int]
    let precipitationProbability: [Int]?
    let isDay: [Int]?

    enum CodingKeys: String, CodingKey {
        case time
        case temperature2m = "temperature_2m"
        case weatherCode = "weather_code"
        case precipitationProbability = "precipitation_probability"
        case isDay = "is_day"
    }
}

struct DailyWeather: Decodable {
    let time: [String]
    let weatherCode: [Int]
    let temperature2mMax: [Double]
    let temperature2mMin: [Double]
    let precipitationProbabilityMax: [Int]?
    let sunrise: [String]
    let sunset: [String]

    enum CodingKeys: String, CodingKey {
        case time
        case weatherCode = "weather_code"
        case temperature2mMax = "temperature_2m_max"
        case temperature2mMin = "temperature_2m_min"
        case precipitationProbabilityMax = "precipitation_probability_max"
        case sunrise
        case sunset
    }
}

struct HourlyItem: Identifiable {
    let id = UUID()
    let timeLabel: String
    let sfSymbol: String
    let tempC: Double
    let precipProb: Int
    let isNow: Bool
}

struct DailyItem: Identifiable {
    let id = UUID()
    let dayLabel: String
    let dateLabel: String
    let description: String
    let sfSymbol: String
    let minC: Double
    let maxC: Double
    let precipProb: Int
}

// MARK: - Wetter-Kategorisierung (WMO Codes)

enum WeatherCategory: String {
    case sunny
    case cloudy
    case rain
    case snow
    case night

    var gradientColors: [Color] {
        switch self {
        case .sunny:
            return [Color(red: 0.06, green: 0.65, blue: 0.91), Color(red: 0.15, green: 0.39, blue: 0.92), Color(red: 0.96, green: 0.62, blue: 0.04)]
        case .cloudy:
            return [Color(red: 0.28, green: 0.33, blue: 0.41), Color(red: 0.39, green: 0.45, blue: 0.55), Color(red: 0.20, green: 0.26, blue: 0.33)]
        case .rain:
            return [Color(red: 0.12, green: 0.16, blue: 0.23), Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.11, green: 0.31, blue: 0.85)]
        case .snow:
            return [Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.51, green: 0.55, blue: 0.97), Color(red: 0.78, green: 0.84, blue: 0.91)]
        case .night:
            return [Color(red: 0.04, green: 0.05, blue: 0.09), Color(red: 0.07, green: 0.09, blue: 0.15), Color(red: 0.12, green: 0.11, blue: 0.29)]
        }
    }
}

struct WeatherDescriptor {
    let description: String
    let sfSymbol: String
    let category: WeatherCategory
    let isRain: Bool
    let isSnow: Bool
    let isThunder: Bool
    let isHeavy: Bool

    static func from(code: Int, isDay: Int) -> WeatherDescriptor {
        let isNight = isDay == 0
        let isThunder = [95, 96, 99].contains(code)
        let isSnow = [71, 73, 75, 77, 85, 86].contains(code)
        let isRain = [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82].contains(code) || isThunder
        let isHeavy = [65, 67, 75, 82, 86, 95, 96, 99].contains(code)

        let base: (desc: String, daySym: String, nightSym: String, cat: WeatherCategory)
        switch code {
        case 0:
            base = ("Klarer Himmel", "sun.max.fill", "moon.stars.fill", .sunny)
        case 1:
            base = ("Überwiegend klar", "sun.max.fill", "moon.stars.fill", .sunny)
        case 2:
            base = ("Teilweise bewölkt", "cloud.sun.fill", "cloud.moon.fill", .cloudy)
        case 3:
            base = ("Bedeckt", "cloud.fill", "cloud.fill", .cloudy)
        case 45, 48:
            base = ("Nebel", "cloud.fog.fill", "cloud.fog.fill", .cloudy)
        case 51, 53, 55, 56, 57:
            base = ("Nieselregen", "cloud.drizzle.fill", "cloud.drizzle.fill", .rain)
        case 61, 63, 80, 81:
            base = ("Regen", "cloud.rain.fill", "cloud.rain.fill", .rain)
        case 65, 66, 67, 82:
            base = ("Starker Regen", "cloud.heavyrain.fill", "cloud.heavyrain.fill", .rain)
        case 71, 73, 75, 77, 85, 86:
            base = ("Schneefall", "cloud.snow.fill", "cloud.snow.fill", .snow)
        case 95, 96, 99:
            base = ("Gewitter", "cloud.bolt.rain.fill", "cloud.bolt.rain.fill", .rain)
        default:
            base = ("Wechselhaft", "cloud.sun.fill", "cloud.moon.fill", .cloudy)
        }

        let resolvedCategory: WeatherCategory = (isNight && (base.cat == .sunny || base.cat == .cloudy)) ? .night : base.cat
        return WeatherDescriptor(
            description: base.desc,
            sfSymbol: isNight ? base.nightSym : base.daySym,
            category: resolvedCategory,
            isRain: isRain,
            isSnow: isSnow,
            isThunder: isThunder,
            isHeavy: isHeavy
        )
    }
}

// MARK: - Standort-Manager (CoreLocation)

struct LocationCoordinate: Equatable {
    let latitude: Double
    let longitude: Double
}

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    @Published var lastCoordinate: LocationCoordinate?
    @Published var statusMessage: String?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestCurrentLocation() {
        statusMessage = nil
        let auth = manager.authorizationStatus
        if auth == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if auth == .denied || auth == .restricted {
            statusMessage = "Standortfreigabe in den iOS-Einstellungen deaktiviert."
        } else {
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        DispatchQueue.main.async {
            self.lastCoordinate = LocationCoordinate(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.statusMessage = "Standort konnte nicht ermittelt werden."
        }
    }
}

// MARK: - ViewModel für Wetter, Suche & Orte in der Nähe

@MainActor
final class WeatherViewModel: ObservableObject {
    @Published var useFahrenheit = false
    @Published var currentLocation = WeatherLocation(
        name: "Oberhausen",
        region: "Nordrhein-Westfalen, Deutschland",
        latitude: 51.4966,
        longitude: 6.8625
    )
    @Published var forecast: ForecastResponse?
    @Published var nearbyCities: [NearbyCity] = []
    @Published var searchResults: [GeocodingPlace] = []
    @Published var searchQuery = ""
    @Published var isLoading = false
    @Published var isLoadingNearby = false
    @Published var errorMessage: String?

    private var searchTask: Task<Void, Never>?

    private let fallbackCities: [(name: String, region: String, lat: Double, lon: Double)] = [
        ("Oberhausen", "Nordrhein-Westfalen, Deutschland", 51.4966, 6.8625),
        ("Mülheim an der Ruhr", "Nordrhein-Westfalen, Deutschland", 51.4275, 6.8825),
        ("Essen", "Nordrhein-Westfalen, Deutschland", 51.4556, 7.0116),
        ("Bottrop", "Nordrhein-Westfalen, Deutschland", 51.5215, 6.9293),
        ("Duisburg", "Nordrhein-Westfalen, Deutschland", 51.4344, 6.7623),
        ("Düsseldorf", "Nordrhein-Westfalen, Deutschland", 51.2277, 6.7735)
    ]

    init() {
        Task {
            await loadAllForCurrentLocation()
        }
    }

    func applyStartupLocationIfNeeded(_ coord: LocationCoordinate?) {
        if let coord = coord {
            applyCoordinate(CLLocationCoordinate2D(latitude: coord.latitude, longitude: coord.longitude))
        } else if forecast == nil && !isLoading {
            Task {
                await loadAllForCurrentLocation()
            }
        }
    }

    func selectLocation(_ loc: WeatherLocation) {
        currentLocation = loc
        searchResults = []
        Task {
            await loadAllForCurrentLocation()
        }
    }

    func applyCoordinate(_ coord: CLLocationCoordinate2D) {
        Task {
            var resolvedName = "Mein Standort"
            var resolvedRegion = String(format: "%.2f° N, %.2f° O", coord.latitude, coord.longitude)

            if let url = URL(string: "https://geocoding-api.open-meteo.com/v1/reverse?latitude=\(coord.latitude)&longitude=\(coord.longitude)&count=1&language=de&format=json") {
                if let (data, response) = try? await URLSession.shared.data(from: url),
                   let http = response as? HTTPURLResponse, http.statusCode == 200,
                   let decoded = try? JSONDecoder().decode(GeocodingResponse.self, from: data),
                   let first = decoded.results?.first {
                    resolvedName = first.name
                    if !first.regionText.isEmpty {
                        resolvedRegion = first.regionText
                    }
                }
            }

            currentLocation = WeatherLocation(
                name: resolvedName,
                region: resolvedRegion,
                latitude: coord.latitude,
                longitude: coord.longitude
            )
            await loadAllForCurrentLocation()
        }
    }

    func loadAllForCurrentLocation() async {
        async let w: () = fetchWeather()
        async let n: () = fetchNearbyCities()
        _ = await (w, n)
    }

    func fetchWeather() async {
        isLoading = true
        errorMessage = nil

        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(currentLocation.latitude)&longitude=\(currentLocation.longitude)&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,surface_pressure,wind_speed_10m,wind_direction_10m,uv_index&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset&timezone=auto&forecast_days=7"

        guard let url = URL(string: urlString) else {
            errorMessage = "Ungültige Anfrage-URL."
            isLoading = false
            return
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
            self.forecast = decoded
        } catch {
            self.errorMessage = "Wetterdaten konnten nicht geladen werden."
        }

        isLoading = false
    }

    func fetchNearbyCities() async {
        isLoadingNearby = true

        let lat = currentLocation.latitude
        let lon = currentLocation.longitude
        let latDelta = 0.75
        let lonDelta = 0.95
        let probes = ["a", "e", "i", "o", "u", "n", "s", "r"]

        var collected: [GeocodingPlace] = []

        await withTaskGroup(of: [GeocodingPlace].self) { group in
            for q in probes {
                group.addTask {
                    guard let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                          let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(encoded)&count=25&language=de&format=json") else {
                        return []
                    }
                    do {
                        let (data, response) = try await URLSession.shared.data(from: url)
                        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                            return []
                        }
                        let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
                        return decoded.results ?? []
                    } catch {
                        return []
                    }
                }
            }

            for await batch in group {
                collected.append(contentsOf: batch)
            }
        }

        var seen = Set<String>()
        var candidates: [NearbyCity] = []

        for place in collected {
            let inBox =
                place.latitude >= (lat - latDelta) &&
                place.latitude <= (lat + latDelta) &&
                place.longitude >= (lon - lonDelta) &&
                place.longitude <= (lon + lonDelta)

            guard inBox else { continue }

            let dist = Self.haversineKm(lat1: lat, lon1: lon, lat2: place.latitude, lon2: place.longitude)
            let normName = place.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let key = "\(normName)_\(String(format: "%.2f", place.latitude))_\(String(format: "%.2f", place.longitude))"

            if normName.isEmpty || seen.contains(key) { continue }
            seen.insert(key)

            let isCurrent = normName == currentLocation.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() && dist < 1.5
            if isCurrent { continue }

            candidates.append(
                NearbyCity(
                    id: key,
                    name: place.name,
                    region: place.regionText.isEmpty ? "Umgebung" : place.regionText,
                    latitude: place.latitude,
                    longitude: place.longitude,
                    distanceKm: max(1, Int(dist.rounded()))
                )
            )
        }

        candidates.sort { $0.distanceKm < $1.distanceKm }

        if !candidates.isEmpty {
            nearbyCities = Array(candidates.prefix(7))
        } else {
            nearbyCities = fallbackCities
                .filter { $0.name.lowercased() != currentLocation.name.lowercased() }
                .map { item in
                    let dist = Self.haversineKm(lat1: lat, lon1: lon, lat2: item.lat, lon2: item.lon)
                    return NearbyCity(
                        id: "\(item.name)_\(item.lat)",
                        name: item.name,
                        region: item.region,
                        latitude: item.lat,
                        longitude: item.lon,
                        distanceKm: max(1, Int(dist.rounded()))
                    )
                }
                .sorted { $0.distanceKm < $1.distanceKm }
                .prefix(6)
                .map { $0 }
        }

        isLoadingNearby = false
    }

    func scheduleSearch(query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 280_000_000)
            if Task.isCancelled { return }
            guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(encoded)&count=6&language=de&format=json") else {
                return
            }

            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
                let decoded = try JSONDecoder().decode(GeocodingResponse.self, from: data)
                if !Task.isCancelled {
                    searchResults = decoded.results ?? []
                }
            } catch {
                if !Task.isCancelled {
                    searchResults = []
                }
            }
        }
    }

    // MARK: - Formatierung & Hilfsfunktionen

    func formatTemp(_ tempC: Double, includeUnit: Bool = false) -> String {
        let val = useFahrenheit ? (tempC * 9.0 / 5.0 + 32.0) : tempC
        let rounded = Int(val.rounded())
        if !includeUnit { return "\(rounded)°" }
        return "\(rounded)°\(useFahrenheit ? "F" : "C")"
    }

    func formatWind(_ windKmh: Double) -> String {
        if useFahrenheit {
            return "\(Int((windKmh * 0.621371).rounded())) mph"
        }
        return "\(Int(windKmh.rounded())) km/h"
    }

    func windDirectionText(_ deg: Double) -> String {
        let dirs = ["N", "NO", "O", "SO", "S", "SW", "W", "NW"]
        let idx = Int(((deg.truncatingRemainder(dividingBy: 360)) / 45.0).rounded()) % 8
        return dirs[max(0, idx)]
    }

    func hourlyItems() -> [HourlyItem] {
        guard let forecast = forecast else { return [] }
        let hourly = forecast.hourly
        let startIndex = hourly.time.firstIndex(where: { $0 >= forecast.current.time }) ?? 0
        let endIndex = min(startIndex + 24, hourly.time.count)
        guard startIndex < endIndex else { return [] }

        return (startIndex..<endIndex).map { idx in
            let isDay = hourly.isDay?[idx] ?? 1
            let desc = WeatherDescriptor.from(code: hourly.weatherCode[idx], isDay: isDay)
            let prob = hourly.precipitationProbability?[idx] ?? 0
            return HourlyItem(
                timeLabel: idx == startIndex ? "Jetzt" : Self.formatTimeOnly(hourly.time[idx]),
                sfSymbol: desc.sfSymbol,
                tempC: hourly.temperature2m[idx],
                precipProb: prob,
                isNow: idx == startIndex
            )
        }
    }

    func dailyItems() -> [DailyItem] {
        guard let forecast = forecast else { return [] }
        let daily = forecast.daily
        return daily.time.indices.map { idx in
            let desc = WeatherDescriptor.from(code: daily.weatherCode[idx], isDay: 1)
            let dayLabel: String
            if idx == 0 {
                dayLabel = "Heute"
            } else if idx == 1 {
                dayLabel = "Morgen"
            } else {
                dayLabel = Self.formatWeekdayShort(daily.time[idx])
            }
            return DailyItem(
                dayLabel: dayLabel,
                dateLabel: Self.formatDayMonth(daily.time[idx]),
                description: desc.description,
                sfSymbol: desc.sfSymbol,
                minC: daily.temperature2mMin[idx],
                maxC: daily.temperature2mMax[idx],
                precipProb: daily.precipitationProbabilityMax?[idx] ?? 0
            )
        }
    }

    static func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let toRad = { (d: Double) in d * .pi / 180.0 }
        let r = 6371.0
        let dLat = toRad(lat2 - lat1)
        let dLon = toRad(lon2 - lon1)
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(toRad(lat1)) * cos(toRad(lat2)) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }

    static func formatTimeOnly(_ iso: String) -> String {
        if iso.count >= 16 {
            let start = iso.index(iso.startIndex, offsetBy: 11)
            let end = iso.index(iso.startIndex, offsetBy: 16)
            return String(iso[start..<end])
        }
        return iso
    }

    static func formatWeekdayShort(_ dateStr: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "de_DE")
        guard let date = formatter.date(from: dateStr) else { return dateStr }
        let out = DateFormatter()
        out.dateFormat = "EEE"
        out.locale = Locale(identifier: "de_DE")
        return out.string(from: date)
    }

    static func formatDayMonth(_ dateStr: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "de_DE")
        guard let date = formatter.date(from: dateStr) else { return dateStr }
        let out = DateFormatter()
        out.dateFormat = "dd.MM."
        out.locale = Locale(identifier: "de_DE")
        return out.string(from: date)
    }
}

// MARK: - Animierte Wetter-Kulisse (Regen wie iPhone Wetter, Schnee, Wolken, Blitz)

private final class RainLoopVideoFactory {
    static let shared = RainLoopVideoFactory()
    private var cachedURL: URL?

    func makeRainVideoURL(isHeavy: Bool) -> URL? {
        let fm = FileManager.default
        let fileName = isHeavy ? "rain_heavy_loop.mp4" : "rain_light_loop.mp4"
        let url = fm.temporaryDirectory.appendingPathComponent(fileName)

        if fm.fileExists(atPath: url.path) {
            cachedURL = url
            return url
        }

        let width = 360
        let height = 640
        let fps: Int32 = 30
        let totalFrames = 60

        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )

        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)

        let dropCount = isHeavy ? 140 : 85
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        for frameIndex in 0..<totalFrames {
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.005)
            }

            var pixelBuffer: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool else { break }
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
            guard let buffer = pixelBuffer else { break }

            CVPixelBufferLockBaseAddress(buffer, [])
            if let baseAddress = CVPixelBufferGetBaseAddress(buffer) {
                let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
                if let ctx = CGContext(
                    data: baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
                ) {
                    ctx.setFillColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.28)
                    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

                    ctx.setStrokeColor(red: 0.74, green: 0.90, blue: 0.99, alpha: 0.55)
                    ctx.setLineWidth(isHeavy ? 1.8 : 1.3)

                    let progress = Double(frameIndex) / Double(totalFrames)
                    for i in 0..<dropCount {
                        let s1 = Double((i * 73) % 1000) / 1000.0
                        let s2 = Double((i * 197) % 1000) / 1000.0
                        let len = (isHeavy ? 18.0 : 12.0) + s2 * 12.0
                        let fallDist = Double(height + 60)
                        let y = ((s1 * fallDist) + progress * fallDist * (isHeavy ? 1.4 : 1.0)).truncatingRemainder(dividingBy: fallDist) - 30.0
                        let x = (s2 * Double(width + 80)) - progress * 24.0

                        ctx.move(to: CGPoint(x: x, y: y))
                        ctx.addLine(to: CGPoint(x: x - 5.0, y: y + len))
                        ctx.strokePath()
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])

            let time = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
            adaptor.append(buffer, withPresentationTime: time)
        }

        input.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting {
            semaphore.signal()
        }
        semaphore.wait()

        guard writer.status == .completed else { return nil }
        cachedURL = url
        return url
    }
}

private struct RainVideoBackdrop: UIViewRepresentable {
    let isHeavy: Bool

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.configure(isHeavy: isHeavy)
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.configure(isHeavy: isHeavy)
    }

    final class PlayerContainerView: UIView {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?
        private var currentHeavyState: Bool?

        override class var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        private var playerLayer: AVPlayerLayer {
            layer as! AVPlayerLayer
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            player.isMuted = true
            playerLayer.player = player
            playerLayer.videoGravity = .resizeAspectFill
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func configure(isHeavy: Bool) {
            guard currentHeavyState != isHeavy || looper == nil else {
                player.play()
                return
            }
            currentHeavyState = isHeavy
            looper = nil
            player.removeAllItems()

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let url = RainLoopVideoFactory.shared.makeRainVideoURL(isHeavy: isHeavy) else { return }
                let asset = AVURLAsset(url: url)
                let item = AVPlayerItem(asset: asset)
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    let queuePlayer = AVQueuePlayer()
                    queuePlayer.isMuted = true
                    let newLooper = AVPlayerLooper(player: queuePlayer, templateItem: item)
                    self.looper = newLooper
                    self.playerLayer.player = queuePlayer
                    queuePlayer.play()
                }
            }
        }
    }
}

struct WeatherBackdropView: View {
    let descriptor: WeatherDescriptor

    var body: some View {
        ZStack {
            LinearGradient(
                colors: descriptor.category.gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if descriptor.isRain {
                RainVideoBackdrop(isHeavy: descriptor.isHeavy)
                    .ignoresSafeArea()
                    .opacity(0.75)

                RainAnimationCanvas(isHeavy: descriptor.isHeavy)
                    .ignoresSafeArea()
            }

            if descriptor.isSnow {
                SnowAnimationCanvas(isHeavy: descriptor.isHeavy)
                    .ignoresSafeArea()
            }

            if descriptor.isThunder {
                ThunderFlashOverlay()
                    .ignoresSafeArea()
            }
        }
    }
}

private struct RainAnimationCanvas: View {
    let isHeavy: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let dropCount = isHeavy ? 150 : 95
                let speedY: Double = isHeavy ? 920 : 640
                let driftX: Double = isHeavy ? -190 : -120

                for i in 0..<dropCount {
                    let seedA = Double((i * 73) % 1000) / 1000.0
                    let seedB = Double((i * 197) % 1000) / 1000.0
                    let seedC = Double((i * 311) % 1000) / 1000.0

                    let length = (isHeavy ? 18.0 : 12.0) + seedB * 14.0
                    let totalTravelH = size.height + 80.0
                    let yRaw = (seedA * totalTravelH + t * (speedY + seedC * 180.0)).truncatingRemainder(dividingBy: totalTravelH)
                    let y = yRaw - 40.0

                    let progress = max(0, y / max(size.height, 1))
                    let xBase = seedB * (size.width + 180.0)
                    let x = xBase + progress * driftX

                    var path = Path()
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + driftX * 0.035, y: y + length))

                    context.stroke(
                        path,
                        with: .color(Color(red: 0.73, green: 0.90, blue: 0.99).opacity(0.28 + seedC * 0.42)),
                        lineWidth: isHeavy ? 1.7 : 1.25
                    )
                }
            }
            .background(Color.black.opacity(0.18))
        }
    }
}

private struct SnowAnimationCanvas: View {
    let isHeavy: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let count = isHeavy ? 75 : 45
                for i in 0..<count {
                    let seedA = Double((i * 89) % 1000) / 1000.0
                    let seedB = Double((i * 151) % 1000) / 1000.0
                    let radius = 2.0 + seedB * 3.2
                    let fallSpeed = 48.0 + seedA * 35.0
                    let y = ((seedA * (size.height + 40.0)) + t * fallSpeed).truncatingRemainder(dividingBy: size.height + 40.0) - 20.0
                    let sway = sin(t * 1.8 + Double(i)) * 16.0
                    let x = seedB * size.width + sway

                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.82)))
                }
            }
        }
    }
}

private struct ThunderFlashOverlay: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08)) { timeline in
            let cycle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6.5)
            let active = (cycle > 5.95 && cycle < 6.07) || (cycle > 6.16 && cycle < 6.24)
            Color(red: 0.86, green: 0.95, blue: 1.0)
                .opacity(active ? 0.35 : 0.0)
        }
    }
}

// MARK: - Hauptansicht der iPhone Wetter-App

@main
struct AtmosphereWeatherApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @StateObject private var viewModel = WeatherViewModel()
    @StateObject private var locationManager = LocationManager()

    var body: some View {
        let current = viewModel.forecast?.current
        let descriptor = WeatherDescriptor.from(
            code: current?.weatherCode ?? 0,
            isDay: current?.isDay ?? 1
        )

        NavigationStack {
            ZStack {
                WeatherBackdropView(descriptor: descriptor)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Obere Aktionsleiste: Mein Standort & °C / °F Segmented Control
                        topControlsBar

                        // Suchfeld + Autocomplete-Treffer
                        searchSection

                        // Orte in der Nähe (dynamisch um den aktuellen Standort)
                        nearbyCitiesSection

                        // Fehlermeldung falls vorhanden
                        if let err = viewModel.errorMessage {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.yellow)
                                Text(err)
                                    .font(.footnote)
                                    .foregroundStyle(.white)
                                Spacer()
                            }
                            .padding(14)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }

                        if viewModel.isLoading && viewModel.forecast == nil {
                            ProgressView("Lade Wetter...")
                                .tint(.white)
                                .foregroundStyle(.white)
                                .padding(.vertical, 60)
                        } else if let current = current {
                            // Hero-Wetteranzeige im iPhone-Wetter-Stil
                            heroWeatherSection(current: current, descriptor: descriptor)

                            // Stündliche Vorhersage
                            hourlyForecastCard

                            // 7-Tage-Vorhersage
                            dailyForecastCard

                            // Detail-Kacheln (2-spaltiges iOS-Grid)
                            metricsGrid(current: current)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
                .refreshable {
                    await viewModel.loadAllForCurrentLocation()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Atmosphäre")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
            }
            .onAppear {
                locationManager.requestCurrentLocation()
            }
            .onChange(of: locationManager.lastCoordinate) { newCoord in
                viewModel.applyStartupLocationIfNeeded(newCoord)
            }
            .onChange(of: locationManager.statusMessage) { msg in
                if let msg = msg {
                    viewModel.errorMessage = msg
                }
            }
        }
    }

    // MARK: - Subviews

    private var topControlsBar: some View {
        HStack {
            Button {
                locationManager.requestCurrentLocation()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "location.fill")
                        .font(.caption)
                    Text("Mein Standort")
                        .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            Picker("Einheit", selection: $viewModel.useFahrenheit) {
                Text("°C").tag(false)
                Text("°F").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 96)
        }
    }

    private var searchSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.white.opacity(0.75))
                TextField("Stadt suchen...", text: $viewModel.searchQuery)
                    .foregroundStyle(.white)
                    .tint(.white)
                    .autocorrectionDisabled()
                    .onChange(of: viewModel.searchQuery) { newVal in
                        viewModel.scheduleSearch(query: newVal)
                    }

                if !viewModel.searchQuery.isEmpty {
                    Button {
                        viewModel.searchQuery = ""
                        viewModel.searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            if !viewModel.searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(viewModel.searchResults) { place in
                        Button {
                            let loc = WeatherLocation(
                                name: place.name,
                                region: place.regionText.isEmpty ? "Weltweit" : place.regionText,
                                latitude: place.latitude,
                                longitude: place.longitude
                            )
                            viewModel.searchQuery = place.name
                            viewModel.selectLocation(loc)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text(place.regionText.isEmpty ? "Weltweit" : place.regionText)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                        }
                        Divider().overlay(.white.opacity(0.14))
                    }
                }
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private var nearbyCitiesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("IN DER NÄHE")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                if viewModel.isLoadingNearby {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(.white)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.nearbyCities) { city in
                        let isSelected =
                            abs(city.latitude - viewModel.currentLocation.latitude) < 0.01 &&
                            abs(city.longitude - viewModel.currentLocation.longitude) < 0.01

                        Button {
                            viewModel.selectLocation(
                                WeatherLocation(
                                    name: city.name,
                                    region: city.region,
                                    latitude: city.latitude,
                                    longitude: city.longitude
                                )
                            )
                        } label: {
                            HStack(spacing: 6) {
                                Text(city.name)
                                    .font(.footnote.weight(isSelected ? .semibold : .medium))
                                Text("\(city.distanceKm) km")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.white.opacity(0.18), in: Capsule())
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? AnyShapeStyle(.white.opacity(0.32)) : AnyShapeStyle(.ultraThinMaterial),
                                in: Capsule()
                            )
                        }
                    }
                }
            }
        }
    }

    private func heroWeatherSection(current: CurrentWeather, descriptor: WeatherDescriptor) -> some View {
        VStack(spacing: 6) {
            Text(viewModel.currentLocation.name.uppercased())
                .font(.title3.weight(.semibold))
                .tracking(1.1)
                .foregroundStyle(.white)

            Text(viewModel.formatTemp(current.temperature2m))
                .font(.system(size: 84, weight: .thin, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 8) {
                Image(systemName: descriptor.sfSymbol)
                    .symbolRenderingMode(.multicolor)
                Text(descriptor.description)
                    .font(.title3.weight(.medium))
            }
            .foregroundStyle(.white.opacity(0.95))

            if let maxToday = viewModel.forecast?.daily.temperature2mMax.first,
               let minToday = viewModel.forecast?.daily.temperature2mMin.first {
                Text("H: \(viewModel.formatTemp(maxToday))   T: \(viewModel.formatTemp(minToday))")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 12)
    }

    private var hourlyForecastCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("STÜNDLICHE VORHERSAGE", systemImage: "clock")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))

            Divider().overlay(.white.opacity(0.16))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(viewModel.hourlyItems()) { item in
                        VStack(spacing: 10) {
                            Text(item.timeLabel)
                                .font(.caption.weight(item.isNow ? .bold : .medium))
                                .foregroundStyle(item.isNow ? .yellow : .white)

                            Image(systemName: item.sfSymbol)
                                .symbolRenderingMode(.multicolor)
                                .font(.title3)

                            Text(viewModel.formatTemp(item.tempC))
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(.white)

                            HStack(spacing: 2) {
                                Image(systemName: "drop.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.cyan)
                                Text("\(item.precipProb)%")
                                    .font(.caption2)
                                    .foregroundStyle(.cyan.opacity(0.9))
                            }
                        }
                        .frame(width: 54)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var dailyForecastCard: some View {
        let items = viewModel.dailyItems()
        let globalMin = items.map(\.minC).min() ?? 0
        let globalMax = items.map(\.maxC).max() ?? 10
        let span = max(globalMax - globalMin, 1)

        return VStack(alignment: .leading, spacing: 12) {
            Label("7-TAGE-VORHERSAGE", systemImage: "calendar")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))

            ForEach(Array(items.enumerated()), id: \.element.id) { idx, day in
                if idx > 0 {
                    Divider().overlay(.white.opacity(0.14))
                }

                HStack(spacing: 10) {
                    Text(day.dayLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 68, alignment: .leading)

                    Image(systemName: day.sfSymbol)
                        .symbolRenderingMode(.multicolor)
                        .frame(width: 24)

                    Text("\(day.precipProb)%")
                        .font(.caption2)
                        .foregroundStyle(.cyan.opacity(0.9))
                        .frame(width: 34, alignment: .leading)

                    Text(viewModel.formatTemp(day.minC))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 34, alignment: .trailing)

                    GeometryReader { geo in
                        let startRatio = (day.minC - globalMin) / span
                        let widthRatio = max((day.maxC - day.minC) / span, 0.12)
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.18))
                                .frame(height: 5)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [.cyan, .yellow, .orange],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geo.size.width * widthRatio, height: 5)
                                .offset(x: geo.size.width * startRatio)
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 16)

                    Text(viewModel.formatTemp(day.maxC))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func metricsGrid(current: CurrentWeather) -> some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

        return LazyVGrid(columns: columns, spacing: 12) {
            metricTile(
                title: "GEFÜHLT",
                systemImage: "thermometer.medium",
                value: viewModel.formatTemp(current.apparentTemperature),
                subtitle: "Empfundene Temperatur"
            )
            metricTile(
                title: "LUFTFEUCHTIGKEIT",
                systemImage: "humidity.fill",
                value: "\(Int(current.relativeHumidity2m.rounded()))%",
                subtitle: "Relative Feuchte"
            )
            metricTile(
                title: "WIND",
                systemImage: "wind",
                value: viewModel.formatWind(current.windSpeed10m),
                subtitle: "Richtung: \(viewModel.windDirectionText(current.windDirection10m))"
            )
            metricTile(
                title: "LUFTDRUCK",
                systemImage: "gauge.medium",
                value: "\(Int(current.surfacePressure.rounded())) hPa",
                subtitle: "Bodenniveau"
            )
        }
    }

    private func metricTile(title: String, systemImage: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))

            Text(value)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

#Preview {
    ContentView()
}