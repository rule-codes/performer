public import Pair

extension Pair: Performer.Score where First: Performer.Score, Second: Performer.Score {

    public var body: Never { fatalError("a pair lays its parts") }

    public func lay(into sheet: inout Performer.Sheet) {
        first.lay(into: &sheet)
        second.lay(into: &sheet)
    }
}
