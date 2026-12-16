import Foundation

/// Associates a display topology (e.g. "Built-in only" or "Studio Display + MacBook")
/// with the selected ZoneLayout for each connected display UUID.
public struct DisplayProfile: Codable, Equatable, Sendable {
    public var topologyKey: String
    public var name: String
    /// Map of `displayUUID -> layoutID`.
    public var displayLayoutIDs: [String: UUID]

    public init(
        topologyKey: String,
        name: String,
        displayLayoutIDs: [String: UUID] = [:]
    ) {
        self.topologyKey = topologyKey
        self.name = name
        self.displayLayoutIDs = displayLayoutIDs
    }
}
