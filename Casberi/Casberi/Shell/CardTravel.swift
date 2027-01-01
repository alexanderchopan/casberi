import SwiftUI
import UIKit

/// **HOME'S CARDS BECOME SEND'S.** Home and a verb's page both show your money
/// as cards on the same edges, and one set faded into the other. Now each card
/// goes to where the page's card stands and turns into it on the way, a card
/// more coming out from under the last; back, they return. Where the two sets
/// are the same (Home on Private) nothing has anywhere to go, and they hold.
///
/// Buy lists nothing of yours, so there they do not turn into it: they slide
/// down off its cards to the foot, and Back slides them up over them
/// (`step`, `WalletAside`). A token it sells that you hold is the one card
/// that stays up.
///
/// The page is drawn and live under all of it: what moves is cut from two
/// pictures, the screen left (`MoveStage`) and the page, and Core Animation
/// carries it. Reduce Motion and an iPad keep the plain hand-over.
@MainActor
final class CardTravel {
    static let shared = CardTravel()

    enum Kind { case card, chip, aside }
    /// Into the page's cards; down off them; up over them again; or Buy's one
    /// list for its other.
    enum Way { case across, aside, back, turn }

    private let cards = NSHashTable<Mark>.weakObjects()
    private let chips = NSHashTable<Mark>.weakObjects()
    private let asides = NSHashTable<Mark>.weakObjects()
    private var left: Scene?
    private weak var flying: UIView?

    private static let time: TimeInterval = 0.42
    var on: Bool { !DS.isPad && !UIAccessibility.isReduceMotionEnabled }

    // MARK: The cards

    /// A screen as it was drawn, and where its cards stood, top first.
    private struct Scene {
        let picture: UIImage
        let cards: [CGRect]
        var names: [String?] = []
        /// The wallet at Buy's foot: where each of its cards shows, by its
        /// place in it.
        var aside: [Int: CGRect] = [:]
        var way = Way.across
        /// Its cards as they were, since the page that kept them may be gone.
        var wallet: [WalletAside.Card] = []
    }

    /// The screen being left, as `MoveStage` pictured it.
    func leave(_ window: UIWindow, picture: UIImage, way: Way = .across) {
        guard on else {
            left = nil
            if way == .aside { WalletAside.shared.clear() }
            return
        }
        let cards = stood(in: window)
        // Named by the page raised next, which draws them at its foot.
        if way == .aside {
            WalletAside.shared.put(cards.map { WalletAside.Card(name: $0.name, fill: Self.colour(picture, at: CGPoint(x: $0.rect.minX + DS.Space.s2, y: $0.rect.minY + DS.Radius.card))) })
        }
        left = Scene(picture: picture, cards: cards.map(\.rect), names: cards.map(\.name), aside: aside(in: window), way: way,
                     wallet: WalletAside.shared.cards)
    }

    /// The page under the held picture is drawn. True when the cards travel;
    /// `uncover` then lets the held picture go at once, behind this one.
    func arrive(uncover: @escaping () -> Void) -> Bool {
        guard on, let left, !(left.way == .across ? left.cards.isEmpty : left.wallet.isEmpty), let window = Self.window else { self.left = nil; return false }
        self.left = nil
        flying?.removeFromSuperview()
        let stage = UIView(frame: window.bounds)
        stage.isUserInteractionEnabled = false
        stage.accessibilityElementsHidden = true
        stage.addSubview(UIImageView(image: left.picture))
        window.addSubview(stage)
        flying = stage
        uncover()
        Task { @MainActor in
            // The held picture goes in the pass after this one, and the page's
            // list may be a few frames behind the page.
            var now: [CGRect] = []
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(16))
                let next = standing(in: window)
                if !next.isEmpty, next == now { break }
                now = next
            }
            guard flying === stage else { return }
            // Buy opened past its lists has no cards, and the wallet goes all the same.
            guard !now.isEmpty || left.way == .aside else { Self.fade(stage); return }
            let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                for view in window.subviews where view !== stage {
                    view.drawHierarchy(in: view.frame, afterScreenUpdates: false)
                }
            }
            if left.way == .across {
                travel(from: left, to: Scene(picture: picture, cards: now, names: stood(in: window).map(\.name)), on: stage)
            } else {
                let cards = stood(in: window)
                step(from: left, to: Scene(picture: picture, cards: cards.map(\.rect), names: cards.map(\.name), aside: aside(in: window)), on: stage)
            }
        }
        return true
    }

    private func travel(from: Scene, to: Scene, on stage: UIView) {
        stage.subviews.forEach { $0.removeFromSuperview() }
        // What is not a card lets go to the live page, whose own lines may
        // still be arriving; only its cards are covered until these land.
        let page = to.cards.first.map { Self.colour(to.picture, at: CGPoint(x: 2, y: $0.midY)) }
        for card in to.cards {
            let cover = UIView(frame: card.insetBy(dx: -2, dy: -2))
            cover.backgroundColor = page
            stage.addSubview(cover)
        }
        // The two pages' words are never read through each other: one goes,
        // then the other comes, as they do round Buy's cards (`step`).
        let ground = UIView(frame: stage.bounds)
        ground.backgroundColor = page
        stage.addSubview(ground)
        UIView.animate(withDuration: 0.2, delay: 0.13, options: .curveEaseOut) { ground.alpha = 0 }
        let was = UIImageView(image: Self.without(from.cards, from.picture))
        stage.addSubview(was)

        // The one card a page leaves that Home knows by name (the place money
        // was just made private in) goes to its own seat there, and Home's
        // others come out from under it.
        let seat: Int? = from.cards.count == 1 && to.names.count == to.cards.count
            ? (from.names.first ?? nil).flatMap { name in to.names.firstIndex { $0 == name } } : nil
        let shared = min(from.cards.count, to.cards.count)
        let all = max(from.cards.count, to.cards.count)
        // One the page has and Home has not comes out from under the last that
        // has a partner. One the page has no place for stays on top, as it
        // lay, and is gone before it lands.
        let more = Array(shared..<all)
        let order = seat.map { own in Array(0..<to.cards.count).filter { $0 != own } + [own] }
            ?? (to.cards.count > shared ? more + Array(0..<shared) : Array(0..<all))
        for i in order {
            // Whether this one was a card on the page left.
            let had = seat.map { $0 == i } ?? (i < from.cards.count)
            let source = seat == nil ? min(i, from.cards.count - 1) : 0
            let start = from.cards[source], end = to.cards[min(i, to.cards.count - 1)]
            let slab = UIView(frame: start)
            slab.clipsToBounds = true
            slab.layer.cornerRadius = DS.Radius.card
            slab.layer.cornerCurve = .continuous
            let foot = i + 1 < to.cards.count && to.cards[i + 1].minY < end.maxY
            slab.layer.maskedCorners = foot ? [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            if had { slab.addSubview(Self.face(start, under: from.cards[(source + 1)...].first, from.picture)) }
            var turned: UIView?
            if i < to.cards.count {
                let face = Self.face(end, under: to.cards[(i + 1)...].first, to.picture)
                face.alpha = had ? 0 : 1
                slab.addSubview(face)
                turned = face
            }
            stage.addSubview(slab)
            // Quick, so two cards' words are not read at once.
            UIView.animate(withDuration: 0.14, delay: 0.08, options: .curveEaseInOut) { turned?.alpha = 1 }
            if turned == nil { UIView.animate(withDuration: 0.14, delay: 0.04) { slab.alpha = 0 } }
            UIView.animate(withDuration: Self.time, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0) { slab.frame = end }
        }
        UIView.animate(withDuration: 0.14, delay: 0, options: .curveEaseOut) { was.alpha = 0 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.time))
            Self.fade(stage, over: 0.08)
        }
    }

    /// The wallet down off Buy's cards, or up over them. Each of its cards is
    /// one card all the way, on Home, at the foot or on Buy's own list; the
    /// page's others lie under it and are uncovered as it goes.
    private func step(from: Scene, to: Scene, on stage: UIView) {
        stage.subviews.forEach { $0.removeFromSuperview() }
        let way = from.way
        var wallet = from.wallet
        // A card Home has gained since comes up with the rest.
        if way == .back, to.cards.count > wallet.count {
            wallet += to.cards[wallet.count...].map {
                WalletAside.Card(name: nil, fill: Self.colour(to.picture, at: CGPoint(x: $0.minX + DS.Space.s2, y: $0.minY + DS.Radius.card)))
            }
        }
        let bounds = stage.bounds
        let page = Self.colour(to.picture, at: CGPoint(x: 2, y: bounds.midY))
        for card in to.cards + Array(to.aside.values) {
            let cover = UIView(frame: card.insetBy(dx: -2, dy: -2))
            cover.backgroundColor = page
            stage.addSubview(cover)
        }
        // The two pages' words are never read through each other: one goes,
        // then the other comes. A turn changes only a word or two.
        if way != .turn {
            let ground = UIView(frame: bounds)
            ground.backgroundColor = page
            stage.addSubview(ground)
            UIView.animate(withDuration: 0.2, delay: 0.13, options: .curveEaseOut) { ground.alpha = 0 }
        }
        let was = UIImageView(image: Self.without(from.cards + Array(from.aside.values), from.picture))
        stage.addSubview(was)
        UIView.animate(withDuration: way == .back ? 0.1 : 0.14, delay: 0, options: .curveEaseOut) { was.alpha = 0 }

        /// Where the wallet's `n`th card stands in a scene: on Home, on Buy's
        /// list, at its foot, else past the screen's edge.
        func seat(_ n: Int, _ scene: Scene, home: Bool) -> (rect: CGRect, under: CGRect?, seen: Bool, listed: Bool) {
            let at = home ? (n < scene.cards.count ? n : nil) : wallet[n].name.flatMap { name in scene.names.firstIndex { $0 == name } }
            if let at { return (Self.tucked(scene.cards[at], in: scene), scene.cards[(at + 1)...].first, true, true) }
            if !home, let rect = scene.aside[n] {
                let next = scene.aside.filter { $0.key > n }.min { $0.key < $1.key }?.value
                return (rect, next, true, false)
            }
            let like = (home ? from : to).cards.first ?? to.cards.first ?? from.cards.first ?? bounds
            return (CGRect(x: like.minX, y: bounds.maxY + WalletAside.peek * CGFloat(n), width: like.width, height: HomePlaceBand.foot * 2), nil, false, false)
        }
        // Buy's own cards, on whichever side it is; those that are yours fly
        // with the wallet.
        let mine = Set(wallet.compactMap(\.name))
        let home = way == .aside ? from.cards : way == .back ? to.cards : []
        let last = max(0, wallet.count - 1)
        var ends: TimeInterval = 0
        func goods(_ scene: Scene, comes: Bool) {
            for (j, card) in scene.cards.enumerated() where scene.names[j].map(mine.contains) != true {
                let rect = Self.tucked(card, in: scene)
                // Under Home's cards and no lower than their foot, else it
                // would show past them; or under the wallet, off the screen.
                var hidden = rect
                if let top = home.first?.minY, let foot = home.last?.maxY {
                    hidden.origin.y = max(top, min(rect.minY, foot - rect.height - DS.Space.s3)) + DS.Space.s1
                    hidden.size.height = min(rect.height, foot - hidden.minY - DS.Space.s1)
                } else {
                    hidden.origin.y = bounds.maxY + DS.Space.s4
                }
                let slab = Slab(frame: comes ? hidden : rect)
                let next = scene.cards[(j + 1)...].first
                slab.body.addSubview(Self.shadeless(Self.face(rect, under: next, scene.picture), rect, under: next))
                stage.addSubview(slab)
                let delay = comes ? 0.04 + 0.026 * Double(j) : way == .turn ? 0.014 * Double(scene.cards.count - 1 - j) : 0
                let time = comes ? 0.48 : Self.time
                UIView.animate(withDuration: time, delay: delay, usingSpringWithDamping: comes ? 0.78 : 0.92, initialSpringVelocity: 0) {
                    slab.frame = comes ? rect : hidden
                }
                ends = max(ends, delay + time)
            }
        }
        if way != .aside { goods(from, comes: false) }
        if way != .back { goods(to, comes: true) }

        for (n, card) in wallet.enumerated() {
            let start = seat(n, from, home: way == .aside), end = seat(n, to, home: way == .back)
            guard start.seen || end.seen else { continue }
            let slab = Slab(frame: start.rect)
            slab.body.backgroundColor = card.fill
            // Its own colour between its two faces, so a name is gone before
            // the card is at the foot and back before it is home.
            if start.seen {
                let face = Self.shadeless(Self.face(start.rect, under: start.under, from.picture, fill: card.fill), start.rect, under: start.under)
                slab.body.addSubview(face)
                let foot = !start.listed
                UIView.animate(withDuration: foot ? 0.08 : 0.14, delay: foot ? 0 : end.listed ? 0.08 : 0.18, options: .curveEaseOut) { face.alpha = 0 }
            }
            if end.seen {
                let face = Self.shadeless(Self.face(end.rect, under: end.under, to.picture, fill: card.fill), end.rect, under: end.under)
                face.alpha = 0
                slab.body.addSubview(face)
                UIView.animate(withDuration: end.listed ? 0.14 : 0.18, delay: end.listed ? 0.06 : 0.26, options: .curveEaseOut) { face.alpha = 1 }
            }
            stage.addSubview(slab)
            // Down, the front one leaves first; up, the top one does. The other
            // way round, one passed over the next and hid its name.
            let delay = 0.026 * Double(end.rect.minY < start.rect.minY ? n : last - n)
            UIView.animate(withDuration: 0.5, delay: delay, usingSpringWithDamping: 0.9, initialSpringVelocity: 0) { slab.frame = end.rect }
            ends = max(ends, delay + 0.5)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(ends))
            Self.fade(stage, over: 0.08)
        }
    }

    /// A card in the air: it casts its own shade, on whatever it passes.
    private final class Slab: UIView {
        let body = UIView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            layer.shadowColor = UIColor(DS.cardShadow).resolvedColor(with: .current).cgColor
            layer.shadowOpacity = 1
            layer.shadowRadius = CardThickness.shade
            layer.shadowOffset = CGSize(width: 0, height: CardThickness.shadeRise)
            body.frame = bounds
            body.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            body.clipsToBounds = true
            body.layer.cornerRadius = HomePlaceBand.corner
            body.layer.cornerCurve = .continuous
            addSubview(body)
        }
        required init?(coder: NSCoder) { fatalError() }
    }

    /// A card as tall as it can be and still end under the last: at rest its
    /// round foot is hidden there, and in the air it has one.
    private static func tucked(_ rect: CGRect, in scene: Scene) -> CGRect {
        guard let foot = scene.cards.last?.maxY, rect.maxY < foot else { return rect }
        var rect = rect
        rect.size.height = max(rect.height, min(rect.height + HomePlaceBand.corner * 1.5, foot - DS.Space.s2 - rect.minY))
        return rect
    }

    /// The face without what was only true where it was pictured: the shade
    /// the card over it cast, or the last one's own round foot. Either was a
    /// line across the card once it moved or grew.
    private static func shadeless(_ face: UIView, _ rect: CGRect, under next: CGRect?) -> UIView {
        let covered = next.map { $0.minY < rect.maxY } ?? false
        let height = covered ? next!.minY - rect.minY : rect.height
        let reach = covered ? CardThickness.shade - CardThickness.shadeRise : HomePlaceBand.corner
        let mask = CAGradientLayer()
        mask.frame = CGRect(x: 0, y: 0, width: rect.width, height: height)
        mask.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor, UIColor.clear.cgColor]
        let solid = max(0, height - reach * 1.5) / max(1, height), gone = max(0, height - reach) / max(1, height)
        mask.locations = [0, NSNumber(value: Double(solid)), NSNumber(value: Double(gone)), 1]
        face.subviews.first?.layer.mask = mask
        return face
    }

    /// A card's face at its own size, on its own colour past its foot, so a
    /// card that grows never shows an edge.
    private static func face(_ rect: CGRect, under next: CGRect?, _ picture: UIImage, fill: UIColor? = nil) -> UIView {
        // As far as the card over it: a slab that grew showed that one's top.
        var seen = rect
        if let next { seen.size.height = min(rect.height, next.minY - rect.minY) }
        let view = UIView(frame: CGRect(x: 0, y: 0, width: rect.width, height: UIScreen.main.bounds.height))
        view.backgroundColor = fill ?? colour(picture, at: CGPoint(x: rect.minX + DS.Space.s2, y: rect.minY + min(rect.height, DS.Radius.card * 2) / 2 + DS.Space.s2))
        view.addSubview(UIImageView(image: cut(seen, picture)))
        return view
    }

    private static func cut(_ rect: CGRect, _ picture: UIImage) -> UIImage {
        UIGraphicsImageRenderer(size: rect.size).image { _ in picture.draw(at: CGPoint(x: -rect.minX, y: -rect.minY)) }
    }

    private static func without(_ cards: [CGRect], _ picture: UIImage) -> UIImage {
        guard let first = cards.first else { return picture }
        let page = colour(picture, at: CGPoint(x: 2, y: first.midY))
        return UIGraphicsImageRenderer(size: picture.size).image { context in
            picture.draw(at: .zero)
            page.setFill()
            // Its lit edge stands a hair outside it.
            cards.forEach { context.fill($0.insetBy(dx: -2, dy: -2)) }
        }
    }

    private static func colour(_ picture: UIImage, at point: CGPoint) -> UIColor {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let image = picture.cgImage?.cropping(to: CGRect(x: (point.x * picture.scale).rounded(), y: (point.y * picture.scale).rounded(), width: 1, height: 1)),
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .black }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }

    /// The cards on the screen in front, each to where the next lies over it,
    /// and clear of what floats at the foot.
    private func standing(in window: UIWindow) -> [CGRect] { stood(in: window).map(\.rect) }

    /// The view in front: the page over Home while one is up.
    private static func front(of window: UIWindow) -> (view: UIView?, presented: Bool) {
        var top = window.rootViewController
        while let over = top?.presentedViewController, !over.isBeingDismissed { top = over }
        return (top?.view, top !== window.rootViewController)
    }

    /// The wallet at Buy's foot, by each card's place in it.
    private func aside(in window: UIWindow) -> [Int: CGRect] {
        guard let front = Self.front(of: window).view else { return [:] }
        let found = asides.allObjects.filter { $0.window === window && $0.isDescendant(of: front) }
        return Dictionary(found.map { ($0.place, $0.convert($0.bounds, to: window)) }, uniquingKeysWith: { _, last in last })
    }

    private func stood(in window: UIWindow) -> [(rect: CGRect, name: String?)] {
        let (view, presented) = Self.front(of: window)
        guard let front = view else { return [] }
        let clear = window.bounds.inset(by: UIEdgeInsets(top: window.safeAreaInsets.top, left: 0,
                                                        bottom: window.safeAreaInsets.bottom + DS.Hit.min * 1.5, right: 0))
        let found = cards.allObjects.filter { $0.window === window && (!presented || $0.isDescendant(of: front)) }
            .map { (rect: $0.convert($0.bounds, to: window), name: $0.name) }
            .filter { $0.rect.height > DS.Radius.card && $0.rect.width > window.bounds.width / 2 && $0.rect.intersects(clear) }
            .map { (rect: $0.rect.intersection(clear), name: $0.name) }
            .sorted { $0.rect.minY < $1.rect.minY }
        return found.enumerated().map { i, card in
            guard i + 1 < found.count, found[i + 1].rect.minY < card.rect.maxY else { return card }
            var seen = card
            seen.rect.size.height = min(card.rect.maxY, found[i + 1].rect.minY + DS.Radius.card) - card.rect.minY
            return seen
        }
    }

    // MARK: The pick

    /// What you picked goes up into the line it answers. Asked before the pick
    /// is made, while its row and the open line both stand.
    func pick(_ row: Mark?) {
        guard on, let row, let window = row.window,
              let chip = chips.allObjects.first(where: { $0.open && $0.window === window }) else { return }
        let inset = DS.Space.s3
        let from = row.convert(row.bounds, to: window).insetBy(dx: -inset, dy: 0)
        let stood = chip.convert(chip.bounds, to: window)
        guard from.height > 0, stood.height > 0,
              let slab = window.resizableSnapshotView(from: from, afterScreenUpdates: false, withCapInsets: .zero) else { return }
        let holder = UIView(frame: from)
        holder.clipsToBounds = true
        holder.layer.cornerRadius = DS.Radius.card
        holder.layer.cornerCurve = .continuous
        holder.isUserInteractionEnabled = false
        holder.accessibilityElementsHidden = true
        slab.frame = CGRect(origin: .zero, size: from.size)
        holder.addSubview(slab)
        window.addSubview(holder)
        Task { @MainActor in
            // The line takes its answer's width in the next pass.
            try? await Task.sleep(for: .milliseconds(32))
            let to = chip.window === window ? chip.convert(chip.bounds, to: window) : stood
            UIView.animate(withDuration: 0.36, delay: 0, usingSpringWithDamping: 0.95, initialSpringVelocity: 0) {
                holder.frame = CGRect(x: to.minX, y: to.minY, width: max(to.width, min(from.width, window.bounds.width - to.minX * 2)), height: to.height)
                slab.center.y = to.height / 2
            }
            UIView.animate(withDuration: 0.16, delay: 0.2, options: .curveEaseIn, animations: { holder.alpha = 0 },
                           completion: { _ in holder.removeFromSuperview() })
        }
    }

    /// A card picked on one page goes up into the line it answers on the next:
    /// the place chosen in Make private's matrix into its page's To. Asked
    /// before the page changes; the line is found once it stands.
    func carry(_ card: Mark?, to line: String) {
        guard on, let card, let window = card.window else { return }
        let from = card.convert(card.bounds, to: window)
        guard from.height > 0,
              let slab = window.resizableSnapshotView(from: from, afterScreenUpdates: false, withCapInsets: .zero) else { return }
        let holder = UIView(frame: from)
        holder.clipsToBounds = true
        holder.layer.cornerRadius = DS.Radius.card
        holder.layer.cornerCurve = .continuous
        holder.isUserInteractionEnabled = false
        holder.accessibilityElementsHidden = true
        slab.frame = CGRect(origin: .zero, size: from.size)
        holder.addSubview(slab)
        window.addSubview(holder)
        Task { @MainActor in
            // The page it opens may be a few frames in arriving.
            var to: CGRect?
            for _ in 0..<24 {
                try? await Task.sleep(for: .milliseconds(16))
                guard let chip = chips.allObjects.first(where: { $0.name == line && $0.window === window }) else { continue }
                let now = chip.convert(chip.bounds, to: window)
                if now.height > 0, now == to { break }
                to = now.height > 0 ? now : to
            }
            guard let to else { Self.fade(holder); return }
            UIView.animate(withDuration: 0.36, delay: 0, usingSpringWithDamping: 0.95, initialSpringVelocity: 0) {
                holder.frame = to
                slab.center.y = to.height / 2
            }
            UIView.animate(withDuration: 0.16, delay: 0.2, options: .curveEaseIn, animations: { holder.alpha = 0 },
                           completion: { _ in holder.removeFromSuperview() })
        }
    }

    /// A token's page comes out of its card: the card's own line, its mark and
    /// name, goes to the page's head as the page rises, so the page is seen
    /// to be that card's. Asked before the page is raised. Nothing moves for
    /// a token with no card on the screen.
    func raise(token symbol: String, to line: String) {
        guard on, let window = Self.window,
              let card = cards.allObjects.first(where: { $0.window === window && $0.name?.caseInsensitiveCompare(symbol) == .orderedSame })
        else { return }
        var from = card.convert(card.bounds, to: window)
        from.size.height = min(from.height, Self.cardLine)
        guard from.height > 0, window.bounds.inset(by: window.safeAreaInsets).contains(from),
              let slab = window.resizableSnapshotView(from: from, afterScreenUpdates: false, withCapInsets: .zero) else { return }
        let holder = UIView(frame: from)
        holder.clipsToBounds = true
        holder.layer.cornerRadius = DS.Radius.card
        holder.layer.cornerCurve = .continuous
        holder.isUserInteractionEnabled = false
        holder.accessibilityElementsHidden = true
        slab.frame = CGRect(origin: .zero, size: from.size)
        holder.addSubview(slab)
        window.addSubview(holder)
        Task { @MainActor in
            // The page is a few frames in arriving; its head is asked where
            // it will stand, not where the rising sheet has it now.
            var to: CGRect?
            for _ in 0..<24 {
                try? await Task.sleep(for: .milliseconds(16))
                // The rising page is put in over everything the window held.
                window.bringSubviewToFront(holder)
                guard let head = chips.allObjects.first(where: { $0.name == line && $0.window === window }) else { continue }
                let now = head.convert(head.bounds, to: window)
                if now.height > 0, now == to { break }
                to = now.height > 0 ? now : to
            }
            guard let to else { Self.fade(holder); return }
            // As long as the sheet takes to rise, and gone as it lands.
            UIView.animate(withDuration: 0.44, delay: 0, usingSpringWithDamping: 0.95, initialSpringVelocity: 0) {
                holder.frame = CGRect(x: to.minX, y: to.minY, width: from.width, height: to.height)
                slab.center.y = to.height / 2
            }
            UIView.animate(withDuration: 0.14, delay: 0.3, options: .curveEaseIn, animations: { holder.alpha = 0 },
                           completion: { _ in holder.removeFromSuperview() })
        }
    }

    /// A card's own line, over whatever is open under it.
    private static let cardLine: CGFloat = 56

    /// Swap turned round: what stood in From goes down to To's seat and what
    /// stood in To comes up to From's, so you see which is which now. Asked
    /// before the change, while both lines hold what they held; To is open
    /// then, a search line and no chip, so it is taken as the line under
    /// From. The lines themselves are out of sight until the two land
    /// (`ChipTrade`).
    func trade() {
        guard on, let window = Self.window, let front = Self.front(of: window).view else { return }
        func lines() -> [CGRect] {
            chips.allObjects.filter { $0.window === window && $0.isDescendant(of: front) }
                .map { $0.convert($0.bounds, to: window) }.filter { $0.height > 0 }.sorted { $0.minY < $1.minY }
        }
        guard let from = lines().first else { return }
        let edge = from.minX
        let wide = CGRect(x: edge, y: from.minY, width: window.bounds.width - edge * 2, height: from.height)
        let under = wide.offsetBy(dx: 0, dy: from.height + MovePad.seam)
        let flown = [wide, under].compactMap { seat -> UIView? in
            guard let slab = window.resizableSnapshotView(from: seat, afterScreenUpdates: false, withCapInsets: .zero) else { return nil }
            slab.frame = seat
            slab.isUserInteractionEnabled = false
            slab.accessibilityElementsHidden = true
            return slab
        }
        guard flown.count == 2 else { return }
        flown.forEach(window.addSubview)
        // The one going down passes over the one coming up.
        window.bringSubviewToFront(flown[0])
        ChipTrade.shared.on = true
        Task { @MainActor in
            // The lines take their new answers in the next pass.
            try? await Task.sleep(for: .milliseconds(32))
            let now = lines()
            let top = now.first?.minY ?? wide.minY, foot = now.dropFirst().first?.minY ?? under.minY
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0) {
                flown[0].frame.origin.y = foot
                flown[1].frame.origin.y = top
            }
            try? await Task.sleep(for: .milliseconds(240))
            ChipTrade.shared.on = false
            UIView.animate(withDuration: 0.12, animations: { flown.forEach { $0.alpha = 0 } },
                           completion: { _ in flown.forEach { $0.removeFromSuperview() } })
        }
    }

    // MARK: Where things stand

    fileprivate func stands(_ mark: Mark, as kind: Kind?) {
        switch kind {
        case .card: cards.add(mark)
        case .chip: chips.add(mark)
        case .aside: asides.add(mark)
        case nil: break
        }
    }

    private static func fade(_ view: UIView, over time: TimeInterval = 0.12) {
        UIView.animate(withDuration: time, animations: { view.alpha = 0 }, completion: { _ in view.removeFromSuperview() })
    }

    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
    }

    /// A clear view the size of what it stands behind, asked where it is only
    /// when something is about to move.
    final class Mark: UIView {
        var open = false
        var name: String?
        var place = 0
    }
}

/// A verb's lines are out of sight while their pictures change seats.
@MainActor @Observable final class ChipTrade {
    static let shared = ChipTrade()
    var on = false
}

/// Marks a card, or a line of a verb's page (`open` while its question is on).
struct TravelMark: UIViewRepresentable {
    let kind: CardTravel.Kind
    var open = false
    /// The token a card is; its place in the wallet at Buy's foot.
    var name: String? = nil
    var place = 0

    func makeUIView(context: Context) -> CardTravel.Mark {
        let view = CardTravel.Mark()
        view.isUserInteractionEnabled = false
        CardTravel.shared.stands(view, as: kind)
        return view
    }
    func updateUIView(_ view: CardTravel.Mark, context: Context) {
        view.open = open
        view.name = name
        view.place = place
    }
}

/// Where a card stands, for one that is carried to the next page (`carry`).
struct TravelSpot: UIViewRepresentable {
    @MainActor final class Spot { weak var mark: CardTravel.Mark? }
    let spot: Spot

    func makeUIView(context: Context) -> CardTravel.Mark {
        let view = CardTravel.Mark()
        view.isUserInteractionEnabled = false
        spot.mark = view
        return view
    }
    func updateUIView(_ view: CardTravel.Mark, context: Context) { spot.mark = view }
}

/// A row whose tap answers a question: its button's act goes through `go`.
struct TravelRow<Content: View>: View {
    @ViewBuilder let content: (_ go: @escaping (() -> Void) -> Void) -> Content
    @State private var spot = Spot()

    @MainActor final class Spot { weak var mark: CardTravel.Mark? }

    var body: some View {
        content { act in
            CardTravel.shared.pick(spot.mark)
            act()
        }
        .background { SpotMark(spot: spot) }
    }

    private struct SpotMark: UIViewRepresentable {
        let spot: Spot
        func makeUIView(context: Context) -> CardTravel.Mark {
            let view = CardTravel.Mark()
            view.isUserInteractionEnabled = false
            spot.mark = view
            return view
        }
        func updateUIView(_ view: CardTravel.Mark, context: Context) { spot.mark = view }
    }
}
