import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../screens/player_screen.dart';
import '../screens/settings_screen.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'media_card.dart';
import 'tv_focus.dart';

Future<void> showStreamPickerSheet(
  BuildContext context,
  PlayContext ctx, {
  bool replaceCurrentPlayer = false,
}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => _StreamPickerTvModal(
        ctx: ctx,
        replaceCurrentPlayer: replaceCurrentPlayer,
      ),
      transitionsBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _StreamPickerTvModal extends StatefulWidget {
  final PlayContext ctx;
  final bool replaceCurrentPlayer;

  const _StreamPickerTvModal({
    required this.ctx,
    required this.replaceCurrentPlayer,
  });

  @override
  State<_StreamPickerTvModal> createState() => _StreamPickerTvModalState();
}

class _StreamPickerTvModalState extends State<_StreamPickerTvModal> {
  bool _loading = true;
  String? _error;
  List<StreamItem> _streams = [];
  late PlayContext _enrichedCtx;
  int? _resolvingIndex;
  bool _didAutoPlay = false;

  String _quickFilter = 'all';

  @override
  void initState() {
    super.initState();
    _enrichedCtx = widget.ctx;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadStreams());
  }

  Future<void> _loadStreams() async {
    final appState = AppStateScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (streams, enriched) = await appState.searchAllStreams(widget.ctx);
      if (!mounted) return;
      setState(() {
        _streams = streams;
        _enrichedCtx = enriched;
        _loading = false;
      });
      if (!widget.replaceCurrentPlayer &&
          appState.settings.autoPlayBest &&
          streams.isNotEmpty &&
          !streams.first.isKinorip &&
          !streams.first.isPreVodSuspect &&
          !_didAutoPlay) {
        _didAutoPlay = true;
        await _playInsideApp(streams.first, 0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  List<StreamItem> get _filteredStreams {
    switch (_quickFilter) {
      case 'cz':
        return _streams
            .where((s) =>
                s.language == 'CZ dabing' ||
                s.language == 'CZ+Tit' ||
                s.language == 'SK')
            .toList();
      case '4k':
        return _streams.where((s) => s.resolution == '4K').toList();
      case '1080p':
        return _streams.where((s) => s.resolution == '1080p').toList();
      default:
        return _streams;
    }
  }

  Future<void> _playInsideApp(StreamItem stream, int idx) async {
    if (_resolvingIndex != null) return;
    AppHaptics.medium();
    final appState = AppStateScope.of(context);
    setState(() => _resolvingIndex = idx);

    try {
      final resolved = await appState.resolveAndVerifyStream(stream);
      await PipController.instance.closePip();
      if (!mounted) return;
      setState(() => _resolvingIndex = null);

      final nav = Navigator.of(context);
      nav.pop();
      final route = MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          ctx: _enrichedCtx,
          stream: stream,
          resolved: resolved,
        ),
      );
      if (widget.replaceCurrentPlayer) {
        await nav.pushReplacement(route);
      } else {
        await nav.push(route);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _resolvingIndex = null);
      _showErrorToast(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _launchExternal(
    StreamItem stream,
    int idx,
    String scheme,
  ) async {
    if (_resolvingIndex != null) return;
    AppHaptics.light();
    final appState = AppStateScope.of(context);
    setState(() => _resolvingIndex = idx);

    try {
      final resolved = await appState.resolveAndVerifyStream(stream);
      await appState.recordWatchProgress(_enrichedCtx);
      if (!mounted) return;
      setState(() => _resolvingIndex = null);

      final uri = scheme == 'http'
          ? Uri.parse(resolved.url)
          : Uri.parse('$scheme://${resolved.url}');
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        _showErrorToast(
          'Externí přehrávač není v Android TV nainstalován.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _resolvingIndex = null);
      _showErrorToast(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _showErrorToast(String msg) {
    NetflixTheme.showIosToast(context, msg, isError: true);
  }

  Widget _techPill(String label, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg ?? Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg ?? Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  String _langPillLabel(String lang) {
    if (lang == 'CZ dabing') return 'CZ DABING';
    if (lang == 'CZ+Tit') return 'CZ+TIT';
    if (lang == 'EN+Tit') return 'TITULKY';
    return lang.toUpperCase();
  }

  Widget _buildVodWarningBanner(VodInfo vod) {
    final expectedPart = vod.vodDate.isNotEmpty
        ? ' (očekáváno ${vod.formattedDateFull})'
        : '';
    return Container(
      margin: const EdgeInsets.fromLTRB(22, 0, 22, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: NetflixTheme.iosAmber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: NetflixTheme.iosAmber.withValues(alpha: 0.40),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            CupertinoIcons.exclamationmark_triangle_fill,
            color: NetflixTheme.iosAmber,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tento titul ještě nevyšel na VOD$expectedPart. Nalezené soubory mohou být nekvalitní nebo falešné.',
              style: const TextStyle(
                color: Color(0xFFFEF08A),
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final visible = _filteredStreams;
    final vod = _enrichedCtx.vodInfo;
    final showPreVodWarning =
        _enrichedCtx.mediaType == 'movie' && vod != null && !vod.isOnVod;

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack)) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: Material(
          type: MaterialType.transparency,
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: Container(
                width: (mq.size.width * 0.78).clamp(520.0, 860.0),
                height: (mq.size.height * 0.86).clamp(360.0, 640.0),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E0E13),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.85),
                      blurRadius: 40,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: FocusScope(
                  autofocus: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hlavička
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 18, 20, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Výběr streamu',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.4,
                                      color: Colors.white,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.ctx.displayTitle +
                                        (widget.ctx.year.isNotEmpty
                                            ? ' (${widget.ctx.year})'
                                            : ''),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: NetflixTheme.textSecondary,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TvPillButton(
                              icon: CupertinoIcons.xmark,
                              label: 'Zavřít',
                              active: false,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),

                      if (!_loading &&
                          _error == null &&
                          _streams.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TvPillButton(
                                label: 'Vše (${_streams.length})',
                                active: _quickFilter == 'all',
                                onTap: () =>
                                    setState(() => _quickFilter = 'all'),
                              ),
                              TvPillButton(
                                label: 'CZ Dabing',
                                active: _quickFilter == 'cz',
                                onTap: () =>
                                    setState(() => _quickFilter = 'cz'),
                              ),
                              TvPillButton(
                                label: '4K',
                                active: _quickFilter == '4k',
                                onTap: () =>
                                    setState(() => _quickFilter = '4k'),
                              ),
                              TvPillButton(
                                label: '1080p',
                                active: _quickFilter == '1080p',
                                onTap: () =>
                                    setState(() => _quickFilter = '1080p'),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      if (!_loading && showPreVodWarning)
                        _buildVodWarningBanner(vod),

                      Expanded(
                        child: _loading
                            ? const Padding(
                                padding: EdgeInsets.fromLTRB(22, 4, 22, 20),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 3.2,
                                      ),
                                    ),
                                    SizedBox(height: 10),
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 3.2,
                                      ),
                                    ),
                                    SizedBox(height: 10),
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 3.2,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : _error != null
                                ? Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _error!,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: NetflixTheme.textSecondary,
                                              fontSize: 15,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          TvActionButton(
                                            autofocus: true,
                                            primary: true,
                                            icon: CupertinoIcons.gear_solid,
                                            label: 'Otevřít Nastavení',
                                            onPressed: () {
                                              Navigator.of(context).pop();
                                              Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      const SettingsScreen(),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : visible.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'Pro tento filtr nebyl nalezen žádný stream.',
                                          style: TextStyle(
                                            color: NetflixTheme.textSecondary,
                                            fontSize: 15,
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                      )
                                    : ListView.separated(
                                        physics: const BouncingScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          22,
                                          4,
                                          22,
                                          22,
                                        ),
                                        itemCount: visible.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (context, idx) {
                                          final st = visible[idx];
                                          final isResolving =
                                              _resolvingIndex == idx;
                                          final mbps = st.bitrateMbps;
                                          final bitrateTxt = mbps >= 0.1
                                              ? '${mbps.toStringAsFixed(1)} Mbit/s'
                                              : '';
                                          final isWarn = st.isKinorip ||
                                              st.isPreVodSuspect;

                                          return _TvStreamOptionCard(
                                            autofocus: idx == 0,
                                            stream: st,
                                            isWarn: isWarn,
                                            isResolving: isResolving,
                                            langLabel:
                                                _langPillLabel(st.language),
                                            bitrateTxt: bitrateTxt,
                                            techPillBuilder: _techPill,
                                            onPlay: () =>
                                                _playInsideApp(st, idx),
                                            onVlc: () => _launchExternal(
                                              st,
                                              idx,
                                              'vlc',
                                            ),
                                          );
                                        },
                                      ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvStreamOptionCard extends StatefulWidget {
  final bool autofocus;
  final StreamItem stream;
  final bool isWarn;
  final bool isResolving;
  final String langLabel;
  final String bitrateTxt;
  final Widget Function(String label, {Color? bg, Color? fg}) techPillBuilder;
  final VoidCallback onPlay;
  final VoidCallback onVlc;

  const _TvStreamOptionCard({
    required this.autofocus,
    required this.stream,
    required this.isWarn,
    required this.isResolving,
    required this.langLabel,
    required this.bitrateTxt,
    required this.techPillBuilder,
    required this.onPlay,
    required this.onVlc,
  });

  @override
  State<_TvStreamOptionCard> createState() => _TvStreamOptionCardState();
}

class _TvStreamOptionCardState extends State<_TvStreamOptionCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final st = widget.stream;
    return Row(
      children: [
        Expanded(
          child: TvFocusable(
            autofocus: widget.autofocus,
            borderRadius: 14,
            focusScale: 1.02,
            borderWidth: 2.4,
            onFocusChanged: (f) => setState(() => _focused = f),
            onPressed: widget.isResolving ? null : widget.onPlay,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _focused
                    ? const Color(0xFF1F1F28)
                    : NetflixTheme.bgSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: st.isPostVodVerified && !st.isKinorip
                      ? Colors.white.withValues(alpha: 0.24)
                      : NetflixTheme.borderSubtle,
                  width: 0.8,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: st.resolution == '4K'
                                    ? const Color(0x3DF59E0B)
                                    : Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                st.resolution,
                                style: TextStyle(
                                  color: st.resolution == '4K'
                                      ? const Color(0xFFFBBF24)
                                      : Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                            widget.techPillBuilder(
                              widget.langLabel,
                              bg: NetflixTheme.badgeBackground(st.language),
                              fg: NetflixTheme.badgeTextColor(st.language),
                            ),
                            if (st.hdrLabel.isNotEmpty)
                              widget.techPillBuilder(
                                st.hdrLabel,
                                bg: const Color(0x33F59E0B),
                                fg: const Color(0xFFFBBF24),
                              ),
                            widget.techPillBuilder(st.codecShort),
                            if (st.isDolby) widget.techPillBuilder('AC3/DTS'),
                            widget.techPillBuilder(st.sourceShort),
                            if (widget.bitrateTxt.isNotEmpty)
                              widget.techPillBuilder(widget.bitrateTxt),
                            if (st.isKinorip)
                              widget.techPillBuilder(
                                'CAM / KINORIP',
                                bg: NetflixTheme.badgeBackground('KINORIP'),
                                fg: NetflixTheme.badgeTextColor('KINORIP'),
                              ),
                            if (st.isPreVodSuspect)
                              widget.techPillBuilder(
                                'Před VOD',
                                bg: NetflixTheme.badgeBackground('PRE_VOD'),
                                fg: NetflixTheme.badgeTextColor('PRE_VOD'),
                              )
                            else if (st.isPostVodVerified && !st.isKinorip)
                              widget.techPillBuilder(
                                'VOD',
                                bg: NetflixTheme.badgeBackground('VOD'),
                                fg: NetflixTheme.badgeTextColor('VOD'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          st.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: widget.isWarn
                                ? const Color(0xFFFCA5A5)
                                : NetflixTheme.textSecondary,
                            fontSize: 12.5,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        st.sizeFormatted,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.isResolving)
                              const CupertinoActivityIndicator(
                                color: Colors.black,
                                radius: 7,
                              )
                            else
                              const Icon(
                                CupertinoIcons.play_fill,
                                size: 13,
                                color: Colors.black,
                              ),
                            const SizedBox(width: 5),
                            Text(
                              widget.isResolving ? 'Ověřuji...' : 'Přehrát',
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        TvPillButton(
          label: 'VLC',
          active: false,
          onTap: widget.isResolving ? () {} : widget.onVlc,
        ),
      ],
    );
  }
}