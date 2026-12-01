internal import Dependency
internal import Numeric
internal import Random

extension Performer {
    /// Slow timing drift that every player shares: each beat's onset moves by a deviation whose spectrum falls as
    /// 1/f, so it wanders slowly rather than jittering note to note.
    ///
    /// Hennig et al. (2011), "The Nature and Perception of Fluctuations in Human Musical Rhythms", PLoS ONE 6(10):
    /// e26457, p. 3: a piece "humanized with 1/f^β-noise with β=1 … where the time series of deviations have zero
    /// mean and standard deviation σ=15 ms" was preferred over the same with white noise by 64.1% of listeners
    /// (SEM 4.0%). Their p. 5: each beat, an eighth note at 250 beats a minute, was shifted by its deviation "for
    /// all tracks", so the band drifts together. Bind one drift for every player through `Performer.Drift.Shared`.
    public struct Drift: Hashable, Sendable {
        /// How long a beat is.
        public let beat: Time.Duration.Value<Double>
        /// Each beat's deviation.
        public let deviations: [Time.Duration.Value<Double>]

        /// `count` beats of `beat` length, their deviations 1/f^`exponent` noise of zero mean and standard
        /// deviation `deviation`, drawn by spectral synthesis with random phases from `generator`.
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
    /// No drift at all.
    public static let none = Self(beat: Time.Duration.seconds(1), deviations: [.zero])

    init(beat: Time.Duration.Value<Double>, deviations: [Time.Duration.Value<Double>]) {
        self.beat = beat
        self.deviations = deviations
    }

    /// How far an onset at `time` moves: read between the beats around it.
    public func deviation(at time: Time.Duration.Value<Double>) -> Time.Duration.Value<Double> {
        let along = Swift.max(time.underlying / beat.underlying, 0)
        let low = Int(along)
        let part = along - Double(low)
        let a = deviations[low % deviations.count].underlying
        let b = deviations[(low + 1) % deviations.count].underlying
        return Time.Duration.seconds(a + (b - a) * part)
    }

    /// The shared drift where this is read.
    public static var shared: Self { Dependency.Scope.current[Shared.self] }
}
