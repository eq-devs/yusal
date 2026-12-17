# Üisal

Flutter app for designing your home (simple CAD), plus a community and hiring platform.
All pull requests target the `dev` branch.

## Engineering rules

- Run `scripts/check.sh` before merging; GitHub CI is not relied on. Merge into `dev` locally, then push.
- Touch only what the task needs; no drive-by refactors or reformatting.
- Follow `docs/architecture.md`; its dependency rules are enforced by `test/architecture_test.dart`, and a new rule becomes a test there, not a habit.
- No empty `catch`: report the error, narrow it to the exception type you expect, or say in a comment why ignoring it is safe.
- One source of truth: contracts shared with the API (`docs/*.json`) are copies checked by tests; constants live in one place (`lib/constant/`: `tokens.dart`, `theme.dart`).
- Types and repository interface first, then the implementation; pure functions for calculation, side effects at the edges.
- Tests first: a bug fix starts with a failing test, and adds a line to `LESSONS.md`; read it before changing the same area.
- The main pages are exams: `test/goldens/page_*.png`. A change that moves them is looked at and written again with `flutter test test/goldens --update-goldens`, never skipped.
- One commit does one thing; one branch does one step.

## UI and design work

Before changing or reviewing any screen, widget, theme, or icon, use the `apple-design` skill
(`.claude/skills/apple-design/`, also available as `/apple-design`). It reviews UI against Apple's
Human Interface Guidelines and maps Apple's terms to Flutter in
`.claude/skills/apple-design/references/cross-platform.md`. Load only the reference pages that
match what is on screen, and cite the page and heading for each recommendation.

## Product and design rules

The owner's rules for every screen, interaction and line of copy (given 2026-12-16, in the
owner's words). Check a change against them before calling it done.

一、视觉设计

- 禁止无意义的装饰性小字。
- 禁止无意义的解释性文案。
- 禁止在功能界面随意添加 Slogan。
- 禁止把页面塞得太满。
- 禁止过度卡片化、容器套容器。
- 颜色、阴影、渐变都要有存在的理由。
- 允许高信息密度，但必须有清晰的视觉层级。

二、交互设计

- 复杂度留在底层，用户界面尽可能简单。
- 动画从哪里进、从哪里出，都要有空间连续性。
- 用户操作后必须立即获得反馈。
- 二级功能按需展开，避免一次性全部展示。
- 日常操作保持克制，关键时刻可以有仪式感。

三、产品文案

- 说人话，一句话只表达一个意思。
- 禁止 PRD 腔、工程师腔、咨询报告腔。
- 不向普通用户解释内部架构和技术实现。
- 能删掉 30% 的文案，就继续删。
- 用户要的是结果，后台处理尽量无感。

四、产品哲学

- 功能可用只是基本要求。
- 所有 Demo 尽可能使用真实产品交互。
- 即使用户一辈子只看一次的 Onboarding，也值得打磨四五个版本。
- 整个产品必须拥有统一的设计语言。
- AI 负责实现，产品判断和审美决策由人主导。
