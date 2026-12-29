extension Performer {
    public struct Each<Element: Performer.Score>: Performer.Score {
        public var elements: [Element]

        public init(_ elements: [Element]) { self.elements = elements }
    }
}

extension Performer.Each {
    public var body: Self { self }

    public func lay(into sheet: inout Performer.Sheet) {
        for element in elements { element.lay(into: &sheet) }
    }
}

extension Performer.Each: Sendable where Element: Sendable {}

extension Performer.Each: Swift.Equatable where Element: Swift.Equatable {}
extension Performer.Each: Swift.Hashable where Element: Swift.Hashable {}
