internal import Standard_Library_Extensions

extension Performer {
    @frozen public struct Note: Hashable, Sendable {
        public var start: Time.Duration.Value<Double>
        public var pitch: Pitch?
        public var strength: Double
        public var held: Time.Duration.Value<Double>
        public var vibrato: Double?
        public var slurred: Bool
        public var swell: Double

        public init(
            at start: Time.Duration.Value<Double>,
            pitch: Pitch?,
            strength: Double,
            held: Time.Duration.Value<Double>,
            vibrato: Double? = nil,
            slurred: Bool = false,
            swell: Double = 0
        ) {
            self.start = start
            self.pitch = pitch
            self.strength = strength
            self.held = held
            self.vibrato = vibrato
            self.slurred = slurred
            self.swell = swell
        }
    }
}

extension Performer.Note {
    public func strength(_ strength: Double) -> Self {
        var note = self
        note.strength = strength
        return note
    }

    public func held(_ held: Time.Duration.Value<Double>) -> Self {
        var note = self
        note.held = held
        return note
    }

    public func vibrato(_ cents: Double) -> Self {
        var note = self
        note.vibrato = cents
        return note
    }

    public func slurred(_ bowing: Performer.Note.Bowing = .slurred) -> Self {
        var note = self
        note.slurred = bowing == .slurred
        return note
    }

    public func swell(_ swell: Double) -> Self {
        var note = self
        note.swell = swell
        return note
    }

    public func humanised(
        timing: Time.Duration.Value<Double>,
        strength spread: Double,
        using generator: inout some RandomNumberGenerator
    ) -> Self {
        var note = self
        let early = -1 + 2 * generator.unit(as: Double.self)
        note.start = Time.Duration.seconds(start.underlying + timing.underlying * early)
        let softer = -1 + 2 * generator.unit(as: Double.self)
        note.strength = Swift.min(Swift.max(strength + spread * softer, 0.05), 1)
        return note
    }
}

extension Performer.Note: Performer.Score {
    public var body: Never { fatalError("a note lays itself") }
    public func lay(into sheet: inout Performer.Sheet) { sheet.notes.append(self) }
}
