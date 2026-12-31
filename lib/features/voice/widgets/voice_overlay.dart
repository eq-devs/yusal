import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/service/voice/voice_settings.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/service/voice/read_aloud.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/service/voice/offline_speech.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/voice/widgets/voice_bar.dart';
import 'package:yusal/features/voice/widgets/voice_dialogs.dart';
import 'package:yusal/features/voice/widgets/voice_orb.dart';

export 'package:yusal/features/shared/ui/voice_slot.dart';
export 'package:yusal/features/voice/widgets/voice_bar.dart';
export 'package:yusal/features/voice/widgets/voice_dialogs.dart';
export 'package:yusal/features/voice/widgets/voice_lines.dart' show briefLine;

/// Voice control is built into every build.
const voiceBuiltIn = true;

/// Voice control is for phones and tablets only.
bool get voicePlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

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

  /// Puts up a question about a call and takes it away again, unanswered,
  /// when the sentence is stopped: a yes to it would do nothing.
  Future<T> _untilStopped<T>(Future<T> Function() ask) async {
    final s = session!;
    late final VoidCallback look;
    look = () {
      if (s.busy) return;
      s.removeListener(look);
      widget.navigator.currentState?.pop();
    };
    s.addListener(look);
    try {
      return await ask();
    } finally {
      s.removeListener(look);
    }
  }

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
            confirm: (action, args) => _untilStopped(() =>
                confirmAction(widget.navigator.currentContext!, action, args)),
            warn: (action, args, caution) => _untilStopped(() => warnAction(
                widget.navigator.currentContext!, action, args, caution)),
            askBeforeChanges: () => VoiceSettings.instance.askChosen
                ? VoiceSettings.instance.askBeforeChanges
                : null),
        repos: repos,
        loggedIn: () => repos.session.currentAccount != null,
        sessionId: const Uuid().v4());
    VoiceSession.current = s;
    VoiceSlot.wanted = s.loggedIn;
    VoiceSlot.still = StillVoiceOrb.new;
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
