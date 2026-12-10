internal import Dependency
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
            let phases = (1...(count / 2)).map { _ -> Double in generator.unit() * 2 * Double.pi }
            var series = (0..<count).map { n -> Double in
                var sum = 0.0
                for (index, phase) in phases.enumerated() {
                    let f = Double(index + 1)
                    sum +=
                        Double.math.pow(f, -exponent / 2)
                        * Double.math.cos(2 * Double.pi * f * Double(n) / Double(count) + phase)
                }
                return sum
            }
            let mean = series.reduce(0, +) / Double(count)
            let spread = (series.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(count)).squareRoot()
            for index in series.indices { series[index] = (series[index] - mean) / spread * deviation.underlying }
            self.deviations = series.map { Time.Duration.seconds($0) }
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

    public static var shared: Self { Dependency.Scope.current[Shared.self] }
}
