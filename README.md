# Pocket Quest

Kids photograph their own toys and turn them into a little game that stars those toys.

* **iOS first**, then web, then Android. Each is built natively, with no cross-platform framework.
* **Everything runs on the device.** No accounts, no cloud AI, no tracking.
* The plan and the reasons behind it are in the [requirements and architecture doc](https://claude.ai/artifact/8XjjnosaX1Lr9PuVSVzLQN).

## Layout

| Folder | What's in it |
| --- | --- |
| [`spec/`](spec/) | The shared contract: level generator, art pipeline, game file format, and test vectors every platform must match. |
| [`ios/`](ios/) | The iPhone and iPad app (Swift, SwiftUI, Vision, SpriteKit). |
| [`ios/PocketQuestKit/`](ios/PocketQuestKit/) | Platform-independent Swift logic (levels, sprites). Tests run on macOS and Linux. |
| [`spikes/web-prototype/`](spikes/web-prototype/) | The first throwaway web test. It's the reference implementation that generates the spec's test vectors, and a starting point for the web app later. |

## iOS

Needs Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd ios
xcodegen                     # generates PocketQuest.xcodeproj from project.yml
open PocketQuest.xcodeproj   # run on an iPhone simulator or a device
```

Finding toys uses Vision subject lifting, which only runs on a real iPhone or iPad (the simulator fails with Vision error 9). Run on a device, or check the art pipeline on the Mac with `ios/Tools/sprite-preview.sh out-dir photo.jpg`.

Tests for the shared logic:

```sh
cd ios/PocketQuestKit && swift test
```

## Status

Milestone 1 (in progress): pick a photo, Vision cuts out each toy, tap your hero, see the generated game art.
