public import Acoustics_String
public import Performer

extension Performer {
    public enum Laws {}
}

extension Performer.Laws {
    public static func repeats(
        _ player: some Performer.Playing,
        on sounding: Acoustics.String.Bridge,
        at time: Time.Duration.Value<Double>
    ) -> Bool {
        var first = sounding
        var second = sounding
        player.play(&first, at: time)
        player.play(&second, at: time)
        first.advance()
        second.advance()
        return first.heard == second.heard
    }

    public static func repeats(_ score: some Performer.Score) -> Bool {
        score.sheet == score.sheet
    }

    public static func appends(_ score: some Performer.Score, after sheet: Performer.Sheet) -> Bool {
        var laid = sheet
        score.lay(into: &laid)
        return laid.notes.starts(with: sheet.notes)
    }
}
