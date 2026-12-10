public import Pair

extension Performer {
    @resultBuilder
    public enum Builder {}
}

extension Performer.Builder {
    public static func buildPartialBlock<First: Performer.Score>(first: First) -> First { first }

    public static func buildPartialBlock<Accumulated: Performer.Score, Next: Performer.Score>(
        accumulated: Accumulated,
        next: Next
    ) -> Pair<Accumulated, Next> {
        Pair(accumulated, next)
    }

    public static func buildArray<Element: Performer.Score>(_ elements: [Element]) -> Performer.Each<Element> {
        Performer.Each(elements)
    }
}
