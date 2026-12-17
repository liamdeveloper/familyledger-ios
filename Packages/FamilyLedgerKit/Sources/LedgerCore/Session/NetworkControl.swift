/// Turns the database's network access off and on, to test offline behavior on a simulator,
/// which shares the Mac's network and has no offline switch of its own.
///
/// Only the DEBUG-only switch in Settings uses it.
public protocol NetworkControl: Sendable {
    /// Disabled: reads come from the local cache and writes wait there until it is enabled again.
    func setNetworkEnabled(_ isEnabled: Bool) async
}
