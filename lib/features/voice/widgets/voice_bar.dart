/// The orb and what is said beside it: listening, typing and the outcome.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/voice/voice_settings.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/voice/read_aloud.dart';
import 'package:yusal/features/voice/actions/tips.dart';
import 'package:yusal/features/voice/widgets/read_aloud_button.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/service/voice/offline_speech.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/features/voice/widgets/voice_dialogs.dart';
import 'package:yusal/features/voice/widgets/voice_lines.dart';
import 'package:yusal/features/voice/widgets/voice_orb.dart';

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

  OrbMood get mood => listening
      ? OrbMood.listening
      : transcribing || s.busy
          ? OrbMood.thinking
          : !flash
              ? OrbMood.idle
              : s.phase == VoicePhase.failed
                  ? OrbMood.failed
                  : s.phase == VoicePhase.done
                      ? OrbMood.done
                      : OrbMood.idle;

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
        mood == OrbMood.idle;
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
        if (!mounted || expanded || (widget.reader?.speaking.value ?? false)) {
          return;
        }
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

  /// Asks for the user's agreement. The bar lies over dialogs, so its
  /// field is away meanwhile; after "no" it is back with what was typed.
  Future<bool> _consent() async {
    final field = typing;
    setState(() => typing = false);
    final yes = await voiceConsent(context);
    if (!mounted) return false;
    if (!yes) setState(() => typing = field);
    return yes;
  }

  Future<void> startListening() async {
    // The microphone is already in use for the last sentence.
    if (mic != _Mic.off) return;
    if (!VoiceSettings.instance.consented && !await _consent()) return;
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
          : voiceFailure(code);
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

  Future<void> send([String? text]) async {
    final t = (text ?? input.text).trim();
    if (t.isEmpty) return;
    if (!VoiceSettings.instance.consented && !await _consent()) return;
    closeIntro();
    input.clear();
    expanded = false;
    // The answer takes the field's place beside the orb.
    typing = false;
    await s.say(t, spoken: false);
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
                                    child: answerText(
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
                                                ? voiceFailure(s.error)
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
                          if (s.busy) VoiceProgress(session: s, style: quiet),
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
                    child: VoiceOrb(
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

/// The microphone: off, hearing a sentence, or turning it into text.
/// off → listening (tap the orb) → transcribing (tap again, or the time
/// limit) → off; tapping the pill while listening goes straight to off.
enum _Mic { off, listening, transcribing }
