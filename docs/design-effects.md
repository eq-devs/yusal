# Design effects: what the app uses, and what it leaves out

The owner's list of effects (given 2026-12-23), checked against the code. An effect is used
where it makes an action clearer or a move easier to follow; the product and design rules in
`CLAUDE.md` win where the two disagree. Motion rules and tokens are in
`lib/features/shared/motion/motion_tokens.dart`.

## In the app

| Effect | Where |
| --- | --- |
| Glassmorphism, Backdrop Blur, Sticky Navigation | The tab bar and pinned bars: `shared/ui/widgets.dart`, `shell/page.dart`; Discover's pinned filters: `home/page.dart` |
| Aurora Gradient, Hero Section | The Me page's header: `AuroraBackdrop` in `shared/ui/surfaces.dart` |
| Film Grain | `FilmGrainPainter` in `shared/ui/surfaces.dart`, under the aurora only |
| Layered and Ambient Shadow | A small set, defined in `constant/theme.dart` and `shared/ui/surfaces.dart` |
| Spotlight, Specular Highlight | A pressed card is lit under the finger: `Pressable` (`shared/motion/motion.dart`), `Spotlight` on house cards |
| Staggered Animation, Fade In, Slide In, Scroll Reveal | `Stagger`, `StaggerScope`, `RiseIn` (`shared/motion/motion.dart`) |
| Spring, Easing, Overshoot | `Motion.spring`, `cardRelease`, `popSpring`, `settle` (`motion_tokens.dart`) |
| Scale Animation, Hitstop | A press shrinks a card; a landing choice dips, holds 45 ms and bounces: `Pressable`, `PopOnActive` |
| Morphing | A confirmation grows out of the button pressed: `confirmFrom` (`shared/motion/morph_confirm.dart`) |
| Shared Element Transition | House card to its page (`HeroSource`, `HeroTarget`); design card to the editor (`ZoomSource`, `ZoomPageRoute`) |
| FLIP Animation | `Flip` in `shared/motion/reveal.dart`: My houses, Discover search |
| Impact Frame | A room closing on the plan, once: `ImpactFrame` in `editor/page.dart` |
| Ripple Effect | Material ripples are off; a press blooms a warm tint from the finger: `PressTint` |
| Magnetic Button, Hover Reveal, Image Magnifier | For a mouse, and for a finger where it makes sense: `shared/motion/pointer.dart` |
| 3D Tilt | A pressed card leans toward the finger; onboarding answers the phone's tilt: `me/pages/intro/tilt.dart` |
| Cursor Trail | Ink follows the finger while a wall is drawn: `InkTrail` in `editor/page.dart` |
| Scroll Snap, Horizontal Scroll | My home's houses and Discover's picks: `AccordionPage` |
| Rubber Banding | Lists fold open at their ends: `Accordion`, `AccordionPhysics` |
| Infinite Scroll | Discover and comments load the next page near the end |
| Typewriter, Kinetic Typography, Text Scramble, Glitch | The assistant's line: typed, heard, working, failed (`voice/widgets/voice_overlay.dart`) |
| Text Marquee | A design's name too long for its card: `Marquee` in `projects/page.dart` |
| Count-up Animation | Likes (`RollingNumber`) and the cost total (`editor/widgets/cost_panel.dart`) |
| Masonry Layout, Responsive Grid | Discover's columns, more of them on a wide screen; wide screens get a side rail |
| Floating Action Button | The assistant's button |
| Bottom Sheet | `showMotionSheet`, the editor's dock sheet |
| Lightbox | Drawings and pictures: `LightboxRoute` |
| Command Palette | `shell/command_palette.dart` |
| Drag and Drop | Doors, windows, furniture and walls on the plan; the order of my designs |
| Debounce | Discover's search waits 300 ms |
| Inline Editing | A design is renamed where its name is: `_NameField` in `projects/page.dart` |
| Progressive Disclosure | Professional pages, "More" menus, folded findings |
| Undo Pattern | Every design change; deleting a design; the ± change beside undo |
| Long Press | `Peekable`: a held card lifts and shows its actions |
| Swipe Actions | `SwipeActions`: my designs, my comments |
| Optimistic UI | `OptimisticLike` in `home/widgets/house_card.dart` |
| Perceived Latency | Skeletons, the last figures shown while new ones load, pictures taken once cards rest |

## Left out, and why

| Effect | Why |
| --- | --- |
| Bento Grid, Split Screen, Asymmetric Layout | Marketing-page layouts. A phone screen here holds one task. |
| Neumorphism, Claymorphism, Neobrutalism | Other design languages. The product keeps one. |
| Mesh Gradient, Halftone, Duotone, Gradient Border, Gradient Text, Text Stroke | Decoration with nothing to say on a working screen. |
| Glow Effect, Inner Shadow, Chromatic Aberration, Liquid Glass | Same; the glass bars already separate layers. |
| Custom Cursor, Particle Trail, Cursor-following Gradient, Hover Lift | Mouse-only ornaments; the app is used by touch. |
| Parallax, Scroll-driven Animation, Scroll Scrubbing, Scrollytelling, Scroll Progress | For long stories. Pages here are short and the onboarding is tapped through, not scrolled. |
| Text Reveal, Variable Font Animation | Nothing they would make clearer. |
| Drawer | The side rail on wide screens does this job. |
| Autocomplete | Search is over a small set of houses and regions; results show as you type. |
| Coyote Time | A game rule. Its nearest relative, forgiving a touch that lands just off a wall or handle, is in the plan's hit testing. |
