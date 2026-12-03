# The Dark Mod for iPhone

The Dark Mod uses its own LiveContainer guest and bundle ID, `org.arjuk7.thedarkmod.ios`. The app targets iOS 17 and later.

## Game data

Install the device IPA as a new guest. Open it and choose the folder containing the original Dark Mod 2.14 `tdm_*.pk4` files and the `fms` folder. The importer copies base and mission archives into that guest. You can also copy the installation into the guest’s `Documents/darkmod` folder. The Training Mission belongs at `fms/training_mission/training_mission.pk4` under that folder. Select it in the game’s mission menu.

[Official game download](https://www.thedarkmod.com/downloads/)

## Touch controls

| Action | Gesture |
| --- | --- |
| Move and look | Drag on the left to move. Drag on the right to turn. |
| Attack and aim | Hold the equipped weapon glyph. Drag that same finger to adjust aim, then release. |
| Interact | Tap or hold the hand or context glyph. It changes near doors, locks, books and items. |
| Jump or mantle | Tap the step glyph to jump. Hold it to attempt a mantle. |
| Select a weapon or item | Drag from its glyph toward an entry on the wheel. Release to select. Tap the item glyph to use the selected item. |
| Lean | Double-tap an upper-corner lean glyph. Double-tap it again to straighten. |
| Change stance | Swipe down anywhere inside the wide lower-right rectangle to crouch. Start a new swipe upward inside the rectangle to stand. |

## Source and verification

The build pins the mobile Dark Mod engine and shader sources in `scripts/prepare.sh`. The iPhone target applies `engine.patch` and links UIKit, OpenGL ES and OpenAL. The gesture recognizer, layout and glyphs come directly from the Thief II Build 66 files in this branch.

The device job packages the arm64 IPA and verifies its bundle ID, Mach-O platform, signature, shader archive and glyphs. The simulator job exercises the official Training Mission and saves its control results, engine output and a screenshot for inspection. Each job has its own result in GitHub Actions.

[Mobile renderer source](https://github.com/glKarin/com.n0n3m4.diii4a/tree/4a14e1ab186160394ed37dc8c204104bc725b218/Q3E/src/main/jni/darkmod) · [Upstream Dark Mod source mirror](https://github.com/stgatilov/darkmod_src)
