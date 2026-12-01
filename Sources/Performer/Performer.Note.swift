internal import Random

extension Performer {
    /// One thing a player does at a moment: sound a pitch, or thump a muted string.
    public struct Note: Hashable, Sendable {
        /// When the note sounds, from the start of the performance.
        public var start: Time.Duration.Value<Double>
        /// The pitch; `nil` for a thump on a muted string.
        public var pitch: Pitch?
        /// How hard it is played, from 0 to 1: how far the string is drawn, in proportion.
        public var strength: Double
        /// How long it rings before the player stops it.
        public var held: Time.Duration.Value<Double>
        /// A bowed note's vibrato, in cents either way; `nil` for the player's own, 0 for none. Plucked notes ignore
        /// it.
        public var vibrato: Double?
        /// Whether a bowed note carries on in the bow of the note before it on its string, with no new stroke.
        /// Plucked notes ignore it.
        public var slurred: Bool
        /// How far a bowed note grows and falls within its stroke: its strength rises by this at the stroke's middle
        /// and falls back, along half a sine; negative falls first. 0 holds it even. Plucked notes ignore it.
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
    /// The note played `strength` hard.
    public func strength(_ strength: Double) -> Self {
        var note = self
        note.strength = strength
        return note
    }

    /// The note held `held` long.
    public func held(_ held: Time.Duration.Value<Double>) -> Self {
        var note = self
        note.held = held
        return note
    }

    /// The note bowed with `cents` of vibrato either way; 0 for none.
    public func vibrato(_ cents: Double) -> Self {
        var note = self
        note.vibrato = cents
        return note
    }

    /// The note carried on in the bow of the note before it on its string.
    public func slurred(_ bowing: Performer.Note.Bowing = .slurred) -> Self {
        var note = self
        note.slurred = bowing == .slurred
        return note
    }

    /// The note growing by `swell` in strength at the middle of its stroke and falling back.
    public func swell(_ swell: Double) -> Self {
        var note = self
        note.swell = swell
        return note
    }

    /// The note as a hand plays it, never quite on the grid: its start moved by up to `timing` either way and
    /// its strength by up to `strength` either way, each a uniform draw from `generator`, the start's first. The
    /// strength stays from 0.05 to 1, so a note is never lost.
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
