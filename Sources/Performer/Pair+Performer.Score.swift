public import Pair

extension Pair: Performer.Score where First: Performer.Score, Second: Performer.Score {

    public var body: Self { self }

    public func lay(into sheet: inout Performer.Sheet) {
        first.lay(into: &sheet)
        second.lay(into: &sheet)
    }
}
