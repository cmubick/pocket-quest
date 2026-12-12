import PocketQuestKit
import SpriteKit
import SwiftUI

/// The game screen: SpriteKit for the level, SwiftUI for the HUD, story cards and the touch pad.
struct PlayView: View {
    let game: PlayableGame
    var close: () -> Void
    @State private var state = PlayState()
    @State private var scene: GameScene?

    var body: some View {
        VStack(spacing: 0) {
            HUD(state: state, collectible: game.spec.form.collectible, close: close)
            ZStack {
                if let scene { SpriteView(scene: scene).aspectRatio(CGFloat(mapWidth) / CGFloat(mapHeight), contentMode: .fit) }
                if let speech = state.speech {
                    VStack {
                        Text(speech).font(.headline).padding(12)
                            .background(.white, in: .rect(cornerRadius: 14)).foregroundStyle(.black)
                            .padding(.top, 8)
                        Spacer()
                    }
                    .transition(.opacity)
                }
                if let card = state.card { StoryCard(card: card, game: game, scene: scene, close: close) }
            }
            Spacer(minLength: 0)
            DPad(held: $state.held).padding(.bottom, 24)
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear { if scene == nil { scene = GameScene(game: game, state: state) } }
        .animation(.easeInOut(duration: 0.2), value: state.speech)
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
                Text("Collect every \(game.spec.form.collectible), then reach the door.")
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

/// A big four-way pad. Holding a direction keeps the hero walking.
struct DPad: View {
    @Binding var held: Direction?

    var body: some View {
        VStack(spacing: 6) {
            button(.up, "arrowtriangle.up.fill")
            HStack(spacing: 70) {
                button(.left, "arrowtriangle.left.fill")
                button(.right, "arrowtriangle.right.fill")
            }
            button(.down, "arrowtriangle.down.fill")
        }
    }

    private func button(_ d: Direction, _ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 34))
            .frame(width: 70, height: 64)
            .background(Color.white.opacity(held == d ? 0.4 : 0.15), in: .rect(cornerRadius: 16))
            .foregroundStyle(.white)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in held = d }
                .onEnded { _ in if held == d { held = nil } })
            .accessibilityLabel("\(d)")
            .accessibilityAddTraits(.isButton)
    }
}
