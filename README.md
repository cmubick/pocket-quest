# Pocket Quest

Kids photograph things they made or love (drawings, toys, pets, people) and turn them into a little game that stars them.

* **iOS first**, then web, then Android. Each is built natively, with no cross-platform framework.
* **Everything runs on the device.** No accounts, no cloud AI, no tracking.
* The plan and the reasons behind it are in the [requirements and architecture doc](https://claude.ai/artifact/8XjjnosaX1Lr9PuVSVzLQN).

## Layout

| Folder | What's in it |
| --- | --- |
| [`spec/`](spec/) | The shared contract: level generator, art pipeline, game file format, and test vectors every platform must match. |
| [`ios/`](ios/) | The iPhone and iPad app (Swift, SwiftUI, Vision, SpriteKit). |
| [`ios/PocketQuestKit/`](ios/PocketQuestKit/) | Platform-independent Swift logic (levels, sprites, cut-out for drawings, game rules, save files). Tests run on macOS and Linux. |
| [`spikes/web-prototype/`](spikes/web-prototype/) | The first throwaway web test. It's the reference implementation that generates the spec's test vectors, and a starting point for the web app later. |

## iOS

Needs Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd ios
xcodegen                     # generates PocketQuest.xcodeproj from project.yml
open PocketQuest.xcodeproj   # run on an iPhone simulator or a device
```

To run on your own device, set your signing team once: copy `ios/Local.xcconfig.example` to `ios/Local.xcconfig` and put your team ID in it. That file is git-ignored and survives `xcodegen`, so you don't have to pick the team in Xcode again.

Finding characters uses Vision subject lifting and person masks. These only run on a real iPhone or iPad. In the simulator the app falls back to the built-in segmenter, which suits drawings and plain backgrounds. Check the Vision path on a Mac with `ios/Tools/sprite-preview.sh out-dir photo.jpg`. In debug builds, the launch argument `-demoPhotoPaths /a.jpg,/b.jpg` loads photos without the picker.

Tests for the shared logic:

```sh
cd ios/PocketQuestKit && swift test
```

## Status

* Milestone 1 (done): pick a photo, cut out each character, see the generated game art.
* Milestone 2 (in progress): several photos make one cast. Give each character a role (hero, baddie, friend), write the story, play the SpriteKit game, and keep games on a shelf.
