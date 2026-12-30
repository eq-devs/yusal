import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// One question of a short form: words, a number, a day or a choice.
class CostField {
  const CostField(this.key, this.label,
      {this.initial = '',
      this.suffix,
      this.number = false,
      this.day = false,
      this.more = false,
      this.when,
      this.choices = const []});
  final String key;
  final String label;
  final String initial;
  final String? suffix;
  final bool number;
  final bool day;

  /// Seldom needed: behind "More" until it is asked for or filled in.
  final bool more;

  /// Whether what is put in so far calls for it; null is always.
  final bool Function(Map<String, String> v)? when;

  /// Value and name; the answer is the value.
  final List<(String, String)> choices;
}

String dayText(DateTime d) => d.toIso8601String().split('T').first;

/// Asks [fields] in one sheet and answers with what was put in, by key; null
/// when it was put away. [problem] says what is still wrong, shown as soon
/// as something has been put in and in the way of [ok] until it is right.
/// [submit] does what [ok] says before the form closes; what it answers is
/// why it could not, and the form stays with it.
Future<Map<String, String>?> askCostForm(BuildContext context,
        {required String title,
        required List<CostField> fields,
        required String ok,
        String? Function(Map<String, String> v)? problem,
        Future<String?> Function(Map<String, String> v)? submit,
        String? remove}) =>
    showMotionSheet<Map<String, String>>(
        context: context,
        isScrollControlled: true,
        // A long form stops under the status bar.
        useSafeArea: true,
        builder: (context) => SafeArea(
            child: Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: _CostForm(title, fields, ok, problem, submit, remove))));

class _CostForm extends StatefulWidget {
  const _CostForm(
      this.title, this.fields, this.ok, this.problem, this.submit, this.remove);
  final String title;
  final List<CostField> fields;
  final String ok;
  final String? Function(Map<String, String>)? problem;
  final Future<String?> Function(Map<String, String>)? submit;
  final String? remove;
  @override
  State<_CostForm> createState() => _CostFormState();
}

class _CostFormState extends State<_CostForm> {
  late final values = {for (final f in widget.fields) f.key: f.initial};
  bool touched = false;

  /// Whether [ok] is being done, and why it could not be the last time.
  bool busy = false;
  String? failed;

  Future<void> send() async {
    final submit = widget.submit;
    if (submit == null) return Navigator.pop(context, values);
    setState(() {
      busy = true;
      failed = null;
    });
    final why = await submit(values);
    if (!mounted) return;
    if (why == null) return Navigator.pop(context, values);
    setState(() {
      busy = false;
      failed = why;
    });
  }

  late bool all = !widget.fields.any((f) => f.more) ||
      widget.fields.any((f) => f.more && f.initial.isNotEmpty);

  void put(String key, String v) => setState(() {
        touched = true;
        failed = null;
        values[key] = v.trim();
      });

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // A number that cannot be read is wrong whatever else is said.
    final unread = widget.fields.any((f) =>
        f.number &&
        values[f.key]!.isNotEmpty &&
        parseAmount(values[f.key]!) == null);
    final problem = unread
        ? tr3('数字没看懂', 'Сан түсініксіз', 'Число не распознано',
            'That number cannot be read',
            ky: 'Сан түшүнүксүз', uz: 'Raqam tushunarsiz')
        : busy
            ? null
            : widget.problem?.call(values);
    final said = touched && problem != null ? problem : failed;
    Widget field(CostField f) {
      if (f.choices.isNotEmpty) {
        return DropdownButtonFormField<String>(
            key: ValueKey('form-${f.key}'),
            isExpanded: true,
            icon: const Icon(YIcons.chevronDown, size: 20),
            initialValue: values[f.key],
            decoration: InputDecoration(labelText: f.label),
            items: [
              for (final (v, name) in f.choices)
                DropdownMenuItem(
                    value: v,
                    child: Text(name, overflow: TextOverflow.ellipsis))
            ],
            onChanged: (v) => put(f.key, v ?? ''));
      }
      if (f.day) {
        final day = values[f.key]!;
        return InkWell(
            key: ValueKey('form-${f.key}'),
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(now.year + 10),
                  initialDate: DateTime.tryParse(day) ?? now);
              if (mounted && picked != null) put(f.key, dayText(picked));
            },
            child: InputDecorator(
                isEmpty: day.isEmpty,
                decoration: InputDecoration(labelText: f.label),
                child: Text(day)));
      }
      return TextFormField(
          key: ValueKey('form-${f.key}'),
          initialValue: values[f.key],
          textInputAction: TextInputAction.next,
          keyboardType: f.number
              ? const TextInputType.numberWithOptions(decimal: true)
              : null,
          decoration: InputDecoration(labelText: f.label, suffixText: f.suffix),
          onChanged: (v) => put(f.key, v));
    }

    return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title,
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: t.ink)),
              for (final f in widget.fields)
                if ((all || !f.more) && (f.when?.call(values) ?? true))
                  Padding(
                      key: ValueKey('row-${f.key}'),
                      padding: const EdgeInsets.only(top: 12),
                      child: field(f)),
              if (!all)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                        key: const Key('form-more'),
                        onPressed: () => setState(() => all = true),
                        child: Text(tr3('更多', 'Тағы', 'Ещё', 'More',
                            ky: 'Дагы', uz: 'Yana')))),
              if (said != null)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Semantics(
                        liveRegion: true,
                        child: Text(said,
                            key: const Key('form-problem'),
                            style:
                                TextStyle(fontSize: 14, color: t.warnText)))),
              const SizedBox(height: 14),
              OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  overflowSpacing: 4,
                  children: [
                    if (widget.remove != null)
                      TextButton(
                          key: const Key('form-remove'),
                          style: TextButton.styleFrom(foregroundColor: t.crit),
                          onPressed: () =>
                              Navigator.pop(context, const {'remove': 'yes'}),
                          child: Text(widget.remove!)),
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(cancelText)),
                    FilledButton(
                        key: const Key('form-ok'),
                        onPressed: problem != null || busy ? null : send,
                        child: Text(widget.ok)),
                  ]),
            ]));
  }
}
