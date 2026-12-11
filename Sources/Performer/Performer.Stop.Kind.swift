extension Performer.Stop {
    public enum Kind: Hashable, Sendable {
        case pressed
        case ending
        case muting
    }
}
