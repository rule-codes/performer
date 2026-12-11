extension Performer.Stroke {
    public struct Swell: Hashable, Sendable {
        public var speed: Velocity.Value<Double>
        public var force: Force.Value<Double>

        public init(speed: Velocity.Value<Double>, force: Force.Value<Double>) {
            self.speed = speed
            self.force = force
        }
    }
}
