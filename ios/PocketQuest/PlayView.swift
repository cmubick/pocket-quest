import PocketQuestKit
import SpriteKit
import SwiftUI

/// The game screen, full screen: SpriteKit for the level, SwiftUI for the HUD and story cards.
/// Swipe to step; keep the finger down to keep walking. A keyboard or game controller works too.
struct PlayView: View {
    let game: PlayableGame
    var close: () -> Void
    @State private var state = PlayState()
    @State private var scene: GameScene?
    @State private var anchor: CGPoint?
    @State private var swipeDirection: Direction?

    /// How far a finger travels before it counts as a swipe, in points.
    static let swipeDistance: CGFloat = 22

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let scene { SpriteView(scene: scene) }
                VStack {
                    HUD(state: state, collectible: game.spec.form.collectible, close: close)
                    if let speech = state.speech {
                        Text(speech).font(.headline).padding(12)
                            .background(.white, in: .rect(cornerRadius: 14)).foregroundStyle(.black)
                            .padding(.horizontal)
                            .transition(.opacity)
                            .allowsHitTesting(false)
                    }
                    Spacer()
                }
                .padding(.top, geo.safeAreaInsets.top)
                if let card = state.card { StoryCard(card: card, game: game, scene: scene, close: close) }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .gesture(swipes)
            .onAppear {
                if scene == nil {
                    scene = GameScene(game: game, state: state, portrait: geo.size.height > geo.size.width)
                }
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .animation(.easeInOut(duration: 0.2), value: state.speech)
        #if DEBUG
        // For simulator checks: `-demoSwipes right,right,down` taps Go, then swipes, and logs where the hero went.
        .task(id: scene == nil) {
            guard let scene, let list = UserDefaults.standard.string(forKey: "demoSwipes") else { return }
            try? await Task.sleep(for: .seconds(1.5))
            scene.beginLevel()
            for word in list.split(separator: ",") {
                let d: Direction? = switch word { case "right": .right; case "left": .left; case "up": .up; case "down": .down; default: nil }
                guard let d else { continue }
                try? await Task.sleep(for: .seconds(0.4))
                scene.swipe(d)
                try? await Task.sleep(for: .seconds(0.05))
                scene.release()
            }
        }
        #endif
    }

    /// A finger travelling `swipeDistance` one way is a swipe: the hero steps that way once, and keeps walking
    /// only while the finger stays down. Changing direction mid-drag turns the hero.
    private var swipes: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { v in
                let from = anchor ?? v.startLocation
                let dx = v.location.x - from.x, dy = v.location.y - from.y
                guard max(abs(dx), abs(dy)) >= Self.swipeDistance else { return }
                anchor = v.location
                let d: Direction = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
                // One flick is one step. Only a turn counts as a new swipe; holding keeps walking.
                if d != swipeDirection {
                    swipeDirection = d
                    scene?.swipe(d)
                }
            }
            .onEnded { _ in
                anchor = nil
                swipeDirection = nil
                scene?.release()
            }
    }
}

struct HUD: View {
    var state: PlayState
    var collectible: String
    var close: () -> Void

    var body: some View {
        HStack {
            Button(action: close) { Image(systemName: "xmark.circle.fill").font(.title) }
                .accessibilityLabel("Back to my games")
            Spacer()
            HStack(spacing: 4) {
                ForEach(0..<GameSession.startingHearts, id: \.self) { i in
                    Image(systemName: i < state.hearts ? "heart.fill" : "heart").foregroundStyle(.red)
                }
            }
            .accessibilityLabel("\(state.hearts) hearts left")
            Spacer()
            Text("\(collectible): \(state.collected)/\(state.need)").font(.headline.monospacedDigit())
        }
        .font(.title2)
        .foregroundStyle(.white)
        .padding()
    }
}

struct StoryCard: View {
    let card: PlayState.Card
    let game: PlayableGame
    let scene: GameScene?
    var close: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            switch card {
            case .intro(let level):
                if level == 0 { Text(game.spec.form.title).font(.largeTitle.bold()) }
                Text(game.spec.levels[level].name).font(.title2.bold())
                Text(game.spec.levels[level].intro).font(.title3).multilineTextAlignment(.center)
                Text("Swipe to move. Collect all the \(game.spec.form.collectible), then reach the door.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Go!") { scene?.beginLevel() }.buttonStyle(.borderedProminent).controlSize(.large)
            case .levelDone:
                Text("You did it!").font(.largeTitle.bold())
                Button("Next chapter") { scene?.nextLevel() }.buttonStyle(.borderedProminent).controlSize(.large)
            case .gameOver:
                Text("Oh no!").font(.largeTitle.bold())
                Text("The \(game.spec.form.villain) got \(game.spec.form.heroName).").multilineTextAlignment(.center)
                Button("Try again") { scene?.retryLevel() }.buttonStyle(.borderedProminent).controlSize(.large)
                Button("Back to my games", action: close)
            case .theEnd:
                PixelSprite(image: game.hero, size: 96)
                Text(game.spec.ending).font(.title3).multilineTextAlignment(.center)
                Text("The End").font(.largeTitle.bold())
                Button("Play again") { scene?.restartGame() }.buttonStyle(.borderedProminent).controlSize(.large)
                Button("Back to my games", action: close)
            }
        }
        .padding(24)
        .frame(maxWidth: 420)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .padding()
    }
}
