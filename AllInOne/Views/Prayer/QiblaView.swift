import SwiftUI

struct QiblaView: View {
    @StateObject private var location = LocationManager()
    @AppStorage(SharedStore.Keys.latitude, store: SharedStore.defaults) private var lat: Double = 23.588
    @AppStorage(SharedStore.Keys.longitude, store: SharedStore.defaults) private var lng: Double = 58.3829
    @AppStorage(SharedStore.Keys.cityName, store: SharedStore.defaults) private var cityName: String = "مسقط"

    private var qibla: Double {
        if let loc = location.location {
            return Qibla.bearing(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
        }
        return Qibla.bearing(latitude: lat, longitude: lng)
    }

    /// الفرق بين اتجاه الجهاز واتجاه القبلة
    private var delta: Double? {
        guard let heading = location.heading else { return nil }
        var d = qibla - heading
        d = d.truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    private var aligned: Bool { abs(delta ?? 999) < 4 }

    var body: some View {
        VStack(spacing: 24) {
            Text(aligned ? "أنت باتجاه القبلة ✓" : "حرّك الجوال حتى يتجه السهم للأعلى")
                .font(.headline)
                .foregroundStyle(aligned ? .green : .primary)
                .animation(.easeInOut, value: aligned)
                .sensoryFeedback(.success, trigger: aligned) { _, isAligned in isAligned }

            ZStack {
                // قرص البوصلة يدور عكس اتجاه الجهاز
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 2)
                    ForEach(0..<72) { i in
                        Rectangle()
                            .fill(i % 18 == 0 ? Color.primary : Color.secondary.opacity(0.5))
                            .frame(width: i % 6 == 0 ? 2 : 1, height: i % 6 == 0 ? 14 : 7)
                            .offset(y: -135)
                            .rotationEffect(.degrees(Double(i) * 5))
                    }
                    ForEach(Array(["ش", "شرق", "ج", "غرب"].enumerated()), id: \.offset) { idx, label in
                        Text(label)
                            .font(.caption.bold())
                            .foregroundStyle(idx == 0 ? .red : .secondary)
                            .rotationEffect(.degrees(-Double(idx) * 90 + (location.heading ?? 0)))
                            .offset(y: -110)
                            .rotationEffect(.degrees(Double(idx) * 90))
                    }
                    // مؤشر الكعبة على القرص
                    Image(systemName: "building.columns.fill")
                        .font(.title2)
                        .foregroundStyle(aligned ? .green : Theme.accent)
                        .rotationEffect(.degrees(-qibla + (location.heading ?? 0)))
                        .offset(y: -165)
                        .rotationEffect(.degrees(qibla))
                }
                .rotationEffect(.degrees(-(location.heading ?? 0)))
                .animation(.easeOut(duration: 0.25), value: location.heading)

                // سهم ثابت يشير لأعلى الجهاز
                Image(systemName: "location.north.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(aligned ? .green : .primary)
            }
            .frame(width: 300, height: 360)
            .environment(\.layoutDirection, .leftToRight)

            VStack(spacing: 6) {
                Text("زاوية القبلة: \(Fmt.number(qibla, maxFraction: 1))° من الشمال")
                if let heading = location.heading {
                    Text("اتجاه الجوال: \(Fmt.number(heading, maxFraction: 0))°").foregroundStyle(.secondary)
                }
                Text("المسافة إلى مكة: \(Fmt.number(Qibla.distanceKm(latitude: lat, longitude: lng), maxFraction: 0)) كم")
                    .foregroundStyle(.secondary)
                Text(location.location == nil ? "حسب موقع: \(cityName)" : "حسب موقعك الحالي")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if !location.headingAvailable {
                Text("البوصلة غير متوفرة على هذا الجهاز").foregroundStyle(.red)
            } else if location.headingAccuracy < 0 || location.headingAccuracy > 25 {
                Text("للدقة: حرّك الجوال على شكل رقم 8 لمعايرة البوصلة، وابتعد عن المعادن والمغناطيس.")
                    .font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .navigationTitle("القبلة")
        .onAppear {
            location.startHeading()
            location.requestLocation()
        }
        .onDisappear { location.stopHeading() }
    }
}
