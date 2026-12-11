import Foundation

/// The Aztec addresses this account has paid, so Send can say what a FIRST
/// payment shows (2026-12-11).
///
/// Aztec v6.1.0's wallet opens a handshake on the registry the first time an
/// account pays an address, and that handshake is tagged from the recipient's
/// address alone: anyone who knows the address can see it was contacted, and
/// when, though not by whom or for how much. A later payment to the same
/// address reuses the handshake and adds nothing. Aztec has no private
/// first-contact route for a stranger's wallet yet (aztec-skill §8.10), so the
/// payment goes and the words say so.
///
/// Kept on this phone only. A payment made before this list existed is not in
/// it, so the first-payment words can show once more for someone already
/// paid: saying too much, never too little.
enum AztecPaid {
    private static let key = "aztec.paidAddresses.v1"

    static func hasPaid(_ address: String) -> Bool {
        all().contains(normal(address))
    }

    /// Whether any of these addresses would get its first payment.
    static func anyFirst(_ addresses: [String]) -> Bool {
        let paid = all()
        return addresses.contains { !paid.contains(normal($0)) }
    }

    static func record(_ addresses: [String]) {
        var paid = all()
        let before = paid.count
        for address in addresses { paid.insert(normal(address)) }
        guard paid.count != before,
              let data = try? JSONEncoder().encode(paid.sorted()) else { return }
        DefaultsWrite.set(data, forKey: key)
    }

    private static func all() -> Set<String> {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(list)
    }

    private static func normal(_ address: String) -> String {
        address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
