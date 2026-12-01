extension Performer.Stroke {
    /// Where a swelling stroke's bow is at the middle of the note: how fast it is drawn and how hard it presses
    /// there. It moves there from the stroke's own speed and force and back along half a sine.
    public struct Swell: Hashable, Sendable {
        public var speed: Velocity.Value<Double>
        public var force: Force.Value<Double>

        public init(speed: Velocity.Value<Double>, force: Force.Value<Double>) {
            self.speed = speed
            self.force = force
        }
    }
}
