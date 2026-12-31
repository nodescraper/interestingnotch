//
//  WeatherSettingsView.swift
//  InterestingNotch
//
//  Current temperature and conditions in the top-left of the open notch.
//  Location comes from Location Services; the forecast from Open-Meteo
//  (https://open-meteo.com, free, no account). Only the rounded location
//  (about 1 km) is sent.
//

import CoreLocation
import SwiftUI

// MARK: - Model

@MainActor
final class WeatherManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherManager()

    struct Current: Equatable {
        let temperature: Int
        let code: Int
        let isDay: Bool

        /// SF Symbol for a WMO weather code.
        var symbol: String {
            switch code {
            case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
            case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
            case 3: "cloud.fill"
            case 45, 48: "cloud.fog.fill"
            case 51, 53, 55, 56, 57: "cloud.drizzle.fill"
            case 61, 63, 66, 80, 81: "cloud.rain.fill"
            case 65, 67, 82: "cloud.heavyrain.fill"
            case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
            case 95, 96, 99: "cloud.bolt.rain.fill"
            default: "cloud.fill"
            }
        }

        var description: String {
            switch code {
            case 0: "Clear"
            case 1: "Mostly clear"
            case 2: "Partly cloudy"
            case 3: "Cloudy"
            case 45, 48: "Fog"
            case 51, 53, 55, 56, 57: "Drizzle"
            case 61, 63, 66, 80, 81: "Rain"
            case 65, 67, 82: "Heavy rain"
            case 71, 73, 75, 77, 85, 86: "Snow"
            case 95, 96, 99: "Thunderstorm"
            default: "Cloudy"
            }
        }
    }

    @Published private(set) var current: Current?
    @Published private(set) var authorization: CLAuthorizationStatus
    @Published private(set) var errorMessage: String?

    private let locationManager = CLLocationManager()
    private var location: CLLocation?
    private var refreshTask: Task<Void, Never>?
    private let refreshInterval: Duration = .seconds(15 * 60)

    static var usesFahrenheit: Bool { Locale.current.measurementSystem == .us }

    private override init() {
        authorization = locationManager.authorizationStatus
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Starts or stops updating to match the setting.
    func setEnabled(_ enabled: Bool) {
        refreshTask?.cancel()
        refreshTask = nil
        guard enabled else { return }
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.locationManager.requestLocation()
                await self?.fetch()
                try? await Task.sleep(for: self?.refreshInterval ?? .seconds(900))
            }
        }
    }

    private func fetch() async {
        guard let location else { return }
        let lat = (location.coordinate.latitude * 100).rounded() / 100
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(lat)),
            .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
            .init(name: "temperature_unit", value: Self.usesFahrenheit ? "fahrenheit" : "celsius"),
        ]
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let is_day: Int
            }
            let current: Current
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: components.url!)
            let decoded = try JSONDecoder().decode(Response.self, from: data).current
            let next = Current(temperature: Int(decoded.temperature_2m.rounded()),
                               code: decoded.weather_code, isDay: decoded.is_day == 1)
            if next != current { current = next }
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't load the weather."
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if status == .authorizedAlways || status == .authorized {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            let first = self.location == nil
            self.location = latest
            if first { await self.fetch() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if self.location == nil { self.errorMessage = "Couldn't find your location." }
        }
    }
}

// MARK: - Header readout

/// "☀︎ 21°" for the top-left of the open notch.
struct WeatherHeaderView: View {
    @ObservedObject private var weather = WeatherManager.shared

    var body: some View {
        if let current = weather.current {
            HStack(spacing: 5) {
                Image(systemName: current.symbol)
                    .symbolRenderingMode(.multicolor)
                Text("\(current.temperature)°")
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
                    .contentTransition(.numericText())
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .padding(.horizontal, 8)
            .help(current.description)
        }
    }
}

// MARK: - Settings

struct WeatherSettings: View {
    @AppStorage("weatherEnabled") private var weatherEnabled = false
    @ObservedObject private var weather = WeatherManager.shared

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.weather.info, isOn: $weatherEnabled)

            if weatherEnabled {
                Section {
                    LabeledContent("Now") {
                        if let current = weather.current {
                            Label("\(current.temperature)° · \(current.description)", systemImage: current.symbol)
                                .symbolRenderingMode(.multicolor)
                        } else {
                            Text(weather.errorMessage ?? "Loading…").foregroundStyle(.secondary)
                        }
                    }
                    if weather.authorization == .denied || weather.authorization == .restricted {
                        HStack {
                            Text("Location access is off for InterestingNotch.")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Open Settings") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Uses your Mac's location (rounded to about 1 km) and Open-Meteo. Updates every 15 minutes. \(WeatherManager.usesFahrenheit ? "Fahrenheit" : "Celsius"), from your region settings.")
                }
            } else {
                SettingsOffNote(text: "Turn on Weather to show the temperature and conditions in the top-left of the notch.")
            }
        }
        .navigationTitle(SettingsPage.weather.info.title)
        .onChange(of: weatherEnabled) { _, on in weather.setEnabled(on) }
    }
}
