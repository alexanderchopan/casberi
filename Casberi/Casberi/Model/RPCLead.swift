import Foundation

/// **THE HOST THAT ANSWERED GOES FIRST (2026-12-09).** A keyless RPC list
/// is tried in order, and on Base the first host (`mainnet.base.org`)
/// refuses every `eth_getLogs` while still answering `eth_call`. So every
/// log chunk paid a refused round trip over Tor before the host that serves
/// logs was asked: approvals and Peer spent most of their 78 s and 31 s that
/// way. This remembers, per network and method, which host last answered,
/// and asks it first. Memory only: a host that stops answering falls back
/// to the list's order on the next miss, and a launch starts from the list.
actor RPCLead {
    static let shared = RPCLead()

    private var lead: [String: String] = [:]

    /// `hosts` with the last host that answered `kind` first, the rest in
    /// their own order.
    func order(_ hosts: [String], for kind: String) -> [String] {
        Self.ordered(hosts, lead: lead[kind])
    }

    func answered(_ host: String, for kind: String) {
        lead[kind] = host
    }

    /// Pure ordering rule, for the self-test.
    nonisolated static func ordered(_ hosts: [String], lead: String?) -> [String] {
        guard let lead, hosts.contains(lead) else { return hosts }
        return [lead] + hosts.filter { $0 != lead }
    }
}
