import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../services/audio_now_playing_service.dart';
import '../services/storage_service.dart';
import '../theme/netflix_theme.dart';
import '../widgets/stream_sheet.dart';
import '../widgets/tv_focus.dart';

enum _PlayerOverlayTab {
  none,
  audioAndSubs,
  episodes,
  titulkySearch,
  speedAndZoom,
}

class PipSession {
  final PlayContext ctx;
  final StreamItem stream;
  final ResolvedStream resolved;
  final AppState appState;
  Duration position;
  Duration duration;

  PipSession({
    required this.ctx,
    required this.stream,
    required this.resolved,
    required this.appState,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });
}

class PipController extends ChangeNotifier {
  static final PipController instance = PipController._();
  PipController._();

  PipSession? _session;
  PipSession? get session => _session;
  bool get hasActivePip => _session != null;

  void enterPip(PipSession s) {
    _session = s;
    notifyListeners();
  }

  PipSession? detachForMaximize() {
    final s = _session;
    _session = null;
    notifyListeners();
    return s;
  }

  Future<void> closePip() async {
    final s = _session;
    if (s == null) return;
    _session = null;
    notifyListeners();
    await s.appState.recordWatchProgress(
      s.ctx,
      positionSec: s.position.inSeconds,
      durationSec: s.duration.inSeconds,
    );
  }
}

class PlayerScreen extends StatefulWidget {
  final PlayContext ctx;
  final StreamItem stream;
  final ResolvedStream resolved;

  const PlayerScreen({
    super.key,
    required this.ctx,
    required this.stream,
    required this.resolved,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const Duration _hudAutoHideDelay = Duration(seconds: 4);

  late final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];

  final FocusNode _rootFocusNode = FocusNode(debugLabel: 'player_root');
  final FocusNode _playPauseNode = FocusNode(debugLabel: 'hud_btn_play_pause');
  final FocusNode _rewindNode = FocusNode(debugLabel: 'hud_btn_rewind');
  final FocusNode _forwardNode = FocusNode(debugLabel: 'hud_btn_forward');
  final FocusNode _nextEpNode = FocusNode(debugLabel: 'hud_btn_next_ep');
  final FocusNode _episodesBtnNode = FocusNode(debugLabel: 'hud_btn_episodes');
  final FocusNode _audioSubsBtnNode = FocusNode(debugLabel: 'hud_btn_audio_subs');
  final FocusNode _speedBtnNode = FocusNode(debugLabel: 'hud_btn_speed');
  final FocusNode _sourcesBtnNode = FocusNode(debugLabel: 'hud_btn_sources');

  final FocusScopeNode _overlayScopeNode =
      FocusScopeNode(debugLabel: 'player_overlay_scope');
  final FocusNode _titulkyInputNode = FocusNode(debugLabel: 'titulky_input_node');
  late final TextEditingController _titulkyCtrl = TextEditingController();

  Timer? _hudTimer;
  Timer? _saveTimer;
  Timer? _seekFeedbackTimer;
  Timer? _countdownTimer;

  final ValueNotifier<Duration> _positionNotifier =
      ValueNotifier(Duration.zero);
  final ValueNotifier<String> _subtitleTextNotifier = ValueNotifier('');

  bool _disposed = false;
  bool _showHud = true;
  bool _isPlaying = true;
  bool _isBuffering = true;
  Duration _duration = Duration.zero;

  Tracks _tracks = const Tracks();
  AudioTrack _activeAudio = AudioTrack.auto();
  SubtitleTrack _activeSub = SubtitleTrack.auto();
  bool _didAutoSelectTracks = false;
  String? _externalSubUri;
  String? _externalSubTitle;

  _PlayerOverlayTab _activeOverlay = _PlayerOverlayTab.none;

  int? _seekFeedbackSec;
  int _seekPulseSeq = 0;

  double _playbackSpeed = 1.0;
  bool _zoomFit = false;
  double _subDelaySec = 0.0;

  bool _titulkySearching = false;
  String? _titulkyErr;
  String? _titulkyBusyId;
  List<TitulkyItem> _titulkyResults = [];

  int _nextEpisodeCountdown = -1;
  bool _navigatedNext = false;
  int? _pendingResumeSec;
  String _lastScrobbleState = '';
  late AppState _appState;

  @override
  void initState() {
    super.initState();
    StorageService.applyPreferredOrientation(forceLandscape: true);
    unawaited(WakelockPlus.enable());

    // 1. Inicializace přehrávače
    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'KinoPlus TV',
        bufferSize: 150 * 1024 * 1024,
      ),
    );

    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    final baseQuery = widget.ctx.titleOrig.isNotEmpty
        ? widget.ctx.titleOrig
        : widget.ctx.titleCs;
    _titulkyCtrl.text = (widget.ctx.mediaType == 'tv' &&
            widget.ctx.season != null &&
            widget.ctx.episode != null)
        ? '$baseQuery S${widget.ctx.season.toString().padLeft(2, '0')}E${widget.ctx.episode.toString().padLeft(2, '0')}'
        : baseQuery;

    _bindPlayerEvents();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _playPauseNode.requestFocus();
        _startPlayback();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _appState = AppStateScope.of(context);
  }

  void _bindPlayerEvents() {
    _subs.add(_player.stream.playing.listen((playing) {
      if (_disposed || !mounted) return;
      setState(() => _isPlaying = playing);
      if (playing) {
        if (_lastScrobbleState != 'start') {
          _lastScrobbleState = 'start';
          _sendTraktScrobble('start');
        }
        _resetHudTimer();
      } else {
        if (_lastScrobbleState == 'start') {
          _lastScrobbleState = 'pause';
          _sendTraktScrobble('pause');
        }
        _hudTimer?.cancel();
        if (!_showHud && _activeOverlay == _PlayerOverlayTab.none) {
          setState(() => _showHud = true);
        }
      }
    }));

    _subs.add(_player.stream.buffering.listen((buffering) {
      if (_disposed || !mounted) return;
      if (_isBuffering != buffering) {
        setState(() => _isBuffering = buffering);
      }
    }));

    _subs.add(_player.stream.position.listen((pos) {
      if (_disposed || !mounted) return;
      _positionNotifier.value = pos;
      _checkNextEpisodeCountdown(pos);
    }));

    _subs.add(_player.stream.duration.listen((dur) {
      if (_disposed || !mounted) return;
      if (dur > Duration.zero && dur != _duration) {
        setState(() => _duration = dur);
        if (_pendingResumeSec != null &&
            dur.inSeconds > 60 &&
            _positionNotifier.value.inSeconds < 10) {
          final target = Duration(seconds: _pendingResumeSec!);
          _pendingResumeSec = null;
          unawaited(_seekTo(target));
        }
      }
    }));

    _subs.add(_player.stream.tracks.listen((tracks) {
      if (_disposed || !mounted) return;
      setState(() => _tracks = tracks);
      if (!_didAutoSelectTracks &&
          (tracks.audio.length > 2 || tracks.subtitle.length > 2)) {
        _didAutoSelectTracks = true;
        unawaited(_autoSelectAudioAndSubtitles(tracks));
      }
    }));

    _subs.add(_player.stream.track.listen((track) {
      if (_disposed || !mounted) return;
      setState(() {
        _activeAudio = track.audio;
        if (_externalSubUri == null || track.subtitle.id != 'auto') {
          _activeSub = track.subtitle;
        }
      });
    }));

    _subs.add(_player.stream.subtitle.listen((lines) {
      if (_disposed || !mounted) return;
      final text = lines.where((l) => l.trim().isNotEmpty).join('\n').trim();
      if (_subtitleTextNotifier.value != text) {
        _subtitleTextNotifier.value = text;
      }
    }));

    _subs.add(_player.stream.completed.listen((completed) {
      if (!completed || _disposed || !mounted) return;
      _lastScrobbleState = 'stop';
      _sendTraktScrobble('stop');
      _saveProgress();
      if (_nextEpisode != null) {
        unawaited(_goToNextEpisode());
      } else {
        Navigator.of(context).maybePop();
      }
    }));

    _subs.add(_player.stream.error.listen((err) {
      if (_disposed || !mounted || err.trim().isEmpty) return;
      setState(() => _isBuffering = false);
      NetflixTheme.showIosToast(context, err, isError: true);
    }));
  }

  Future<void> _startPlayback() async {
    final native = _player.platform;
    if (native is NativePlayer) {
      try {
        // Optimální nastavení pro všechny formáty (MKV, MP4, AVI, TS, WebM) + 4K HDR10 / AC3 / DTS
        await native.setProperty('hwdec', 'auto-safe');
        await native.setProperty('vo', 'gpu');
        await native.setProperty('ao', 'audiotrack,opensles');
        await native.setProperty('demuxer-max-bytes', '157286400');
        await native.setProperty('cache', 'yes');
        await native.setProperty('tone-mapping', 'bt.2390');
        await native.setProperty('volume-max', '200');
        await native.setProperty('sub-auto', 'no');
      } catch (_) {}
    }

    final savedSec = _appState.getSavedPositionSec(widget.ctx);
    if (savedSec > 10) _pendingResumeSec = savedSec;

    try {
      await _player.open(
        Media(
          widget.resolved.url,
          httpHeaders: widget.resolved.headers,
          start: _pendingResumeSec != null && _pendingResumeSec! > 10
              ? Duration(seconds: _pendingResumeSec!)
              : null,
        ),
        play: true,
      );
      _pendingResumeSec = null;
    } catch (e) {
      if (mounted) {
        setState(() => _isBuffering = false);
        NetflixTheme.showIosToast(
          context,
          'Chyba otevření streamu: $e',
          isError: true,
        );
      }
      return;
    }

    if (!mounted || _disposed) return;
    if (_appState.settings.autoSubtitlesForeign) {
      unawaited(_loadExternalSubtitles());
    }

    _resetHudTimer();
    _saveTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      _saveProgress();
    });
  }

  Future<void> _autoSelectAudioAndSubtitles(Tracks tracks) async {
    final preferOrig = _appState.settings.preferredLanguage == 2;
    AudioTrack? czAudio;
    for (final a in tracks.audio) {
      if (a.id == 'no' || a.id == 'auto') continue;
      final meta = '${a.language ?? ''} ${a.title ?? ''}'.toLowerCase();
      if (meta.contains('cs') ||
          meta.contains('ces') ||
          meta.contains('cze') ||
          meta.contains('czech') ||
          meta.contains('česk') ||
          meta.contains('sk') ||
          meta.contains('slk') ||
          meta.contains('slo') ||
          meta.contains('slovak')) {
        czAudio = a;
        break;
      }
    }
    if (czAudio != null && !preferOrig) {
      await _player.setAudioTrack(czAudio);
      if (_appState.settings.subtitleMode == 0 && _externalSubUri == null) {
        await _player.setSubtitleTrack(SubtitleTrack.no());
      }
      return;
    }
    if (_appState.settings.autoSubtitlesForeign &&
        _appState.settings.subtitleMode != 2 &&
        _externalSubUri == null) {
      for (final s in tracks.subtitle) {
        if (s.id == 'no' || s.id == 'auto') continue;
        final meta = '${s.language ?? ''} ${s.title ?? ''}'.toLowerCase();
        if (meta.contains('cs') ||
            meta.contains('ces') ||
            meta.contains('cze') ||
            meta.contains('czech') ||
            meta.contains('česk') ||
            meta.contains('sk') ||
            meta.contains('slk')) {
          await _player.setSubtitleTrack(s);
          break;
        }
      }
    }
  }

  Future<void> _loadExternalSubtitles() async {
    try {
      final path = await _appState.subtitles.prepareLocalSubtitleFile(
        _appState.settings,
        stream: widget.stream,
        ctx: widget.ctx,
        ptSubUrl: widget.resolved.prehrajtoSubUrl,
      );
      if (path != null && mounted && !_disposed) {
        setState(() {
          _externalSubUri = path;
          _externalSubTitle = 'CZ / SK externí titulky';
        });
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(
            path,
            title: 'CZ / SK externí titulky',
            language: 'cs',
          ),
        );
      }
    } catch (_) {}
  }

  void _sendTraktScrobble(String action) {
    final pos = _positionNotifier.value;
    final pct = _duration.inSeconds > 0
        ? (pos.inSeconds / _duration.inSeconds) * 100.0
        : 0.0;
    _appState.trakt.scrobble(
      _appState.settings,
      _appState.traktSession,
      action: action,
      ctx: widget.ctx,
      progressPct: pct,
    );
  }

  void _saveProgress() {
    _appState.recordWatchProgress(
      widget.ctx,
      positionSec: _positionNotifier.value.inSeconds,
      durationSec: _duration.inSeconds,
    );
  }

  void _resetHudTimer() {
    _hudTimer?.cancel();
    if (!_isPlaying || _activeOverlay != _PlayerOverlayTab.none) return;
    _hudTimer = Timer(_hudAutoHideDelay, () {
      if (mounted && _isPlaying && _activeOverlay == _PlayerOverlayTab.none) {
        setState(() => _showHud = false);
        _rootFocusNode.requestFocus();
      }
    });
  }

  void _wakeHud({FocusNode? target}) {
    if (!mounted) return;
    if (!_showHud) {
      setState(() => _showHud = true);
    }
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) target.requestFocus();
      });
    }
    _resetHudTimer();
  }

  void _seekRelative(int seconds) {
    final cur = _positionNotifier.value;
    final next = cur + Duration(seconds: seconds);
    final clamped = next < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && next > _duration ? _duration : next);
    _seekTo(clamped);

    _seekFeedbackTimer?.cancel();
    setState(() {
      _seekFeedbackSec = seconds;
      _seekPulseSeq++;
    });
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _seekFeedbackSec = null);
    });
    _wakeHud();
  }

  Future<void> _seekTo(Duration d) async {
    _positionNotifier.value = d;
    await _player.seek(d);
  }

  TvEpisode? get _nextEpisode {
    if (widget.ctx.mediaType != 'tv' ||
        widget.ctx.episode == null ||
        widget.ctx.seasonEpisodes.isEmpty) {
      return null;
    }
    final nextNum = widget.ctx.episode! + 1;
    for (final ep in widget.ctx.seasonEpisodes) {
      if (ep.episode == nextNum) return ep;
    }
    return null;
  }

  void _checkNextEpisodeCountdown(Duration pos) {
    if (_nextEpisode == null || _duration.inSeconds < 100) return;
    final rem = _duration.inSeconds - pos.inSeconds;
    if (rem in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] && _nextEpisodeCountdown == -1) {
      setState(() => _nextEpisodeCountdown = rem);
      _countdownTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _disposed) {
          t.cancel();
          return;
        }
        if (_nextEpisodeCountdown <= 1) {
          t.cancel();
          _goToNextEpisode();
        } else {
          setState(() => _nextEpisodeCountdown--);
        }
      });
    }
  }

  Future<void> _goToNextEpisode() async {
    final nextEp = _nextEpisode;
    if (nextEp == null || _navigatedNext) return;
    _navigatedNext = true;
    _countdownTimer?.cancel();
    AppHaptics.medium();

    _lastScrobbleState = 'stop';
    _sendTraktScrobble('stop');
    _saveProgress();

    try {
      await _player.stop();
    } catch (_) {}
    if (!mounted) return;

    final nextCtx = PlayContext(
      mediaType: 'tv',
      tmdbId: widget.ctx.tmdbId,
      imdbId: widget.ctx.imdbId,
      titleCs: widget.ctx.titleCs,
      titleOrig: widget.ctx.titleOrig,
      year: widget.ctx.year,
      season: nextEp.season,
      episode: nextEp.episode,
      episodeTitle: nextEp.name,
      poster: widget.ctx.poster,
      fanart: widget.ctx.fanart,
      landscape: nextEp.still.isNotEmpty ? nextEp.still : widget.ctx.landscape,
      clearlogo: widget.ctx.clearlogo,
      duration: nextEp.duration > 0 ? nextEp.duration : widget.ctx.duration,
      rating: nextEp.rating,
      overview: nextEp.overview,
      altTitles: widget.ctx.altTitles,
      seasonEpisodes: widget.ctx.seasonEpisodes,
      vodInfo: widget.ctx.vodInfo,
    );

    final nav = Navigator.of(context);
    nav.pop();
    showStreamPickerSheet(nav.context, nextCtx);
  }

  void _openOverlay(_PlayerOverlayTab tab) {
    _hudTimer?.cancel();
    setState(() {
      _showHud = true;
      _activeOverlay = _activeOverlay == tab ? _PlayerOverlayTab.none : tab;
    });
    if (_activeOverlay == _PlayerOverlayTab.titulkySearch) {
      if (_titulkyResults.isEmpty && !_titulkySearching) {
        unawaited(_runTitulkySearch());
      }
    }
    if (_activeOverlay != _PlayerOverlayTab.none) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _overlayScopeNode.requestFocus();
      });
    } else {
      _playPauseNode.requestFocus();
      _resetHudTimer();
    }
  }

  void _closeOverlay() {
    if (_activeOverlay == _PlayerOverlayTab.none) return;
    _titulkyInputNode.unfocus();
    setState(() => _activeOverlay = _PlayerOverlayTab.none);
    _playPauseNode.requestFocus();
    _resetHudTimer();
  }

  Future<void> _runTitulkySearch() async {
    final q = _titulkyCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _titulkySearching = true;
      _titulkyErr = null;
    });
    try {
      final res = await _appState.titulky.searchSubtitles(
        _appState.settings,
        q,
        season: widget.ctx.season,
        episode: widget.ctx.episode,
      );
      if (!mounted) return;
      setState(() {
        _titulkyResults = res;
        _titulkySearching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _titulkyErr = e.toString().replaceFirst('Exception: ', '');
        _titulkySearching = false;
      });
    }
  }

  Future<void> _activateTitulky(TitulkyItem item) async {
    if (_titulkyBusyId != null) return;
    setState(() {
      _titulkyBusyId = item.id;
      _titulkyErr = null;
    });
    try {
      final path = await _appState.titulky
          .downloadAndSaveSubtitle(_appState.settings, item);
      if (!mounted) return;
      setState(() {
        _externalSubUri = path;
        _externalSubTitle = 'Titulky.com • ${item.title}';
        _titulkyBusyId = null;
        _activeOverlay = _PlayerOverlayTab.none;
      });
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(
          path,
          title: 'Titulky.com • ${item.title}',
          language: item.language.toLowerCase(),
        ),
      );
      _playPauseNode.requestFocus();
      _resetHudTimer();
      NetflixTheme.showIosToast(context, 'Titulky aktivovány: ${item.title}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _titulkyBusyId = null;
        _titulkyErr = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _shiftSubDelay(double delta) async {
    AppHaptics.selection();
    final next = delta == 0.0
        ? 0.0
        : double.parse((_subDelaySec + delta).toStringAsFixed(1));
    setState(() => _subDelaySec = next);
    final native = _player.platform;
    if (native is NativePlayer) {
      try {
        await native.setProperty('sub-delay', next.toStringAsFixed(2));
      } catch (_) {}
    }
  }

  KeyEventResult _handleDpadEvents(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;

    // Tlačítko Zpět / Escape
    if ((key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) &&
        event is KeyDownEvent) {
      if (_activeOverlay != _PlayerOverlayTab.none) {
        _closeOverlay();
        return KeyEventResult.handled;
      }
      if (_showHud) {
        setState(() => _showHud = false);
        _rootFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
      _lastScrobbleState = 'stop';
      _sendTraktScrobble('stop');
      _saveProgress();
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }

    // Když je otevřený overlay (Zvuk, Titulky, Epizody), ovládání řídí overlay
    if (_activeOverlay != _PlayerOverlayTab.none) {
      return KeyEventResult.ignored;
    }

    // Vyhrazená mediální tlačítka ovladače
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.mediaPlayPause) {
        _player.playOrPause();
        _wakeHud(target: _playPauseNode);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPlay) {
        _player.play();
        _wakeHud(target: _playPauseNode);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPause) {
        _player.pause();
        _wakeHud(target: _playPauseNode);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaFastForward) {
        _seekRelative(10);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaRewind) {
        _seekRelative(-10);
        return KeyEventResult.handled;
      }
    }

    // Když je HUD skrytý
    if (!_showHud) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _seekRelative(-10);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _seekRelative(10);
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          (key == LogicalKeyboardKey.select ||
              key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter ||
              key == LogicalKeyboardKey.space ||
              key == LogicalKeyboardKey.gameButtonA ||
              key == LogicalKeyboardKey.arrowUp ||
              key == LogicalKeyboardKey.arrowDown)) {
        _wakeHud(target: _playPauseNode);
        return KeyEventResult.handled;
      }
    } else {
      _resetHudTimer();
    }

    return KeyEventResult.ignored;
  }

  String _fmt(Duration d) {
    final t = d.inSeconds.abs();
    final h = t ~/ 3600;
    final m = (t % 3600) ~/ 60;
    final s = t % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _disposed = true;
    _hudTimer?.cancel();
    _saveTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _countdownTimer?.cancel();

    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();

    _rootFocusNode.dispose();
    _playPauseNode.dispose();
    _rewindNode.dispose();
    _forwardNode.dispose();
    _nextEpNode.dispose();
    _episodesBtnNode.dispose();
    _audioSubsBtnNode.dispose();
    _speedBtnNode.dispose();
    _sourcesBtnNode.dispose();
    _overlayScopeNode.dispose();
    _titulkyInputNode.dispose();
    _titulkyCtrl.dispose();
    _positionNotifier.dispose();
    _subtitleTextNotifier.dispose();

    unawaited(WakelockPlus.disable());
    unawaited(_player.dispose());
    StorageService.applyPreferredOrientation(forceLandscape: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTv = widget.ctx.mediaType == 'tv';
    final hasNext = _nextEpisode != null;

    return Focus(
      focusNode: _rootFocusNode,
      onKeyEvent: _handleDpadEvents,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Video vrstva (HW dekódování + poměr stran)
            Positioned.fill(
              child: ClipRect(
                child: Video(
                  controller: _videoController,
                  controls: NoVideoControls,
                  fit: _zoomFit ? BoxFit.cover : BoxFit.contain,
                  fill: Colors.black,
                  subtitleViewConfiguration:
                      const SubtitleViewConfiguration(visible: false),
                ),
              ),
            ),

            // 2. Titulky (čistý Netflix styl bez těžkých rámečků)
            Positioned(
              left: 48,
              right: 48,
              bottom: _showHud ? 116 : 42,
              child: IgnorePointer(
                child: ValueListenableBuilder<String>(
                  valueListenable: _subtitleTextNotifier,
                  builder: (_, text, __) {
                    if (text.isEmpty) return const SizedBox.shrink();
                    return Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // 3. Načítací indikátor
            if (_isBuffering)
              const Center(
                child: IgnorePointer(
                  child: CupertinoActivityIndicator(
                    color: Colors.white,
                    radius: 20,
                  ),
                ),
              ),

            // 4. Vizuální odezva přetočení (±10s)
            if (_seekFeedbackSec != null)
              Center(
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _seekFeedbackSec! < 0
                              ? CupertinoIcons.gobackward_10
                              : CupertinoIcons.goforward_10,
                          color: Colors.white,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _seekFeedbackSec! < 0 ? '-10 s' : '+10 s',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // 5. Automatický Netflix odpočet další epizody vpravo dole
            if (_nextEpisodeCountdown >= 0)
              Positioned(
                right: 36,
                bottom: _showHud ? 130 : 36,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141419),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Další díl za ${_nextEpisodeCountdown} s',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(width: 12),
                      TvActionButton(
                        autofocus: true,
                        primary: true,
                        icon: CupertinoIcons.play_fill,
                        label: 'Spustit hned',
                        onPressed: _goToNextEpisode,
                      ),
                    ],
                  ),
                ),
              ),

            // 6. Moderní Netflix TV HUD
            AnimatedOpacity(
              opacity: _showHud ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: ExcludeFocus(
                excluding: !_showHud || _activeOverlay != _PlayerOverlayTab.none,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Horní a spodní gradientní clona
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.78),
                                Colors.transparent,
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.88),
                              ],
                              stops: const [0.0, 0.22, 0.68, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Horní lišta: Tlačítko zpět + Název titulu + Technické odznáčky
                    Positioned(
                      top: 24,
                      left: 36,
                      right: 36,
                      child: Row(
                        children: [
                          TvFocusable(
                            borderRadius: 99,
                            focusScale: 1.1,
                            onPressed: () {
                              _lastScrobbleState = 'stop';
                              _sendTraktScrobble('stop');
                              _saveProgress();
                              Navigator.of(context).maybePop();
                            },
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                              child: const Icon(
                                CupertinoIcons.chevron_back,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.ctx.displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    _buildBadge(widget.stream.resolution),
                                    const SizedBox(width: 6),
                                    if (widget.stream.hdrLabel.isNotEmpty) ...[
                                      _buildBadge(
                                        widget.stream.hdrLabel,
                                        color: const Color(0xFFFBBF24),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    _buildBadge(widget.stream.codecShort),
                                    const SizedBox(width: 6),
                                    _buildBadge(
                                      widget.stream.source == 'prehrajto'
                                          ? 'Přehraj.to'
                                          : 'Webshare',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Spodní Netflix TV lišta: Červená časová osa + řada tlačítek
                    Positioned(
                      left: 36,
                      right: 36,
                      bottom: 22,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Časová osa s plynulým červeným posuvem
                          ValueListenableBuilder<Duration>(
                            valueListenable: _positionNotifier,
                            builder: (_, pos, __) {
                              final totalMs = _duration.inMilliseconds > 0
                                  ? _duration.inMilliseconds
                                  : 1;
                              final curMs = pos.inMilliseconds.clamp(0, totalMs);
                              final pct = (curMs / totalMs).clamp(0.0, 1.0);
                              final rem = _duration > pos
                                  ? _duration - pos
                                  : Duration.zero;

                              return Column(
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        _fmt(pos),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      Text(
                                        '-${_fmt(rem)}',
                                        style: const TextStyle(
                                          color: NetflixTheme.textSecondary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: SizedBox(
                                      height: 4.5,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Container(
                                            color: Colors.white.withValues(
                                              alpha: 0.22,
                                            ),
                                          ),
                                          FractionallySizedBox(
                                            alignment: Alignment.centerLeft,
                                            widthFactor: pct,
                                            child: Container(
                                              color: NetflixTheme.netflixRed,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Řada akčních TV tlačítek pro dálkový ovladač
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Row(
                              children: [
                                // Play / Pauza
                                _buildHudButton(
                                  node: _playPauseNode,
                                  icon: _isPlaying
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  label: _isPlaying ? 'Pauza' : 'Přehrát',
                                  primary: true,
                                  onTap: () {
                                    _player.playOrPause();
                                    _resetHudTimer();
                                  },
                                ),
                                const SizedBox(width: 8),

                                // -10 s
                                _buildHudButton(
                                  node: _rewindNode,
                                  icon: CupertinoIcons.gobackward_10,
                                  label: '-10 s',
                                  onTap: () => _seekRelative(-10),
                                ),
                                const SizedBox(width: 8),

                                // +10 s
                                _buildHudButton(
                                  node: _forwardNode,
                                  icon: CupertinoIcons.goforward_10,
                                  label: '+10 s',
                                  onTap: () => _seekRelative(10),
                                ),
                                const SizedBox(width: 8),

                                // Další epizoda (u seriálů)
                                if (isTv && hasNext) ...[
                                  _buildHudButton(
                                    node: _nextEpNode,
                                    icon: CupertinoIcons.forward_end_fill,
                                    label: 'Další epizoda',
                                    onTap: _goToNextEpisode,
                                  ),
                                  const SizedBox(width: 8),
                                ],

                                // Seznam epizod (přímo v přehrávači)
                                if (isTv && widget.ctx.seasonEpisodes.isNotEmpty) ...[
                                  _buildHudButton(
                                    node: _episodesBtnNode,
                                    icon: CupertinoIcons.square_stack_3d_up,
                                    label: 'Epizody',
                                    active: _activeOverlay ==
                                        _PlayerOverlayTab.episodes,
                                    onTap: () =>
                                        _openOverlay(_PlayerOverlayTab.episodes),
                                  ),
                                  const SizedBox(width: 8),
                                ],

                                // Zvuk a titulky (2sloupcový Netflix panel)
                                _buildHudButton(
                                  node: _audioSubsBtnNode,
                                  icon: CupertinoIcons.captions_bubble,
                                  label: 'Zvuk a titulky',
                                  active: _activeOverlay ==
                                          _PlayerOverlayTab.audioAndSubs ||
                                      _activeOverlay ==
                                          _PlayerOverlayTab.titulkySearch,
                                  onTap: () => _openOverlay(
                                    _PlayerOverlayTab.audioAndSubs,
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Rychlost a poměr stran
                                _buildHudButton(
                                  node: _speedBtnNode,
                                  icon: CupertinoIcons.speedometer,
                                  label: '${_playbackSpeed}x • ${_zoomFit ? 'Výřez' : '16:9'}',
                                  active: _activeOverlay ==
                                      _PlayerOverlayTab.speedAndZoom,
                                  onTap: () => _openOverlay(
                                    _PlayerOverlayTab.speedAndZoom,
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Přepnout zdroj (jiný stream z Webshare/Prehraj.to)
                                _buildHudButton(
                                  node: _sourcesBtnNode,
                                  icon: CupertinoIcons.layers,
                                  label: 'Změnit stream',
                                  onTap: () {
                                    _hudTimer?.cancel();
                                    showStreamPickerSheet(
                                      context,
                                      widget.ctx,
                                      replaceCurrentPlayer: true,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 7. Rozbalovací TV panely (Zvuk a Titulky / Epizody / Rychlost)
            if (_activeOverlay != _PlayerOverlayTab.none)
              _buildOverlayPanel(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String text, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: (color ?? Colors.white).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color ?? Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  Widget _buildHudButton({
    required FocusNode node,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
    bool active = false,
  }) {
    return TvFocusable(
      focusNode: node,
      borderRadius: 999,
      focusScale: 1.05,
      borderWidth: 2.0,
      showBorderOnFocus: !primary,
      onPressed: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: primary
              ? Colors.white
              : (active
                  ? Colors.white.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.10)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: primary ? NetflixTheme.bgBlack : Colors.white,
              size: 15,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: primary ? NetflixTheme.bgBlack : Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverlayPanel(BuildContext context) {
    Widget content;
    final width = MediaQuery.sizeOf(context).width;

    switch (_activeOverlay) {
      case _PlayerOverlayTab.audioAndSubs:
        content = _buildAudioSubs2Col();
        break;
      case _PlayerOverlayTab.episodes:
        content = _buildEpisodesDrawer();
        break;
      case _PlayerOverlayTab.titulkySearch:
        content = _buildTitulkySearchDialog();
        break;
      case _PlayerOverlayTab.speedAndZoom:
        content = _buildSpeedAndZoomSheet();
        break;
      case _PlayerOverlayTab.none:
        content = const SizedBox.shrink();
    }

    return Positioned.fill(
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _closeOverlay,
            child: Container(color: Colors.black.withValues(alpha: 0.60)),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FocusScope(
              node: _overlayScopeNode,
              autofocus: true,
              child: Container(
                width: width * 0.90,
                constraints: const BoxConstraints(maxHeight: 330),
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF141419),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 0.8,
                  ),
                ),
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Moderní 2sloupcový Netflix panel: vlevo Zvuk, vpravo Titulky
  Widget _buildAudioSubs2Col() {
    final audioList = _tracks.audio
        .where((a) => a.id != 'no' && a.id != 'auto')
        .toList();
    final subList = _tracks.subtitle
        .where((s) => s.id != 'no' && s.id != 'auto')
        .toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Levý sloupec: Zvukové stopy
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Zvuk',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  itemCount: audioList.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final tr = audioList[idx];
                    final sel = tr == _activeAudio;
                    final label = (tr.title != null && tr.title!.isNotEmpty)
                        ? tr.title!
                        : (tr.language ?? 'Stopa ${idx + 1}');

                    return TvFocusable(
                      autofocus: idx == 0,
                      borderRadius: 10,
                      focusScale: 1.02,
                      onPressed: () {
                        AppHaptics.selection();
                        _player.setAudioTrack(tr);
                        _closeOverlay();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: sel
                              ? Colors.white.withValues(alpha: 0.16)
                              : Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              sel
                                  ? CupertinoIcons.checkmark_alt_circle_fill
                                  : CupertinoIcons.circle,
                              color: sel ? Colors.white : Colors.white54,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: sel ? Colors.white : Colors.white70,
                                  fontSize: 13,
                                  fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        const SizedBox(width: 18),
        Container(width: 0.7, color: Colors.white.withValues(alpha: 0.14)),
        const SizedBox(width: 18),

        // Pravý sloupec: Titulky + Hledat na Titulky.com + Sync ±0.1 s
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Titulky',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  Row(
                    children: [
                      TvPillButton(
                        label: '-0.1 s',
                        active: false,
                        onTap: () => _shiftSubDelay(-0.1),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_subDelaySec >= 0 ? '+' : ''}${_subDelaySec.toStringAsFixed(1)} s',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(width: 6),
                      TvPillButton(
                        label: '+0.1 s',
                        active: false,
                        onTap: () => _shiftSubDelay(0.1),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  children: [
                    // Možnost: Vypnout titulky
                    _buildSubTrackTile(
                      label: 'Vypnuto',
                      selected: _externalSubUri == null &&
                          _activeSub == SubtitleTrack.no(),
                      onTap: () {
                        setState(() {
                          _externalSubUri = null;
                          _subtitleTextNotifier.value = '';
                        });
                        _player.setSubtitleTrack(SubtitleTrack.no());
                        _closeOverlay();
                      },
                    ),
                    const SizedBox(height: 6),

                    // Externě stažené titulky (pokud existují)
                    if (_externalSubUri != null) ...[
                      _buildSubTrackTile(
                        label: _externalSubTitle ?? 'Stažené titulky',
                        selected: true,
                        onTap: _closeOverlay,
                      ),
                      const SizedBox(height: 6),
                    ],

                    // Vestavěné titulkové stopy
                    ...subList.map((tr) {
                      final sel = _externalSubUri == null && tr == _activeSub;
                      final label = (tr.title != null && tr.title!.isNotEmpty)
                          ? tr.title!
                          : (tr.language ?? 'Titulky');
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _buildSubTrackTile(
                          label: label,
                          selected: sel,
                          onTap: () {
                            setState(() => _externalSubUri = null);
                            _player.setSubtitleTrack(tr);
                            _closeOverlay();
                          },
                        ),
                      );
                    }),

                    // Tlačítko: Vyhledat na Titulky.com
                    TvFocusable(
                      borderRadius: 10,
                      focusScale: 1.02,
                      onPressed: () =>
                          _openOverlay(_PlayerOverlayTab.titulkySearch),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              CupertinoIcons.cloud_download,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Vyhledat na Titulky.com / OpenSubtitles...',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSubTrackTile({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return TvFocusable(
      borderRadius: 10,
      focusScale: 1.02,
      onPressed: () {
        AppHaptics.selection();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? CupertinoIcons.checkmark_alt_circle_fill
                  : CupertinoIcons.circle,
              color: selected ? Colors.white : Colors.white54,
              size: 16,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white70,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Rychlý horizontální výběr epizod přímo v přehrávači
  Widget _buildEpisodesDrawer() {
    final eps = widget.ctx.seasonEpisodes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Epizody (${eps.length})',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.none,
              ),
            ),
            TvPillButton(
              icon: CupertinoIcons.xmark,
              label: 'Zavřít',
              active: false,
              onTap: _closeOverlay,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: eps.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, idx) {
              final ep = eps[idx];
              final isCur = ep.episode == widget.ctx.episode &&
                  ep.season == widget.ctx.season;

              return SizedBox(
                width: 180,
                child: TvFocusable(
                  autofocus: isCur,
                  borderRadius: 10,
                  focusScale: 1.04,
                  onPressed: () {
                    _closeOverlay();
                    _playEpisodeDirect(ep);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: isCur
                          ? Colors.white.withValues(alpha: 0.16)
                          : const Color(0xFF1E1E26),
                      borderRadius: BorderRadius.circular(9),
                      border: isCur
                          ? Border.all(color: Colors.white, width: 1.2)
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 90,
                          width: double.infinity,
                          child: ep.still.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: ep.still,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 360,
                                  errorWidget: (_, __, ___) => Image.asset(
                                    'assets/fanart.jpg',
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : Image.asset(
                                  'assets/fanart.jpg',
                                  fit: BoxFit.cover,
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(7),
                          child: Text(
                            '${ep.episode}. ${ep.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _playEpisodeDirect(TvEpisode ep) {
    AppHaptics.medium();
    _lastScrobbleState = 'stop';
    _sendTraktScrobble('stop');
    _saveProgress();

    final nextCtx = PlayContext(
      mediaType: 'tv',
      tmdbId: widget.ctx.tmdbId,
      imdbId: widget.ctx.imdbId,
      titleCs: widget.ctx.titleCs,
      titleOrig: widget.ctx.titleOrig,
      year: widget.ctx.year,
      season: ep.season,
      episode: ep.episode,
      episodeTitle: ep.name,
      poster: widget.ctx.poster,
      fanart: widget.ctx.fanart,
      landscape: ep.still.isNotEmpty ? ep.still : widget.ctx.landscape,
      clearlogo: widget.ctx.clearlogo,
      duration: ep.duration > 0 ? ep.duration : widget.ctx.duration,
      rating: ep.rating,
      overview: ep.overview,
      altTitles: widget.ctx.altTitles,
      seasonEpisodes: widget.ctx.seasonEpisodes,
      vodInfo: widget.ctx.vodInfo,
    );

    final nav = Navigator.of(context);
    nav.pop();
    showStreamPickerSheet(nav.context, nextCtx);
  }

  // Dialog vyhledávání na Titulky.com
  Widget _buildTitulkySearchDialog() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: CupertinoTextField(
                controller: _titulkyCtrl,
                focusNode: _titulkyInputNode,
                placeholder: 'Hledat na Titulky.com...',
                placeholderStyle: const TextStyle(
                  color: NetflixTheme.textMuted,
                  fontSize: 13,
                ),
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                onSubmitted: (_) => _runTitulkySearch(),
              ),
            ),
            const SizedBox(width: 8),
            TvPillButton(
              label: 'Hledat',
              active: false,
              onTap: _runTitulkySearch,
            ),
            const SizedBox(width: 8),
            TvPillButton(
              icon: CupertinoIcons.xmark,
              label: 'Zavřít',
              active: false,
              onTap: _closeOverlay,
            ),
          ],
        ),
        if (_titulkyErr != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _titulkyErr!,
              style: const TextStyle(
                color: Color(0xFFFF8080),
                fontSize: 12,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: _titulkySearching
              ? const Center(child: CupertinoActivityIndicator(color: Colors.white))
              : _titulkyResults.isEmpty
                  ? const Center(
                      child: Text(
                        'Žádné titulky nenalezeny.',
                        style: TextStyle(
                          color: NetflixTheme.textSecondary,
                          fontSize: 13,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    )
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      itemCount: _titulkyResults.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final item = _titulkyResults[idx];
                        final busy = _titulkyBusyId == item.id;
                        return TvFocusable(
                          autofocus: idx == 0,
                          borderRadius: 8,
                          focusScale: 1.01,
                          onPressed: () => _activateTitulky(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  item.language,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.releaseName.isNotEmpty
                                        ? item.releaseName
                                        : item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ),
                                if (busy)
                                  const CupertinoActivityIndicator(
                                    color: Colors.white,
                                    radius: 7,
                                  )
                                else
                                  const Icon(
                                    CupertinoIcons.arrow_down_circle,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  // Panel: Rychlost přehrávání a přizpůsobení obrazu (Zoom)
  Widget _buildSpeedAndZoomSheet() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Rychlost a poměr stran',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.none,
              ),
            ),
            TvPillButton(
              icon: CupertinoIcons.xmark,
              label: 'Zavřít',
              active: false,
              onTap: _closeOverlay,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Rychlost videa',
          style: TextStyle(
            color: NetflixTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [0.75, 1.0, 1.25, 1.5]
              .map(
                (r) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TvPillButton(
                    autofocus: _playbackSpeed == r,
                    label: '${r == 1.0 ? '1.0' : r}x',
                    active: _playbackSpeed == r,
                    onTap: () async {
                      setState(() => _playbackSpeed = r);
                      await _player.setRate(r);
                      _closeOverlay();
                    },
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
        const Text(
          'Režim obrazovky',
          style: TextStyle(
            color: NetflixTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TvPillButton(
              label: 'Původní poměr (16:9)',
              active: !_zoomFit,
              onTap: () {
                setState(() => _zoomFit = false);
                _closeOverlay();
              },
            ),
            const SizedBox(width: 8),
            TvPillButton(
              label: 'Přizpůsobit / Oříznout černé pruhy',
              active: _zoomFit,
              onTap: () {
                setState(() => _zoomFit = true);
                _closeOverlay();
              },
            ),
          ],
        ),
      ],
    );
  }
}
