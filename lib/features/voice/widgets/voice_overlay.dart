import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/brand/assistant_mark.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';
export 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/voice/voice_settings.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/voice/read_aloud.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/actions/tips.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/widgets/read_aloud_button.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/service/voice/offline_speech.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/reveal.dart'
    show Glitch, KineticText, ScrambleText, SnapPulse, Typewriter;
import 'package:yusal/service/haptics/haptic.dart';

/// Voice control is built into every build.
const voiceBuiltIn = true;

/// Voice control is for phones and tablets only.
bool get voicePlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

/// Asks before an outbound action runs, and before a design change when
/// the user asked to be asked. Never confirms by itself. The first change
/// voice makes asks too, and the answer is the user's choice from then on.
Future<bool> confirmAction(
    BuildContext context, AppAction action, Args args) async {
  final lang = appLang;
  final settings = VoiceSettings.instance;
  final first = action.risk == Risk.undoable && !settings.askChosen;
  final what = _describe(action, args);
  final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
              key: const Key('voice-confirm'),
              title: Text(action.title.of(lang)),
              content: Text(what ??
                  (action.risk == Risk.outbound
                      ? tr3(
                          '确认后才会执行。',
                          'Растасаңыз ғана орындалады.',
                          'Выполнится только после подтверждения.',
                          'Runs only after you confirm.',
                          ky: 'Сиз ырастагандан кийин гана аткарылат.',
                          uz: 'Faqat siz tasdiqlagandan keyin bajariladi.')
                      : tr3(
                          '确认后才会改图。',
                          'Растасаңыз ғана сызба өзгереді.',
                          'Чертёж изменится только после подтверждения.',
                          'The drawing changes only after you confirm.',
                          ky: 'Сиз ырастагандан кийин гана чийме өзгөрөт.',
                          uz: 'Chizma faqat siz tasdiqlagandan keyin oʻzgaradi.'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(cancelText)),
                // The first time: go ahead either way, and keep asking or
                // stop asking from now on.
                if (first)
                  TextButton(
                      key: const Key('voice-ask-always'),
                      onPressed: () {
                        settings.setAskBeforeChanges(true);
                        Navigator.pop(context, true);
                      },
                      child: Text(tr3('改，以后先问我', 'Өзгерт, келесіде сұра',
                          'Да, но спрашивай', 'Yes, but ask me',
                          ky: 'Ооба, бирок сура', uz: 'Ha, lekin soʻra'))),
                FilledButton(
                    key: const Key('voice-confirm-yes'),
                    onPressed: () {
                      if (first) settings.setAskBeforeChanges(false);
                      Navigator.pop(context, true);
                    },
                    child: Text(first
                        ? tr3('改，以后直接改', 'Өзгерт, сұрамай-ақ',
                            'Да, не спрашивай', 'Yes, just do it',
                            ky: 'Ооба, сурабай эле', uz: 'Ha, soʻramay')
                        : tr3('确认', 'Растау', 'Подтвердить', 'Confirm',
                            ky: 'Ырастоо', uz: 'Tasdiqlash'))),
              ]));
  return yes ?? false;
}

/// What the call would change, or null where the title says it all.
String? _describe(AppAction action, Args args) {
  try {
    final text = action.describe?.call(args);
    return text == null || text.trim().isEmpty ? null : text;
  } on Object catch (e) {
    if (kDebugMode) debugPrint('describe ${action.id}: $e');
    return null;
  }
}

/// Says what a call would take away, whatever the user's setting, and
/// offers the way that keeps it first where there is one.
Future<Heed> warnAction(
    BuildContext context, AppAction action, Args args, Caution caution) async {
  final colors = Theme.of(context).colorScheme;
  final what = _describe(action, args);
  final instead = caution.instead;
  final lost = instead == null
      ? tr3('会删掉：', 'Жойылады: ', 'Удалится: ', 'This removes ',
          ky: 'Өчүрүлөт: ', uz: 'Oʻchiriladi: ')
      : tr3('会换掉：', 'Ауыстырылады: ', 'Заменится: ', 'This replaces ',
          ky: 'Алмаштырылат: ', uz: 'Almashtiriladi: ');
  final heed = await showDialog<Heed>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
              key: const Key('voice-warn'),
              title: Text(action.title.of(appLang)),
              content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (what != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(what)),
                    Text('$lost${caution.lost}',
                        key: const Key('voice-warn-lost'),
                        style: TextStyle(color: colors.error)),
                  ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, Heed.cancel),
                    child: Text(cancelText)),
                if (instead != null) ...[
                  TextButton(
                      key: const Key('voice-warn-proceed'),
                      style:
                          TextButton.styleFrom(foregroundColor: colors.error),
                      onPressed: () => Navigator.pop(context, Heed.proceed),
                      child: Text(tr3('换掉', 'Ауыстыру', 'Заменить', 'Replace',
                          ky: 'Алмаштыруу', uz: 'Almashtirish'))),
                  FilledButton(
                      key: const Key('voice-warn-instead'),
                      onPressed: () => Navigator.pop(context, Heed.instead),
                      child: Text(instead)),
                ] else
                  FilledButton(
                      key: const Key('voice-warn-proceed'),
                      style: FilledButton.styleFrom(
                          backgroundColor: colors.error,
                          foregroundColor: colors.onError),
                      onPressed: () => Navigator.pop(context, Heed.proceed),
                      child: Text(tr3('删掉', 'Жою', 'Удалить', 'Remove',
                          ky: 'Өчүрүү', uz: 'Oʻchirish'))),
              ]));
  return heed ?? Heed.cancel;
}

/// The bubble's line: the assistant's answer is written out ([typed]);
/// what it heard lands word by word ([heard]); the line that says it is
/// working resolves out of noise ([working]); a
/// failure arrives with one short glitch ([failed]); a status line just
/// shows.
Widget _answerText(
        {required bool typed,
        required String text,
        bool heard = false,
        bool working = false,
        bool failed = false,
        int? maxLines,
        TextOverflow? overflow,
        TextStyle? style}) =>
    typed
        ? Typewriter(text, maxLines: maxLines, overflow: overflow, style: style)
        : heard
            ? KineticText(text,
                maxLines: maxLines, overflow: overflow, style: style)
            : working
                ? ScrambleText(text,
                    maxLines: maxLines, overflow: overflow, style: style)
                : failed
                    ? Glitch(
                        trigger: text,
                        child: Text(text,
                            maxLines: maxLines,
                            overflow: overflow,
                            style: style))
                    : Text(text,
                        maxLines: maxLines, overflow: overflow, style: style);

String _failure(String? code) => switch (code) {
      // The client's own code (an answer that never came, or a timeout)
      // and the session's, for anything else that broke on the way.
      VoiceCodes.network || ApiCodes.network => tr3(
          '现在连不上服务器，请再试一次',
          'Серверге қосылу мүмкін болмады, қайталап көріңіз',
          'Нет связи с сервером, попробуйте ещё раз',
          "Can't reach the server; try again",
          ky: 'Серверге туташуу мүмкүн эмес; кайра аракет кылыңыз',
          uz: 'Serverga ulanib boʻlmadi; qayta urining'),
      ApiCodes.notSignedIn => tr3('请先登录', 'Алдымен жүйеге кіріңіз',
          'Сначала войдите в аккаунт', 'Sign in first',
          ky: 'Адегенде кириңиз', uz: 'Avval kiring'),
      ApiCodes.rateLimited => tr3(
          '用得太频繁了，请稍后再试',
          'Тым жиі, сәл кейінірек көріңіз',
          'Слишком часто, попробуйте чуть позже',
          'Too many tries; try again a bit later',
          ky: 'Аракеттер өтө көп; бир аздан кийин кайталаңыз',
          uz: 'Urinishlar juda koʻp; birozdan keyin qayta urining'),
      ApiCodes.voiceBusy => tr3(
          '语音服务正忙，请稍后再试',
          'Дауыс қызметі бос емес, сәл кейінірек көріңіз',
          'Голосовой сервис занят, попробуйте чуть позже',
          'The voice service is busy; try again a bit later',
          ky: 'Үн кызматы бош эмес; бир аздан кийин кайталаңыз',
          uz: 'Ovoz xizmati band; birozdan keyin qayta urining'),
      VoiceCodes.cancelled => tr3('停下了', 'Тоқтатылды', 'Остановлено', 'Stopped',
          ky: 'Токтотулду', uz: 'Toʻxtatildi'),
      VoiceCodes.tooManySteps => tr3(
          '这句话要做的步骤太多，请分开说',
          'Қадам тым көп, бөліп айтыңыз',
          'Слишком много шагов, скажите по частям',
          'Too many steps; say it in parts',
          ky: 'Кадамдар өтө көп; бөлүп айтыңыз',
          uz: 'Qadamlar juda koʻp; qismlarga boʻlib ayting'),
      _ => tr3('没有成功，请再试一次', 'Сәтсіз болды, қайталап көріңіз',
          'Не получилось, попробуйте ещё раз', "That didn't work; try again",
          ky: 'Болбой калды; кайра аракет кылыңыз',
          uz: 'Boʻlmadi; qayta urining'),
    };

/// Actions shown as "you can say" suggestions, most useful first.
const _suggestionOrder = [
  'design.create_house',
  'design.resize_room',
  'design.add_opening',
  'design.add_furniture',
  'design.add_room',
  'design.add_floor',
  'houses.create',
  'houses.open',
  'form.fill',
  'nav.tab',
];

/// Voice control in the manner of a phone assistant: a small orb in the
/// corner that turns and breathes while it listens and works, what was
/// heard and the outcome in a bubble beside it. A short outcome goes away
/// by itself after a few seconds ([_VoiceBarState.away]); a question, a
/// long answer or one being read stays until it is closed or the next
/// sentence starts. The page underneath stays visible.
///
/// Tapping the orb starts listening and tapping it again sends; without
/// speech, or on a long press, it opens a text field instead.
class VoiceBar extends StatefulWidget {
  const VoiceBar({super.key, required this.session, this.speech, this.reader});
  final VoiceSession session;

  /// Reads replies aloud; null leaves the speaker button out.
  final ReplyReader? reader;

  /// Null leaves the bar typed-only.
  final Speech? speech;

  @override
  State<VoiceBar> createState() => _VoiceBarState();
}

class _VoiceBarState extends State<VoiceBar> with TickerProviderStateMixin {
  final input = TextEditingController();
  final focus = FocusNode();
  bool typing = false;

  /// What the microphone is doing: one thing at a time.
  _Mic mic = _Mic.off;
  bool get listening => mic == _Mic.listening;
  bool get transcribing => mic == _Mic.transcribing;
  bool bannerShown = false;
  bool expanded = false;

  /// The card that says what the orb is, until the orb is first used.
  bool intro = false;
  static const _introSeen = 'voice-intro-seen';

  /// Whether the user has been told which languages voice understands.
  /// Until then the first tap in another language says so first.
  bool langSeen = true;
  static const _langSeen = 'voice-lang-seen';

  /// The card that says which languages voice understands is up.
  bool langCard = false;
  String? speechNote;

  /// Puts a note that needs nothing from the user away by itself.
  Timer? noted;
  static const _noteFor = Duration(seconds: 4);

  /// Listening with no voice at all gives up after this long.
  Timer? hush;
  static const _silence = Duration(seconds: 6);

  /// The page voice was listening on; leaving it drops the sentence.
  Object? listenedOn;

  /// The speech service is down and the phone has no model yet: tapping
  /// the note offers one.
  bool offerOffline = false;
  Timer? limit;
  // The place the page on top keeps for the orb, if it keeps one.
  Rect? slot;
  // The page on top is one the assistant can do something on.
  bool here = false;
  // The page on top is a tab, not a page opened over one.
  bool onTab = true;
  // One turn of the orb, and how loud the voice is (0 to 1).
  late final glow = AnimationController(vsync: this, duration: _calm);
  late final level = AnimationController(vsync: this);
  StreamSubscription<double>? levels;
  static const _calm = Duration(milliseconds: 7000);
  static const _quick = Duration(milliseconds: 2600);

  VoiceSession get s => widget.session;
  bool get active => listening || transcribing || s.busy;

  /// The orb answers a finished sentence for a moment, then goes back to
  /// its microphone: the bubble keeps the answer.
  bool flash = false;
  Timer? flashing;
  static const _flashFor = Duration(milliseconds: 1400);

  /// Pressed: the orb gives under the finger.
  bool pressed = false;

  /// The voice was heard, and how long it has been quiet since: a pause
  /// after speech sends the sentence.
  bool spoke = false;
  Timer? quiet;
  static const _pause = Duration(milliseconds: 1600);

  _Mood get mood => listening
      ? _Mood.listening
      : transcribing || s.busy
          ? _Mood.thinking
          : !flash
              ? _Mood.idle
              : s.phase == VoicePhase.failed
                  ? _Mood.failed
                  : s.phase == VoicePhase.done
                      ? _Mood.done
                      : _Mood.idle;

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    s.summon.addListener(orb);
    VoiceSlot.hidden.addListener(_hiddenChanged);
    // Signing in and out shows and hides the orb.
    s.repos.session.changes.addListener(_hiddenChanged);
    // The suggestions show only while the field is empty.
    input.addListener(() => setState(() {}));
    here = VoiceScreens.current?.showsAssistant ?? false;
    slot = VoiceSlot.rect;
    WidgetsBinding.instance.addPostFrameCallback(_followSlot);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        intro = prefs.getBool(_introSeen) != true;
        langSeen = prefs.getBool(_langSeen) == true;
      });
    }).catchError((_) {/* No storage: no introduction. */});
  }

  /// The bubble and the orb, so a touch on either is not "the next thing".
  final _bubble = GlobalKey();
  final _orbKey = GlobalKey();

  /// A change stays with its undo until the user does the next thing: a
  /// touch anywhere but the bubble and the orb puts it away.
  void _touched(PointerEvent e) {
    if (e is! PointerDownEvent ||
        !mounted ||
        !answering ||
        !changedDesign ||
        s.options.isNotEmpty) {
      return;
    }
    bool on(GlobalKey key) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) return false;
      return (box.localToGlobal(Offset.zero) & box.size).contains(e.position);
    }

    if (on(_bubble) || on(_orbKey)) return;
    setState(() => bannerShown = false);
  }

  /// Keeps the orb on the page's slot as the page lays out and changes.
  void _followSlot(Duration _) {
    if (!mounted) return;
    final now = VoiceSlot.rect;
    final onPage = VoiceScreens.current?.showsAssistant ?? false;
    // The bar lives in the navigator's overlay, so this is the app's.
    final tab = !(Navigator.maybeOf(context)?.canPop() ?? false);
    // What was being said was meant for the page it was said on.
    if (listening && !identical(VoiceScreens.current, listenedOn)) {
      cancelListening();
    }
    if (now != slot || onPage != here || tab != onTab) {
      setState(() {
        slot = now;
        here = onPage;
        onTab = tab;
      });
    }
    _hold();
    WidgetsBinding.instance.addPostFrameCallback(_followSlot);
  }

  /// Lets the page's slot hold the orb while it rests; pressed, or with a
  /// sentence in hand, the live one shows itself.
  void _hold() {
    // Under the page's own keyboard the button is away, not only dead.
    final typingInPage = here &&
        !VoiceSlot.moving &&
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final hold = s.loggedIn() &&
        !typingInPage &&
        !pressed &&
        !active &&
        !typing &&
        !answering &&
        mood == _Mood.idle;
    if (hold == VoiceSlot.holding.value) return;
    VoiceSlot.holding.value = hold;
    setState(() {});
  }

  /// What came of the last sentence is on the screen.
  bool get answering =>
      bannerShown &&
      (s.phase == VoicePhase.done || s.phase == VoicePhase.failed);

  void closeIntro() {
    if (!intro) return;
    setState(() => intro = false);
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(_introSeen, true))
        .catchError((_) => false);
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    s.summon.removeListener(orb);
    VoiceSlot.hidden.removeListener(_hiddenChanged);
    s.repos.session.changes.removeListener(_hiddenChanged);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    limit?.cancel();
    hush?.cancel();
    noted?.cancel();
    flashing?.cancel();
    quiet?.cancel();
    levels?.cancel();
    away?.cancel();
    glow.dispose();
    level.dispose();
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void _hiddenChanged() {
    if (!mounted) return;
    _hold();
    setState(() {});
  }

  /// Puts a short outcome away by itself: it said what happened, and the
  /// bar it covers is wanted back.
  Timer? away;
  static const _doneFor = Duration(seconds: 4);
  static const _failedFor = Duration(seconds: 6);

  /// At most this many characters count as a short outcome.
  static const _shortReply = 48;

  void _changed() {
    if (!mounted) return;
    final finished = s.phase == VoicePhase.done || s.phase == VoicePhase.failed;
    if (s.busy || finished) bannerShown = true;
    away?.cancel();
    away = null;
    // A change stays on screen, with its undo, until the user does the
    // next thing.
    if (finished &&
        s.options.isEmpty &&
        !changedDesign &&
        (s.phase == VoicePhase.failed || s.reply.length <= _shortReply)) {
      away = Timer(s.phase == VoicePhase.failed ? _failedFor : _doneFor, () {
        // Opened to read the steps, or being read aloud: it stays.
        if (!mounted || expanded || (widget.reader?.speaking.value ?? false))
          return;
        setState(() => bannerShown = false);
      });
    }
    if (finished && mic == _Mic.off && !flash && flashing == null) {
      flash = true;
      if (s.phase == VoicePhase.failed) Haptic.error();
      flashing = Timer(_flashFor, () {
        if (mounted) setState(() => flash = false);
      });
    }
    if (s.busy) {
      flashing?.cancel();
      flashing = null;
      flash = false;
    }
    _animate();
    setState(() {});
  }

  void _animate() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (active && !still) {
      // Slow while listening, quicker while working.
      final turn = listening ? _calm : _quick;
      if (!glow.isAnimating || glow.duration != turn) {
        glow.duration = turn;
        glow.repeat();
      }
    } else {
      glow.stop();
    }
  }

  /// The orb swells with the voice: quickly up, slowly down, eased between
  /// the microphone's readings so it moves on every frame.
  void _follow(bool on) {
    levels?.cancel();
    levels = null;
    hush?.cancel();
    hush = null;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!on) {
      level.animateTo(0, duration: const Duration(milliseconds: 260));
      return;
    }
    spoke = false;
    quiet?.cancel();
    quiet = null;
    hush = Timer(_silence, _nothingHeard);
    // The pause still sends with animations off; only the halo stays still.
    levels = widget.speech!.audio.levels.listen((v) {
      if (!still) {
        level.animateTo(v,
            duration: Duration(milliseconds: v > level.value ? 90 : 340),
            curve: Curves.easeOut);
      }
      _pauseSends(v);
    }, onError: (Object e) {
      if (kDebugMode) debugPrint('microphone levels: $e');
    });
  }

  /// Tapped and never spoke: stop listening and say so.
  void _nothingHeard() {
    if (!mounted || !listening || spoke) return;
    cancelListening(
        note: tr3('没听到声音', 'Дауыс естілмеді', 'Голоса не слышно',
            "Didn't hear anything",
            ky: 'Үн угулган жок', uz: 'Ovoz eshitilmadi'));
  }

  /// Drops the sentence being heard, and leaves [note] in its place.
  Future<void> cancelListening({String? note}) async {
    if (!listening) return;
    limit?.cancel();
    _follow(false);
    setState(() => mic = _Mic.off);
    _animate();
    try {
      await widget.speech!.audio.stopRecording();
    } on Object catch (e) {
      if (kDebugMode) debugPrint('stop recording: $e');
    }
    if (mounted) _note(note);
  }

  /// Shows [note] under the orb, and puts it away after a while unless the
  /// user can do something with it.
  void _note(String? note, {bool stays = false}) {
    noted?.cancel();
    noted = null;
    setState(() => speechNote = note);
    if (note != null && !stays) {
      noted = Timer(_noteFor, () {
        if (mounted && speechNote == note) setState(() => speechNote = null);
      });
    }
  }

  /// After some speech, a pause sends the sentence, as a person would
  /// expect from someone listening; tapping the orb still sends at once.
  void _pauseSends(double v) {
    if (spoke && v < 0.18) {
      quiet ??= Timer(_pause, stopListening);
      return;
    }
    if (v > 0.35) {
      spoke = true;
      hush?.cancel();
    }
    quiet?.cancel();
    quiet = null;
  }

  /// The orb: listen, or send what was said. Speaking while a sentence
  /// is running interrupts it.
  Future<void> orb() async {
    closeIntro();
    if (widget.speech == null) return toggleTyping();
    if (transcribing) return;
    if (langCard) return hearLanguages(speak: true);
    if (!listening && !langSeen && appLang != AppLang.kk) {
      setState(() => langCard = true);
      return;
    }
    if (!listening) return startListening();
    await stopListening();
  }

  /// The languages the next sentence can be said in.
  String get spokenLanguages {
    final speech = widget.speech?.backend;
    final both = speech is ChosenSpeech &&
        speech.onDevice &&
        identical(speech.chosen, OfflineSpeech.standard);
    return both
        ? tr3(
            '语音现在听得懂哈萨克语和俄语',
            'Дауыс қазір қазақ және орыс тілін түсінеді',
            'Голос пока понимает казахский и русский',
            'Voice understands Kazakh and Russian for now',
            ky: 'Үн азырынча казак жана орус тилин түшүнөт',
            uz: 'Ovoz hozircha qozoq va rus tilini tushunadi')
        : tr3(
            '语音现在只听得懂哈萨克语',
            'Дауыс қазір тек қазақ тілін түсінеді',
            'Голос пока понимает только казахский',
            'Voice understands only Kazakh for now',
            ky: 'Үн азырынча казак тилин гана түшүнөт',
            uz: 'Ovoz hozircha faqat qozoq tilini tushunadi');
  }

  /// Puts the language card away for good: then speak, or type.
  Future<void> hearLanguages({required bool speak}) async {
    setState(() {
      langCard = false;
      langSeen = true;
    });
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setBool(_langSeen, true))
        .catchError((_) => false);
    if (speak) return startListening();
    toggleTyping();
  }

  void toggleTyping() {
    closeIntro();
    noted?.cancel();
    setState(() {
      typing = !typing;
      langCard = false;
      speechNote = null;
      offerOffline = false;
    });
    if (typing) focus.requestFocus();
  }

  Future<void> startListening() async {
    // The microphone is already in use for the last sentence.
    if (mic != _Mic.off) return;
    // The microphone must not hear the reply being read.
    if (widget.reader?.speaking.value ?? false) await widget.reader!.stop();
    final speech = widget.speech!;
    Haptic.tap();
    bool ok;
    String? note;
    try {
      ok = await speech.start();
      if (!ok) {
        note = tr3(
            '请在系统设置里允许使用麦克风',
            'Баптаулардан микрофонға рұқсат беріңіз',
            'Разрешите доступ к микрофону в настройках',
            'Allow microphone access in settings',
            ky: 'Жөндөөлөрдөн микрофонго уруксат бериңиз',
            uz: 'Sozlamalarda mikrofonga ruxsat bering');
      }
    } on Object catch (e) {
      // Allowed, and still it would not start: another app has it, or a
      // call is on.
      if (kDebugMode) debugPrint('microphone: $e');
      ok = false;
      note = tr3(
          '麦克风正被别的应用或通话占用',
          'Микрофонды басқа қолданба не қоңырау алып тұр',
          'Микрофон занят другим приложением или звонком',
          'Another app or a call is using the microphone',
          ky: 'Микрофонду башка колдонмо же чалуу ээлеп турат',
          uz: 'Mikrofon boshqa ilova yoki qoʻngʻiroq bilan band');
    }
    if (!mounted) return;
    noted?.cancel();
    setState(() {
      typing = false;
      flash = false;
      mic = ok ? _Mic.listening : _Mic.off;
      bannerShown = false;
      offerOffline = false;
      speechNote = note;
      listenedOn = ok ? VoiceScreens.current : null;
    });
    _animate();
    if (ok) {
      _follow(true);
      limit = Timer(Speech.maxSentence, stopListening);
    }
  }

  Future<void> stopListening() async {
    if (!listening) return;
    limit?.cancel();
    hush?.cancel();
    Haptic.tick();
    _follow(false);
    setState(() {
      mic = _Mic.transcribing;
    });
    var text = '';
    String? note;
    var offer = false;
    try {
      text = (await widget.speech!.heard()).trim();
      if (text.isEmpty) {
        note = tr3('没听清，请再说一次', 'Естілмеді, қайталап айтыңыз',
            'Не расслышал, повторите', "Didn't catch that; say it again",
            ky: 'Түшүнгөн жокмун; кайра айтыңыз',
            uz: 'Tushunmadim; qayta ayting');
      }
    } catch (e) {
      final code = e is ApiFailure ? e.code : VoiceCodes.network;
      final model = OfflineSpeech.standard;
      offer = model != null &&
          !model.ready &&
          (code == ApiCodes.voiceUpstream || code == ApiCodes.voiceUnavailable);
      note = offer
          ? tr3(
              '语音识别服务暂时用不了。点这里，改用手机识别',
              'Сөз тану қызметі қазір істемейді. Телефонда тану үшін осында басыңыз',
              'Сервис распознавания сейчас не работает. Нажмите, чтобы распознавать на телефоне',
              'Speech recognition is down right now. Tap here to use the phone instead',
              ky: 'Сөз таануу кызматы азыр иштебейт. Телефондо таануу үчүн бул жерди басыңыз',
              uz: 'Nutqni tanish xizmati hozir ishlamayapti. Telefonda tanish uchun shu yerni bosing')
          : _failure(code);
    }
    if (!mounted) return;
    setState(() {
      mic = _Mic.off;
      offerOffline = offer;
    });
    // A note that offers something stays for the tap.
    _note(note, stays: offer);
    _animate();
    if (text.isEmpty) return;
    await s.say(text, spoken: true);
  }

  /// Offers the phone's own recognizer, and uses it from then on.
  Future<void> recognizeOnPhone() async {
    final model = OfflineSpeech.standard;
    if (model == null) return;
    final got = await showVoiceDownload(context, model,
        title: tr3('下载语音识别模型', 'Сөз тану моделін жүктеу',
            'Скачать модель распознавания', 'Download the speech model',
            ky: 'Сөз таануу моделин жүктөп алуу',
            uz: 'Nutqni tanish modelini yuklab olish'),
        about: tr3(
            '下载后在手机上识别，录音不上传。',
            'Жүктелген соң телефонда таниды, жазба жіберілмейді.',
            'После загрузки распознаёт на телефоне, запись не отправляется.',
            'Once downloaded, speech is recognized on the phone and the recording is not sent.',
            ky: 'Жүктөлгөндөн кийин телефондо тааныйт, жазуу жөнөтүлбөйт.',
            uz: 'Yuklangach, telefonda taniydi, yozuv yuborilmaydi.'));
    // Null: put away with the download still running.
    if (got == false || (got == null && !model.status.value.busy)) return;
    VoiceSettings.instance.setStt(SttEngine.device);
    if (!mounted) return;
    setState(() {
      speechNote = null;
      offerOffline = false;
    });
  }

  void send([String? text]) {
    final t = (text ?? input.text).trim();
    if (t.isEmpty) return;
    closeIntro();
    input.clear();
    expanded = false;
    // The answer takes the field's place beside the orb.
    typing = false;
    s.say(t, spoken: false);
  }

  /// What this page offers, as things to say: in the editor, about the
  /// rooms of the house on screen.
  List<String> suggestions() {
    final Object? screen = VoiceScreens.current;
    if (screen is DesignHost) {
      final tips =
          designTips(screen.document, screen.currentFloorId, screen.floorBase);
      if (tips.isNotEmpty) return tips;
    }
    final ctx = VoiceScreens.context(s.repos, loggedIn: s.loggedIn());
    final offered = {for (final a in s.executor.registry.offered(ctx)) a.id: a};
    final lang = appLang;
    return [
      for (final id in _suggestionOrder)
        if (offered[id] != null) offered[id]!.examples.of(lang)
    ].take(3).toList();
  }

  /// The sentence changed the open design, so one undo takes it back.
  bool get canUndo {
    final Object? screen = VoiceScreens.current;
    return screen is DesignHost &&
        (s.phase == VoicePhase.done || s.phase == VoicePhase.failed) &&
        changedDesign;
  }

  /// The sentence changed something, even if it failed later on.
  bool get changedDesign => s.steps
      .any((step) => step.result.ok && step.action?.risk == Risk.undoable);

  void undo() {
    final Object? screen = VoiceScreens.current;
    if (screen is DesignHost) screen.undoDesign();
    setState(() => bannerShown = false);
  }

  @override
  Widget build(BuildContext context) {
    // Out of the way on the sign-in page, and for someone not signed in:
    // the assistant acts on an account's own designs.
    if ((VoiceSlot.hidden.value > 0 || !s.loggedIn()) && !active) {
      return const SizedBox.shrink();
    }
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // At rest it shows only where it can do something (not over a
    // settings page, a picture, a dialog), and never over someone
    // typing into the page. A sentence in hand or an answer stays.
    if ((!here || VoiceSlot.moving || keyboard > 0) &&
        !active &&
        !typing &&
        !answering) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lang = appLang;
    final quiet =
        theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    final failed = s.phase == VoicePhase.failed;

    // A floating surface in the app's one style: its fill, a hairline and
    // the soft shadow the tab bar has.
    final tk = YTokens.of(context);
    // Beside the orb what is said has the shape of the bar it covers.
    final beside = this.slot != null &&
        this.slot!.center.dy >= MediaQuery.sizeOf(context).height / 2 &&
        VoiceSlot.speaksBeside;
    final round = beside ? 28.0 : 22.0;
    Widget card(
            {required Widget child, Key? key, EdgeInsets? padding}) =>
        DecoratedBox(
            key: key,
            decoration: BoxDecoration(
                color: tk.card,
                borderRadius: BorderRadius.circular(round),
                border: Border.all(color: tk.line),
                boxShadow: tk.softShadow),
            child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(round),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                    padding: padding ??
                        const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                    child: child)));

    // What came of the sentence, beside the orb. It stays until closed
    // or the next sentence starts.
    final cancelled = failed && s.error == VoiceCodes.cancelled;
    final banner = bannerShown &&
            (s.busy || s.phase == VoicePhase.done || failed)
        ? KeyedSubtree(
            key: _bubble,
            child: card(
                key: const Key('voice-bar'),
                child: InkWell(
                    onTap: () => setState(() => expanded = !expanded),
                    // A long answer scrolls inside its bubble.
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          // What was heard stays above what came of it, so a
                          // wrong word can be told from a wrong deed.
                          if (!s.busy && s.heard.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text('“${s.heard}”',
                                    key: const Key('voice-heard'),
                                    maxLines: expanded ? null : 2,
                                    overflow:
                                        expanded ? null : TextOverflow.ellipsis,
                                    style: quiet)),
                          // Only as wide as its text: a short answer is a
                          // small bubble.
                          Row(
                              mainAxisSize:
                                  beside ? MainAxisSize.max : MainAxisSize.min,
                              children: [
                                Flexible(
                                    fit: beside ? FlexFit.tight : FlexFit.loose,
                                    // The assistant's answer is written out, a few
                                    // letters at a time; status lines just show.
                                    child: _answerText(
                                        typed: !s.busy &&
                                            !failed &&
                                            s.reply.isNotEmpty,
                                        heard: s.busy && s.heard.isNotEmpty,
                                        working: s.busy && s.heard.isEmpty,
                                        failed: !s.busy && failed,
                                        text: s.busy
                                            ? (s.heard.isEmpty
                                                ? tr3('正在处理…', 'Орындалуда…',
                                                    'Выполняю…', 'Working…',
                                                    ky: 'Иштеп жатат…',
                                                    uz: 'Bajarilmoqda…')
                                                : s.heard)
                                            : failed
                                                ? _failure(s.error)
                                                : s.reply.isNotEmpty
                                                    ? s.reply
                                                    : tr3('完成了', 'Дайын',
                                                        'Готово', 'Done',
                                                        ky: 'Даяр',
                                                        uz: 'Tayyor'),
                                        maxLines: expanded ? null : 4,
                                        overflow: expanded
                                            ? null
                                            : TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                color: failed && !cancelled
                                                    ? colors.error
                                                    : null))),
                                // Gone with the reply: closing the bubble or a new
                                // sentence stops the voice.
                                if (widget.reader case final reader?
                                    when reader.available &&
                                        !s.busy &&
                                        !failed &&
                                        ReadAloud.canRead(s.reply))
                                  ReadAloudButton(
                                      reader: reader, text: s.reply),
                                if (canUndo)
                                  TextButton(
                                      key: const Key('voice-undo'),
                                      onPressed: undo,
                                      child: Text(tr3(
                                          '撤销', 'Болдырмау', 'Отменить', 'Undo',
                                          ky: 'Артка кайтаруу',
                                          uz: 'Bekor qilish'))),
                                if (failed &&
                                    !cancelled &&
                                    s.heard.isNotEmpty &&
                                    s.error != ApiCodes.notSignedIn)
                                  TextButton(
                                      key: const Key('voice-retry'),
                                      onPressed: s.retry,
                                      child: Text(tr3('再试一次', 'Қайталау',
                                          'Ещё раз', 'Try again',
                                          ky: 'Кайталоо', uz: 'Qayta'))),
                                // Thinking or acting, the sentence can be given up.
                                if (s.busy)
                                  IconButton(
                                      key: const Key('voice-cancel'),
                                      tooltip: cancelText,
                                      icon: const Icon(YIcons.stop),
                                      onPressed: s.cancel),
                                if (!s.busy)
                                  IconButton(
                                      key: const Key('voice-close'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: closeText,
                                      icon: const Icon(YIcons.close, size: 18),
                                      onPressed: () =>
                                          setState(() => bannerShown = false)),
                              ]),
                          if (s.busy) _Progress(session: s, style: quiet),
                          if (s.steps.isNotEmpty &&
                              (expanded || s.busy || changedDesign))
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (final step in s.steps)
                                        Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                  step.result.ok
                                                      ? YIcons.checkCircle
                                                      : YIcons.alert,
                                                  size: 14,
                                                  color: step.result.ok
                                                      ? colors.primary
                                                      : colors.error),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                  child: Text(
                                                      step.action?.title
                                                              .of(lang) ??
                                                          '?',
                                                      style: quiet)),
                                            ]),
                                    ])),
                          if (briefLine(s.brief).isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(briefLine(s.brief),
                                    key: const Key('voice-brief'),
                                    style: quiet)),
                          if (s.options.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Wrap(spacing: 8, children: [
                                  for (final o in s.options)
                                    ActionChip(
                                        label: Text(o,
                                            style: theme.textTheme.bodyMedium),
                                        onPressed: () => send(o)),
                                ])),
                        ])))))
        : null;

    // Bottom: what is being heard, or the text field.
    // While it listens, one word; the orb's turning arc says the rest.
    final hint = listening
        ? tr3('在听…', 'Тыңдап тұрмын…', 'Слушаю…', 'Listening…',
            ky: 'Угуп жатам…', uz: 'Tinglayapman…')
        : transcribing
            ? null
            : speechNote;
    final pill = typing
        ? card(
            padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      key: const Key('voice-input'),
                      controller: input,
                      focusNode: focus,
                      enabled: !s.busy,
                      textInputAction: TextInputAction.send,
                      onSubmitted: send,
                      // Plain text in the pill, whatever the app's
                      // field style.
                      decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          hintText: tr3('想做什么？', 'Не істейміз?', 'Что сделать?',
                              'What should I do?',
                              ky: 'Эмне кылайын?', uz: 'Nima qilay?')))),
              if (widget.speech != null)
                IconButton(
                    key: const Key('voice-mic'),
                    tooltip: tr3('说话（哈萨克语）', 'Сөйлеу', 'Говорить (по-казахски)',
                        'Speak (in Kazakh)',
                        ky: 'Сүйлөңүз (казакча)', uz: 'Gapiring (qozoqcha)'),
                    icon: const YusalIcon(YIcon.mic),
                    onPressed: s.busy ? null : startListening),
              IconButton(
                  tooltip: sendText,
                  icon: const Icon(YIcons.arrowUp),
                  onPressed: s.busy ? null : send),
            ]))
        : hint != null
            ? GestureDetector(
                key: const Key('voice-pill'),
                onTap: offerOffline && !listening ? recognizeOnPhone : null,
                child: card(
                    padding: listening
                        ? const EdgeInsets.fromLTRB(16, 0, 2, 0)
                        : null,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                          child: Text(hint,
                              style: speechNote != null && !listening
                                  ? TextStyle(color: colors.error)
                                  : null)),
                      // Said the wrong thing: drop it, nothing is sent.
                      if (listening)
                        IconButton(
                            key: const Key('voice-listen-cancel'),
                            visualDensity: VisualDensity.compact,
                            tooltip: cancelText,
                            icon: const Icon(YIcons.close, size: 18),
                            onPressed: cancelListening),
                      // Rather type: the sentence so far is dropped.
                      if (listening)
                        IconButton(
                            key: const Key('voice-keyboard'),
                            visualDensity: VisualDensity.compact,
                            tooltip: tr3('打字', 'Жазу', 'Написать', 'Type',
                                ky: 'Жазуу', uz: 'Yozish'),
                            icon: const Icon(YIcons.edit, size: 18),
                            onPressed: () async {
                              limit?.cancel();
                              _follow(false);
                              noted?.cancel();
                              await widget.speech!.audio.stopRecording();
                              setState(() => mic = _Mic.off);
                              _animate();
                              toggleTyping();
                            }),
                    ])))
            : null;
    final tips = typing && !s.busy && input.text.isEmpty && !bannerShown
        ? suggestions()
        : const <String>[];
    // What the orb is and what to say to it, until it is first used.
    // Only on the tabs: over a page that keeps a slot, or a page opened
    // over a tab (a cooperation, a demand), it would cover the work.
    final welcome = intro &&
            onTab &&
            this.slot == null &&
            !active &&
            !typing &&
            !bannerShown &&
            pill == null
        ? card(
            key: const Key('voice-intro'),
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                        child: Text(
                            widget.speech != null
                                ? tr3(
                                    '点一下，说出你想做的',
                                    'Басып, не керегін айтыңыз',
                                    'Нажмите и скажите, что сделать',
                                    'Tap and say what you want',
                                    ky: 'Басып, эмне керегин айтыңыз',
                                    uz: 'Bosing va nima kerakligini ayting')
                                : tr3(
                                    '点一下，写下你想做的',
                                    'Басып, не керегін жазыңыз',
                                    'Нажмите и напишите, что сделать',
                                    'Tap and type what you want',
                                    ky: 'Басып, эмне керегин жазыңыз',
                                    uz: 'Bosing va nima kerakligini yozing'),
                            style: theme.textTheme.titleSmall)),
                    IconButton(
                        key: const Key('voice-intro-close'),
                        visualDensity: VisualDensity.compact,
                        tooltip: tr3('知道了', 'Түсінікті', 'Понятно', 'Got it',
                            ky: 'Түшүндүм', uz: 'Tushundim'),
                        icon: const Icon(YIcons.close, size: 18),
                        onPressed: closeIntro),
                  ]),
                  const SizedBox(height: 6),
                  Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Wrap(spacing: 8, runSpacing: 6, children: [
                        for (final tip in suggestions())
                          ActionChip(
                              label:
                                  Text(tip, style: theme.textTheme.bodyMedium),
                              onPressed: () => send(tip)),
                      ])),
                ]))
        : null;

    // On a page's slot the orb is the slot's size; in the top half of
    // the screen what it says opens downwards, away from the edge.
    final screen = MediaQuery.sizeOf(context);
    final slot = this.slot;
    final orbSize = slot?.shortestSide.clamp(36.0, 52.0) ?? 52.0;
    final down = slot != null && slot.center.dy < screen.height / 2;
    final parts = [
      if (tips.isNotEmpty)
        Padding(
            padding: EdgeInsets.only(top: down ? 8 : 0, bottom: down ? 0 : 8),
            child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final tip in tips)
                    ActionChip(
                        avatar: const Icon(YIcons.idea, size: 16),
                        label: Text(tip, style: theme.textTheme.bodyMedium),
                        onPressed: () => send(tip)),
                ])),
      if (welcome != null)
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420), child: welcome),
      if (langCard && !active)
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: card(
                key: const Key('voice-languages'),
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(spokenLanguages, style: theme.textTheme.bodyMedium),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(
                            key: const Key('voice-languages-type'),
                            onPressed: () => hearLanguages(speak: false),
                            child: Text(tr3('打字', 'Жазу', 'Написать', 'Type',
                                ky: 'Жазуу', uz: 'Yozish'))),
                        TextButton(
                            key: const Key('voice-languages-speak'),
                            onPressed: () => hearLanguages(speak: true),
                            child: Text(tr3('说话', 'Сөйлеу', 'Говорить', 'Speak',
                                ky: 'Сүйлөө', uz: 'Gapirish'))),
                      ]),
                    ]))),
      if (banner != null)
        Container(
            constraints: BoxConstraints(
                minHeight: orbSize,
                maxWidth: 420,
                maxHeight: screen.height * 0.45),
            margin: EdgeInsets.only(
                top: pill != null && down ? 8 : 0,
                bottom: pill != null && !down ? 8 : 0),
            child: beside
                ? ConstrainedBox(
                    constraints: const BoxConstraints(
                        minWidth: double.infinity, minHeight: 54),
                    child: banner)
                : Align(
                    alignment: Alignment.centerRight,
                    heightFactor: 1,
                    child: banner)),
      // As tall as the orb, so the two share a centre line.
      if (pill != null)
        Container(
            constraints: BoxConstraints(minHeight: orbSize),
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420), child: pill)),
    ];

    // At rest the page's slot draws it: nothing is handed over while
    // pages move, so nothing can blink.
    final orbButton = Opacity(
        opacity: slot != null && VoiceSlot.holding.value ? 0 : 1,
        alwaysIncludeSemantics: true,
        child: Semantics(
            button: true,
            label: listening
                ? tr3('说完了', 'Айтып болдым', 'Готово', 'Done',
                    ky: 'Даяр', uz: 'Tayyor')
                : tr3('语音操作', 'Дауыспен басқару', 'Голосовое управление',
                    'Voice control',
                    ky: 'Үн менен башкаруу', uz: 'Ovozli boshqaruv'),
            child: GestureDetector(
                key: const Key('voice-button'),
                onTapDown: (_) => setState(() => pressed = true),
                onTapCancel: () => setState(() => pressed = false),
                onTapUp: (_) => setState(() => pressed = false),
                onTap: orb,
                onLongPress: () {
                  setState(() => pressed = false);
                  Haptic.thud();
                  toggleTyping();
                },
                child: AnimatedScale(
                    scale: pressed ? 0.9 : 1,
                    duration: Motion.press,
                    curve: Curves.easeOut,
                    child: _Orb(
                        size: orbSize,
                        glow: glow,
                        level: level,
                        mood: mood,
                        // Its own mark in every state; only closing the typed bar
                        // shows another sign.
                        icon: !listening && typing && widget.speech == null
                            ? YIcons.close
                            : null)))));
    final bubbles = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: down ? parts.reversed.toList() : parts);
    final padding = MediaQuery.viewPaddingOf(context);
    // With the keyboard up the page's buttons are under it anyway.
    final (lift, clearEnd) =
        slot == null || keyboard > 0 ? (0.0, 0.0) : VoiceSlot.room;
    final edged = Padding(
        padding: EdgeInsets.only(right: math.max(16, clearEnd)),
        child: bubbles);

    // Transparent: taps between the parts reach the page.
    return Material(
        type: MaterialType.transparency,
        child: Stack(children: [
          if (slot == null)
            // No place kept for it: the bottom right corner, what it says
            // beside it.
            Positioned(
                left: 16,
                right: 16,
                bottom: keyboard > 0 ? keyboard + 12 : padding.bottom + 20,
                child:
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: bubbles),
                  const SizedBox(width: 10),
                  orbButton,
                ]))
          else if (beside)
            // On the page's slot, and what it says takes the bar's place
            // beside it: nothing opens over the page.
            Positioned(
                left: 16,
                right: math.max(0, screen.width - slot.right),
                bottom: keyboard > 0
                    ? math.max(keyboard + 12, screen.height - slot.bottom)
                    : screen.height - slot.bottom,
                child:
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: bubbles),
                  if (parts.isNotEmpty) const SizedBox(width: 10),
                  orbButton,
                ]))
          else
            // On the page's slot; what it says opens above it, or below a
            // slot in the top half of the screen, clear of what is beside
            // the slot.
            Positioned(
                left: 16,
                right: 0,
                top: down ? slot.top : null,
                bottom: down
                    ? null
                    : keyboard > 0
                        ? math.max(keyboard + 12, screen.height - slot.bottom)
                        : screen.height - slot.bottom,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (!down) edged,
                      if (!down && parts.isNotEmpty) SizedBox(height: 8 + lift),
                      Padding(
                          padding: EdgeInsets.only(
                              right: math.max(0, screen.width - slot.right)),
                          child: orbButton),
                      if (down && parts.isNotEmpty) const SizedBox(height: 8),
                      if (down) edged,
                    ])),
        ]));
  }
}

/// Where the sentence in hand is, and how long it has taken once that is
/// long enough to wonder: a whole house takes the assistant a minute or two.
class _Progress extends StatefulWidget {
  const _Progress({required this.session, this.style});
  final VoiceSession session;
  final TextStyle? style;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  late final Timer tick;

  /// Seconds since the sentence in hand began, counted here so the count
  /// follows the app's own clock.
  int seconds = 0;
  DateTime? counting;

  @override
  void initState() {
    super.initState();
    counting = widget.session.started;
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        if (!identical(counting, widget.session.started)) {
          counting = widget.session.started;
          seconds = 0;
        }
        seconds++;
      });
    });
  }

  @override
  void dispose() {
    tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final where = s.phase == VoicePhase.acting
        ? tr3('正在改图', 'Сызба өзгеріп жатыр', 'Меняю чертёж',
            'Changing the drawing',
            ky: 'Чийме өзгөрүп жатат', uz: 'Chizma oʻzgarmoqda')
        : s.steps.isEmpty
            ? tr3('在想怎么做', 'Ойланып жатыр', 'Думаю', 'Thinking',
                ky: 'Ойлонуп жатат', uz: 'Oʻylayapman')
            : tr3('在看结果', 'Нәтижені қарап жатыр', 'Проверяю результат',
                'Checking the result',
                ky: 'Жыйынтыкты карап жатат', uz: 'Natijani tekshiryapman');
    return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
            seconds < 10
                ? where
                : '$where · ${tr3('$seconds 秒', '$seconds с', '$seconds с', '$seconds s', ky: '$seconds сек', uz: '$seconds s')}',
            key: const Key('voice-progress'),
            style: widget.style));
  }
}

/// The microphone: off, hearing a sentence, or turning it into text.
/// off → listening (tap the orb) → transcribing (tap again, or the time
/// limit) → off; tapping the pill while listening goes straight to off.
enum _Mic { off, listening, transcribing }

/// What the orb is doing; each has its own colours.
enum _Mood { idle, listening, thinking, done, failed }

/// The assistant's button: a flat disc the height of the tab bar beside
/// it, holding a microphone. The disc says the state by its fill (the
/// page's surface at rest, the accent while it listens, the soft accent
/// while it thinks) and the microphone by changing shape; a halo follows
/// the voice, an arc runs round the rim while it works, and a done or
/// failed sentence answers once, then the microphone comes back. No glass
/// and no gradient.
class _Orb extends StatefulWidget {
  const _Orb(
      {required this.size,
      required this.glow,
      required this.mood,
      this.level,
      this.icon});
  final double size;
  final Animation<double> glow;
  final _Mood mood;

  /// How loud the voice is, 0 to 1; the bars and the halo follow it.
  final Animation<double>? level;

  /// Shown in place of the mark (closing the typed bar).
  final IconData? icon;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  // A short shake when a sentence fails: the button says no.
  late final shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(_Orb old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood &&
        widget.mood == _Mood.failed &&
        !Motion.reduced(context)) {
      shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final size = widget.size;
    final mood = widget.mood;
    final (fill, ink) = switch (mood) {
      _Mood.idle => (t.ink, t.card),
      _Mood.listening => (t.accent, t.accentInk),
      _Mood.thinking => (t.accentSoft, t.accent),
      _Mood.done => (t.card, t.ok),
      _Mood.failed => (t.card, t.crit),
    };
    final state = switch (mood) {
      _Mood.idle => AssistantState.rest,
      _Mood.listening => AssistantState.listening,
      _Mood.thinking => AssistantState.thinking,
      _Mood.done => AssistantState.done,
      _Mood.failed => AssistantState.failed,
    };
    final level = widget.level;
    final still = Motion.reduced(context);
    final disc = AnimatedContainer(
        duration: still ? Duration.zero : Motion.base,
        curve: Motion.settle,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border:
                Border.all(color: mood == _Mood.listening ? t.accent : t.line),
            // Lifted like the tab bar beside it.
            boxShadow: t.softShadow),
        child: widget.icon != null
            ? Icon(widget.icon, color: ink, size: size * 0.46)
            : AssistantMark(
                key: const Key('voice-mark'),
                color: ink,
                size: size * 0.6,
                state: state,
                level: level,
                phase: widget.glow));
    return AnimatedBuilder(
        animation: shake,
        builder: (context, child) => Transform.translate(
            offset: Offset(
                5 * math.sin(shake.value * math.pi * 4) * (1 - shake.value), 0),
            child: child),
        child: Stack(
            key: Key('orb-${switch (mood) {
              _Mood.idle || _Mood.done || _Mood.failed => 'rest',
              _Mood.listening => 'listening',
              _Mood.thinking => 'thinking',
            }}'),
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // A soft halo that grows with the voice.
              if (level != null)
                FadeTransition(
                    opacity: level.drive(Tween(begin: 0, end: 0.24)),
                    child: ScaleTransition(
                        scale: level.drive(Tween(begin: 1, end: 1.55)),
                        child: SizedBox.square(
                            dimension: size,
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: t.accent))))),
              disc,
              // Working: one arc runs round the rim.
              IgnorePointer(
                  child: AnimatedOpacity(
                      opacity: mood == _Mood.thinking ? 1 : 0,
                      duration: still ? Duration.zero : Motion.fast,
                      child: CustomPaint(
                          size: Size.square(size),
                          painter: _RimPainter(widget.glow, t.accent)))),
              // The sentence landed: one ring leaves the button.
              if (mood == _Mood.done || mood == _Mood.failed)
                IgnorePointer(
                    child: SizedBox.square(
                        dimension: size,
                        child: OverflowBox(
                            maxWidth: size * 2.2,
                            maxHeight: size * 2.2,
                            child: SnapPulse(
                                key: ValueKey(mood),
                                color: mood == _Mood.done ? t.ok : t.crit,
                                size: size * 2.2)))),
            ]));
  }
}

/// [_Orb] at rest, drawn by the page's own bar while the live one is away.
class _StillOrb extends StatelessWidget {
  const _StillOrb(this.size);
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ExcludeSemantics(
        child: DecoratedBox(
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.ink,
                border: Border.all(color: t.line),
                boxShadow: t.softShadow),
            child:
                Center(child: AssistantMark(color: t.card, size: size * 0.6))));
  }
}

/// A quarter of the rim, going round.
class _RimPainter extends CustomPainter {
  _RimPainter(this.turn, this.color) : super(repaint: turn);
  final Animation<double> turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final start = 2 * math.pi * turn.value * 2 - math.pi / 2;
    canvas.drawArc(
        rect,
        start,
        math.pi / 2,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.color != color;
}

/// Puts the voice bar over every page. Wraps the app's content in
/// `MaterialApp.builder`; shows nothing unless voice is built in, the
/// device is a phone or tablet and the backend serves voice.
class VoiceHost extends StatefulWidget {
  const VoiceHost(
      {super.key,
      required this.navigator,
      required this.repos,
      required this.voice,
      required this.child,
      this.audio,
      this.enabled = voiceBuiltIn});
  final GlobalKey<NavigatorState> navigator;
  final VoiceRepositories repos;

  /// The assistant behind the bar; it may also turn speech into text.
  final VoiceBackend voice;
  final Widget child;

  /// The microphone; without it, or with a backend that does
  /// no speech, the bar is typed-only. Disposed with this widget.
  final AudioDevice? audio;
  final bool enabled;

  @override
  State<VoiceHost> createState() => _VoiceHostState();
}

class _VoiceHostState extends State<VoiceHost> {
  VoiceSession? session;
  OverlayEntry? entry;
  ReplyReader? reader;

  @override
  void initState() {
    super.initState();
    final repos = widget.repos;
    final backend = widget.voice;
    final audio = widget.audio;
    if (!widget.enabled || !voicePlatform) return;
    final s = session = VoiceSession(
        backend: backend,
        executor: ActionExecutor(appActions,
            confirm: (action, args) =>
                confirmAction(widget.navigator.currentContext!, action, args),
            warn: (action, args, caution) => warnAction(
                widget.navigator.currentContext!, action, args, caution),
            askBeforeChanges: () => VoiceSettings.instance.askChosen
                ? VoiceSettings.instance.askBeforeChanges
                : null),
        repos: repos,
        loggedIn: () => repos.session.currentAccount != null,
        sessionId: const Uuid().v4());
    VoiceSession.current = s;
    VoiceSlot.wanted = s.loggedIn;
    VoiceSlot.still = _StillOrb.new;
    final reader = this.reader = ReplyReader(
        device: ReadAloud.instance,
        server: switch (backend) {
          final SpeechSynth synth => synth,
          _ => null,
        });
    ReplyReader.current = reader;
    // Reads which on-device models are installed; nothing is downloaded.
    for (final VoiceModel? m in [
      ReadAloud.instance,
      OfflineSpeech.standard,
      OfflineSpeech.accurate
    ]) {
      m?.start().catchError((Object e) {
        if (kDebugMode) debugPrint('voice model: $e');
      });
    }
    // In the navigator's overlay, not a route: pages stay "current" for
    // voice while the bar is open, and its text field has an overlay.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final overlay = widget.navigator.currentState?.overlay;
      if (!mounted || overlay == null) return;
      entry = OverlayEntry(
          builder: (context) => Positioned.fill(
              child: VoiceBar(
                  session: s,
                  speech: switch (backend) {
                    final SpeechBackend speaker when audio != null =>
                      Speech(ChosenSpeech(server: speaker), audio),
                    _ => null,
                  },
                  reader: reader)));
      overlay.insert(entry!);
    });
  }

  @override
  void dispose() {
    entry?.remove();
    if (VoiceSession.current == session) {
      VoiceSession.current = null;
      VoiceSlot.wanted = VoiceSlot.never;
      VoiceSlot.still = null;
      VoiceSlot.holding.value = false;
    }
    session?.dispose();
    if (identical(ReplyReader.current, reader)) ReplyReader.current = null;
    reader?.dispose();
    widget.audio?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What the assistant has noted of the house it is asking about, in one
/// line: "12 × 13 м · 2 қабат · 3 жатын бөлме". Empty when nothing is.
String briefLine(Map<String, Object?> brief) {
  String n(Object? v) =>
      v is num && v == v.roundToDouble() ? '${v.round()}' : '$v';
  final width = brief['width_m'];
  final depth = brief['depth_m'];
  final entrance = switch (brief['entrance']) {
    'north' =>
      tr3('北', 'солтүстік', 'север', 'north', ky: 'түндүк', uz: 'shimol'),
    'east' => tr3('东', 'шығыс', 'восток', 'east', ky: 'чыгыш', uz: 'sharq'),
    'south' => tr3('南', 'оңтүстік', 'юг', 'south', ky: 'түштүк', uz: 'janub'),
    'west' => tr3('西', 'батыс', 'запад', 'west', ky: 'батыш', uz: 'gʻarb'),
    _ => null,
  };
  return [
    if (width != null && depth != null)
      '${n(width)} × ${n(depth)} ${tr3('米', 'м', 'м', 'm', ky: 'м', uz: 'm')}'
    else if (brief['area_m2'] case final area?)
      '${n(area)} ${tr3('平米', 'м²', 'м²', 'm²', ky: 'м²', uz: 'm²')}',
    if (brief['floors'] case final floors?)
      tr3('${n(floors)} 层', '${n(floors)} қабат', 'этажей: ${n(floors)}',
          'floors: ${n(floors)}',
          ky: 'кабаттар: ${n(floors)}', uz: 'qavatlar: ${n(floors)}'),
    if (brief['bedrooms'] case final bedrooms?)
      tr3('${n(bedrooms)} 间卧室', '${n(bedrooms)} жатын бөлме',
          'спален: ${n(bedrooms)}', 'bedrooms: ${n(bedrooms)}',
          ky: 'уктоочу бөлмөлөр: ${n(bedrooms)}',
          uz: 'yotoqxonalar: ${n(bedrooms)}'),
    if (entrance != null)
      tr3('入口朝$entrance', 'кіреберіс: $entrance', 'вход: $entrance',
          'entrance: $entrance',
          ky: 'кире бериш: $entrance', uz: 'kirish: $entrance'),
  ].join(' · ');
}
