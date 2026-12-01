extension Performer {
    /// Writes a piece's body as its parts in order, one to a line, and repeats with `for`.
    @resultBuilder
    public enum Builder {}
}

extension Performer.Builder {
    public static func buildPartialBlock<First: Performer.Score>(first: First) -> First { first }

    public static func buildPartialBlock<Accumulated: Performer.Score, Next: Performer.Score>(
        accumulated: Accumulated,
        next: Next
    ) -> Performer.Pair<Accumulated, Next> {
        Performer.Pair(first: accumulated, second: next)
    }

    public static func buildArray<Element: Performer.Score>(_ elements: [Element]) -> Performer.Each<Element> {
        Performer.Each(elements)
    }
}
