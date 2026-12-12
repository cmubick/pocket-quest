import GameController
import Observation
import PocketQuestKit
import SpriteKit

/// What SwiftUI shows on top of the game: the HUD and story cards.
@MainActor @Observable
final class PlayState {
    enum Card: Equatable {
        case intro(level: Int)
        case levelDone(level: Int)
        case gameOver
        case theEnd
    }

    var hearts = GameSession.startingHearts
    var collected = 0
    var need = 0
    var level = 0
    var card: Card? = .intro(level: 0)
    var speech: String?
}

/// Draws a `GameSession` and runs its clock. One map cell is one `tileSize` sprite.
@MainActor
final class GameScene: SKScene {
    let game: PlayableGame
    let state: PlayState
    private(set) var session: GameSession

    private var textures: [SpriteName: SKTexture] = [:]
    private var heroTexture = SKTexture()
    private var baddieTextures: [SKTexture] = []
    private var friendTextures: [SKTexture] = []
    private let world = SKNode()
    private var heroNode = SKSpriteNode()
    private var enemyNodes: [SKSpriteNode] = []
    private var itemNodes: [Pos: SKSpriteNode] = [:]
    private var doorNode = SKSpriteNode()

    private var lastStep: TimeInterval = 0
    private var lastEnemyStep: TimeInterval = 0
    private var safeUntil: TimeInterval = 0
    private var now: TimeInterval = 0
    /// The swipe direction (on screen) the finger is still holding, so the hero keeps walking.
    private var heldSwipe: Direction?
    private var swipeJustStarted = false
    private var nextRepeat: TimeInterval = 0
    private var lastKey: Direction?
    /// On a portrait screen the map is drawn turned a quarter (map x runs down the screen) so it fills the phone.
    let portrait: Bool
    private var speechUntil: TimeInterval = 0

    static let heroRepeat: TimeInterval = 0.14
    static let grace: TimeInterval = 1.5

    var enemyInterval: TimeInterval {
        switch session.spec.form.difficulty {
        case .easy: 0.65
        case .normal: 0.48
        case .hard: 0.36
        }
    }

    init(game: PlayableGame, state: PlayState, portrait: Bool) {
        self.game = game
        self.state = state
        self.portrait = portrait
        session = GameSession(spec: game.spec, friends: game.friendSlots)
        let w = (portrait ? mapHeight : mapWidth) * tileSize, h = (portrait ? mapWidth : mapHeight) * tileSize
        super.init(size: CGSize(width: w, height: h))
        scaleMode = .aspectFit
        backgroundColor = .black
        func tex(_ img: RGBAImage) -> SKTexture {
            let t = img.cgImage.map { SKTexture(cgImage: $0) } ?? SKTexture()
            t.filteringMode = .nearest
            return t
        }
        for (name, img) in game.world { textures[name] = tex(img) }
        heroTexture = tex(game.hero)
        baddieTextures = game.baddies.map(tex)
        friendTextures = game.friends.map { tex($0.sprite) }
        addChild(world)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: - Drawing

    private func point(_ p: Pos) -> CGPoint {
        let t = Double(tileSize)
        if portrait { return CGPoint(x: (Double(p.y) + 0.5) * t, y: (Double(mapWidth - 1 - p.x) + 0.5) * t) }
        return CGPoint(x: (Double(p.x) + 0.5) * t, y: (Double(mapHeight - 1 - p.y) + 0.5) * t)
    }

    /// A direction on screen, as a direction on the map.
    private func mapDirection(_ screen: Direction) -> Direction {
        guard portrait else { return screen }
        switch screen {
        case .right: return .down
        case .left: return .up
        case .down: return .right
        case .up: return .left
        }
    }

    // MARK: - Input

    /// A swipe on screen: the hero steps at once, and keeps walking while the finger stays down.
    func swipe(_ screen: Direction) {
        guard state.card == nil else { return }
        heldSwipe = screen
        swipeJustStarted = true
        handle(session.move(mapDirection(screen)))
    }

    /// The finger lifted: stop walking.
    func release() { heldSwipe = nil }

    private func sprite(_ t: SKTexture?, at p: Pos, z: CGFloat) -> SKSpriteNode {
        let n = SKSpriteNode(texture: t, size: CGSize(width: tileSize, height: tileSize))
        n.position = point(p)
        n.zPosition = z
        world.addChild(n)
        return n
    }

    /// Lay out the current level from the session.
    func buildLevel() {
        world.removeAllChildren()
        itemNodes = [:]
        let level = session.level
        for y in 0..<mapHeight {
            for x in 0..<mapWidth {
                let wall = level.map[y][x] == .wall
                _ = sprite(textures[wall ? .wall : .floor], at: Pos(x: x, y: y), z: 0)
            }
        }
        doorNode = sprite(textures[.goal], at: level.exit, z: 1)
        doorNode.alpha = session.exitOpen ? 1 : 0.35
        for p in session.items { itemNodes[p] = sprite(textures[.item], at: p, z: 2) }
        for (slot, p) in session.friends.enumerated() {
            let i = (session.levelIndex * PlayableGame.friendsPerLevel + slot) % max(1, friendTextures.count)
            _ = sprite(friendTextures[i], at: p, z: 3)
        }
        enemyNodes = session.enemies.enumerated().map { i, p in
            sprite(baddieTextures[i % baddieTextures.count], at: p, z: 4)
        }
        heroNode = sprite(heroTexture, at: session.hero, z: 5)
        syncHUD()
        #if DEBUG
        print("[PocketQuest] level \(session.levelIndex) built, hero at \(session.hero.x),\(session.hero.y), portrait \(portrait)")
        #endif
    }

    private func syncHUD() {
        state.hearts = session.hearts
        state.collected = session.collected
        state.need = session.level.items.count
        state.level = session.levelIndex
    }

    // MARK: - Flow (called from the cards)

    func beginLevel() {
        state.card = nil
        safeUntil = now + Self.grace
        lastEnemyStep = now
        blink(heroNode)
    }

    func nextLevel() {
        session.startLevel(session.levelIndex + 1)
        buildLevel()
        state.card = .intro(level: session.levelIndex)
    }

    func retryLevel() {
        session.restoreHearts()
        session.startLevel(session.levelIndex)
        buildLevel()
        state.card = .intro(level: session.levelIndex)
    }

    func restartGame() {
        session = GameSession(spec: game.spec, friends: game.friendSlots)
        buildLevel()
        state.card = .intro(level: 0)
    }

    override func didMove(to view: SKView) {
        buildLevel()
    }

    // MARK: - Clock

    /// The direction (on screen) held on a keyboard or game controller, if any.
    private var keyDirection: Direction? {
        if let kb = GCKeyboard.coalesced?.keyboardInput {
            if kb.button(forKeyCode: .rightArrow)?.isPressed == true || kb.button(forKeyCode: .keyD)?.isPressed == true { return .right }
            if kb.button(forKeyCode: .leftArrow)?.isPressed == true || kb.button(forKeyCode: .keyA)?.isPressed == true { return .left }
            if kb.button(forKeyCode: .downArrow)?.isPressed == true || kb.button(forKeyCode: .keyS)?.isPressed == true { return .down }
            if kb.button(forKeyCode: .upArrow)?.isPressed == true || kb.button(forKeyCode: .keyW)?.isPressed == true { return .up }
        }
        if let pad = GCController.current?.extendedGamepad {
            let x = pad.dpad.xAxis.value + pad.leftThumbstick.xAxis.value
            let y = pad.dpad.yAxis.value + pad.leftThumbstick.yAxis.value
            if abs(x) > 0.5 || abs(y) > 0.5 { return abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .up : .down) }
        }
        return nil
    }

    override func update(_ currentTime: TimeInterval) {
        now = currentTime
        if state.speech != nil, now > speechUntil { state.speech = nil }
        guard state.card == nil else { heldSwipe = nil; lastKey = nil; return }

        // Swipe and hold: after a short pause, keep stepping the way the finger went.
        if swipeJustStarted {
            swipeJustStarted = false
            nextRepeat = now + 0.25
        } else if let d = heldSwipe, now >= nextRepeat {
            nextRepeat = now + Self.heroRepeat
            handle(session.move(mapDirection(d)))
        }

        // Keyboard or controller: step on press, repeat while held.
        let k = keyDirection
        if let k, k != lastKey || now >= nextRepeat {
            nextRepeat = now + (k != lastKey ? 0.25 : Self.heroRepeat)
            handle(session.move(mapDirection(k)))
        }
        lastKey = k

        if now - lastEnemyStep >= enemyInterval {
            lastEnemyStep = now
            session.moveEnemies()
            for (node, p) in zip(enemyNodes, session.enemies) {
                node.run(.move(to: point(p), duration: 0.12))
            }
        }
        if now >= safeUntil, state.card == nil, let hit = session.checkHit() { handle([hit]) }
    }

    private func handle(_ events: [GameEvent]) {
        for e in events {
            switch e {
            case .moved:
                #if DEBUG
                print("[PocketQuest] hero moved to \(session.hero.x),\(session.hero.y)")
                #endif
                heroNode.removeAction(forKey: "walk")
                heroNode.run(.move(to: point(session.hero), duration: 0.08), withKey: "walk")
            case .blocked:
                break
            case .collected:
                if let p = itemNodes.keys.first(where: { !session.items.contains($0) }), let n = itemNodes.removeValue(forKey: p) {
                    n.run(.sequence([.group([.scale(to: 1.6, duration: 0.15), .fadeOut(withDuration: 0.15)]), .removeFromParent()]))
                }
            case .exitOpened:
                doorNode.run(.fadeAlpha(to: 1, duration: 0.3))
            case .metFriend(index: let slot):
                let f = game.friend(level: session.levelIndex, slot: slot)
                state.speech = friendLine(friend: f.name, form: session.spec.form, level: session.levelIndex + slot,
                                          exitOpen: session.exitOpen)
                speechUntil = now + 3
            case .hurt:
                heldSwipe = nil // a hit stops the walk; swipe again to go
                heroNode.removeAllActions()
                heroNode.position = point(session.hero)
                safeUntil = now + Self.grace
                blink(heroNode)
            case .levelComplete:
                state.card = .levelDone(level: session.levelIndex)
            case .gameComplete:
                state.card = .theEnd
            case .gameOver:
                state.card = .gameOver
            }
        }
        syncHUD()
    }

    private func blink(_ node: SKNode) {
        node.run(.repeat(.sequence([.fadeAlpha(to: 0.2, duration: 0.125), .fadeAlpha(to: 1, duration: 0.125)]),
                         count: Int(Self.grace / 0.25)))
    }
}
