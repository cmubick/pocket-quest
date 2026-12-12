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
    /// The direction held on the on-screen pad.
    var held: Direction?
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
    private var lastHeld: Direction?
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

    init(game: PlayableGame, state: PlayState) {
        self.game = game
        self.state = state
        session = GameSession(spec: game.spec, friends: game.friendSlots)
        super.init(size: CGSize(width: mapWidth * tileSize, height: mapHeight * tileSize))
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
        CGPoint(x: (Double(p.x) + 0.5) * Double(tileSize), y: (Double(mapHeight - 1 - p.y) + 0.5) * Double(tileSize))
    }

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

    /// The direction held on the touch pad, a keyboard or a game controller.
    private var heldDirection: Direction? {
        if let d = state.held { return d }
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
        guard state.card == nil else { lastHeld = nil; return }

        // Hero: move at once on a new press, then repeat while held.
        let d = heldDirection
        if let d, d != lastHeld || now - lastStep >= Self.heroRepeat {
            lastStep = now
            handle(session.move(d))
        }
        lastHeld = d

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
                heroNode.run(.move(to: point(session.hero), duration: 0.08))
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
