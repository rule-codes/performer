import Performer
import Signal
import Testing

extension `Performer Tests` {
    @Suite struct Score {}
}

private struct Figure: Performer.Score {
    var body: some Performer.Score {
        `Performer Tests`.Score.note(0, 50)
        `Performer Tests`.Score.note(0.5, 52)
    }
}

extension `Performer Tests`.Score {
    static func note(_ start: Double, _ semitones: Int, held: Double = 0.4) -> Performer.Note {
        .init(at: Time.Duration.seconds(start), pitch: Pitch(semitones: Integer(semitones)), strength: 0.5, held: Time.Duration.seconds(held))
    }

    @Test func `a figure is performed as its notes on a sheet`() {
        let played = Performer.Rules.none.perform(Figure(), drift: .none)
        #expect(played == Performer.Rules.none.perform(Figure().sheet, drift: .none))
        #expect(played.count == 2)
    }

    @Test(arguments: [0..<9, -3..<2, 0..<Int.max])
    func `a phrase that reaches past the notes shapes the notes it holds`(phrase: Range<Int>) {
        var whole = Figure().sheet
        whole.phrases = [0..<2]
        var past = Figure().sheet
        past.phrases = [phrase]
        #expect(Performer.Rules().perform(past) == Performer.Rules().perform(whole))
        #expect(Performer.Rules().perform(past) != Performer.Rules().perform(Performer.Sheet(Figure().sheet.notes)))
    }

    @Test func `a note's held time is replaced`() {
        #expect(Self.note(0, 50).held(Time.Duration.seconds(2)).held == Time.Duration.seconds(2))
    }

    @Test func `a figure is given to each plucked and bowed player as it is performed`() throws {
        let performed = Performer.Rules.none.perform(Figure())
        let lute = try Performer.Lutenist(Figure(), rules: .none)
        let bass = try Performer.Bassist(Figure(), rules: .none)
        let cello = try Performer.Cellist(Figure(), on: .init(), rules: .none)
        #expect(try lute.hands.plucks.map(\.count) == Performer.Lutenist(performed).hands.plucks.map(\.count))
        #expect(try bass.hands.plucks.map(\.count) == Performer.Bassist(performed).hands.plucks.map(\.count))
        #expect(try cello.strokes.map(\.count) == Performer.Cellist(performed, on: .init()).strokes.map(\.count))
    }

    @Test func `a note below the lowest course is played on the lowest`() {
        #expect(Performer.Bassist.course(of: Self.note(0, 0)) == 0)
        #expect(Performer.Lutenist.course(of: Self.note(0, 0), among: [Pitch(semitones: 40), Pitch(semitones: 45)]) == 0)
    }

    @Test func `a shaken note leaves an open string for a stopped one`() {
        let still = Performer.Violinist.strung([Self.note(0, 50, held: 1).vibrato(0)])
        let shaken = Performer.Violinist.strung([Self.note(0, 50, held: 1)])
        #expect(still.map(\.string) != shaken.map(\.string))
    }

    @Test func `a note below every open string is given to the first`() {
        #expect(Performer.Violinist.strung([Self.note(0, 30)]).map(\.string) == [0])
    }

    @Test func `a slur up one string keeps the finger down behind it`() throws {
        let notes = [Self.note(0, 45, held: 0.5), Self.note(0.5, 47, held: 0.5).slurred()]
        let cello = try Performer.Cellist(notes, on: .init())
        #expect(cello.stops.map(\.count).reduce(0, +) >= 2)
    }

    @Test func `hearing stops once the string has gone quiet`() throws {
        let bass = try Performer.Bassist([Self.note(0.01, 38, held: 0.02)])
        var generator = `Performer Tests`.Seeded(state: 1)
        let sounding = try bass.bass.sounding(heard: 1, every: Time.Duration.seconds(1.0 / 48_000), using: &generator)
        let heard = try bass.heard(on: sounding, lasting: Time.Duration.seconds(0.2), settling: Time.Duration.seconds(0.05), under: 10)
        #expect(heard.allSatisfy { $0.count < 9_600 })
    }

    @Test func `timpani with no notes are silent`() throws {
        var generator = `Performer Tests`.Seeded(state: 1)
        let heard = try Performer.Timpanist([]).heard(lasting: Time.Duration.seconds(0.01), every: Time.Duration.seconds(1.0 / 48_000), using: &generator)
        #expect(heard.allSatisfy { $0.allSatisfy { $0 == 0 } })
    }
}
