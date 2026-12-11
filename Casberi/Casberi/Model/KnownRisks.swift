import Foundation

/// **WHAT YOU RELY ON, ON RISKS (user, 2026-12-09: "we can put other risks
/// there too").** Known facts about the services your money depends on, each
/// shown only while it touches you, each counted in Risks until you mark it
/// seen (`ThreatsSeen`, by a fixed id). None tells anyone to move money:
/// each says what is true and opens where it is said.
///
/// - **The curve.** The Ethereum Foundation calls BN254 unsafe (2026-12-06).
///   Aztec, Railgun and Privacy Pools prove on it (checked in the bundled
///   engines, `docs/pq-inventory.md`), named where they hold money. Tacit is
///   not: its chain proves on Pasta, only its Ethereum pool on BN254.
/// - **Human Passport.** Its page refuses Tor (measured 2026-12-08), so the
///   page that raises Aztec's daily cap would see your IP address. Shown
///   with an Aztec account; opens the issue asking Passport to allow Tor.
/// - **0xBow.** Privacy Pools' approver checks every deposit; one it
///   declines can only go back to where it came from. Shown with a Privacy
///   Pools place.
/// - **Single operators (improve spec 2026-12-10 item 18).** One company
///   runs each, and each line says what still works without it: Shield
///   (human.tech) is Aztec's one way in and out, and sends inside Aztec need
///   no one; 0xBow runs Privacy Pools' one relayer, and a ragequit returns a
///   deposit to the address it came from without it; Tacit's servers
///   (`*.onrender.com`, `NetworkReach`) read the chain's notes and relay a
///   farm's steps, and the Ethereum pool stays on Ethereum without them.
///   Shown with the place each touches.
///
/// - **Unproven balances (user, 2026-12-09: "move the 'not proven' stuff to
///   Risks").** Helios proves Ethereum only; Base and Robinhood balances are
///   read from Zerion and Alchemy as they say. Said once here, not under
///   every figure; shown with an account of your own; opens Nodes. A proof
///   that FAILS on Ethereum is an event, and stays where the figure is.
///
/// Bundlers are not here: every network has two, both through Tor.
///
/// Pure: the caller hands it the places. `known-risks-selftest.sh`.
enum KnownRisks {
    struct Place { let id: String; let name: String; let usd: Double? }

    enum Kind: String, CaseIterable {
        case curve, unproven, passport, asp, shield, relayer, tacitServers

        /// One id each, so `ThreatsSeen` keeps them with the findings.
        var id: UUID {
            switch self {
            case .curve: UUID(uuidString: "B2540000-2026-1206-0000-000000000254")!
            case .passport: UUID(uuidString: "B2540000-2026-1208-0000-0000000070A5")!
            case .asp: UUID(uuidString: "B2540000-2026-1209-0000-00000000A5B0")!
            case .unproven: UUID(uuidString: "B2540000-2026-1209-0000-0000000F4CF5")!
            case .shield: UUID(uuidString: "B2540000-2026-1210-0000-00000005A1E1")!
            case .relayer: UUID(uuidString: "B2540000-2026-1210-0000-0000000E1A7E")!
            case .tacitServers: UUID(uuidString: "B2540000-2026-1210-0000-00000007AC17")!
            }
        }

        /// Where the row opens: a page read in place, or nil for Nodes.
        var page: URL? {
            switch self {
            case .unproven: nil
            case .curve: URL(string: "https://blog.ethereum.org/2026/12/06/bn254-security-warning")!
            case .passport: URL(string: "https://github.com/passportxyz/passport/issues/3973")!
            case .asp, .relayer: URL(string: "https://privacypools.com")!
            case .shield: URL(string: "https://shield.human.tech")!
            case .tacitServers: URL(string: "https://tacit.finance")!
            }
        }
    }

    struct Risk: Equatable {
        let kind: Kind
        let name: String
        let line: String
    }

    /// Home's place ids the curve covers (`FeedScreen.homeAztecPlace` and siblings).
    static let onTheCurve: [String] = ["aztec", "railgun", "pools"]

    /// Covered places that hold money. A place still reading (nil) counts:
    /// what it holds is not known to be nothing.
    static func curvePlaces(_ places: [Place]) -> [String] {
        places.filter { onTheCurve.contains($0.id) && ($0.usd.map { $0 > 0 } ?? true) }.map(\.name)
    }

    /// What applies, in the order drawn.
    ///
    /// **NO ACCOUNT, NO OPERATOR (owner, 2026-12-10: a wallet with no account
    /// was told "Risks 3").** Privacy Pools and Railgun stand on Home at $0
    /// for everyone, because they exist for the account you would make; with
    /// no account of yours a place counts only while it shows money, so
    /// nothing is relied on before there is anything. A place with no
    /// figure (Tacit's place keeps a status line after its account is gone)
    /// is not money shown.
    static func risks(_ all: [Place], hasAccount: Bool = false) -> [Risk] {
        let places = hasAccount ? all : all.filter { ($0.usd ?? 0) > 0 }
        var out: [Risk] = []
        let curve = curvePlaces(places)
        if !curve.isEmpty {
            out.append(Risk(kind: .curve, name: ListFormatter.localizedString(byJoining: curve),
                            line: String(localized: "Their proofs' curve is now called unsafe")))
        }
        if hasAccount {
            out.append(Risk(kind: .unproven, name: String(localized: "Base and Robinhood balances"),
                            line: String(localized: "Read from Zerion and Alchemy, not proven")))
        }
        if places.contains(where: { $0.id == "aztec" }) {
            out.append(Risk(kind: .passport, name: "Human Passport",
                            line: String(localized: "Refuses Tor, so it would see your IP address")))
        }
        if places.contains(where: { $0.id == "aztec" }) {
            out.append(Risk(kind: .shield, name: "Shield",
                            line: String(localized: "The one way in and out of Aztec; sends inside Aztec need no one")))
        }
        if places.contains(where: { $0.id == "pools" }) {
            out.append(Risk(kind: .asp, name: "0xBow",
                            line: String(localized: "A deposit it declines can only go back")))
            out.append(Risk(kind: .relayer, name: String(localized: "0xBow's relayer"),
                            line: String(localized: "The one relayer; without it, a deposit can still go back to where it came from")))
        }
        if places.contains(where: { $0.id == "tacit" }) {
            out.append(Risk(kind: .tacitServers, name: String(localized: "Tacit's servers"),
                            line: String(localized: "Read and relay for Tacit; without them, its pool stays on Ethereum")))
        }
        return out
    }

    /// How many apply and have not been seen.
    static func unseen(_ risks: [Risk], seen: (UUID) -> Bool) -> Int {
        risks.filter { !seen($0.kind.id) }.count
    }
}
