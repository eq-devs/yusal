# State machines

Every place in the app and in yusal-api where something moves through a set of states. **Explicit** machines have a typed list of states and the events that move between them, and refuse anything else. **Implicit** ones are booleans, strings or ad-hoc `if`s that together behave like a machine.

For people and agents alike: to know what can happen to a record now, read its machine, not the screen code.

## Explicit

### Voice

- `VoicePhase` (`lib/voice/session.dart`): idle → thinking ⇄ acting → done | failed, at most `maxSteps` acting rounds. A sentence said while busy stops the running one and runs next.
- The orb's microphone, `_Mic` in `lib/features/voice/widgets/voice_bar.dart`: off → listening → transcribing → off (tapping the pill while listening goes straight to off). One enum, so it cannot be listening and transcribing at once.
- `_Mood` (the orb's colours) is derived from the two above and never stored.
- Gateway dialog (yusal-api `internal/gateway/dialog.go`): the house brief gathers size, floors and bedrooms; `design.plan_house` and `design.create_house` are refused until they are known, the user said to decide, or `MaxQuestions` (4) questions were asked. State is the brief and the question count, derived by `missing()`.

### Other

- Editor tool, `EditorTool` in `lib/features/editor/page.dart`: the one thing a press on the plan does (browse, drawWall, selectWall, editWall, split, box, resize, placeOpening, placeFurniture, placeUtility, measure, and the advanced wall, opening, grid, room). Browse is the rest state; `browse` is derived from it, not stored. Every way out of a tool (Esc on a tool, the browse button, another tab, another floor, a new tool) goes through `resetInteraction()`, which clears the gesture, its preview, the selection and the tool's mode together. The voice context's `summary` says `tool: <name>` while any other tool is in hand.
- What a finger is doing with the wall tools, `WallGesture` (tap, pan, draw, edit, opening, held, fromWall), decided on press and refined as it moves (`lib/features/editor/tools/pointer.dart`); which handle it holds, `WallGrip` (start, middle, end) and `FurnitureGrip` (move, resize, rotate). Esc cancels a gesture first, then the selection, then the tool.
- Editor save status, `_SaveStatus` in `lib/features/editor/page.dart`: saved | indexPending | unsaved | failed (retries every 5 s). An edit makes it unsaved.
- `BackupState` (none, inSync, localNewer, cloudNewer, diverged), derived by comparing a design with its backup.
- Posts (`published` ⇄ `hidden`), accounts (`active`, `blocked`, `deleted`): two- or three-state flags whose rules live in their services.

## Still implicit, on purpose

1. **Sign-in page** (`login_page.dart`, `codeSent`): two steps, one flag; an enum would add nothing.
2. **HTTP read retries** (`http_backend.dart`): an attempt counter over a backoff list.

Checked and left as they are: none of these has a state that can't be told apart or a combination that shouldn't exist.
