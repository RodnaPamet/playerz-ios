import PlayerzAPI

/// A marker is one position: its slot is its identity, for sheets and lists.
extension Components.Schemas.LineupMarker: @retroactive Identifiable {
    public var id: String { slotId }
}
