extension Performer {
    public protocol Score {
        associatedtype Body: Performer.Score
        @Performer.Builder var body: Body { get }
        func lay(into sheet: inout Performer.Sheet)
    }
}

extension Performer.Score {
    public func lay(into sheet: inout Performer.Sheet) { body.lay(into: &sheet) }

    public var sheet: Performer.Sheet {
        var sheet = Performer.Sheet()
        lay(into: &sheet)
        return sheet
    }
}

extension Never: Performer.Score {
    public var body: Never { fatalError("a piece with no body has none to read") }
    public func lay(into sheet: inout Performer.Sheet) {}
}
