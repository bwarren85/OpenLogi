# Phase 14.3: whose resolution the preview opens at

2 Jan 2027, from `d51ac981`, the commit reviewed; nothing had been added since. Swift app, tests and documents only. The desk checklist stays in `phase-14-2.md`, and there's no other.

## The findings, checked against the code

| Finding | Verdict |
|---|---|
| A (P2): another camera can start at the last one's resolution | **Confirmed.** `connectionChanged()` returned whatever was last saved, for any camera, and `setCamera` started the preview with it before the settings had been read. The same gap showed without a second camera: on a fresh launch the preview could start at 720p although 4K was saved |
| B (P2): a failed or abandoned pick can stay | **Confirmed.** With nothing known to be saved, `failed()` and `connectionChanged()` returned nothing, so nobody cleared the preview's own copy. The test `withNothingKnownAPickIsKept` required it |

## What changed (`dde35237`)

- **`PreviewPreference`** keeps what's saved under the camera's capture id, and the latest pick with the camera it was for. It answers with one thing, what to open at: a resolution, the usual one, or "not known yet". Not known, known to have none, and picked but not yet saved are three different states.
- **`PreviewRequest`** holds a start while that isn't known, and `CameraPreview` makes it once it is. A preview that's running is never restarted for it.
- **`CameraModel`** ends the wait when the camera answers, when the read fails, or after two seconds. It then opens at the usual resolution, 720p, if the camera is free.
- **`AgentModel`** passes it on.

What follows from it:

- The Brio back from the KVM under the same id opens at once, as before.
- A first launch, another camera, or the Brio on another port waits for its settings. So does a camera back before the save of a pick has answered.
- A pick is never held, and is still the only thing that may change another app's format.
- A save counts for the camera it was made to, even if it ends while that camera is away, and for no other.

The capture id goes with the USB port and isn't the camera's identity. It decides only whether to wait: the settings are read either way.

## Results

- `scripts/test-app.sh`: **548 tests in 60 suites passed** (536 in 60 before). One run on the way failed: `aPickLostWithTheCameraIsForgotten` expected the saved resolution the moment the camera left, which is now rightly "not known yet" until the waiting save has answered. It now checks each start instead.
- Debug build of the MXBar scheme: succeeded.
- No view file changed. `git diff --check` is clean. Nothing under `crates/`, `Cargo.toml` or `Cargo.lock`; no TOML in Swift; no AI attribution.
- Nothing was installed or launched, and no device was touched.

### Tests

The tests write down every start the preview makes: its resolution, and whether it set the camera's format. They use the app's own `PreviewRequest`, `CameraModel` and `PreviewStart` on a stand-in camera. `CameraPreview` and `AgentModel` can't be in the test target, so the few lines that join them are repeated in the test, not run.

Corrected: `anotherCameraBringsItsOwn` (with the read held, with and without a gap), `withNothingKnownAPickIsKept` (now two tests, that it's forgotten), `aPickSavedAsTheCameraWentIsKept` and the older-read tests (each start, and not only the end).

Each defect was put back alone, in a copy of the project, and the whole suite run. All were caught; the last only after its two tests were made to look before the save had finished.

| Defect | Tests that failed |
|---|---|
| Another camera keeps the last one's resolution | `anotherCameraBringsItsOwn`, `aSaveForTheCameraBeforeSaysNothingOfThisOne`, `theSameCameraUnderAnotherIDOpensAtWhatIsSaved` |
| A start isn't held for the settings | thirteen, `anotherCameraBringsItsOwn` among them |
| No limit to the wait | `aCameraThatIsSlowToSayOpensAtTheUsual` |
| A failed read leaves it waiting | `aCameraThatCannotBeReadOpensAtTheUsual`, `withNothingKnownAFailedPickIsForgotten` |
| A returning camera always waits | `aCameraThatComesBackOpensAtOnce` and three more |
| A held start outlives the preview | `aHeldStartGoesWithThePreview` |
| A failed pick stays | `withNothingKnownAFailedPickIsForgotten` and three more |
| An abandoned pick stays | `withNothingKnownAPickLostWithTheCameraIsForgotten` and two more |
| A save for another camera counts | `aSaveCountsOnlyForItsOwnCamera` |
| A save that ends while the camera is away is lost | `aPickSavedAsTheCameraWentIsKept`, `aCameraBackBeforeTheSaveAnswersWaitsForIt` |
| A camera back before the save answers doesn't wait | `aCameraBackBeforeTheSaveAnswersWaitsForIt` |
| An earlier failure ends a later pick | `aFailedPickThenOneThatIsSaved`, `eachOfTwoPicksAnswersForItself` |
| A pick's permission outlives its start | `aPickCountsForOneStart`, `tryingAgainAfterARefusedPickSetsNothing` and two more |
| An older read replaces a pick | `aReadFromBeforeAPickDoesNotUndoIt`, `theLastOfSeveralPicksStands` |

## Limits

- **Two identical cameras swapped on the same USB port** may not be told apart: see the correction in `phase-14-2.md`. Accepted, as there's one Brio.
- **Settings that take more than two seconds** leave that preview at 720p until it next starts. It isn't changed while it runs.
- The other limits in `phase-14-2.md` stand.

## Recommendation

**Ready for hardware acceptance.** No known fault in the code blocks the merge. Merge once the thirteen checks in `phase-14-2.md` pass; not before.
