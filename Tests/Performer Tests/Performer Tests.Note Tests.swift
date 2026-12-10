import Performer
import Standard_Library_Extensions
import Testing

extension `Performer Tests` {
    @Suite struct Note {}
}

extension `Performer Tests`.Note {
    @Test func `A humanised note moves its start and strength within the spreads, the start drawn first`() {
        let note = Performer.Note(at: 2, pitch: Pitch(.a, octave: 3), strength: 0.5, held: 0.4)
        var generator = `Performer Tests`.Seeded(state: 11)
        var check = `Performer Tests`.Seeded(state: 11)
        for _ in 0..<64 {
            let played = note.humanised(timing: 0.012, strength: 0.06, using: &generator)
            let early = -1 + 2 * check.unit(as: Double.self)
            let softer = -1 + 2 * check.unit(as: Double.self)
            #expect(played.start.underlying == 2 + 0.012 * early)
            #expect(played.strength == 0.5 + 0.06 * softer)
            #expect(abs(played.start.underlying - 2) <= 0.012)
            #expect(played.pitch == note.pitch && played.held == note.held)
        }
    }

    @Test func `A humanised note's strength stays from 0.05 to 1`() {
        var generator = `Performer Tests`.Seeded(state: 3)
        let quiet = Performer.Note(at: 0, pitch: nil, strength: 0.02, held: 0.1)
        let loud = quiet.strength(0.99)
        for _ in 0..<64 {
            #expect(quiet.humanised(timing: .zero, strength: 0.01, using: &generator).strength == 0.05)
            #expect(loud.humanised(timing: .zero, strength: 0.5, using: &generator).strength <= 1)
        }
    }
}
