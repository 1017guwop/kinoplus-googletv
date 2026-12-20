import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/media_card.dart';
import '../widgets/stream_sheet.dart';
import '../widgets/trailer_player_sheet.dart';
import '../widgets/tv_focus.dart';
import 'person_screen.dart';

class DetailScreen extends StatefulWidget {
  final String mediaType;
  final int tmdbId;
  final MediaItem? fallback;
  final String? heroTag;

  const DetailScreen({
    super.key,
    required this.mediaType,
    required this.tmdbId,
    this.fallback,
    this.heroTag,
  });

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  MediaDetail? _detail;
  bool _loading = true;
  String? _error;

  int _selectedSeason = 1;
  List<TvEpisode> _episodes = [];
  bool _loadingEpisodes = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetail());
  }

  Future<void> _loadDetail() async {
    final appState = AppStateScope.of(context);
    try {
      final det = await appState.tmdb.getFullMediaDetail(
        appState.settings,
        widget.mediaType,
        widget.tmdbId,
      );
      if (!mounted) return;
      setState(() {
        _detail = det;
        _loading = false;
        if (det.seasons.isNotEmpty) {
          _selectedSeason = det.seasons.first.seasonNumber;
        }
      });
      if (widget.mediaType == 'tv' && det.seasons.isNotEmpty) {
        await _loadEpisodes(_selectedSeason);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _loadEpisodes(int seasonNum) async {
    final appState = AppStateScope.of(context);
    setState(() {
      _selectedSeason = seasonNum;
      _loadingEpisodes = true;
    });
    try {
      final eps = await appState.tmdb.getTvSeasonEpisodes(
        appState.settings,
        widget.tmdbId,
        seasonNum,
      );
      if (!mounted) return;
      setState(() {
        _episodes = eps;
        _loadingEpisodes = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingEpisodes = false);
    }
  }

  void _openStreamsMain() {
    final item = _detail?.item ?? widget.fallback;
    if (item == null) return;
    AppHaptics.light();
    if (item.mediaType == 'tv') {
      if (_episodes.isNotEmpty) {
        _playEpisode(_episodes.first);
      } else {
        showStreamPickerSheet(
          context,
          PlayContext.fromMediaItem(item, season: _selectedSeason, episode: 1),
        );
      }
    } else {
      showStreamPickerSheet(context, PlayContext.fromMediaItem(item));
    }
  }

  void _playEpisode(TvEpisode ep) {
    final item = _detail?.item ?? widget.fallback;
    if (item == null) return;
    AppHaptics.light();
    showStreamPickerSheet(
      context,
      PlayContext.fromMediaItem(
        item,
        season: ep.season,
        episode: ep.episode,
        episodeTitle: ep.name,
        durationOverride: ep.duration > 0 ? ep.duration : item.duration,
        stillOverride: ep.still,
        seasonEpisodes: _episodes,
      ),
    );
  }

  Widget _glassBadge(String label, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
      decoration: BoxDecoration(
        color: bg ?? Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 0.6,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg ?? Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final item = _detail?.item ?? widget.fallback;
    final bgUrl = item?.bestBackdrop ?? '';
    final screenW = MediaQuery.sizeOf(context).width;
    final vod = item?.vodInfo;
    final portraitW = TvScale.portraitCardWidth(context, withSidebar: false);

    Widget backdropImg = bgUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: bgUrl,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
            memCacheWidth: 1280,
            fadeInDuration: const Duration(milliseconds: 200),
            errorWidget: (_, __, ___) =>
                Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
          )
        : Image.asset('assets/fanart.jpg', fit: BoxFit.cover);

    if (widget.heroTag != null) {
      backdropImg = Hero(tag: widget.heroTag!, child: backdropImg);
    }

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack)) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: NetflixTheme.bgBlack,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: screenW * 0.18,
              right: 0,
              top: 0,
              height: MediaQuery.sizeOf(context).height * 0.70,
              child: backdropImg,
            ),
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        NetflixTheme.bgBlack,
                        NetflixTheme.bgBlack,
                        Color(0xE00A0A0C),
                        Color(0x550A0A0C),
                        Color(0x000A0A0C),
                      ],
                      stops: [0.0, 0.28, 0.50, 0.74, 0.96],
                    ),
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        NetflixTheme.bgBlack,
                        NetflixTheme.bgBlack,
                        Color(0xD90A0A0C),
                        Color(0x220A0A0C),
                        Color(0x000A0A0C),
                      ],
                      stops: [0.0, 0.28, 0.44, 0.72, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            if (_loading && item == null)
              const Center(child: CupertinoActivityIndicator(radius: 15))
            else if (_error != null && item == null)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: NetflixTheme.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TvPillButton(
                      autofocus: true,
                      icon: CupertinoIcons.chevron_back,
                      label: 'Zpět',
                      active: true,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              )
            else if (item != null)
              ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(32, 18, 32, 30),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TvPillButton(
                      icon: CupertinoIcons.chevron_back,
                      label: 'Zpět',
                      active: false,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(height: 18),

                  SizedBox(
                    width: (screenW * 0.54).clamp(380.0, 620.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.clearlogo.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: 260,
                                maxHeight: 58,
                              ),
                              child: CachedNetworkImage(
                                imageUrl: item.clearlogo,
                                fit: BoxFit.contain,
                                alignment: Alignment.centerLeft,
                                memCacheWidth: 520,
                                errorWidget: (_, __, ___) =>
                                    _DetailTitle(item.title),
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _DetailTitle(item.title),
                          ),

                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (item.rating > 0)
                              _glassBadge(
                                'TMDB ${(item.rating * 10).round()} %',
                                bg: const Color(0x3322C55E),
                                fg: const Color(0xFF4ADE80),
                              ),
                            if (item.year.isNotEmpty) _glassBadge(item.year),
                            if (item.duration > 0)
                              _glassBadge(
                                '${(item.duration / 60).round()} min',
                              ),
                            if (vod != null && vod.vodLabel.isNotEmpty)
                              _glassBadge(
                                vod.vodLabel,
                                bg: vod.isOnVod
                                    ? NetflixTheme.badgeBackground('VOD')
                                    : const Color(0x2EFFD60A),
                                fg: vod.isOnVod
                                    ? NetflixTheme.badgeTextColor('VOD')
                                    : const Color(0xFFFFD60A),
                              ),
                            for (final tag in item.langTags)
                              _glassBadge(
                                tag,
                                bg: NetflixTheme.badgeBackground(tag),
                                fg: NetflixTheme.badgeTextColor(tag),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (item.overview.isNotEmpty)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: (screenW * 0.50).clamp(360.0, 600.0),
                            ),
                            child: Text(
                              item.overview,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: NetflixTheme.textSecondary,
                                fontSize: 13,
                                height: 1.42,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        if (item.genres.isNotEmpty) ...[
                          const SizedBox(height: 7),
                          Text(
                            item.genres.take(4).join(' • '),
                            style: const TextStyle(
                              color: NetflixTheme.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Jednotné pořadí: Přehrát, Můj seznam, Trailer, Zdroje
                        FocusTraversalGroup(
                          policy: OrderedTraversalPolicy(),
                          child: Wrap(
                            spacing: 9,
                            runSpacing: 8,
                            children: [
                              TvActionButton(
                                autofocus: true,
                                primary: true,
                                icon: CupertinoIcons.play_fill,
                                label: 'Přehrát',
                                onPressed: _openStreamsMain,
                              ),
                              TvActionButton(
                                icon: appState.isInWatchlist(
                                  item.mediaType,
                                  item.id,
                                )
                                    ? CupertinoIcons.checkmark_alt
                                    : CupertinoIcons.plus,
                                label: appState.isInWatchlist(
                                  item.mediaType,
                                  item.id,
                                )
                                    ? 'V seznamu'
                                    : 'Můj seznam',
                                active: appState.isInWatchlist(
                                  item.mediaType,
                                  item.id,
                                ),
                                onPressed: () =>
                                    appState.toggleWatchlist(item),
                              ),
                              if ((_detail?.trailerKey ?? '').isNotEmpty)
                                TvActionButton(
                                  icon: CupertinoIcons.film,
                                  label: 'Trailer',
                                  onPressed: () {
                                    showTrailerPlayerModal(
                                      context,
                                      trailerKey: _detail!.trailerKey,
                                      title: item.title,
                                    );
                                  },
                                ),
                              TvActionButton(
                                icon: CupertinoIcons.layers,
                                label: 'Zdroje',
                                onPressed: _openStreamsMain,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (item.mediaType == 'tv' &&
                      (_detail?.seasons.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Série a epizody',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        clipBehavior: Clip.none,
                        itemCount: _detail!.seasons.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final s = _detail!.seasons[idx];
                          return TvPillButton(
                            label: '${s.name} (${s.episodeCount})',
                            active: s.seasonNumber == _selectedSeason,
                            onTap: () => _loadEpisodes(s.seasonNumber),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 170,
                      child: _loadingEpisodes
                          ? Row(
                              children: List.generate(
                                4,
                                (i) => const Padding(
                                  padding: EdgeInsets.only(right: 12),
                                  child: SizedBox(
                                    width: 204,
                                    child: ShimmerSkeleton(
                                      aspectRatio: 16 / 9,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              clipBehavior: Clip.none,
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              itemCount: _episodes.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (_, idx) {
                                final ep = _episodes[idx];
                                final watched = appState.isEpisodeWatched(
                                  item.id,
                                  ep.season,
                                  ep.episode,
                                );
                                return _TvEpisodeCard(
                                  episode: ep,
                                  watched: watched,
                                  onTap: () => _playEpisode(ep),
                                );
                              },
                            ),
                    ),
                  ],

                  if (_detail != null &&
                      (_detail!.cast.isNotEmpty ||
                          _detail!.crew.isNotEmpty)) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Obsazení a tvůrci',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 160,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        clipBehavior: Clip.none,
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        itemCount:
                            _detail!.crew.length + _detail!.cast.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final all = [..._detail!.crew, ..._detail!.cast];
                          return _TvCastCard(person: all[idx]);
                        },
                      ),
                    ),
                  ],

                  if (_detail != null && _detail!.similar.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Podobné tituly',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: portraitW * 1.5 + 14,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        clipBehavior: Clip.none,
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        itemCount: _detail!.similar.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, idx) {
                          final sim = _detail!.similar[idx];
                          final simTag =
                              'detail_sim_${widget.tmdbId}_${idx}_${sim.uniqueKey}';
                          return MediaCard(
                            item: sim,
                            width: portraitW,
                            portrait: true,
                            heroTag: simTag,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DetailScreen(
                                    mediaType: sim.mediaType,
                                    tmdbId: sim.id,
                                    fallback: sim,
                                    heroTag: simTag,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailTitle extends StatelessWidget {
  final String title;
  const _DetailTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 28,
        height: 1.08,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.6,
        color: Colors.white,
        decoration: TextDecoration.none,
      ),
    );
  }
}

class _TvEpisodeCard extends StatelessWidget {
  final TvEpisode episode;
  final bool watched;
  final VoidCallback onTap;

  const _TvEpisodeCard({
    required this.episode,
    required this.watched,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 204,
      child: TvFocusable(
        borderRadius: 11,
        focusScale: 1.05,
        borderWidth: 2.0,
        onPressed: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: NetflixTheme.bgSurface,
            borderRadius: BorderRadius.circular(9.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 102,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (episode.still.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: episode.still,
                        fit: BoxFit.cover,
                        memCacheWidth: 400,
                        errorWidget: (_, __, ___) =>
                            Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
                      )
                    else
                      Image.asset('assets/fanart.jpg', fit: BoxFit.cover),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.72),
                          ],
                          stops: const [0.45, 1.0],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white70),
                        ),
                        child: const Icon(
                          CupertinoIcons.play_fill,
                          color: Colors.white,
                          size: 13,
                        ),
                      ),
                    ),
                    if (watched)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 17,
                          height: 17,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            CupertinoIcons.checkmark_alt,
                            color: NetflixTheme.bgBlack,
                            size: 11,
                          ),
                        ),
                      ),
                    if (episode.runtimeMin > 0)
                      Positioned(
                        right: 7,
                        bottom: 5,
                        child: Text(
                          '${episode.runtimeMin} min',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${episode.episode}. ${episode.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      if (episode.overview.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          episode.overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: NetflixTheme.textMuted,
                            fontSize: 10,
                            height: 1.25,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TvCastCard extends StatelessWidget {
  final PersonCredit person;
  const _TvCastCard({required this.person});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: TvFocusable(
        borderRadius: 11,
        focusScale: 1.05,
        borderWidth: 2.0,
        onPressed: () {
          AppHaptics.selection();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PersonScreen(
                personId: person.id,
                initialName: person.name,
              ),
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: NetflixTheme.bgSurface,
            borderRadius: BorderRadius.circular(9.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 106,
                width: double.infinity,
                child: person.profile.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: person.profile,
                        fit: BoxFit.cover,
                        memCacheWidth: 240,
                        errorWidget: (_, __, ___) => Center(
                          child: PersonInitialsAvatar(
                            name: person.name,
                            imageUrl: '',
                            size: 48,
                          ),
                        ),
                      )
                    : Center(
                        child: PersonInitialsAvatar(
                          name: person.name,
                          imageUrl: '',
                          size: 48,
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (person.role.isNotEmpty)
                      Text(
                        person.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: NetflixTheme.textMuted,
                          fontSize: 9.5,
                          decoration: TextDecoration.none,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}