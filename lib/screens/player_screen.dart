import 'dart:async';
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
import '../widgets/liquid_glass.dart';
import '../widgets/stream_sheet.dart';
import '../widgets/tv_focus.dart';

enum _ActivePopover {
  none,
  audioSubs,
  titulkySearch,
  audioSubSettings,
  speed,
  zoom,
}

enum _SubBgMode {
  shadow('Stín'),
  translucent('Box 60 %'),
  solid('Černý box');

  final String label;
  const _SubBgMode(this.label);
}

enum _SubFontMode {
  sans('Sans'),
  bold('Bold'),
  serif('Serif');

  final String label;
  const _SubFontMode(this.label);
}

class PipSession {
  final PlayContext ctx;
  final StreamItem stream;
  final ResolvedStream resolved;
  final AppState appState;
  final double videoScale;
  final double playbackSpeed;
  final double volume;
  final double subDelaySec;
  String lastScrobbleState;
  Duration position;
  Duration duration;

  PipSession({
    required this.ctx,
    required this.stream,
    required this.resolved,
    required this.appState,
    required this.videoScale,
    required this.playbackSpeed,
    required this.volume,
    required this.subDelaySec,
    required this.lastScrobbleState,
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
  bool isPlaying = true;

  void enterPip(PipSession session) {
    _session = session;
    isPlaying = true;
    notifyListeners();
  }

  PipSession? detachForMaximize() {
    final s = _session;
    _session = null;
    notifyListeners();
    return s;
  }

  Future<void> togglePlayPause() async {
    if (_session == null) return;
    isPlaying = !isPlaying;
    notifyListeners();
    if (isPlaying) {
      await AudioNowPlayingService.instance.triggerPlay();
    } else {
      await AudioNowPlayingService.instance.triggerPause();
    }
  }

  Future<void> closePip() async {
    final s = _session;
    if (s == null) return;
    _session = null;
    notifyListeners();
    await _saveAndScrobbleStop(s);
  }

  Future<void> _saveAndScrobbleStop(PipSession s) async {
    final pos = s.position;
    final dur = s.duration;
    await s.appState.recordWatchProgress(
      s.ctx,
      positionSec: pos.inSeconds,
      durationSec: dur.inSeconds,
    );
    if (s.lastScrobbleState != 'stop') {
      s.lastScrobbleState = 'stop';
      final pct =
          dur.inSeconds > 0 ? (pos.inSeconds / dur.inSeconds) * 100.0 : 0.0;
      try {
        await s.appState.trakt.scrobble(
          s.appState.settings,
          s.appState.traktSession,
          action: 'stop',
          ctx: s.ctx,
          progressPct: pct,
        );
      } catch (_) {}
    }
  }
}

class PlayerScreen extends StatefulWidget {
  final PlayContext ctx;
  final StreamItem stream;
  final ResolvedStream resolved;
  final PipSession? existingPip;

  const PlayerScreen({
    super.key,
    required this.ctx,
    required this.stream,
    required this.resolved,
    this.existingPip,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const Duration _hudAutoHideDelay = Duration(seconds: 4);
  static const List<Color> _subColors = [
    Colors.white,
    Color(0xFFFFE066),
    Color(0xFF7DD3FC),
  ];

  late final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];

  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'player_root');
  final FocusNode _hudPlayPauseNode = FocusNode(debugLabel: 'hud_play_pause');
  final FocusNode _hudTimelineNode = FocusNode(debugLabel: 'hud_timeline');
  final FocusNode _hudAudioSubsNode = FocusNode(debugLabel: 'hud_audio_subs');
  final FocusNode _hudUnlockNode = FocusNode(debugLabel: 'hud_unlock');
  final FocusScopeNode _popoverScopeNode =
      FocusScopeNode(debugLabel: 'player_popover_scope');
  final FocusNode _titulkyFocusNode = FocusNode(debugLabel: 'titulky_input');
  late final TextEditingController _titulkyCtrl = TextEditingController();

  Timer? _hudTimer;
  Timer? _saveTimer;
  Timer? _centerToastTimer;
  Timer? _zoomBadgeTimer;
  Timer? _seekFeedbackTimer;
  Timer? _volumeFeedbackTimer;
  Timer? _sleepTimer;

  final ValueNotifier<Duration> _positionNotifier =
      ValueNotifier(Duration.zero);
  final ValueNotifier<Duration?> _scrubTargetNotifier = ValueNotifier(null);
  final ValueNotifier<String> _subtitleTextNotifier = ValueNotifier('');

  bool _disposed = false;
  bool _didInitDeps = false;
  bool _showControls = true;
  bool _isLocked = false;
  bool _isPlaying = true;
  bool _isBuffering = true;
  Duration _duration = Duration.zero;
  Tracks _tracks = const Tracks();
  AudioTrack _activeAudio = AudioTrack.auto();
  SubtitleTrack _activeSub = SubtitleTrack.auto();
  bool _didAutoSelectTracks = false;
  String? _externalSubUri;
  String? _externalSubTitle;

  _ActivePopover _activePopover = _ActivePopover.none;
  int _settingsTab = 0;

  bool _titulkySearching = false;
  String? _titulkyErr;
  String? _titulkyBusyId;
  List<TitulkyItem> _titulkyResults = [];

  double _videoScale = 1.0;
  String? _zoomBadgeText;

  String? _centerToastLabel;
  IconData? _centerToastIcon;

  bool _showVolumeIndicator = false;
  double _playbackSpeed = 1.0;
  double _volume = 100.0;
  double _volumeBeforeMute = 100.0;
  bool _isAudioMuted = false;

  int _sleepMinutes = 0;
  bool _sleepAtEpisodeEnd = false;

  double _subDelaySec = 0.0;
  double _subFontSize = 24.0;
  _SubFontMode _subFontMode = _SubFontMode.sans;
  int _subColorIdx = 0;
  _SubBgMode _subBgMode = _SubBgMode.shadow;
  double _subBottomOffset = 28.0;

  int? _seekFeedbackSec;
  int _seekPulseSeq = 0;

  int? _pendingResumeSec;
  String _lastScrobbleState = '';
  bool _navigatedNextEpisode = false;
  int _nextEpisodeRemainingSec = -1;
  late AppState _appState;

  @override
  void initState() {
    super.initState();
    StorageService.applyPreferredOrientation(forceLandscape: true);
    unawaited(WakelockPlus.enable());

    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'KinoPlus TV',
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    final baseName = widget.ctx.titleOrig.isNotEmpty
        ? widget.ctx.titleOrig
        : widget.ctx.titleCs;
    _titulkyCtrl.text = (widget.ctx.mediaType == 'tv' &&
            widget.ctx.season != null &&
            widget.ctx.episode != null)
        ? '$baseName S${widget.ctx.season.toString().padLeft(2, '0')}E${widget.ctx.episode.toString().padLeft(2, '0')}'
        : baseName;

    final pip = widget.existingPip;
    if (pip != null) {
      _videoScale = pip.videoScale;
      _playbackSpeed = pip.playbackSpeed;
      _volume = pip.volume;
      _volumeBeforeMute = pip.volume > 0 ? pip.volume : 100.0;
      _subDelaySec = pip.subDelaySec;
      _lastScrobbleState = pip.lastScrobbleState;
      _positionNotifier.value = pip.position;
      _duration = pip.duration;
      _pendingResumeSec = pip.position.inSeconds;
    }

    _bindPlayerStreams();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hudPlayPauseNode.requestFocus();
      _initPlayback();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _appState = AppStateScope.of(context);
    if (!_didInitDeps) {
      _didInitDeps = true;
      _applyAppSettingsDefaults(_appState.settings);
    }
  }

  void _bindPlayerStreams() {
    _subs.add(
      _player.stream.playing.listen((playing) {
        if (_disposed || !mounted) return;
        final wasPlaying = _isPlaying;
        setState(() => _isPlaying = playing);
        if (playing != wasPlaying) {
          if (playing && _lastScrobbleState != 'start') {
            _lastScrobbleState = 'start';
            _sendTraktScrobble('start');
          } else if (!playing && _lastScrobbleState == 'start') {
            _lastScrobbleState = 'pause';
            _sendTraktScrobble('pause');
          }
          if (playing && _showControls && _activePopover == _ActivePopover.none) {
            _resetHudTimer();
          } else if (!playing) {
            _hudTimer?.cancel();
            if (!_showControls) setState(() => _showControls = true);
          }
        }
        AudioNowPlayingService.instance.updatePlaybackState(
          playing: _isPlaying,
          position: _positionNotifier.value,
          speed: _playbackSpeed,
          buffering: _isBuffering,
        );
      }),
    );

    _subs.add(
      _player.stream.buffering.listen((buffering) {
        if (_disposed || !mounted) return;
        if (_isBuffering != buffering) {
          setState(() => _isBuffering = buffering);
        }
      }),
    );

    _subs.add(
      _player.stream.position.listen((pos) {
        if (_disposed || !mounted) return;
        if (_scrubTargetNotifier.value == null) {
          _positionNotifier.value = pos;
        }
        _updateNextEpisodeCountdown(pos);
      }),
    );

    _subs.add(
      _player.stream.duration.listen((dur) {
        if (_disposed || !mounted) return;
        if (dur != _duration && dur > Duration.zero) {
          setState(() => _duration = dur);
          _attachSystemNowPlaying();
          if (_pendingResumeSec != null &&
              dur.inSeconds > 60 &&
              _positionNotifier.value.inSeconds < 10) {
            final target = Duration(seconds: _pendingResumeSec!);
            _pendingResumeSec = null;
            unawaited(_seekTo(target));
          }
        }
      }),
    );

    _subs.add(
      _player.stream.tracks.listen((tracks) {
        if (_disposed || !mounted) return;
        setState(() => _tracks = tracks);
        if (!_didAutoSelectTracks &&
            (tracks.audio.length > 2 || tracks.subtitle.length > 2)) {
          _didAutoSelectTracks = true;
          unawaited(_autoSelectAudioAndSubtitles(tracks));
        }
      }),
    );

    _subs.add(
      _player.stream.track.listen((track) {
        if (_disposed || !mounted) return;
        setState(() {
          _activeAudio = track.audio;
          if (_externalSubUri == null || track.subtitle.id != 'auto') {
            _activeSub = track.subtitle;
          }
        });
      }),
    );

    _subs.add(
      _player.stream.subtitle.listen((lines) {
        if (_disposed || !mounted) return;
        final text =
            lines.where((l) => l.trim().isNotEmpty).join('\n').trim();
        if (_subtitleTextNotifier.value != text) {
          _subtitleTextNotifier.value = text;
        }
      }),
    );

    _subs.add(
      _player.stream.completed.listen((completed) {
        if (!completed || _disposed || !mounted) return;
        _lastScrobbleState = 'stop';
        _sendTraktScrobble('stop');
        _saveLocalProgress();
        if (_sleepAtEpisodeEnd) {
          unawaited(_exitPlayer());
        } else if (_appState.settings.autoPlayNextEpisode &&
            _nextEpisode != null) {
          unawaited(_goToNextEpisode());
        }
      }),
    );

    _subs.add(
      _player.stream.error.listen((err) {
        if (_disposed || !mounted || err.trim().isEmpty) return;
        setState(() => _isBuffering = false);
        NetflixTheme.showIosToast(context, err, isError: true);
      }),
    );
  }

  Future<void> _initPlayback() async {
    if (!mounted || _disposed) return;
    _appState = AppStateScope.of(context);
    _attachSystemNowPlaying();

    // Optimalizace hardwarového dekódování pro 4K MKV, HDR10 a Dolby Vision na Google TV / Android TV
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('hwdec', 'mediacodec');
        await platform.setProperty('hwdec-codecs', 'all');
        await platform.setProperty('tone-mapping', 'bt.2390');
        await platform.setProperty('gamut-mapping-mode', 'perceptual');
        await platform.setProperty('volume-max', '200');
        await platform.setProperty('sub-auto', 'no');
      } catch (_) {}
    }

    if (widget.existingPip == null) {
      final savedSec = _appState.getSavedPositionSec(widget.ctx);
      if (savedSec > 10) _pendingResumeSec = savedSec;
    }

    await _setNativeVolume(_volume);
    if (_playbackSpeed != 1.0) await _setNativeRate(_playbackSpeed);
    if (_subDelaySec != 0.0) await _applyNativeSubDelay(_subDelaySec);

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
          'Nepodařilo se otevřít stream: $e',
          isError: true,
        );
      }
      return;
    }

    if (!mounted || _disposed) return;
    if (_appState.settings.autoSubtitlesForeign) {
      unawaited(_loadExternalSubtitles());
    }
    unawaited(_checkTraktResumeProgress());

    _resetHudTimer();
    _saveTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      _saveLocalProgress();
      AudioNowPlayingService.instance.updatePlaybackState(
        playing: _isPlaying,
        position: _positionNotifier.value,
        speed: _playbackSpeed,
        buffering: _isBuffering,
      );
    });
  }

  void _applyAppSettingsDefaults(AppSettings s) {
    if (widget.existingPip == null) {
      _volume = switch (s.dialogueBoost) {
        1 => 150.0,
        2 => 200.0,
        _ => 100.0,
      };
      _volumeBeforeMute = _volume;
    }
    _subFontSize = switch (s.subFontSizePreset) {
      0 => 18.0,
      2 => 30.0,
      3 => 36.0,
      _ => 24.0,
    };
    _subFontMode = _SubFontMode
        .values[s.subFontPreset.clamp(0, _SubFontMode.values.length - 1)];
    _subColorIdx = s.subColorPreset.clamp(0, _subColors.length - 1);
    _subBgMode =
        _SubBgMode.values[s.subBgPreset.clamp(0, _SubBgMode.values.length - 1)];
    _subBottomOffset = s.subBottomOffset.clamp(10.0, 140.0);
  }

  Future<void> _persistSubtitleSettings() async {
    final sizePreset = _subFontSize <= 18.0
        ? 0
        : (_subFontSize <= 24.0 ? 1 : (_subFontSize <= 30.0 ? 2 : 3));
    await _appState.updateSettings(
      _appState.settings.copyWith(
        subFontSizePreset: sizePreset,
        subFontPreset: _subFontMode.index,
        subColorPreset: _subColorIdx,
        subBgPreset: _subBgMode.index,
        subBottomOffset: _subBottomOffset,
      ),
      reloadHome: false,
    );
  }

  void _updateNextEpisodeCountdown(Duration pos) {
    if (_nextEpisode == null || _duration.inSeconds < 120) {
      if (_nextEpisodeRemainingSec != -1 && mounted) {
        setState(() => _nextEpisodeRemainingSec = -1);
      }
      return;
    }
    final rem = _duration.inSeconds - pos.inSeconds;
    final nextVal = (rem >= 0 && rem <= 25) ? rem : -1;
    if (nextVal != _nextEpisodeRemainingSec && mounted) {
      setState(() => _nextEpisodeRemainingSec = nextVal);
    }
  }

  void _attachSystemNowPlaying() {
    final art = widget.ctx.poster.isNotEmpty
        ? widget.ctx.poster
        : widget.ctx.landscape;
    final sub = widget.ctx.year.isNotEmpty
        ? 'KinoPlus • ${widget.ctx.year}'
        : 'KinoPlus';
    AudioNowPlayingService.instance.attachPlayer(
      id: widget.ctx.historyKey,
      title: widget.ctx.displayTitle,
      subtitle: sub,
      artUrl: art,
      duration: _duration > Duration.zero
          ? _duration
          : (widget.ctx.duration > 0
              ? Duration(seconds: widget.ctx.duration)
              : null),
      onPlay: _play,
      onPause: _pause,
      onSeek: _seekTo,
      onSkip: (sec) async => _seekRelative(sec),
    );
  }

  Future<void> _play() async => _player.play();
  Future<void> _pause() async => _player.pause();
  Future<void> _playOrPause() async => _player.playOrPause();

  Future<void> _seekTo(Duration target) async {
    _positionNotifier.value = target;
    await _player.seek(target);
  }

  Future<void> _setNativeVolume(double vol) async {
    final clamped = vol.clamp(0.0, 200.0).toDouble();
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('volume', clamped.toStringAsFixed(0));
        return;
      } catch (_) {}
    }
    await _player.setVolume(clamped.clamp(0.0, 100.0).toDouble());
  }

  Future<void> _setNativeRate(double rate) async {
    await _player.setRate(rate);
  }

  Future<void> _applyNativeSubDelay(double delaySec) async {
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('sub-delay', delaySec.toStringAsFixed(2));
      } catch (_) {}
    }
  }

  Future<void> _setNativeAudioTrack(AudioTrack track) async {
    setState(() {
      _isAudioMuted = false;
      _activeAudio = track;
      _volume = _volumeBeforeMute > 0 ? _volumeBeforeMute : 100.0;
    });
    await _setNativeVolume(_volume);
    await _player.setAudioTrack(track);
  }

  Future<void> _setNativeAudioOff() async {
    setState(() {
      if (_volume > 0) _volumeBeforeMute = _volume;
      _isAudioMuted = true;
      _volume = 0.0;
    });
    await _setNativeVolume(0.0);
  }

  Future<void> _setNativeSubtitleTrack(SubtitleTrack track) async {
    setState(() {
      _activeSub = track;
      if (track.uri) {
        _externalSubUri = track.id;
        _externalSubTitle = track.title ?? 'Externí titulky';
      } else {
        _externalSubUri = null;
        _externalSubTitle = null;
      }
    });
    if (track.id == 'no') _subtitleTextNotifier.value = '';
    await _player.setSubtitleTrack(track);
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
      await _setNativeAudioTrack(czAudio);
      if (_appState.settings.subtitleMode == 0 && _externalSubUri == null) {
        await _setNativeSubtitleTrack(SubtitleTrack.no());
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
          await _setNativeSubtitleTrack(s);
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
        await _setNativeSubtitleTrack(
          SubtitleTrack.uri(
            path,
            title: 'CZ / SK externí titulky',
            language: 'cs',
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _checkTraktResumeProgress() async {
    if (_appState.traktSession == null) return;
    try {
      final (pct, updated) = await _appState.trakt.getPlaybackProgress(
        _appState.settings,
        _appState.traktSession,
        widget.ctx,
      );
      if (updated != null) await _appState.setTraktSession(updated);
      if (pct != null &&
          mounted &&
          !_disposed &&
          _duration.inSeconds > 60 &&
          _positionNotifier.value.inSeconds < 15) {
        final targetSec = ((pct / 100.0) * _duration.inSeconds).round();
        if (targetSec > 15) {
          await _seekTo(Duration(seconds: targetSec));
        }
      }
    } catch (_) {}
  }

  void _sendTraktScrobble(String action) {
    final pos = _positionNotifier.value;
    final pct = _duration.inSeconds > 0
        ? (pos.inSeconds / _duration.inSeconds) * 100.0
        : 0.0;
    _appState.trakt
        .scrobble(
          _appState.settings,
          _appState.traktSession,
          action: action,
          ctx: widget.ctx,
          progressPct: pct,
        )
        .then((sess) {
      if (sess != null) _appState.setTraktSession(sess);
    });
  }

  void _saveLocalProgress() {
    _appState.recordWatchProgress(
      widget.ctx,
      positionSec: _positionNotifier.value.inSeconds,
      durationSec: _duration.inSeconds,
    );
  }

  Future<void> _exitPlayer() async {
    if (mounted) Navigator.of(context).pop();
  }

  void _wakeHud({bool focusPlayPause = false}) {
    if (!mounted) return;
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    if (focusPlayPause) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hudPlayPauseNode.requestFocus();
      });
    }
    _resetHudTimer();
  }

  void _hideHud() {
    _hudTimer?.cancel();
    if (!mounted) return;
    setState(() => _showControls = false);
    _playerFocusNode.requestFocus();
  }

  void _resetHudTimer() {
    _hudTimer?.cancel();
    if (!_isPlaying || _isLocked || _activePopover != _ActivePopover.none) {
      return;
    }
    _hudTimer = Timer(_hudAutoHideDelay, () {
      if (mounted &&
          _isPlaying &&
          !_isLocked &&
          _activePopover == _ActivePopover.none) {
        _hideHud();
      }
    });
  }

  void _toggleControlsImmediate() {
    _hudTimer?.cancel();
    if (_activePopover != _ActivePopover.none) {
      _closePopover();
      return;
    }
    if (_showControls) {
      _hideHud();
    } else {
      _wakeHud(focusPlayPause: true);
    }
  }

  void _openPopover(_ActivePopover target) {
    _hudTimer?.cancel();
    setState(() {
      _showControls = true;
      _activePopover = _activePopover == target ? _ActivePopover.none : target;
    });
    if (_activePopover == _ActivePopover.titulkySearch) {
      if (_titulkyResults.isEmpty && !_titulkySearching) {
        unawaited(_runTitulkySearch());
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _popoverScopeNode.requestFocus();
      });
    } else if (_activePopover != _ActivePopover.none) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _popoverScopeNode.requestFocus();
      });
    } else {
      _hudAudioSubsNode.requestFocus();
      _resetHudTimer();
    }
  }

  void _closePopover() {
    if (_activePopover == _ActivePopover.none) return;
    _titulkyFocusNode.unfocus();
    setState(() => _activePopover = _ActivePopover.none);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hudAudioSubsNode.requestFocus();
    });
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

  Future<void> _activateTitulkyItem(TitulkyItem item) async {
    if (_titulkyBusyId != null) return;
    AppHaptics.medium();
    setState(() {
      _titulkyBusyId = item.id;
      _titulkyErr = null;
    });
    try {
      final path = await _appState.titulky
          .downloadAndSaveSubtitle(_appState.settings, item);
      if (!mounted) return;
      await _setNativeSubtitleTrack(
        SubtitleTrack.uri(
          path,
          title: 'Titulky.com • ${item.title}',
          language: item.language.toLowerCase(),
        ),
      );
      setState(() {
        _titulkyBusyId = null;
        _activePopover = _ActivePopover.none;
      });
      _hudAudioSubsNode.requestFocus();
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

  void _openSourcesSheet() {
    AppHaptics.light();
    _hudTimer?.cancel();
    setState(() => _activePopover = _ActivePopover.none);
    showStreamPickerSheet(context, widget.ctx, replaceCurrentPlayer: true)
        .whenComplete(() {
      if (mounted) {
        _hudPlayPauseNode.requestFocus();
        if (_showControls) _resetHudTimer();
      }
    });
  }

  void _showCenterToast(String label, IconData icon) {
    _centerToastTimer?.cancel();
    setState(() {
      _centerToastLabel = label;
      _centerToastIcon = icon;
    });
    _centerToastTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _centerToastLabel = null;
          _centerToastIcon = null;
        });
      }
    });
  }

  void _showZoomBadge(double scale, {bool autoHide = true}) {
    _zoomBadgeTimer?.cancel();
    final pct = (scale * 100).round();
    setState(
      () => _zoomBadgeText = (scale - 1.0).abs() <= 0.02
          ? 'Originál (100 %)'
          : (scale < 1.0 ? 'Zmenšeno ($pct %)' : 'Zvětšeno ($pct %)'),
    );
    if (autoHide) {
      _zoomBadgeTimer = Timer(const Duration(seconds: 1), () {
        if (mounted) setState(() => _zoomBadgeText = null);
      });
    }
  }

  void _seekRelative(int seconds, {bool showRipple = false}) {
    final target = _positionNotifier.value + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && target > _duration
            ? _duration
            : target);
    unawaited(_seekTo(clamped));
    if (showRipple) {
      _seekFeedbackTimer?.cancel();
      setState(() {
        _seekFeedbackSec = seconds;
        _seekPulseSeq++;
      });
      _seekFeedbackTimer = Timer(const Duration(milliseconds: 680), () {
        if (mounted) setState(() => _seekFeedbackSec = null);
      });
    }
    _wakeHud();
  }

  void _handleBackAction() {
    if (_activePopover != _ActivePopover.none) {
      _closePopover();
    } else if (_isLocked) {
      if (_showControls) {
        _hideHud();
      } else {
        setState(() => _showControls = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _hudUnlockNode.requestFocus();
        });
      }
    } else if (_showControls) {
      _hideHud();
    } else {
      unawaited(_exitPlayer());
    }
  }

  KeyEventResult _handleGlobalRemoteKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;

    if ((key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) &&
        event is KeyDownEvent) {
      _handleBackAction();
      return KeyEventResult.handled;
    }

    if (_titulkyFocusNode.hasFocus) {
      return KeyEventResult.ignored;
    }

    // Mediální tlačítka na ovladači fungují vždy
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.mediaPlayPause) {
        unawaited(_playOrPause());
        _showCenterToast(
          _isPlaying ? 'Pozastaveno' : 'Přehrávání',
          _isPlaying ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
        );
        _wakeHud(focusPlayPause: true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPlay) {
        unawaited(_play());
        _wakeHud();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaPause) {
        unawaited(_pause());
        _wakeHud(focusPlayPause: true);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.mediaFastForward) {
      _seekRelative(10, showRipple: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.mediaRewind) {
      _seekRelative(-10, showRipple: true);
      return KeyEventResult.handled;
    }

    if (_isLocked) {
      if (event is KeyDownEvent) {
        setState(() => _showControls = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _hudUnlockNode.requestFocus();
        });
      }
      return KeyEventResult.ignored;
    }

    if (_activePopover != _ActivePopover.none) {
      return KeyEventResult.ignored;
    }

    // Když je HUD skrytý, D-Pad šipky vlevo/vpravo přetáčejí ±10s a OK pauzne + zobrazí HUD
    if (!_showControls) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _seekRelative(-10, showRipple: true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _hudTimelineNode.requestFocus();
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _seekRelative(10, showRipple: true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _hudTimelineNode.requestFocus();
        });
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp ||
          key == LogicalKeyboardKey.arrowDown) {
        _wakeHud(focusPlayPause: true);
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          (key == LogicalKeyboardKey.select ||
              key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter ||
              key == LogicalKeyboardKey.space ||
              key == LogicalKeyboardKey.gameButtonA)) {
        unawaited(_playOrPause());
        _showCenterToast(
          _isPlaying ? 'Pozastaveno' : 'Přehrávání',
          _isPlaying ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
        );
        _wakeHud(focusPlayPause: true);
        return KeyEventResult.handled;
      }
    } else {
      // HUD je viditelný: obnovit časovač při pohybu ovladačem
      _resetHudTimer();
      if (_playerFocusNode.hasFocus) {
        if (key == LogicalKeyboardKey.arrowLeft) {
          _seekRelative(-10, showRipple: true);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowRight) {
          _seekRelative(10, showRipple: true);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown) {
          _hudPlayPauseNode.requestFocus();
          return KeyEventResult.handled;
        }
      }
    }

    return KeyEventResult.ignored;
  }

  Future<void> _setSpeed(double rate) async {
    AppHaptics.selection();
    setState(() => _playbackSpeed = rate);
    await _setNativeRate(rate);
  }

  Future<void> _setVolumePreset(double vol) async {
    AppHaptics.selection();
    setState(() {
      _volume = vol;
      _volumeBeforeMute = vol;
      _isAudioMuted = false;
    });
    await _setNativeVolume(vol);
  }

  Future<void> _shiftSubDelay(double delta) async {
    AppHaptics.selection();
    final next = delta == 0.0
        ? 0.0
        : double.parse((_subDelaySec + delta).toStringAsFixed(1));
    setState(() => _subDelaySec = next);
    await _applyNativeSubDelay(next);
  }

  void _setSleepTimer(int minutes, {bool atEpisodeEnd = false}) {
    _sleepTimer?.cancel();
    AppHaptics.selection();
    setState(() {
      _sleepMinutes = minutes;
      _sleepAtEpisodeEnd = atEpisodeEnd;
    });
    if (minutes > 0) {
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        if (mounted) {
          unawaited(_pause());
          unawaited(_exitPlayer());
        }
      });
      _showCenterToast('Časovač: $minutes min', CupertinoIcons.moon_fill);
    } else if (atEpisodeEnd) {
      _showCenterToast('Po konci epizody', CupertinoIcons.moon_fill);
    } else {
      _showCenterToast('Časovač vypnut', CupertinoIcons.moon);
    }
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

  Future<void> _goToNextEpisode() async {
    final nextEp = _nextEpisode;
    if (nextEp == null || _navigatedNextEpisode) return;
    _navigatedNextEpisode = true;
    AppHaptics.medium();
    _lastScrobbleState = 'stop';
    _sendTraktScrobble('stop');
    _saveLocalProgress();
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

  TextStyle _buildSubtitleStyle({double? sizeOverride}) => TextStyle(
        fontSize: sizeOverride ?? _subFontSize,
        height: 1.32,
        color: _subColors[_subColorIdx],
        fontWeight: _subFontMode == _SubFontMode.bold
            ? FontWeight.w800
            : FontWeight.w600,
        fontFamily: _subFontMode == _SubFontMode.serif ? 'Georgia' : null,
        backgroundColor: _subBgMode == _SubBgMode.shadow
            ? null
            : (_subBgMode == _SubBgMode.translucent
                ? Colors.black.withValues(alpha: 0.62)
                : Colors.black),
        shadows: _subBgMode == _SubBgMode.shadow
            ? const [
                Shadow(
                  color: Colors.black,
                  blurRadius: 8,
                  offset: Offset(0, 1.5),
                ),
                Shadow(
                  color: Colors.black,
                  blurRadius: 3,
                  offset: Offset(1, 1),
                ),
              ]
            : null,
      );

  String _formatLangName(String? rawLang) =>
      switch ((rawLang ?? '').trim().toLowerCase()) {
        'cs' || 'ces' || 'cze' || 'czech' => 'Čeština',
        'sk' || 'slk' || 'slo' || 'slovak' => 'Slovenština',
        'en' || 'eng' || 'english' => 'Angličtina',
        'de' || 'ger' || 'deu' => 'Němčina',
        'fr' || 'fra' || 'fre' => 'Francouzština',
        'es' || 'spa' => 'Španělština',
        'pl' || 'pol' => 'Polština',
        '' => '',
        _ => rawLang!.toUpperCase(),
      };

  (String, String) _formatTrackParts({
    required String? title,
    required String? language,
    required int idx,
    required bool isDup,
    required String fallbackPrefix,
  }) {
    final t = (title ?? '').trim();
    final lang = _formatLangName(language);
    if (lang.isNotEmpty &&
        t.isNotEmpty &&
        t.toLowerCase() != lang.toLowerCase()) {
      return (lang, t);
    }
    if (lang.isNotEmpty) return (isDup ? '$lang • $idx' : lang, '');
    if (t.isNotEmpty) return (t, '');
    return ('$fallbackPrefix $idx', '');
  }

  String _videoResolutionText() => switch (widget.stream.resolution) {
        '4K' => '3840 × 2160',
        '1080p' => '1920 × 1080',
        '720p' => '1280 × 720',
        _ => widget.stream.resolution,
      };

  Widget _popoverHeader(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 7),
        child: Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 0.6,
                color: Colors.white.withValues(alpha: 0.22),
              ),
            ),
          ],
        ),
      );

  Widget _checkRow({
    required String title,
    String subtitle = '',
    required bool selected,
    bool muted = false,
    bool autofocus = false,
    required VoidCallback onTap,
  }) =>
      TvFocusable(
        autofocus: autofocus,
        borderRadius: 10,
        focusScale: 1.02,
        borderWidth: 2.0,
        onPressed: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: selected
                    ? const Icon(
                        CupertinoIcons.checkmark_circle_fill,
                        color: Colors.white,
                        size: 19,
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: muted ? Colors.white60 : Colors.white,
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.none,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _segRow<T>({
    required List<(T, String)> items,
    required T current,
    required ValueChanged<T> onPick,
  }) =>
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 0.6,
          ),
        ),
        child: Row(
          children: items.map((entry) {
            final sel = entry.$1 == current;
            return Expanded(
              child: TvFocusable(
                borderRadius: 9,
                focusScale: 1.03,
                borderWidth: 2.0,
                onPressed: () {
                  AppHaptics.selection();
                  onPick(entry.$1);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: sel
                        ? Colors.white.withValues(alpha: 0.90)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    entry.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: sel ? Colors.black : Colors.white,
                      fontSize: 12.5,
                      fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      );

  Widget _buildActivePopoverLayer(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (_activePopover == _ActivePopover.none) return const SizedBox.shrink();

    final maxH = (mq.size.height - 134).clamp(180.0, 420.0);
    final audioTracks = _tracks.audio
        .where((tr) => tr.id != 'no' && tr.id != 'auto')
        .toList();
    final subTracks = _tracks.subtitle
        .where((tr) => tr.id != 'no' && tr.id != 'auto')
        .toList();
    final videoMeta = [
      widget.stream.codecShort,
      if (widget.stream.hdrLabel.isNotEmpty) widget.stream.hdrLabel,
    ].join(' · ');

    Widget card;
    Alignment align;
    EdgeInsets pad;

    switch (_activePopover) {
      case _ActivePopover.audioSubs:
        align = Alignment.bottomLeft;
        pad = const EdgeInsets.only(left: 28, bottom: 72);
        card = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 320, maxHeight: maxH),
          child: PlayerGlassSurface(
            borderRadius: 24,
            fillColor: Colors.black.withValues(alpha: 0.56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _popoverHeader('Video'),
                  _checkRow(
                    title: _videoResolutionText(),
                    subtitle: videoMeta,
                    selected: true,
                    onTap: () {},
                  ),
                  _popoverHeader('Audio'),
                  _checkRow(
                    autofocus: true,
                    title: 'Off',
                    muted: true,
                    selected: _isAudioMuted,
                    onTap: () {
                      AppHaptics.selection();
                      _setNativeAudioOff();
                    },
                  ),
                  if (audioTracks.isEmpty)
                    _checkRow(
                      title: 'Výchozí stopa',
                      selected: !_isAudioMuted,
                      onTap: () {
                        AppHaptics.selection();
                        _setVolumePreset(_volumeBeforeMute);
                      },
                    )
                  else
                    ...List.generate(audioTracks.length, (i) {
                      final tr = audioTracks[i];
                      final (t, s) = _formatTrackParts(
                        title: tr.title,
                        language: tr.language,
                        idx: i + 1,
                        isDup: audioTracks.length > 1,
                        fallbackPrefix: 'Zvuk',
                      );
                      return _checkRow(
                        title: t,
                        subtitle: s,
                        selected: !_isAudioMuted && tr == _activeAudio,
                        onTap: () {
                          AppHaptics.selection();
                          _setNativeAudioTrack(tr);
                        },
                      );
                    }),
                  _popoverHeader('Titulky'),
                  _checkRow(
                    title: 'Off',
                    muted: true,
                    selected: _externalSubUri == null &&
                        _activeSub == SubtitleTrack.no(),
                    onTap: () {
                      AppHaptics.selection();
                      _setNativeSubtitleTrack(SubtitleTrack.no());
                    },
                  ),
                  if (_externalSubUri != null)
                    _checkRow(
                      title: _externalSubTitle ?? 'Externí titulky',
                      selected: true,
                      onTap: () {},
                    ),
                  ...List.generate(subTracks.length, (i) {
                    final tr = subTracks[i];
                    final (t, s) = _formatTrackParts(
                      title: tr.title,
                      language: tr.language,
                      idx: i + 1,
                      isDup: subTracks.length > 1,
                      fallbackPrefix: 'Titulky',
                    );
                    return _checkRow(
                      title: t,
                      subtitle: s,
                      selected: _externalSubUri == null && tr == _activeSub,
                      onTap: () {
                        AppHaptics.selection();
                        _setNativeSubtitleTrack(tr);
                      },
                    );
                  }),
                  const SizedBox(height: 6),
                  Container(
                    height: 0.6,
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                  const SizedBox(height: 4),
                  TvFocusable(
                    borderRadius: 10,
                    focusScale: 1.02,
                    borderWidth: 2.0,
                    onPressed: () => _openPopover(_ActivePopover.titulkySearch),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.cloud_download,
                            color: Colors.white,
                            size: 19,
                          ),
                          SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              'Import titulků (Titulky.com)',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  TvFocusable(
                    borderRadius: 10,
                    focusScale: 1.02,
                    borderWidth: 2.0,
                    onPressed: () =>
                        _openPopover(_ActivePopover.audioSubSettings),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.slider_horizontal_3,
                            color: Colors.white,
                            size: 19,
                          ),
                          SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              'Nastavení zvuku a titulků',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          Icon(
                            CupertinoIcons.chevron_right,
                            color: Colors.white70,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        break;

      case _ActivePopover.titulkySearch:
        align = Alignment.center;
        pad = const EdgeInsets.symmetric(horizontal: 24, vertical: 20);
        card = SizedBox(
          width: (mq.size.width * 0.60).clamp(420.0, 620.0),
          height: (mq.size.height * 0.72).clamp(300.0, 480.0),
          child: PlayerGlassSurface(
            borderRadius: 24,
            fillColor: Colors.black.withValues(alpha: 0.68),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: CupertinoTextField(
                        controller: _titulkyCtrl,
                        focusNode: _titulkyFocusNode,
                        placeholder: 'Hledat na Titulky.com...',
                        placeholderStyle: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13.5,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                            width: 0.6,
                          ),
                        ),
                        onSubmitted: (_) => _runTitulkySearch(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TvPillButton(
                      icon: CupertinoIcons.search,
                      label: 'Hledat',
                      active: false,
                      onTap: () {
                        if (!_titulkySearching) _runTitulkySearch();
                      },
                    ),
                    const SizedBox(width: 6),
                    TvPillButton(
                      icon: CupertinoIcons.xmark,
                      label: 'Zavřít',
                      active: false,
                      onTap: _closePopover,
                    ),
                  ],
                ),
                if (_titulkyErr != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _titulkyErr!,
                      style: const TextStyle(
                        color: KinoLogoStyle.pink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Expanded(
                  child: _titulkySearching
                      ? const Center(child: CupertinoActivityIndicator())
                      : _titulkyResults.isEmpty
                          ? const Center(
                              child: Text(
                                'Žádné titulky nenalezeny.',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13.5,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            )
                          : ListView.separated(
                              physics: const BouncingScrollPhysics(),
                              itemCount: _titulkyResults.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, idx) {
                                final item = _titulkyResults[idx];
                                final busy = _titulkyBusyId == item.id;
                                return TvFocusable(
                                  autofocus: idx == 0,
                                  borderRadius: 12,
                                  focusScale: 1.02,
                                  borderWidth: 2.0,
                                  onPressed: () => _activateTitulkyItem(item),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white
                                          .withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: item.language == 'SK'
                                                ? const Color(0xE6164E63)
                                                : const Color(0xE614532D),
                                            borderRadius:
                                                BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            item.language,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            item.releaseName.isNotEmpty
                                                ? item.releaseName
                                                : item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        busy
                                            ? const CupertinoActivityIndicator(
                                                radius: 8,
                                              )
                                            : const Icon(
                                                CupertinoIcons
                                                    .arrow_down_circle,
                                                color: Colors.white,
                                                size: 19,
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
        );
        break;

      case _ActivePopover.audioSubSettings:
        align = Alignment.bottomLeft;
        pad = const EdgeInsets.only(left: 28, bottom: 72);
        card = SizedBox(
          width: (mq.size.width * 0.48).clamp(380.0, 500.0),
          child: PlayerGlassSurface(
            borderRadius: 24,
            fillColor: Colors.black.withValues(alpha: 0.62),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _segRow<int>(
                        items: const [
                          (0, 'Zvuk & Sync'),
                          (1, 'Vzhled titulků'),
                        ],
                        current: _settingsTab,
                        onPick: (t) => setState(() => _settingsTab = t),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TvPillButton(
                      icon: CupertinoIcons.xmark,
                      label: 'Zavřít',
                      active: false,
                      onTap: _closePopover,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_settingsTab == 0) ...[
                  _popoverHeader('Zesílení dialogů'),
                  _segRow<int>(
                    items: const [
                      (100, '100 %'),
                      (150, '150 %'),
                      (200, '200 %'),
                    ],
                    current: _isAudioMuted
                        ? 100
                        : (_volume >= 185
                            ? 200
                            : (_volume >= 125 ? 150 : 100)),
                    onPick: (v) => _setVolumePreset(v.toDouble()),
                  ),
                  const SizedBox(height: 4),
                  _popoverHeader(
                    'Synchronizace · ${_subDelaySec >= 0 ? '+' : ''}${_subDelaySec.toStringAsFixed(1)} s',
                  ),
                  Row(
                    children: [
                      for (final step in const [-0.5, -0.1, 0.0, 0.1, 0.5])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: TvPillButton(
                              autofocus: step == 0.0,
                              label: step == 0.0
                                  ? '0.0s'
                                  : '${step > 0 ? '+' : ''}${step}s',
                              active: step == 0.0 && _subDelaySec == 0.0,
                              onTap: () => _shiftSubDelay(step),
                            ),
                          ),
                        ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Text(
                        'Výška · ${_subBottomOffset.round()} px',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const Spacer(),
                      TvPillButton(
                        label: '-10 px',
                        active: false,
                        onTap: () {
                          setState(
                            () => _subBottomOffset =
                                (_subBottomOffset - 10).clamp(10.0, 140.0),
                          );
                          unawaited(_persistSubtitleSettings());
                        },
                      ),
                      const SizedBox(width: 8),
                      TvPillButton(
                        label: '+10 px',
                        active: false,
                        onTap: () {
                          setState(
                            () => _subBottomOffset =
                                (_subBottomOffset + 10).clamp(10.0, 140.0),
                          );
                          unawaited(_persistSubtitleSettings());
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _segRow<double>(
                    items: const [
                      (18.0, 'Malé'),
                      (24.0, 'Střední'),
                      (30.0, 'Velké'),
                      (36.0, 'Obří'),
                    ],
                    current: _subFontSize,
                    onPick: (v) {
                      setState(() => _subFontSize = v);
                      unawaited(_persistSubtitleSettings());
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _segRow<_SubFontMode>(
                          items: _SubFontMode.values
                              .map((m) => (m, m.label))
                              .toList(),
                          current: _subFontMode,
                          onPick: (m) {
                            setState(() => _subFontMode = m);
                            unawaited(_persistSubtitleSettings());
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ...List.generate(_subColors.length, (i) {
                        final active = _subColorIdx == i;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: TvFocusable(
                            borderRadius: 99,
                            focusScale: 1.15,
                            borderWidth: 2.0,
                            onPressed: () {
                              AppHaptics.selection();
                              setState(() => _subColorIdx = i);
                              unawaited(_persistSubtitleSettings());
                            },
                            child: Container(
                              width: active ? 28 : 24,
                              height: active ? 28 : 24,
                              decoration: BoxDecoration(
                                color: _subColors[i],
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: active ? Colors.white : Colors.white38,
                                  width: active ? 2.5 : 1.0,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _segRow<_SubBgMode>(
                    items: _SubBgMode.values.map((b) => (b, b.label)).toList(),
                    current: _subBgMode,
                    onPick: (b) {
                      setState(() => _subBgMode = b);
                      unawaited(_persistSubtitleSettings());
                    },
                  ),
                ],
              ],
            ),
          ),
        );
        break;

      case _ActivePopover.speed:
        final sleepLabel = _sleepAtEpisodeEnd
            ? 'Konec dílu'
            : (_sleepMinutes > 0 ? '$_sleepMinutes min' : 'Vyp');
        align = Alignment.bottomLeft;
        pad = const EdgeInsets.only(left: 160, bottom: 72);
        card = SizedBox(
          width: 340,
          child: PlayerGlassSurface(
            borderRadius: 22,
            fillColor: Colors.black.withValues(alpha: 0.60),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _popoverHeader('Rychlost přehrávání'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [0.75, 1.0, 1.25, 1.5, 2.0]
                      .map(
                        (r) => TvPillButton(
                          autofocus: _playbackSpeed == r,
                          label: '${r == 1.0 ? '1' : r}x',
                          active: _playbackSpeed == r,
                          onTap: () => _setSpeed(r),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 6),
                _popoverHeader('Časovač vypnutí · $sleepLabel'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final opt in [
                      (0, false, 'Vypnuto'),
                      (15, false, '15 min'),
                      (30, false, '30 min'),
                      (45, false, '45 min'),
                      (60, false, '60 min'),
                      if (widget.ctx.mediaType == 'tv')
                        (0, true, 'Konec dílu'),
                    ])
                      TvPillButton(
                        label: opt.$3,
                        active: _sleepMinutes == opt.$1 &&
                            _sleepAtEpisodeEnd == opt.$2,
                        onTap: () =>
                            _setSleepTimer(opt.$1, atEpisodeEnd: opt.$2),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
        break;

      case _ActivePopover.zoom:
        final pct = (_videoScale * 100).round();
        align = Alignment.bottomRight;
        pad = const EdgeInsets.only(right: 28, bottom: 72);
        card = SizedBox(
          width: 340,
          child: PlayerGlassSurface(
            borderRadius: 22,
            fillColor: Colors.black.withValues(alpha: 0.60),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _popoverHeader('Velikost obrazu · $pct %'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in const [
                      (0.75, '75 %'),
                      (0.85, '85 %'),
                      (1.00, '100 %'),
                      (1.15, '115 %'),
                      (1.28, 'Vyplnit'),
                    ])
                      TvPillButton(
                        autofocus: (_videoScale - preset.$1).abs() < 0.03,
                        label: preset.$2,
                        active: (_videoScale - preset.$1).abs() < 0.03,
                        onTap: () {
                          setState(() => _videoScale = preset.$1);
                          _showZoomBadge(preset.$1);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
        break;

      case _ActivePopover.none:
        return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _closePopover,
            child: const ColoredBox(color: Color(0x33000000)),
          ),
          Align(
            alignment: align,
            child: Padding(
              padding: pad,
              child: FocusScope(
                node: _popoverScopeNode,
                autofocus: true,
                child: card,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtDuration(Duration d) {
    final total = d.inSeconds.abs();
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _zoomButtonLabel() {
    final pct = (_videoScale * 100).round();
    if ((_videoScale - 1.0).abs() <= 0.02) return 'Originál';
    if (_videoScale > 1.20) return 'Vyplnit';
    return '$pct %';
  }

  Widget _badgeChip(String label, {Color? color}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: (color ?? Colors.white).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: (color ?? Colors.white).withValues(alpha: 0.22),
            width: 0.6,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color ?? Colors.white,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  @override
  void dispose() {
    _disposed = true;
    _hudTimer?.cancel();
    _saveTimer?.cancel();
    _centerToastTimer?.cancel();
    _zoomBadgeTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _volumeFeedbackTimer?.cancel();
    _sleepTimer?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();

    _playerFocusNode.dispose();
    _hudPlayPauseNode.dispose();
    _hudTimelineNode.dispose();
    _hudAudioSubsNode.dispose();
    _hudUnlockNode.dispose();
    _popoverScopeNode.dispose();
    _titulkyFocusNode.dispose();
    _titulkyCtrl.dispose();
    _positionNotifier.dispose();
    _scrubTargetNotifier.dispose();
    _subtitleTextNotifier.dispose();

    unawaited(WakelockPlus.disable());
    AudioNowPlayingService.instance.clear();

    if (_lastScrobbleState != 'stop') _sendTraktScrobble('stop');
    _saveLocalProgress();

    unawaited(_player.dispose());
    StorageService.applyPreferredOrientation(forceLandscape: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxMs =
        _duration.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
    final controlsVisible =
        _showControls && !_isLocked && _activePopover == _ActivePopover.none;
    final barsVisible = _showControls && !_isLocked;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackAction();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _playerFocusNode,
          onKeyEvent: _handleGlobalRemoteKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Video vrstva
              Positioned.fill(
                child: ClipRect(
                  child: AnimatedScale(
                    scale: _videoScale,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Video(
                      controller: _videoController,
                      controls: NoVideoControls,
                      fit: BoxFit.contain,
                      fill: Colors.black,
                      subtitleViewConfiguration:
                          const SubtitleViewConfiguration(visible: false),
                    ),
                  ),
                ),
              ),

              // 2. Titulky
              Positioned(
                left: 48,
                right: 48,
                bottom: _subBottomOffset + (barsVisible ? 64.0 : 0.0),
                child: IgnorePointer(
                  child: ValueListenableBuilder<String>(
                    valueListenable: _subtitleTextNotifier,
                    builder: (_, text, __) => text.isEmpty
                        ? const SizedBox.shrink()
                        : Center(
                            child: Text(
                              text,
                              textAlign: TextAlign.center,
                              style: _buildSubtitleStyle(),
                            ),
                          ),
                  ),
                ),
              ),

              // Kliknutí do videa
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _isLocked
                      ? setState(() => _showControls = !_showControls)
                      : _toggleControlsImmediate(),
                  child: const SizedBox.expand(),
                ),
              ),

              if (_isBuffering)
                const Center(
                  child: IgnorePointer(
                    child: CupertinoActivityIndicator(radius: 18),
                  ),
                ),

              // Vizuální zpětná vazba ±10 s
              if (_seekFeedbackSec != null)
                Positioned(
                  left: _seekFeedbackSec! < 0 ? 72 : null,
                  right: _seekFeedbackSec! > 0 ? 72 : null,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IgnorePointer(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey('seek_$_seekPulseSeq'),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        builder: (_, t, child) => Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(
                              (_seekFeedbackSec! < 0 ? -1 : 1) * (1 - t) * 14,
                              0,
                            ),
                            child: child,
                          ),
                        ),
                        child: PlayerGlassSurface(
                          borderRadius: 999,
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _seekFeedbackSec! < 0
                                    ? CupertinoIcons.gobackward_10
                                    : CupertinoIcons.goforward_10,
                                color: Colors.white,
                                size: 32,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _seekFeedbackSec! < 0 ? '-10 s' : '+10 s',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              if (_showVolumeIndicator)
                Center(
                  child: IgnorePointer(
                    child: PlayerGlassSurface(
                      borderRadius: 16,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _volume <= 1
                                ? CupertinoIcons.speaker_slash_fill
                                : (_volume < 55
                                    ? CupertinoIcons.speaker_1_fill
                                    : CupertinoIcons.speaker_2_fill),
                            color: Colors.white,
                            size: 19,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${_volume.round()} %',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              if (_zoomBadgeText != null)
                Center(
                  child: IgnorePointer(
                    child: PlayerGlassSurface(
                      borderRadius: 999,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            CupertinoIcons.arrow_up_left_arrow_down_right,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _zoomBadgeText!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              if (_centerToastLabel != null)
                Center(
                  child: IgnorePointer(
                    child: PlayerGlassSurface(
                      borderRadius: 999,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_centerToastIcon != null) ...[
                            Icon(
                              _centerToastIcon,
                              color: Colors.white,
                              size: 17,
                            ),
                            const SizedBox(width: 7),
                          ],
                          Text(
                            _centerToastLabel!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Gradient pozadí HUD
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: barsVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.56),
                            Colors.transparent,
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.68),
                          ],
                          stops: const [0.0, 0.24, 0.72, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Horní lišta HUD (Zpět, Název, Odznáčky, Zámek, Zdroje)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ExcludeFocus(
                  excluding: !barsVisible || _activePopover != _ActivePopover.none,
                  child: IgnorePointer(
                    ignoring: !barsVisible,
                    child: AnimatedSlide(
                      offset:
                          barsVisible ? Offset.zero : const Offset(0, -0.25),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: barsVisible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 18, 28, 10),
                          child: Row(
                            children: [
                              _TvHudCircleBtn(
                                icon: CupertinoIcons.chevron_back,
                                onPressed: _exitPlayer,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        widget.ctx.displayTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    _badgeChip(widget.stream.resolution),
                                    if (widget.stream.hdrLabel.isNotEmpty) ...[
                                      const SizedBox(width: 5),
                                      _badgeChip(
                                        widget.stream.hdrLabel,
                                        color: const Color(0xFFFBBF24),
                                      ),
                                    ],
                                    const SizedBox(width: 5),
                                    _badgeChip(widget.stream.codecShort),
                                  ],
                                ),
                              ),
                              _TvHudCircleBtn(
                                icon: CupertinoIcons.lock_open,
                                onPressed: () {
                                  AppHaptics.light();
                                  setState(() {
                                    _activePopover = _ActivePopover.none;
                                    _isLocked = true;
                                    _showControls = true;
                                  });
                                  WidgetsBinding.instance.addPostFrameCallback(
                                    (_) {
                                      if (mounted) _hudUnlockNode.requestFocus();
                                    },
                                  );
                                },
                              ),
                              const SizedBox(width: 10),
                              _TvHudCircleBtn(
                                icon: CupertinoIcons.layers,
                                onPressed: _openSourcesSheet,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Středová tlačítka (-10s, Play/Pause, +10s)
              Center(
                child: ExcludeFocus(
                  excluding: !controlsVisible,
                  child: IgnorePointer(
                    ignoring: !controlsVisible,
                    child: AnimatedOpacity(
                      opacity: controlsVisible ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TvHudCircleBtn(
                            icon: CupertinoIcons.gobackward_10,
                            size: 56,
                            iconSize: 26,
                            onPressed: () =>
                                _seekRelative(-10, showRipple: true),
                          ),
                          const SizedBox(width: 34),
                          _TvHudCircleBtn(
                            focusNode: _hudPlayPauseNode,
                            autofocus: true,
                            icon: _isPlaying
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_fill,
                            size: 74,
                            iconSize: 34,
                            onPressed: () {
                              unawaited(_playOrPause());
                              _resetHudTimer();
                            },
                          ),
                          const SizedBox(width: 34),
                          _TvHudCircleBtn(
                            icon: CupertinoIcons.goforward_10,
                            size: 56,
                            iconSize: 26,
                            onPressed: () =>
                                _seekRelative(10, showRipple: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Spodní lišta HUD (Časová osa s ±10s na D-Pad + Zvuk/Titulky/Rychlost/Zoom)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: ExcludeFocus(
                  excluding: !barsVisible || _activePopover != _ActivePopover.none,
                  child: IgnorePointer(
                    ignoring: !barsVisible,
                    child: AnimatedSlide(
                      offset:
                          barsVisible ? Offset.zero : const Offset(0, 0.25),
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: barsVisible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TvFocusable(
                                focusNode: _hudTimelineNode,
                                borderRadius: 10,
                                focusScale: 1.01,
                                borderWidth: 2.0,
                                autoScrollIntoView: false,
                                onMoveLeft: () {
                                  _seekRelative(-10, showRipple: true);
                                  return KeyEventResult.handled;
                                },
                                onMoveRight: () {
                                  _seekRelative(10, showRipple: true);
                                  return KeyEventResult.handled;
                                },
                                onPressed: () {
                                  unawaited(_playOrPause());
                                  _resetHudTimer();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  child: ValueListenableBuilder<Duration?>(
                                    valueListenable: _scrubTargetNotifier,
                                    builder: (_, scrubTarget, __) {
                                      return ValueListenableBuilder<Duration>(
                                        valueListenable: _positionNotifier,
                                        builder: (_, pos, __) {
                                          final shown = scrubTarget ?? pos;
                                          final posMs = shown.inMilliseconds
                                              .toDouble()
                                              .clamp(0.0, maxMs);
                                          final rem = _duration > shown
                                              ? _duration - shown
                                              : Duration.zero;
                                          return Row(
                                            children: [
                                              Text(
                                                _fmtDuration(shown),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                              Expanded(
                                                child: SliderTheme(
                                                  data: SliderTheme.of(context)
                                                      .copyWith(
                                                    activeTrackColor:
                                                        KinoLogoStyle.coral,
                                                    inactiveTrackColor:
                                                        Colors.white24,
                                                    thumbColor: Colors.white,
                                                    trackHeight: 4.5,
                                                    thumbShape:
                                                        const RoundSliderThumbShape(
                                                      enabledThumbRadius: 7,
                                                    ),
                                                  ),
                                                  child: Slider(
                                                    min: 0.0,
                                                    max: maxMs,
                                                    value: posMs,
                                                    onChangeStart: (val) {
                                                      _hudTimer?.cancel();
                                                      _scrubTargetNotifier
                                                              .value =
                                                          Duration(
                                                        milliseconds:
                                                            val.round(),
                                                      );
                                                    },
                                                    onChanged: (val) =>
                                                        _scrubTargetNotifier
                                                                .value =
                                                            Duration(
                                                      milliseconds: val.round(),
                                                    ),
                                                    onChangeEnd: (val) {
                                                      _scrubTargetNotifier
                                                          .value = null;
                                                      unawaited(
                                                        _seekTo(
                                                          Duration(
                                                            milliseconds:
                                                                val.round(),
                                                          ),
                                                        ),
                                                      );
                                                      _resetHudTimer();
                                                    },
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '-${_fmtDuration(rem)}',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: [
                                                    FontFeature
                                                        .tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TvPillButton(
                                        focusNode: _hudAudioSubsNode,
                                        label: 'Zvuk a titulky',
                                        icon: CupertinoIcons.captions_bubble,
                                        active: _activePopover ==
                                                _ActivePopover.audioSubs ||
                                            _activePopover ==
                                                _ActivePopover
                                                    .audioSubSettings ||
                                            _activePopover ==
                                                _ActivePopover.titulkySearch,
                                        onTap: () => _openPopover(
                                          _ActivePopover.audioSubs,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      TvPillButton(
                                        label: 'Titulky.com',
                                        icon: CupertinoIcons.cloud_download,
                                        active: _activePopover ==
                                            _ActivePopover.titulkySearch,
                                        onTap: () => _openPopover(
                                          _ActivePopover.titulkySearch,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      TvPillButton(
                                        label: _sleepMinutes > 0 ||
                                                _sleepAtEpisodeEnd
                                            ? '${_playbackSpeed}x • ☾'
                                            : '${_playbackSpeed}x',
                                        icon: CupertinoIcons.speedometer,
                                        active: _activePopover ==
                                                _ActivePopover.speed ||
                                            _playbackSpeed != 1.0 ||
                                            _sleepMinutes > 0 ||
                                            _sleepAtEpisodeEnd,
                                        onTap: () =>
                                            _openPopover(_ActivePopover.speed),
                                      ),
                                      const SizedBox(width: 10),
                                      _TvHudCircleBtn(
                                        icon: _isAudioMuted || _volume <= 1
                                            ? CupertinoIcons.speaker_slash_fill
                                            : CupertinoIcons.speaker_2_fill,
                                        size: 38,
                                        iconSize: 17,
                                        onPressed: () {
                                          if (_isAudioMuted || _volume <= 1) {
                                            unawaited(
                                              _setVolumePreset(
                                                _volumeBeforeMute > 0
                                                    ? _volumeBeforeMute
                                                    : 100.0,
                                              ),
                                            );
                                          } else {
                                            unawaited(_setNativeAudioOff());
                                          }
                                          _resetHudTimer();
                                        },
                                      ),
                                    ],
                                  ),
                                  if (_appState.settings.enablePinchToZoom)
                                    TvPillButton(
                                      label: _zoomButtonLabel(),
                                      icon: CupertinoIcons
                                          .arrow_up_left_arrow_down_right,
                                      active: _activePopover ==
                                              _ActivePopover.zoom ||
                                          (_videoScale - 1.0).abs() > 0.02,
                                      onTap: () =>
                                          _openPopover(_ActivePopover.zoom),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              _buildActivePopoverLayer(context),

              if (_nextEpisodeRemainingSec >= 0 &&
                  !_isLocked &&
                  _activePopover == _ActivePopover.none)
                Positioned(
                  right: 32,
                  bottom: 92,
                  child: TvActionButton(
                    primary: true,
                    icon: CupertinoIcons.play_fill,
                    label: 'Další díl • ${_nextEpisodeRemainingSec}s',
                    onPressed: _goToNextEpisode,
                  ),
                ),

              if (_isLocked && _showControls)
                Positioned(
                  top: 24,
                  left: 28,
                  child: TvPillButton(
                    focusNode: _hudUnlockNode,
                    autofocus: true,
                    icon: CupertinoIcons.lock_fill,
                    label: 'Odemknout',
                    active: true,
                    onTap: () {
                      AppHaptics.light();
                      setState(() {
                        _isLocked = false;
                        _showControls = true;
                      });
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) _hudPlayPauseNode.requestFocus();
                      });
                      _resetHudTimer();
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TvHudCircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final double size;
  final double iconSize;
  final FocusNode? focusNode;
  final bool autofocus;

  const _TvHudCircleBtn({
    required this.icon,
    required this.onPressed,
    this.size = 42,
    this.iconSize = 19,
    this.focusNode,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      focusNode: focusNode,
      autofocus: autofocus,
      borderRadius: 999,
      focusScale: 1.12,
      borderWidth: 2.5,
      autoScrollIntoView: false,
      onPressed: () {
        AppHaptics.light();
        onPressed();
      },
      child: PlayerGlassSurface(
        borderRadius: 999,
        padding: EdgeInsets.zero,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Icon(icon, color: Colors.white, size: iconSize),
          ),
        ),
      ),
    );
  }
}