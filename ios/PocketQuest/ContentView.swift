import PhotosUI
import PocketQuestKit
import SwiftUI

/// Milestone 1: photo → find the toys → tap your hero → see the game art.
struct ContentView: View {
    enum Step {
        case photo
        case working
        case pickHero(ToyFinder.Result)
    }

    @State private var step = Step.photo
    @State private var pickerItem: PhotosPickerItem?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .photo, .working:
                    PhotoStep(pickerItem: $pickerItem, isWorking: isWorking, message: message)
                case .pickHero(let result):
                    HeroStep(result: result) { step = .photo; pickerItem = nil }
                }
            }
            .navigationTitle("Pocket Quest")
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        #if DEBUG
        // For simulator checks: `-demoPhotoPath /path/in/app/container.jpg` skips the picker.
        .task {
            if let path = UserDefaults.standard.string(forKey: "demoPhotoPath"),
               let data = FileManager.default.contents(atPath: path) {
                await analyse(data)
            }
        }
        #endif
    }

    private var isWorking: Bool {
        if case .working = step { return true }
        return false
    }

    private func load(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            message = "That photo didn't work. Try another one."
            return
        }
        await analyse(data)
    }

    private func analyse(_ data: Data) async {
        step = .working
        message = nil
        do {
            guard let image = UIImage(data: data)?.uprightCGImage else { throw ToyFinder.Failure.unreadablePhoto }
            let result = try await Task.detached(priority: .userInitiated) { try ToyFinder.find(in: image) }.value
            step = .pickHero(result)
        } catch ToyFinder.Failure.needsRealDevice {
            message = "Finding toys needs a real iPhone or iPad. The simulator can't run it."
            step = .photo
        } catch ToyFinder.Failure.noToys {
            message = "I couldn't spot any toys in that one. Try a photo with the toys side by side."
            step = .photo
        } catch {
            message = "That photo didn't work. Try another one."
            step = .photo
        }
    }
}

struct PhotoStep: View {
    @Binding var pickerItem: PhotosPickerItem?
    var isWorking: Bool
    var message: String?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Show me your toys!").font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text("Put them side by side on a table, then pick a photo.")
                .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let message {
                Text(message).padding().background(.orange.opacity(0.15), in: .rect(cornerRadius: 12))
            }
            if isWorking {
                ProgressView("Looking for your toys…").controlSize(.large)
            } else {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Pick a photo", systemImage: "photo.on.rectangle").font(.title2.bold()).padding(.horizontal, 12)
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            Spacer()
        }
        .padding()
    }
}

struct HeroStep: View {
    let result: ToyFinder.Result
    var startOver: () -> Void
    @State private var heroIndex = 0
    @State private var toySprites: [RGBAImage] = []
    @State private var sheet: SpriteSheet?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text(result.toys.count == 1 ? "Here is your hero!" : "Tap your hero")
                    .font(.largeTitle.bold())
                Text(result.toys.count == 1
                     ? "I found one toy. Its twin will be the baddie."
                     : "I found \(result.toys.count) toys. The one you tap is the hero. The others are the baddies.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 16) {
                    ForEach(toySprites.indices, id: \.self) { i in
                        Button { heroIndex = i } label: {
                            PixelSprite(image: toySprites[i], size: 128)
                                .padding(8)
                                .background(Color(white: 0.2), in: .rect(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20)
                                    .stroke(i == heroIndex ? Color.orange : .clear, lineWidth: 5))
                        }
                        .accessibilityLabel("Toy \(i + 1)\(i == heroIndex ? ", hero" : "")")
                    }
                }
                if toySprites.isEmpty { ProgressView("Making your sprites…") }

                if let sheet {
                    Text("Your game art").font(.title2.bold()).padding(.top)
                    HStack(spacing: 12) {
                        ForEach(SpriteName.allCases, id: \.self) { name in
                            VStack {
                                PixelSprite(image: sheet[name]!, size: 48)
                                Text(name.rawValue.capitalized).font(.caption)
                            }
                        }
                    }
                }
                Button("Use a different photo", action: startOver).padding(.top)
            }
            .padding()
        }
        .task {
            let r = result
            toySprites = await Task.detached {
                let balanced = whiteBalanced(photo: r.photo, toys: r.toys)
                return r.toys.map { toySprite(photo: balanced, toy: $0) }
            }.value
        }
        .task(id: heroIndex) {
            let r = result, hero = heroIndex
            sheet = await Task.detached { buildSpriteSheet(photo: r.photo, toys: r.toys, heroIndex: hero) }.value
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
