import PocketQuestKit
import SwiftUI

/// The kid's saved games. Opens straight into making a game when there are none.
struct ShelfView: View {
    @State private var games: [SavedGame] = []
    @State private var editor: NewGameModel?
    @State private var playing: SavedGame?
    @State private var loaded = false
    @State private var confirmDelete: SavedGame?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Button { editor = NewGameModel() } label: {
                        Label("Make a new game", systemImage: "plus.circle.fill").font(.title2.bold()).padding(.horizontal)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160))], spacing: 16) {
                        ForEach(games) { game in
                            Button { playing = game } label: { GameCard(game: game) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Play", systemImage: "play.fill") { playing = game }
                                    Button("Edit", systemImage: "pencil") { editor = NewGameModel(editing: game.file) }
                                    Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = game }
                                }
                        }
                    }
                    if !games.isEmpty {
                        Text("Press and hold a game to edit or delete it.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("Pocket Quest")
        }
        .onAppear {
            reload()
            if !loaded {
                loaded = true
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "demoMakeGame") { return }
                #endif
                if games.isEmpty { editor = NewGameModel() }
            }
        }
        #if DEBUG
        // For simulator checks: `-demoMakeGame YES -demoPhotoPaths /a.jpg` makes a game from those photos
        // with default roles and story, saves it, and starts playing it.
        .task {
            guard UserDefaults.standard.bool(forKey: "demoMakeGame"),
                  let paths = UserDefaults.standard.string(forKey: "demoPhotoPaths") else { return }
            let model = NewGameModel()
            model.story = "The heroes set out at dawn. The baddies were waiting. Nobody gives up. Home at last!"
            await model.add(paths.split(separator: ",").compactMap { FileManager.default.contents(atPath: String($0)) })
            if let file = try? await model.save() {
                reload()
                playing = SavedGame(file: file)
            }
        }
        #endif
        .fullScreenCover(item: $editor) { model in
            NewGameView(model: model, onSaved: { file in
                editor = nil
                reload()
                playing = SavedGame(file: file)
            }, onCancel: { editor = nil })
        }
        .fullScreenCover(item: $playing) { game in
            PlayView(game: PlayableGame(file: game.file)) { playing = nil }
        }
        .alert("Delete \(confirmDelete?.title ?? "this game")?", isPresented: Binding(
            get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button("Delete", role: .destructive) {
                if let g = confirmDelete { GameStore.delete(g.id); reload() }
            }
            Button("Keep it", role: .cancel) {}
        }
    }

    private func reload() { games = GameStore.list() }
}

struct GameCard: View {
    let game: SavedGame

    var body: some View {
        VStack(spacing: 8) {
            if let hero = game.heroSprite { PixelSprite(image: hero, size: 96) }
            Text(game.title).font(.headline).lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 150)
        .padding()
        .background(Color(white: 0.15), in: .rect(cornerRadius: 18))
        .foregroundStyle(.white)
    }
}
