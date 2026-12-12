import PhotosUI
import PocketQuestKit
import SwiftUI

/// Make (or edit) a game: photos → who's who → the story → play.
struct NewGameView: View {
    @Bindable var model: NewGameModel
    var onSaved: (GameFile) -> Void
    var onCancel: () -> Void

    enum Step { case photos, cast, story }
    @State private var step: Step

    init(model: NewGameModel, onSaved: @escaping (GameFile) -> Void, onCancel: @escaping () -> Void) {
        self.model = model
        self.onSaved = onSaved
        self.onCancel = onCancel
        _step = State(initialValue: model.isEditing ? .cast : .photos)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .photos: PhotosStep(model: model) { step = .cast }
                case .cast: CastStep(model: model, back: model.isEditing ? nil : { step = .photos }) { step = .story }
                case .story: StoryStep(model: model, back: { step = .cast }, onSaved: onSaved)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            }
        }
    }
}

// MARK: - Photos

struct PhotosStep: View {
    @Bindable var model: NewGameModel
    var next: () -> Void
    @State private var picked: [PhotosPickerItem] = []
    @State private var showCamera = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Show me your characters!").font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text("Take photos of drawings, toys, pets or people. Use as many photos as you like, up to \(NewGameModel.maxPhotos).")
                    .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)

                if let message = model.message {
                    Text(message).padding().background(.orange.opacity(0.15), in: .rect(cornerRadius: 12))
                }
                if !model.characters.isEmpty {
                    Text("I found \(model.characters.count) character\(model.characters.count == 1 ? "" : "s")")
                        .font(.title2.bold())
                    CharacterGrid(model: model, size: 72) { _ in }
                }
                if model.busy > 0 { ProgressView("Looking for characters…").controlSize(.large) }

                if model.canAddPhotos {
                    HStack(spacing: 12) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: {
                                Label("Take a photo", systemImage: "camera").font(.title3.bold())
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        PhotosPicker(selection: $picked, maxSelectionCount: NewGameModel.maxPhotos - model.photos.count,
                                     matching: .images) {
                            Label(model.photos.isEmpty ? "Pick photos" : "Add photos", systemImage: "photo.on.rectangle")
                                .font(.title3.bold())
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)
                }
                if !model.characters.isEmpty && model.busy == 0 {
                    Button(action: next) { Text("Next: who's who").font(.title2.bold()).padding(.horizontal) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }
            }
            .padding()
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                var datas = [Data]()
                for item in items { if let d = try? await item.loadTransferable(type: Data.self) { datas.append(d) } }
                await model.add(datas)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                showCamera = false
                if let data { Task { await model.add([data]) } }
            }
            .ignoresSafeArea()
        }
        #if DEBUG
        // For simulator checks: `-demoPhotoPaths /a.jpg,/b.jpg` loads photos without the picker.
        .task {
            guard model.photos.isEmpty, let paths = UserDefaults.standard.string(forKey: "demoPhotoPaths") else { return }
            await model.add(paths.split(separator: ",").compactMap { FileManager.default.contents(atPath: String($0)) })
        }
        #endif
    }
}

/// All the characters found so far, with a badge for their role.
struct CharacterGrid: View {
    var model: NewGameModel
    var size: CGFloat
    var tap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size + 24))], spacing: 12) {
            ForEach(model.cast) { member in
                Button { tap(member.id) } label: {
                    VStack(spacing: 4) {
                        if let s = model.sprite(for: member.id) {
                            PixelSprite(image: s, size: size)
                                .opacity(member.role == .skip ? 0.35 : 1)
                                .padding(6)
                                .background(Color(white: 0.2), in: .rect(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(member.role.color, lineWidth: 4))
                        }
                        Text(member.name.isEmpty ? member.role.label : member.name)
                            .font(.caption.bold()).lineLimit(1)
                        Text(member.role.label).font(.caption2).foregroundStyle(member.role.color)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(member.name.isEmpty ? "Character" : member.name), \(member.role.label)")
            }
        }
    }
}

extension Role {
    var label: String {
        switch self {
        case .hero: "Hero"
        case .baddie: "Baddie"
        case .friend: "Friend"
        case .skip: "Not playing"
        }
    }

    var color: Color {
        switch self {
        case .hero: .orange
        case .baddie: .red
        case .friend: .green
        case .skip: .gray
        }
    }

    var symbol: String {
        switch self {
        case .hero: "star.fill"
        case .baddie: "flame.fill"
        case .friend: "heart.fill"
        case .skip: "moon.zzz.fill"
        }
    }
}

// MARK: - Cast

struct CastStep: View {
    @Bindable var model: NewGameModel
    var back: (() -> Void)?
    var next: () -> Void
    @State private var editing: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Who's who?").font(.largeTitle.bold())
                Text("Tap a character to give it a name and a job. You need one hero. Baddies chase the hero. Friends help out.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                if let message = model.message {
                    Text(message).padding().background(.orange.opacity(0.15), in: .rect(cornerRadius: 12))
                }
                CharacterGrid(model: model, size: 96) { editing = $0 }
                HStack {
                    if let back { Button("Back", action: back).controlSize(.large) }
                    Button(action: next) { Text("Next: the story").font(.title2.bold()).padding(.horizontal) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(!model.hasHero)
                }
            }
            .padding()
        }
        .sheet(item: Binding(get: { editing.map { EditID(id: $0) } }, set: { editing = $0?.id })) { item in
            CharacterSheet(model: model, id: item.id)
                .presentationDetents([.medium, .large])
        }
    }

    struct EditID: Identifiable { let id: String }
}

struct CharacterSheet: View {
    @Bindable var model: NewGameModel
    let id: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let member = model.member(id)
        VStack(spacing: 18) {
            if let s = model.sprite(for: id) { PixelSprite(image: s, size: 128) }
            TextField("Name", text: member.name)
                .font(.title2).multilineTextAlignment(.center)
                .textFieldStyle(.roundedBorder).frame(maxWidth: 320)
            HStack(spacing: 10) {
                ForEach(Role.allCases, id: \.self) { role in
                    Button {
                        model.setRole(role, for: id)
                    } label: {
                        VStack {
                            Image(systemName: role.symbol).font(.title2)
                            Text(role.label).font(.caption.bold())
                        }
                        .frame(width: 76, height: 64)
                        .background(member.wrappedValue.role == role ? role.color.opacity(0.3) : Color.secondary.opacity(0.1),
                                    in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(member.wrappedValue.role == role ? role.color : .clear, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Done") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
    }
}

// MARK: - Story

struct StoryStep: View {
    @Bindable var model: NewGameModel
    var back: () -> Void
    var onSaved: (GameFile) -> Void
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        Form {
            Section("What's your game called?") {
                TextField("My Quest", text: $model.title)
            }
            Section("What does \(model.form.heroName) collect?") {
                TextField("stars", text: $model.collectible)
            }
            Section("How hard?") {
                Picker("How hard?", selection: $model.difficulty) {
                    Text("Easy").tag(Difficulty.easy)
                    Text("Medium").tag(Difficulty.normal)
                    Text("Hard").tag(Difficulty.hard)
                }
                .pickerStyle(.segmented)
            }
            Section {
                TextEditor(text: $model.story).frame(minHeight: 160)
            } header: {
                Text("Tell the story")
            } footer: {
                Text("A few sentences. Tap the microphone on the keyboard to say it out loud.")
            }
            if let error { Text(error).foregroundStyle(.red) }
            Section {
                Button {
                    Task { await save() }
                } label: {
                    HStack { Spacer(); if saving { ProgressView() } else { Text("Make my game!").bold() }; Spacer() }
                }
                .disabled(saving)
                Button("Back", action: back)
            }
        }
        .navigationTitle(model.isEditing ? "Edit game" : "Your story")
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            onSaved(try await model.save())
        } catch {
            self.error = "Couldn't save the game. Try again."
        }
    }
}

/// Shows a tiny sprite big and crisp (no smoothing).
struct PixelSprite: View {
    let image: RGBAImage
    let size: CGFloat

    var body: some View {
        if let cg = image.cgImage {
            Image(decorative: cg, scale: 1).interpolation(.none).resizable().frame(width: size, height: size)
        } else {
            Color.gray.frame(width: size, height: size)
        }
    }
}
