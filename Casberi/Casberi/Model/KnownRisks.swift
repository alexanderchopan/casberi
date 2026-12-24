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
/// - **Single operators with no way around them (improve spec 2026-12-10
///   item 18).** Shield (human.tech) signs every move into and out of
///   Aztec, so without it your money stays in Aztec; Tacit's servers
///   (`*.onrender.com`, `NetworkReach`) read your private TAC and relay a
///   farm's steps. Shown with the place each touches.
///
/// - **Changes to contracts holding your money (owner, 2026-12-18).** A
///   pause, an upgrade (at once or scheduled through a timelock), a new
///   admin or owner, one row each (`ContractChanges`, read by
///   `ContractChangesWatch`), as `.contractChange` with its own seen-id.
///
/// **THE RULE (owner, 2026-12-10): a risk can cost you money or expose you,
/// and there is no way around it. Widened 2026-12-18: a timelocked upgrade
/// counts too, though it leaves a way around it, because you can act on it
/// before it takes effect.** So these are NOT here:
/// - 0xBow's approval is a FEATURE ("it isn't a risk it is a feature"): a
///   no sends the deposit back to where it came from, which reveals nothing
///   new. The deposit says it where it matters: "Being checked", "Not
///   approved", and the notice to take it back (owner: that is sufficient).
/// - 0xBow's relayer has a way around it, a ragequit, as Pimlico has Candide.
/// - Base and Robinhood balances read from Zerion and Alchemy ("that wording
///   would make me as a user say my balance isn't clear"): a wrong figure
///   cannot spend what is not there. Said nowhere: no operating manual
///   (owner, 2026-12-10).
/// - Bundlers: every network has two, both through Tor.
///
/// Pure: the caller hands it the places. `known-risks-selftest.sh`.
enum KnownRisks {
    struct Place { let id: String; let name: String; let usd: Double? }

    enum Kind: String, CaseIterable {
        case curve, passport, shield, tacitServers
        /// A change to a contract holding your money (`ContractChanges`):
        /// each row carries its own seen-id and page.
        case contractChange

        /// One id each, so `ThreatsSeen` keeps them with the findings.
        var id: UUID {
            switch self {
            case .curve: UUID(uuidString: "B2540000-2026-1206-0000-000000000254")!
            case .passport: UUID(uuidString: "B2540000-2026-1208-0000-0000000070A5")!
            case .shield: UUID(uuidString: "B2540000-2026-1210-0000-00000005A1E1")!
            case .tacitServers: UUID(uuidString: "B2540000-2026-1210-0000-00000007AC17")!
            case .contractChange: UUID(uuidString: "B2540000-2026-1218-0000-0000C0DEC4A6")!
            }
        }

        /// The page its sheet opens, read in place.
        var page: URL {
            switch self {
            case .curve: URL(string: "https://blog.ethereum.org/2026/12/06/bn254-security-warning")!
            case .passport: URL(string: "https://github.com/passportxyz/passport/issues/3973")!
            case .shield: URL(string: "https://shield.human.tech")!
            case .tacitServers: URL(string: "https://tacit.finance")!
            case .contractChange: URL(string: "https://etherscan.io")!
            }
        }
    }

    struct Risk: Equatable {
        let kind: Kind
        let name: String
        /// A few words on the row (owner, 2026-12-16: every word earns its place).
        let line: String
        /// The whole fact, behind a tap (`KnownRiskSheet`).
        let detail: String
        /// What `ThreatsSeen` keeps it by: the kind's, or a change's own.
        let seenID: UUID
        /// The page its sheet opens.
        let page: URL
        /// Whose marks lead its row: each service it names.
        let marks: [String]

        init(kind: Kind, name: String, line: String, detail: String, marks: [String]? = nil) {
            self.marks = marks ?? [name]
            self.kind = kind; self.name = name; self.line = line; self.detail = detail
            seenID = kind.id; page = kind.page
        }

        /// A change to a contract holding your money: its page is the
        /// transaction that made it.
        init(change name: String, line: String, detail: String, seenID: UUID, page: URL?) {
            marks = [name]
            kind = .contractChange; self.name = name; self.line = line; self.detail = detail
            self.seenID = seenID
            self.page = page ?? Kind.contractChange.page
        }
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
                            line: String(localized: "Proof curve unsafe"),
                            detail: String(localized: "The Ethereum Foundation now calls BN254, the curve behind their proofs, unsafe."),
                            marks: curve))
        }
        if places.contains(where: { $0.id == "aztec" }) {
            out.append(Risk(kind: .passport, name: "Human Passport",
                            line: String(localized: "Would see your IP"),
                            detail: String(localized: "Its page refuses Tor, so opening it would show it your IP address.")))
        }
        if places.contains(where: { $0.id == "aztec" }) {
            out.append(Risk(kind: .shield, name: "Shield",
                            line: String(localized: "Can block Aztec moves"),
                            detail: String(localized: "Shield signs every move into and out of Aztec. If it stops, your money stays in Aztec until it's back.")))
        }
        if places.contains(where: { $0.id == "tacit" }) {
            out.append(Risk(kind: .tacitServers, name: "Tacit",
                            line: String(localized: "Reads your private TAC"),
                            detail: String(localized: "Tacit's servers read your private TAC. If they stop, Casberi can't show or move it. Money in Tacit's Ethereum pool stays there.")))
        }
        return out
    }

    /// How many apply and have not been seen.
    static func unseen(_ risks: [Risk], seen: (UUID) -> Bool) -> Int {
        risks.filter { !seen($0.seenID) }.count
    }
}
