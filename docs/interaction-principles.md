# Interaction principles: what the app uses, what was added, and what it leaves out

The owner's list of principles (given 2026-12-24, thirteen groups), checked against the code. A
principle is taken up where a person would feel its absence; the product and design rules in
`CLAUDE.md` win where the two disagree. The list of visual effects is in `design-effects.md`.

In the tables, **In** was already in the app, **Added** came in on 2026-12-24, **Part** holds in
some places and not in others, and **Out** is left out, with the reason. Paths are under
`lib/features/` unless they say otherwise.

## Added on 2026-12-24

| Principle | Before | Now | Where |
| --- | --- | --- | --- |
| Forgiving input (宽容输入) | A price typed as `1,200` was saved as 1 and a budget typed as `1,5` as 15. A sheet closed on text it could not read as if it had taken it. | Money has one reader: grouped digits, a comma or a dot for the decimal part, the currency left on, full-width digits, `30 млн`, `500 тыс`, `120万`, `50k`. Text that is not a figure stays in the field with "Enter a number" under it. | `parseAmount` in `editor/engine/core/number_input.dart`; `promptText` in `editor/widgets/editor_kit.dart` |
| Anti-flicker loading delay (防闪烁加载延迟) | A skeleton, or a button's spinner, flashed before an answer that came at once. | A wait under 150 ms is not marked; after that the mark comes up gradually. The three pages that still waited with a bare spinner show an outline. | `Motion.patience` and rule 12 in `shared/motion/motion_tokens.dart`; `Skeleton`, `BusyButton` |
| Zero-result rescue (零结果救援), state kept (状态持久化) | "No houses found", and nothing else. The district chosen was forgotten when the app closed. | One tap widens the search: every district first, then the words cleared. The district is kept on the phone and Discover opens on it. | `home/page.dart`; `UiPrefs.load` and `peek` in `lib/service/storage/ui_prefs.dart` |
| Undo over confirm (撤销优于确认), nothing lost on return (任务恢复延迟) | "Delete this comment? It can't be brought back." A comment typed and not sent was lost when its sheet closed. | The comment leaves at once with Undo beside the message; the server is told only when that chance has passed. An unsent comment is still there when the sheet opens again. | `home/widgets/critiques.dart`; `CommentPages.take` and `putBack` in `home/state/post.dart`; `onPassed` in `shared/ui/toast.dart` |
| Deliberate friction (刻意摩擦) | The yes of "Delete account?" stood where the finger already was: the second tap of a double tap could answer it. | That one yes is held for 1.2 s while it fills; let go early and nothing happens. A screen reader or a keyboard activates it as any button. | `HoldButton` and `confirmFrom(hold: true)` in `shared/motion/morph_confirm.dart`; `me/pages/settings.dart` |
| Minimum touch target (最小触控目标), hit-area extension (热区扩展) | Reply, the mark in a comment's corner, "Read more", "Start from this", the plan or model switch and Discover's name were pressed in 38 to 40 pt. | Each looks as it did and is pressed in 44 pt or more. A control can reach over its neighbour without moving it. | `Reach` and `ThumbRow.inset` in `shared/motion/touch.dart`; `Segments` in `shared/ui/components.dart`; the exam `test/platform/tap_targets_test.dart` |
| Orphan suppression (孤字抑制) | A two-line title left one word, or one character, alone on its last line. | A few centred lines are wrapped evenly, in the room they already had. | `Balanced` in `shared/ui/balanced.dart`, on `EmptyState`, the question that grows out of a button, and a page that could not load |

Found on the way and fixed: an empty page whose title fits on one line stood against the left edge
(the signed-out notices, My appeals, the closed admin console). `LESSONS.md` has the line.

Apple's Human Interface Guidelines, by page and heading, for the screens that changed:

- Loading › Best practices, "Show something as soon as possible"; Loading › Showing progress
  speaks of a wait of "more than a moment or two". A wait shorter than that is not a wait to mark.
- Searching › Best practices, "Provide suggestions to make searching easier".
- Alerts › Best practices, "Avoid displaying alerts for common, undoable actions, even when
  they're destructive"; Alerts › Buttons, "If there's a destructive action, include a Cancel
  button".
- Entering data › Best practices, "Dynamically validate field values".
- Accessibility › Mobility, "Offer sufficiently sized controls" (44x44 pt); Buttons › Best
  practices, "a button needs a hit region of at least 44x44 pt".
- The guidelines have no line on a word left alone at the end of a title. That one is a
  typesetter's habit.

## The list, group by group

### 1. Feel and precision (操作手感与交互精度)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Touch slop (触摸容差) | In | A door or a window on the plan is caught within 14 px of the finger at any zoom (`openingAt` in `editor/page.dart`); a press that slides further than the system's slop is no longer a press (`Pressable`). |
| Hysteresis (滞回机制) | In | A wall's snap holds until the finger is 1.5 times its radius away, and its direction until the other axis is 1.5 times larger: `snapWallEnd` in `editor/util/wall_snap.dart`. |
| Input buffering (输入缓冲) | Out | Nothing is queued. Motion here can be interrupted, so a tap is not lost to an animation, and a busy button ignores a second tap on purpose so nothing is sent twice. |
| Gesture disambiguation (手势消歧) | In | A card tells a tap from a hold and from the start of a scroll (`Pressable` waits a moment before it answers, `Peekable` takes the hold); on the plan one finger uses the tool in hand and two always pan and zoom (`editor/tools/pointer.dart`). |
| Pointer capture (指针捕获) | In | Flutter's own: a drag keeps its finger once it has won it, wherever the finger goes. |
| Pointer cancel (指针取消) | In | A press is taken back by sliding off before letting go (`Pressable`, `HoldButton`, every button); a touch the system takes away ends the drag or the stroke cleanly (`Accordion`, `planPointerCancel`). |
| Haptics (触觉反馈) | In | One name per meaning (tick, tap, thud, snap, success, warn, error): `lib/service/haptics/haptic.dart`. |
| Inertial scrolling (惯性滚动) | In | Flutter's scrolling, with `AccordionPhysics` at the ends. |
| Scroll snap (滚动吸附) | In | My home's houses and Discover's picks: `AccordionPage`. |
| Rubber banding (橡皮筋效应) | In | Lists fold open at their ends: `Accordion`. |
| Hover intent (悬停意图), safe triangle (安全三角) | Out | Both are for menus that open under a mouse. No menu here opens on hover. |
| Hit-area extension (热区扩展) | Added | `Reach`. |
| Magnetic detents (磁吸档位) | In | A wall's end snaps to a join, then an alignment, then a 100 mm grid, with its own haptic; the design tool's sheet rests at set heights (`DockDetent`). |
| Axis lock (轴向锁定) | In | A wall being drawn keeps its direction (see hysteresis). A sideways pull on a row (`SwipeActions`) or a pager does not scroll the list, nor the other way round: Flutter gives a drag to one axis. |
| Scroll chaining contained (滚动穿透遏制) | In | A sheet takes the drag first and its content scrolls only once the sheet is as tall as it goes (`SheetScrollController`). Flutter does not hand a scroll that has reached its end to the page behind. |

### 2. Speed and motion (响应速度与动效)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Perceived latency (感知延迟) | In | Outlines in the shape of what is coming; the last answer stays on screen while the new one loads (`Live`). |
| Frame pacing (帧间隔稳定性) | Part | The design engine measures its own work under fixed names against a baseline (`docs/PERFORMANCE.md`, `docs/perf`). The platform pages have no such measure. |
| Spring animation (弹簧动画) | In | `Motion.spring`, `cardRelease`, `popSpring`, `settle` in `shared/motion/motion_tokens.dart`. |
| Interruptible animation (可中断动画), velocity continuity (速度连续性) | In | A spring caught mid-way takes its new target from where it is (`Stagger`); a sheet that is let go settles from the speed it was thrown at (`SheetScrollController.onEnd`). |
| Object constancy (对象恒常性) | In | What moves is seen to be the same thing before and after: `Flip` (My houses, Discover's search), `HeroSource` and `HeroTarget`. |
| Spatial continuity (空间连续性) | In | A question grows out of the button pressed (`confirmFrom`); a design opens out of its card (`ZoomPageRoute`). The owner's rule. |
| Optimistic update (乐观更新) | In | A like (`OptimisticLike`), and now a deleted comment. |
| Progressive rendering (渐进式渲染) | In | The outline first, then the rows one after another (`Skeleton`, `Stagger`); pictures are taken once cards rest. |
| Doherty threshold (多尔蒂阈值) | In | A press is drawn in 100 ms (`Motion.press`) and a move takes 160 to 420 ms. Only work that waits on the network is ever marked. |
| FLIP (FLIP 动画) | In | `Flip` in `shared/motion/reveal.dart`. |
| Shared element transition (共享元素转场) | In | A house's card to its page; a design's card to the design tool. |
| Speculative preloading (投机性预加载) | In | The design and the author of a house are asked for the moment its card is tapped, before the page itself asks: `prefetchHouse` in `home/state/post.dart`. |
| Anti-flicker loading delay (防闪烁加载延迟) | Added | `Motion.patience`. |

### 3. State and continuity (状态管理与体验连续性)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Scroll anchoring (滚动锚定) | Part | Lists grow at their end (the next page of houses or comments), so what is being read stays where it is. A list that reloads while it is being read has not been checked. |
| Scroll position restored (滚动位置恢复) | In | Back from a house, the list is where it was left: the page underneath stays alive, and so do the tabs (`MotionIndexedStack` in `shell/page.dart`). The groups of the notices and the cost pages keep their place too (`PageStorageKey`). |
| State kept (状态持久化) | In, added to | Designs, settings, the choice of list or grid and now Discover's district are on the phone (`ProjectStore`, `UiPrefs`). Discover's sort order is not kept. |
| State restored (状态恢复) | Part | The design tool opens the design last open (`reopenLast` in `editor/pages/home.dart`). The pages that were open are not rebuilt after the system ends the app. |
| Focus management (焦点管理) | In | A sheet that asks for text opens with the cursor in its field: renaming, a wall's length, the command palette, `promptText`. |
| Resumption lag (任务恢复延迟) | Added | An unsent comment is kept. |
| Focus trap (焦点陷阱), focus return (焦点归还) | In | Flutter's own: each route is its own focus scope, so focus stays inside an open sheet or question and goes back to the page when it closes. |
| Roving tabindex (漫游索引) | Out | For tool bars worked from a keyboard. The app is used by touch. |
| URL as the source of truth (URL 状态真源) | Part | A link opens its page, signed in or not (`linkDestination`, `lib/app.dart`). Filters and tabs are not written into a link. |

### 4. Architecture and reliability (软件架构与可靠性)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Graceful degradation (优雅降级) | In | A part that fails to draw is replaced by a small notice, not the whole page (`FailedPart`); a reload that fails leaves what was on screen (`Live`); storage that cannot open is an empty cache (`LocalCache`). |
| Progressive enhancement (渐进增强) | In | A mouse gets hover effects and a wide screen a side rail; touch misses nothing (`shared/motion/pointer.dart`). |
| Local-first (本地优先) | In | Designs live on the phone (`ProjectStore`); backing them up to the account is a choice. |
| Offline-first (离线优先) | Part | The design tool works offline. The community needs the network and says so, with a way to try again; my own published houses and Discover show from the last answer (`LocalCache`), pictures from the device (`PictureCache`). |
| Idempotency (幂等性) | In | Every signed-in write carries an `Idempotency-Key` that stays the same across its retries (`lib/service/api/api_client.dart`). |
| Race conditions (竞态条件) | In | An answer to a question no longer being asked is dropped (`_generation` in `home/state/post.dart`); signing in as someone else clears the page until their own data is in (`Live`). |
| Eventual consistency (最终一致性) | In | A page reloads when the backend reports a change, once the burst settles and only while it is on top (`Live`); a like shown early goes back if the call fails and follows the server once the page reloads (`OptimisticLike`). |
| Finite state machines (有限状态机) | In | Requests, quotes and cooperation: `docs/STATE_MACHINES.md` and `state_machines.json`, shared with the API. |
| CRDT (CRDT 协同) | Out | A design has one author and is changed on one phone at a time. There is nothing to merge. |
| Single source of truth (单一数据源) | In | A rule of `CLAUDE.md`: contracts are copies checked by tests, constants live in `lib/constant/`. |
| Stale-while-revalidate (过期重验证) | In | `Live` keeps the last answer on screen while the new one loads, and if it fails. |
| Virtualised rendering (虚拟化渲染) | Part | Discover's grid, My designs and the command palette build only what is on screen. Short lists (the notices, a page of comments) are built whole. |

### 5. People and thinking (人机交互与认知)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Direct manipulation (直接操纵) | In | Walls, doors, windows and furniture are moved on the plan by the finger; my designs are put in order by dragging. |
| Natural mapping (自然映射) | In | Two fingers pan and zoom the plan; a sheet follows the drag that holds it. |
| Affordance (可供性), signifier (意符) | In | A held card lifts before its actions show (`Peekable`); a pressed control takes a tint from under the finger (`PressTint`); the tool in hand is marked in the dock. |
| Gulf of execution (执行鸿沟) | In | A new designer starts from example houses, not an empty sheet (`_FirstDesign` in `projects/page.dart`); anything can be asked for by name (the command palette, the assistant). |
| Gulf of evaluation (评估鸿沟) | In | The total cost is always in sight above the house, and what the last change came to shows beside undo for a moment (`editor/widgets/cost_panel.dart`). |
| Mode errors (模式错误) | In | Two fingers pan and zoom whatever the tool, and the tool in hand is marked. |
| Cognitive offloading (认知卸载) | In | Lengths, areas and costs are worked out and shown. Nobody adds up. |
| Viscosity (认知黏滞性) | In | Every design change can be undone; a wall's length can be typed; a design is renamed where its name is. |
| Premature commitment (过早承诺) | In | A design is private until it is published, and a published house can be hidden again. |
| Mental model (心智模型) | In | The plan is the paper plan; the house is the unit everywhere: My houses, Discover, a house's page. |
| Hick's law (希克定律) | In | Few choices at a time: second-level actions sit under "More" and in a held card's menu. |
| Tesler's law (泰斯勒定律) | In | The owner's rule: the complexity stays below. Snapping, costing and now the reading of typed figures are the app's work. |
| Jakob's law (雅各布定律) | In | A tab bar, back, sheets, swipe actions and touch-and-hold work as they do in the apps people already use. |

### 6. Information and finding the way (信息架构与导航)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Information scent (信息气味) | In | A house's card says what is behind it: the picture, the name, floors and rooms, the estimate, whether it asks for feedback and how often it was used as a base (`home/widgets/house_card.dart`). |
| Information foraging (信息觅食) | In | Discover: picks at the top, tags, a search that answers as you type. |
| Progressive disclosure (渐进式披露) | In | Professional pages, "More" menus, folded findings. |
| Faceted navigation (分面导航) | In | Discover narrows by district, tag, sort order, open to builders and asking for feedback, together. |
| Semantic distance (语义距离) | In | The copy rules: the words on screen are the user's (house, room, wall) and say the result. |
| Command palette (命令面板) | In | `shell/command_palette.dart`. |
| Wayfinding (寻路定位) | In | The tab bar marks where you are; a page says what it is in its title and goes back the way it came. |
| Zero-result rescue (零结果救援) | Added | Discover. A search that mends a typo or offers near matches needs the API. |

### 7. Seeing and attention (视觉感知与注意力)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Change blindness (变化盲视) | In | A number that changes rolls (`RollingNumber`), a card that moves is seen moving (`Flip`), a change to the cost is named beside undo. |
| Inattentional blindness (无意视盲) | In | The answer to a press appears where the finger is: the tint, the question that grows out of the button, the message with its Undo. |
| Attention capture (注意力捕获) | In | Motion rule 4: one thing performs at a time. The impact frame plays once, when a room closes. |
| Salience (凸显效应), isolation effect (孤立效应) | In | One accent colour, kept for the action a page is for; the assistant's button is the one thing that floats. |
| Figure and ground (图底关系) | In | Glass bars over the page; a sheet or a question dims what is behind it. |
| Visual weight (视觉重量), rhythm (视觉节奏) | In | Sizes, spaces and radii come from one scale (`YFont`, `YSpace`, `YRadius`); a test refuses literal ones on the platform pages (`test/platform/design_system_test.dart`). |
| Perceptual uniformity (感知均匀性) | Out | See OKLCH in group 9. |
| Gestalt (格式塔原则) | In | Things are grouped by space and alignment before boxes: the owner's rule against cards inside cards. |
| Banner blindness (旗帜盲区) | In | No banners or slogans on working screens (the owner's rule), so there is nothing to learn to skip. |

### 8. The hand (人体工学)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Fitts's law (菲茨定律) | In, added to | Main buttons are 48 high, and nothing tappable on the main pages is under 44 now. |
| Steering law (导引定律) | In | No nested menus to steer through: a menu is a short list or a sheet, and a swipe action is a straight pull. |
| Infinite edges (无限边缘) | Out | A mouse stops at the screen's edge. A finger has no such edge. |
| Thumb zone (拇指热区) | Part | The tab bar, the assistant's button, sheets, messages and the design tool's dock are at the bottom. Some actions are still in top bars. |
| Minimum touch target (最小触控目标) | Added | The exam walks the main pages. The design tool's top bar keeps the two targets the exam allows: see the end. |
| Two hands, two jobs (双手非对称分工) | Part | On the plan two fingers always pan and zoom, so one hand can frame while the other draws. Nothing else is built for two hands. |

### 9. Craft and type (视觉工艺与字体排版)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Optical alignment (光学对齐) | Part | Reply now starts exactly under the comment's words (it was 1 to 2 px to the right). Not checked glyph by glyph elsewhere. |
| Optical centring (光学居中) | Out | Not checked: a pass for the owner's eye, icon by icon. |
| Optical size (光学尺寸) | In | Headlines are set in Inter Display, text in Inter (`fontDisplay` in `lib/constant/tokens.dart`). |
| Overshoot (字形超调) | In | The typeface's own drawing. Nothing for the app to do. |
| Baseline alignment (基线对齐) | Part | The intro's moving headline sits on one baseline (`me/pages/intro/kinetic.dart`). A figure beside its unit elsewhere has not been checked. |
| Tabular figures (等宽数字) | In | Money, sizes and counts: `YText.tabular` in `lib/constant/theme.dart`, the cost pages. |
| Kerning (字偶间距) | In | The font's own, left on. |
| Hanging punctuation (标点悬挂) | Out | Flutter's text layout has no setting for it. |
| Concentric corners (同心圆角) | Part | The radii come from one scale (8, 12, 20, 24). Whether each nested pair is concentric has not been checked. |
| Superellipse corners (超椭圆圆角) | Out for now | This Flutter can draw them (`RoundedSuperellipseBorder`). It changes the corner of every card, sheet and button and rewrites every page picture: the owner's eye first. |
| OKLCH (OKLCH 色空间) | Out | The palette is the brand's, given in sRGB. Working it out again in OKLCH is a design decision, not a fix. |
| Simultaneous contrast (同时对比) | Part | Text and fill colours are tested for a contrast of 4.5 on each surface they sit on (`test/platform/ux_round_test.dart`). How a colour reads beside another is not. |
| Orphan suppression (孤字抑制) | Added | `Balanced`. Not on the intro's headlines or on system dialogs. |

### 10. Accessibility (无障碍与包容性设计)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Dynamic type (动态字号) | In | Pages are tested at larger type (the intro, the costs, messages); a name too long for its card moves (`Marquee`). |
| Situational limits (情境性能力受限) | In | One hand, on a building site: the assistant does by voice what a tap does, and haptics confirm without a look. |
| Reduce motion (减弱动态效果) | In | Motion rule 6: no offsets, no scale, no shared-element moves (`Motion.reduced`). |
| Visible keyboard focus (键盘焦点可见) | Part | A focused field has an ink ring (`lib/constant/theme.dart`). Buttons keep Material's own focus highlight, not designed further. |
| Not by colour alone (非纯色编码) | In | A status is a word in a pill (`StatusPill`); an error is a sentence under its field; a like is a filled heart and a count. |
| Mirrored layout (镜像布局) | Part | Text that grows is looked after: every page of the design tool is opened in Russian at phone width (`test/ru_coverage_test.dart`), and a question's two buttons stack when their words do not fit side by side. The six languages are all written left to right, so nothing is mirrored; new pieces take directional insets (`Reach`). |

### 11. Working with the assistant (AI 交互设计)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Mixed initiative (混合主动性交互) | In | The assistant acts when asked, and asks back when a name fits more than one thing (`ActionCodes.ambiguous`). |
| Adjustable autonomy (可调节自主性) | In | "Ask before changes" in the voice settings (`askBeforeChanges`). |
| Trust calibration (信任校准) | In | Its line shows what it heard and what it is doing; a change it makes can be undone like any other. |
| Human in the loop (人在回路) | In | What goes out to other people is confirmed first, and some actions are for the hand only (`Risk.outbound`, `Risk.manual` in `voice/state/executor.dart`). |
| Ghost text (幽灵文本) | Out | No suggested text in fields. The nearest thing is the wall trial below. |
| Diff review (差异审阅) | Part | A wall moved to reach an area asked for is first shown on the plan as a trial, with what it does to the area and the estimate, to keep or cancel (`editor/tools/voice_wall_preview.dart`). Other changes are made and can be undone. |
| Context made visible (上下文显性化) | In | The assistant's line shows what it heard and what it is doing; while it asks about a house it says in one line what it has noted so far (`briefLine` in `voice/widgets/voice_overlay.dart`). |
| Generative interface (生成式界面) | Out | The assistant uses the app's own actions and screens (`docs/voice_tools.json`), so its work looks like the user's own. |

### 12. Forgiveness and feedback (容错与反馈设计)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Undo over confirm (撤销优于确认) | In, added to | Every design change, deleting a design, and now deleting a comment. |
| Deliberate friction (刻意摩擦) | Added | Deleting the account. |
| Forgiving input (宽容输入) | Added | Typed figures. |
| Reward early, punish late (早奖励晚惩罚) | In | Signing in: an error shows when the form is sent and goes at the next keystroke (`auth/page.dart`). |
| Interruption gradient (打扰梯度) | In | A message for what is done, a sheet for a choice, a question only before what cannot be taken back; notifications are muted kind by kind and have quiet hours (`NotificationSettingsPage`). |
| Mistake-proofing (防呆设计) | In | A busy button cannot be pressed twice; a wall cannot be dragged past the house; an action that is not available now is refused before it runs (`ActionExecutor`). |

### 13. System and ethics (设计系统与行为伦理)

| Principle | State | Where, or why not |
| --- | --- | --- |
| Semantic tokens (语义设计令牌) | In | `YTokens`, `YSpace`, `YRadius`, `YFont` in `lib/constant/`; `test/platform/design_system_test.dart` refuses literals. |
| Container queries (容器查询) | In | A piece sizes itself by the room it is given, not by the screen: `Segments`, `FailedPart`, the two buttons of a question, `Balanced`. |
| Headless components (无头组件) | Part | Behaviour without a look: `Live`, `Peekable`, `SwipeActions`, `Reach`, `Balanced`. Most widgets carry their look. |
| Peak-end rule (峰终定律) | In | The owner's rule: restraint day to day, ceremony at the moment that matters. A room closing on the plan is the one impact frame. |
| Calm technology (冷静技术) | In | Work in the background is not announced, a short wait is not marked, and notifications are muted kind by kind and have quiet hours. |
| Dark patterns (暗黑模式反模式) | In | Deleting the account is in Settings in plain words; the hold makes it deliberate without hiding it or arguing. Signing out says what stays on the phone. |

## For the owner to decide

1. **The design tool's top bar.** The house's name (tapped to rename) is written over its floor
   (tapped to change it) in 43 pt, so neither can have 44. Three ways out: a taller bar; renaming
   moves under ⋯ and the floor takes the whole height; or one target that opens both. The exam
   counts these two and allows no third.
2. **Superellipse corners.** Possible in this Flutter. Every card, sheet and button changes a
   little, and every page picture is written again.
3. **Hiding a house, blocking a person.** Both can be taken back, so both could be done at once
   with Undo, as a comment is now. They stay questions because other people see the result at
   once.
4. **The design tool's compact controls.** `VisualDensity.compact` is in 16 files of the design
   tool and the assistant. The platform pages now refuse it by test; the design tool is a pass of
   its own.
5. **House cards have no spoken name.** Flutter's own check for labels reports three things that
   are tapped and say nothing to a screen reader: the peeking card on My home, a design's card on
   My houses, a house's card on Discover. Not changed here.
6. **A search that mends a typo** needs the API to answer with near matches.
