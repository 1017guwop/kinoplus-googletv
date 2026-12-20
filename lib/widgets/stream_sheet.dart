import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      barrierColor: Colors.black.withValues(alpha: 0.82),
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 170),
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
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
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
      case 'ws':
        return _streams.where((s) => s.source == 'webshare').toList();
      case 'pt':
        return _streams.where((s) => s.source == 'prehrajto').toList();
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
      NetflixTheme.showIosToast(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Widget _techPill(String label, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.2),
      decoration: BoxDecoration(
        color: bg ?? Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg ?? Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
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
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: NetflixTheme.iosAmber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: NetflixTheme.iosAmber.withValues(alpha: 0.35),
          width: 0.7,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            CupertinoIcons.exclamationmark_triangle_fill,
            color: NetflixTheme.iosAmber,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tento titul ještě nevyšel na VOD$expectedPart. Nalezené soubory mohou být nekvalitní.',
              style: const TextStyle(
                color: Color(0xFFFEF08A),
                fontSize: 12,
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

    final modalWidth = (mq.size.width * 0.84).clamp(580.0, 940.0);
    final modalHeight = (mq.size.height * 0.88).clamp(400.0, 680.0);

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
                width: modalWidth,
                height: modalHeight,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0F14),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.88),
                      blurRadius: 36,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: FocusScope(
                  autofocus: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Kompaktní hlavička s názvem a zavíracím tlačítkem
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 18, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Výběr streamu',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.3,
                                      color: Colors.white,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.ctx.displayTitle +
                                        (widget.ctx.year.isNotEmpty
                                            ? ' (${widget.ctx.year})'
                                            : ''),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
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

                      // Přehledné filtrační pilulky na šířku (včetně Webshare a Přehraj.to filtrů)
                      if (!_loading &&
                          _error == null &&
                          _streams.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            child: Row(
                              children: [
                                TvPillButton(
                                  label: 'Vše (${_streams.length})',
                                  active: _quickFilter == 'all',
                                  onTap: () =>
                                      setState(() => _quickFilter = 'all'),
                                ),
                                const SizedBox(width: 8),
                                TvPillButton(
                                  label: 'CZ Dabing',
                                  active: _quickFilter == 'cz',
                                  onTap: () =>
                                      setState(() => _quickFilter = 'cz'),
                                ),
                                const SizedBox(width: 8),
                                TvPillButton(
                                  label: '4K UHD',
                                  active: _quickFilter == '4k',
                                  onTap: () =>
                                      setState(() => _quickFilter = '4k'),
                                ),
                                const SizedBox(width: 8),
                                TvPillButton(
                                  label: '1080p',
                                  active: _quickFilter == '1080p',
                                  onTap: () =>
                                      setState(() => _quickFilter = '1080p'),
                                ),
                                const SizedBox(width: 8),
                                TvPillButton(
                                  label: 'Webshare',
                                  active: _quickFilter == 'ws',
                                  onTap: () =>
                                      setState(() => _quickFilter = 'ws'),
                                ),
                                const SizedBox(width: 8),
                                TvPillButton(
                                  label: 'Přehraj.to',
                                  active: _quickFilter == 'pt',
                                  onTap: () =>
                                      setState(() => _quickFilter = 'pt'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      const Divider(height: 1),
                      const SizedBox(height: 6),
                      if (!_loading && showPreVodWarning)
                        _buildVodWarningBanner(vod),

                      // Kompaktní seznam streamů: 5 až 6 zdrojů najednou, klikací celý řádek
                      Expanded(
                        child: _loading
                            ? const Padding(
                                padding: EdgeInsets.fromLTRB(20, 4, 20, 16),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 2.8,
                                        borderRadius: 10,
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 2.8,
                                        borderRadius: 10,
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    Expanded(
                                      child: ShimmerSkeleton(
                                        aspectRatio: 16 / 2.8,
                                        borderRadius: 10,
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
                                              fontSize: 14,
                                              decoration: TextDecoration.none,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          TvActionButton(
                                            autofocus: true,
                                            primary: true,
                                            icon: CupertinoIcons.gear,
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
                                            fontSize: 14,
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                      )
                                    : ListView.separated(
                                        physics: const BouncingScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          20,
                                          2,
                                          20,
                                          16,
                                        ),
                                        itemCount: visible.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 6),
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

                                          return _TvStreamRowTile(
                                            autofocus: idx == 0,
                                            stream: st,
                                            isWarn: isWarn,
                                            isResolving: isResolving,
                                            langLabel:
                                                _langPillLabel(st.language),
                                            bitrateTxt: bitrateTxt,
                                            techPillBuilder: _techPill,
                                            onTap: () =>
                                                _playInsideApp(st, idx),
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

/// Kompaktní TV řádek streamu: klikací celá plocha, bez VLC tlačítka, odznáčky v jedné řadě
class _TvStreamRowTile extends StatefulWidget {
  final bool autofocus;
  final StreamItem stream;
  final bool isWarn;
  final bool isResolving;
  final String langLabel;
  final String bitrateTxt;
  final Widget Function(String label, {Color? bg, Color? fg}) techPillBuilder;
  final VoidCallback onTap;

  const _TvStreamRowTile({
    required this.autofocus,
    required this.stream,
    required this.isWarn,
    required this.isResolving,
    required this.langLabel,
    required this.bitrateTxt,
    required this.techPillBuilder,
    required this.onTap,
  });

  @override
  State<_TvStreamRowTile> createState() => _TvStreamRowTileState();
}

class _TvStreamRowTileState extends State<_TvStreamRowTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final st = widget.stream;

    return TvFocusable(
      autofocus: widget.autofocus,
      borderRadius: 11,
      focusScale: 1.015,
      borderWidth: 2.0,
      focusBorderColor: Colors.white,
      glowColor: Colors.white,
      onFocusChanged: (f) => setState(() => _focused = f),
      onPressed: widget.isResolving ? null : widget.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5),
        decoration: BoxDecoration(
          color: _focused ? const Color(0xFF262632) : const Color(0xFF16161C),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: st.isPostVodVerified && !st.isKinorip
                ? Colors.white.withValues(alpha: 0.20)
                : Colors.white.withValues(alpha: 0.06),
            width: 0.7,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Levá část: Odznáčky a název souboru
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.2,
                        ),
                        decoration: BoxDecoration(
                          color: st.resolution == '4K'
                              ? const Color(0x3DF59E0B)
                              : Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          st.resolution,
                          style: TextStyle(
                            color: st.resolution == '4K'
                                ? const Color(0xFFFBBF24)
                                : Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      widget.techPillBuilder(
                        widget.langLabel,
                        bg: NetflixTheme.badgeBackground(st.language),
                        fg: NetflixTheme.badgeTextColor(st.language),
                      ),
                      if (st.hdrLabel.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        widget.techPillBuilder(
                          st.hdrLabel,
                          bg: const Color(0x33F59E0B),
                          fg: const Color(0xFFFBBF24),
                        ),
                      ],
                      const SizedBox(width: 5),
                      widget.techPillBuilder(st.codecShort),
                      const SizedBox(width: 5),
                      widget.techPillBuilder(
                        st.source == 'prehrajto' ? 'Přehraj.to' : 'Webshare',
                        bg: st.source == 'prehrajto'
                            ? const Color(0x2E0A84FF)
                            : const Color(0x22FFFFFF),
                        fg: st.source == 'prehrajto'
                            ? const Color(0xFF70B4FF)
                            : Colors.white70,
                      ),
                      if (st.isKinorip) ...[
                        const SizedBox(width: 5),
                        widget.techPillBuilder(
                          'KINORIP',
                          bg: NetflixTheme.badgeBackground('KINORIP'),
                          fg: NetflixTheme.badgeTextColor('KINORIP'),
                        ),
                      ],
                      if (st.isPreVodSuspect) ...[
                        const SizedBox(width: 5),
                        widget.techPillBuilder(
                          'Před VOD',
                          bg: NetflixTheme.badgeBackground('PRE_VOD'),
                          fg: NetflixTheme.badgeTextColor('PRE_VOD'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    st.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.isWarn
                          ? const Color(0xFFFCA5A5)
                          : NetflixTheme.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 14),

            // Pravá část: Velikost + Bitrate + Stav ověření
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      st.sizeFormatted,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (widget.bitrateTxt.isNotEmpty)
                      Text(
                        widget.bitrateTxt,
                        style: const TextStyle(
                          color: NetflixTheme.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                if (widget.isResolving)
                  const CupertinoActivityIndicator(
                    color: Colors.white,
                    radius: 8,
                  )
                else
                  Icon(
                    CupertinoIcons.play_circle_fill,
                    color: _focused ? Colors.white : Colors.white60,
                    size: 22,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}