import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show Frost, glassAlpha;
import 'package:yusal/service/settings/settings.dart';

/// One thing the command palette can do. Every command is a shortcut to
/// a control that is also on screen somewhere (Apple, Keyboards: keyboard
/// shortcuts supplement, never replace, the visible way).
class PaletteCommand {
  const PaletteCommand(this.label, this.icon, this.run, {this.hint = ''});
  final String label;
  final IconData icon;
  final VoidCallback run;

  /// Other words it answers to (in English and the current language), so
  /// "dark" finds "Dark theme" whatever the interface language.
  final String hint;
}

/// The keys that open the palette: ⌘K on Apple keyboards, Ctrl+K elsewhere.
const paletteShortcuts = [
  SingleActivator(LogicalKeyboardKey.keyK, meta: true),
  SingleActivator(LogicalKeyboardKey.keyK, control: true),
];

/// Where a query's letters fall in [text], in order (a subsequence), or
/// null when they do not all appear. Fewer and earlier gaps score higher.
({int score, List<int> at})? paletteMatch(String query, String text) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return (score: 0, at: const []);
  final s = text.toLowerCase();
  final at = <int>[];
  var from = 0;
  for (final ch in q.characters) {
    if (ch == ' ') continue;
    final i = s.indexOf(ch, from);
    if (i < 0) return null;
    at.add(i);
    from = i + ch.length;
  }
  var score = 100 - (at.isEmpty ? 0 : at.first);
  for (var k = 1; k < at.length; k++) {
    if (at[k] == at[k - 1] + 1) score += 8;
  }
  if (s.startsWith(q)) score += 50;
  return (score: score, at: at);
}

/// Opens the palette over the page: a frosted panel with a search field
/// that narrows the list as you type, the arrow keys to move, Return to
/// run and Escape to close.
Future<void> showCommandPalette(
    BuildContext context, List<PaletteCommand> commands) {
  Haptic.tap();
  final t = YTokens.of(context);
  return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: t.scrim,
      transitionDuration: Motion.base,
      pageBuilder: (context, _, __) => _Palette(commands: commands),
      transitionBuilder: (context, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Motion.settle);
        return FadeTransition(
            opacity: c,
            child: Motion.reduced(context)
                ? child
                : ScaleTransition(
                    scale:
                        Tween(begin: Motion.switchScale, end: 1.0).animate(c),
                    alignment: Alignment.topCenter,
                    child: child));
      });
}

class _Palette extends StatefulWidget {
  const _Palette({required this.commands});
  final List<PaletteCommand> commands;
  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _query = TextEditingController();
  int _sel = 0;

  List<(PaletteCommand, List<int>)> get _shown {
    final q = _query.text;
    final scored = <(PaletteCommand, int, List<int>)>[];
    for (final c in widget.commands) {
      final m = paletteMatch(q, c.label);
      final h = m == null ? paletteMatch(q, c.hint) : null;
      if (m != null) {
        scored.add((c, m.score + 10, m.at));
      } else if (h != null) {
        scored.add((c, h.score, const []));
      }
    }
    // A stable sort: equal scores keep the given order.
    final indexed = scored.indexed.toList()
      ..sort((a, b) {
        final d = b.$2.$2.compareTo(a.$2.$2);
        return d != 0 ? d : a.$1.compareTo(b.$1);
      });
    return [for (final (_, e) in indexed) (e.$1, e.$3)];
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _run(PaletteCommand c) {
    Navigator.of(context).pop();
    c.run();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final n = _shown.length;
    if (e.logicalKey == LogicalKeyboardKey.arrowDown && n > 0) {
      setState(() => _sel = (_sel + 1) % n);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp && n > 0) {
      setState(() => _sel = (_sel - 1 + n) % n);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter && n > 0) {
      _run(_shown[_sel.clamp(0, n - 1)].$1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final shown = _shown;
    final sel = shown.isEmpty ? -1 : _sel.clamp(0, shown.length - 1);
    final radius = BorderRadius.circular(YRadius.sheet);
    return SafeArea(
        child: Align(
            alignment: const Alignment(0, -0.6),
            child: Padding(
                padding: const EdgeInsets.all(YSpace.xl),
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: 560, maxHeight: 440),
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            borderRadius: radius, boxShadow: t.softShadow),
                        child: ClipRRect(
                            borderRadius: radius,
                            // Glass: the page shows through, blurred.
                            child: Frost(
                                sigma: 20,
                                child: Material(
                                    color: t.card.withValues(
                                        alpha: glassAlpha(context, 0.82)),
                                    child: Focus(
                                        onKeyEvent: _key,
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                          YSpace.lg,
                                                          YSpace.sm,
                                                          YSpace.sm,
                                                          0),
                                                  child: TextField(
                                                      key: const Key(
                                                          'palette-query'),
                                                      controller: _query,
                                                      autofocus: true,
                                                      onChanged: (_) =>
                                                          setState(
                                                              () => _sel = 0),
                                                      onSubmitted: (_) {
                                                        if (sel >= 0)
                                                          _run(shown[sel].$1);
                                                      },
                                                      decoration: InputDecoration(
                                                          border:
                                                              InputBorder.none,
                                                          filled: false,
                                                          icon: Icon(
                                                              YIcons.search,
                                                              color: t.muted),
                                                          hintText: tr3(
                                                              '输入要去的地方或要做的事',
                                                              'Қайда барасыз не не істейсіз',
                                                              'Куда перейти или что сделать',
                                                              'Go to or do…',
                                                              ky: 'Кайда барасыз же эмне кыласыз',
                                                              uz: 'Qayerga oʻtish yoki nima qilish')))),
                                              Divider(height: 1, color: t.line),
                                              Flexible(
                                                  child: shown.isEmpty
                                                      ? Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(
                                                                  YSpace.xl),
                                                          child: Text(
                                                              tr3(
                                                                  '没有匹配的命令',
                                                                  'Сәйкес команда жоқ',
                                                                  'Нет таких команд',
                                                                  'No matching commands',
                                                                  ky:
                                                                      'Мындай буйрук жок',
                                                                  uz:
                                                                      'Mos buyruq yoʻq'),
                                                              style: TextStyle(
                                                                  color:
                                                                      t.muted)))
                                                      : ListView.builder(
                                                          shrinkWrap: true,
                                                          padding:
                                                              const EdgeInsets.all(
                                                                  YSpace.sm),
                                                          itemCount:
                                                              shown.length,
                                                          itemBuilder:
                                                              (context, i) {
                                                            final (c, at) =
                                                                shown[i];
                                                            return _Row(
                                                                command: c,
                                                                matched: at,
                                                                selected:
                                                                    i == sel,
                                                                onTap: () =>
                                                                    _run(c),
                                                                onHover: () =>
                                                                    setState(() =>
                                                                        _sel =
                                                                            i));
                                                          })),
                                            ]))))))))));
  }
}

class _Row extends StatelessWidget {
  const _Row(
      {required this.command,
      required this.matched,
      required this.selected,
      required this.onTap,
      required this.onHover});
  final PaletteCommand command;
  final List<int> matched;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onHover;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final label = command.label;
    final hit = matched.toSet();
    return MouseRegion(
        onHover: (_) {
          if (!selected) onHover();
        },
        child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.settle,
            decoration: BoxDecoration(
                color: selected ? t.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(YRadius.control)),
            child: InkWell(
                borderRadius: BorderRadius.circular(YRadius.control),
                onTap: onTap,
                child: Semantics(
                    button: true,
                    selected: selected,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: YSpace.md, vertical: YSpace.md),
                        child: Row(children: [
                          Icon(command.icon, size: 20, color: t.ink),
                          const SizedBox(width: YSpace.md),
                          Expanded(
                              // The letters typed are drawn in the accent.
                              child: Text.rich(TextSpan(children: [
                            for (var i = 0; i < label.length; i++)
                              TextSpan(
                                  text: label[i],
                                  style: hit.contains(i)
                                      ? TextStyle(
                                          color: t.accentText,
                                          fontWeight: FontWeight.w700)
                                      : null),
                          ]))),
                          if (selected)
                            Icon(YIcons.chevronRight, size: 18, color: t.muted),
                        ]))))));
  }
}

/// The palette's commands for the app shell.
List<PaletteCommand> shellCommands(BuildContext context,
    {required void Function(int tab) go,
    required VoidCallback newDesign,
    required VoidCallback openMe}) {
  final settings = context.read(settingsProvider.notifier);
  return [
    PaletteCommand(
        tr3('我的家', 'Үйім', 'Мой дом', 'My home', ky: 'Үйүм', uz: 'Uyim'),
        YIcons.home,
        () => go(0),
        hint: 'my home houses designs projects'),
    PaletteCommand(
        tr3('发现', 'Шолу', 'Обзор', 'Discover',
            ky: 'Карап чыгуу', uz: 'Kashf qilish'),
        YIcons.discover,
        () => go(1),
        hint: 'discover feed houses'),
    PaletteCommand(
        tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil'),
        YIcons.profile,
        openMe,
        hint: 'profile me account settings'),
    PaletteCommand(
        tr3('新建设计', 'Жаңа жоба', 'Новый проект', 'New design',
            ky: 'Жаңы долбоор', uz: 'Yangi loyiha'),
        YIcons.add,
        newDesign,
        hint: 'new design create start'),
    PaletteCommand(
        tr3('浅色外观', 'Жарық тақырып', 'Светлая тема', 'Light theme',
            ky: 'Жарык тема', uz: 'Yorugʻ mavzu'),
        YIcons.light,
        () => settings.setTheme(ThemeChoice.day),
        hint: 'light day theme'),
    PaletteCommand(
        tr3('深色外观', 'Қараңғы тақырып', 'Тёмная тема', 'Dark theme',
            ky: 'Караңгы тема', uz: 'Qorongʻi mavzu'),
        YIcons.moon,
        () => settings.setTheme(ThemeChoice.night),
        hint: 'dark night theme'),
    PaletteCommand(
        tr3('外观跟随系统', 'Жүйе тақырыбы', 'Тема как в системе', 'System theme',
            ky: 'Системанын темасы', uz: 'Tizim mavzusi'),
        YIcons.theme,
        () => settings.setTheme(ThemeChoice.auto),
        hint: 'system auto theme'),
    for (final (lang, name) in languageNames)
      PaletteCommand(name, YIcons.globe, () => settings.setLang(lang),
          hint: 'language ${lang.name}'),
  ];
}
