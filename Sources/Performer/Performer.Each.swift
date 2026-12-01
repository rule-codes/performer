extension Performer {
    /// Pieces of one kind, in order.
    public struct Each<Element: Performer.Score>: Performer.Score {
        public var elements: [Element]

        public init(_ elements: [Element]) { self.elements = elements }
    }
}

extension Performer.Each {
    public var body: Never { fatalError("each lays its elements") }

    public func lay(into sheet: inout Performer.Sheet) {
        for element in elements { element.lay(into: &sheet) }
    }
}

extension Performer.Each: Sendable where Element: Sendable {}
