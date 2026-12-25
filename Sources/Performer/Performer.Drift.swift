internal import Numeric
internal import Standard_Library_Extensions

extension Performer {
    @frozen public struct Drift: Hashable, Sendable {
        public let beat: Time.Duration.Value<Double>
        public let deviations: [Time.Duration.Value<Double>]

        public init(
            beat: Time.Duration.Value<Double> = Time.Duration.seconds(0.24),
            deviation: Time.Duration.Value<Double> = Time.Duration.seconds(0.015),
            exponent: Double = 1,
            count: Cardinal = 1_024,
            using generator: inout some RandomNumberGenerator
        ) {
            let count = Int(bitPattern: count)
            self.beat = beat
            var series = [Time.Duration.Value<Double>](repeating: .zero, count: count)
            for harmonic in 1...(count / 2) {
                let phase = generator.unit() * 2 * Double.pi
                let f = Double(harmonic)
                let amplitude = Double.math.pow(f, -exponent / 2)
                for n in series.indices {
                    let angle: Double = 2 * Double.pi * f * Double(n) / Double(count) + phase
                    series[n] = Time.Duration.seconds(series[n].underlying + amplitude * Double.math.cos(angle))
                }
            }
            let mean = series.reduce(0) { $0 + $1.underlying } / Double(count)
            let spread = (series.reduce(0) { $0 + ($1.underlying - mean) * ($1.underlying - mean) } / Double(count)).squareRoot()
            for index in series.indices { series[index] = Time.Duration.seconds((series[index].underlying - mean) / spread * deviation.underlying) }
            self.deviations = series
        }
    }
}

extension Performer.Drift {
    public static let none = Self(beat: Time.Duration.seconds(1), deviations: [.zero])

    init(beat: Time.Duration.Value<Double>, deviations: [Time.Duration.Value<Double>]) {
        self.beat = beat
        self.deviations = deviations
    }

    public func deviation(at time: Time.Duration.Value<Double>) -> Time.Duration.Value<Double> {
        let along = Swift.max(time.underlying / beat.underlying, 0)
        let low = Int(along)
        let part = along - Double(low)
        let a = deviations[low % deviations.count].underlying
        let b = deviations[(low + 1) % deviations.count].underlying
        return Time.Duration.seconds(a + (b - a) * part)
    }
}
