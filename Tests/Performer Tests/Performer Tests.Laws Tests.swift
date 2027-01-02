import Performer
import Performer_Test_Support
import Random
import Testing

extension `Performer Tests` {
    @Suite struct Laws {}
}

private struct Couplet: Performer.Score {
    var body: some Performer.Score {
        `Performer Tests`.Score.note(0, 45)
        `Performer Tests`.Score.note(0.5, 47)
    }
}

private struct Erasing: Performer.Score {
    var body: Never { fatalError("laid without a body") }

    func lay(into sheet: inout Performer.Sheet) { sheet = Performer.Sheet() }
}

extension `Performer Tests`.Laws {
    @Test func `a score lays the same notes each time, after those already laid`() {
        let held = Performer.Sheet([`Performer Tests`.Score.note(0, 40)])
        #expect(Performer.Laws.repeats(Couplet()))
        #expect(Performer.Laws.appends(Couplet(), after: held))
        #expect(!Performer.Laws.appends(Erasing(), after: held))
    }

    @Test func `a plucked player plays a string the same way each time`() throws {
        let bass = try Performer.Bassist([`Performer Tests`.Score.note(0.01, 38)])
        var generator = Random.Splitmix64(seed: 1)
        let sounding = try bass.bass.sounding(heard: 1, every: Time.Duration.seconds(1.0 / 48_000), using: &generator)
        #expect(Performer.Laws.repeats(bass, on: sounding, at: Time.Duration.seconds(0.01)))
    }
}
