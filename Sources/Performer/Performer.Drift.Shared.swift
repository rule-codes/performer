public import Dependency

extension Performer.Drift {
    /// The drift all players read, through swift-dependency: none unless bound.
    public enum Shared: Dependency.Key {}
}

extension Performer.Drift.Shared {
    public static var liveValue: Performer.Drift { .none }
}
