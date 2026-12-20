import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/hero_billboard.dart';
import '../widgets/media_card.dart';
import '../widgets/stream_sheet.dart';
import '../widgets/tv_focus.dart';
import 'settings_screen.dart';

enum HomeViewMode { home, movies, tv }

class HomeScreen extends StatefulWidget {
  final HomeViewMode mode;
  final VoidCallback onOpenSearchTab;
  final KeyEventResult Function()? onOpenSidebar;

  const HomeScreen({
    super.key,
    this.mode = HomeViewMode.home,
    required this.onOpenSearchTab,
    this.onOpenSidebar,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  MediaItem? _focusedHeroItem;
  Timer? _heroDebounce;
  final Map<String, MediaItem> _hydratedCache = {};
  final Set<String> _hydratingKeys = {};
  final Set<String> _preloadedRowSignatures = {};

  final FocusNode _heroPlayFocusNode =
      FocusNode(debugLabel: 'home_hero_play');
  final FocusNode _firstRowCardFocusNode =
      FocusNode(debugLabel: 'home_first_card');

  bool _catalogLoading = false;
  bool _catalogLoaded = false;
  String? _catalogError;
  List<_HomeRowSpec> _catalogRows = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.mode != HomeViewMode.home && !_catalogLoaded && !_catalogLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCategoryCarousels();
      });
    }
  }

  @override
  void dispose() {
    _heroDebounce?.cancel();
    _heroPlayFocusNode.dispose();
    _firstRowCardFocusNode.dispose();
    super.dispose();
  }

  void _prewarmRowLogos(List<MediaItem> items) {
    if (items.isEmpty || !mounted) return;
    final sig = '${items.first.uniqueKey}_${items.length}';
    if (!_preloadedRowSignatures.add(sig)) return;

    final appState = AppStateScope.of(context);
    if (!appState.settings.hasTmdbKey) return;

    appState.tmdb.preloadLogosForCatalog(
      appState.settings,
      items,
      context: context,
    );

    // Dávkové před-hydratování log pro prvních 10 karet v řádku, aby Hero nikdy neproblikával
    unawaited(() async {
      for (final it in items.take(10)) {
        if (!mounted) return;
        if (it.id <= 0 || _hydratedCache.containsKey(it.uniqueKey)) continue;
        try {
          final det = await appState.tmdb.getDetailCached(
            appState.settings,
            it.mediaType,
            it.id,
          );
          final logo = (det['clearlogo'] ?? '').toString();
          final updated = it.copyWith(
            imdbId: it.imdbId.isNotEmpty
                ? it.imdbId
                : (det['imdb_id'] ?? '').toString(),
            clearlogo: logo.isNotEmpty ? logo : it.clearlogo,
            landscape: ((det['landscape'] ?? '').toString().isNotEmpty)
                ? det['landscape'].toString()
                : it.landscape,
            fanart: ((det['fanart'] ?? '').toString().isNotEmpty)
                ? det['fanart'].toString()
                : it.fanart,
            duration: it.duration > 0
                ? it.duration
                : ((det['duration'] as int?) ?? 0),
            genres: it.genres.isNotEmpty
                ? it.genres
                : List<String>.from((det['genres'] ?? const []) as List),
            overview: it.overview.isNotEmpty
                ? it.overview
                : (det['overview'] ?? '').toString(),
            rating: it.rating > 0
                ? it.rating
                : ((det['rating'] as num?)?.toDouble() ?? 0.0),
            altTitles: it.altTitles.isNotEmpty
                ? it.altTitles
                : List<String>.from((det['alt_titles'] ?? const []) as List),
            vodInfo: it.vodInfo ?? VodInfo.tryParse(det['vod_info']),
          );
          _hydratedCache[it.uniqueKey] = updated;
          if (logo.isNotEmpty && mounted) {
            unawaited(
              precacheImage(
                CachedNetworkImageProvider(logo, maxWidth: 500),
                context,
              ).catchError((_) {}),
            );
          }
        } catch (_) {}
      }
    }());
  }

  Future<void> _hydrateHeroItemIfNeeded(MediaItem item) async {
    if (item.id <= 0) return;
    final key = item.uniqueKey;
    if (_hydratedCache.containsKey(key)) {
      final cached = _hydratedCache[key]!;
      if (mounted &&
          _focusedHeroItem?.uniqueKey == key &&
          _focusedHeroItem?.clearlogo != cached.clearlogo) {
        setState(() => _focusedHeroItem = cached);
      }
      return;
    }
    if (item.clearlogo.isNotEmpty && item.duration > 0) return;
    if (!_hydratingKeys.add(key)) return;

    final appState = AppStateScope.of(context);
    if (!appState.settings.hasTmdbKey) {
      _hydratingKeys.remove(key);
      return;
    }

    try {
      final det = await appState.tmdb.getDetailCached(
        appState.settings,
        item.mediaType,
        item.id,
      );
      final logo = (det['clearlogo'] ?? '').toString();
      if (logo.isNotEmpty && mounted) {
        await precacheImage(
          CachedNetworkImageProvider(logo, maxWidth: 500),
          context,
        ).catchError((_) {});
      }
      final updated = item.copyWith(
        imdbId: item.imdbId.isNotEmpty
            ? item.imdbId
            : (det['imdb_id'] ?? '').toString(),
        clearlogo: logo.isNotEmpty ? logo : item.clearlogo,
        landscape: ((det['landscape'] ?? '').toString().isNotEmpty)
            ? det['landscape'].toString()
            : item.landscape,
        fanart: ((det['fanart'] ?? '').toString().isNotEmpty)
            ? det['fanart'].toString()
            : item.fanart,
        duration: item.duration > 0
            ? item.duration
            : ((det['duration'] as int?) ?? 0),
        genres: item.genres.isNotEmpty
            ? item.genres
            : List<String>.from((det['genres'] ?? const []) as List),
        overview: item.overview.isNotEmpty
            ? item.overview
            : (det['overview'] ?? '').toString(),
        rating: item.rating > 0
            ? item.rating
            : ((det['rating'] as num?)?.toDouble() ?? 0.0),
        altTitles: item.altTitles.isNotEmpty
            ? item.altTitles
            : List<String>.from((det['alt_titles'] ?? const []) as List),
        vodInfo: item.vodInfo ?? VodInfo.tryParse(det['vod_info']),
      );
      _hydratedCache[key] = updated;
      if (mounted &&
          (_focusedHeroItem?.uniqueKey == key ||
              (_focusedHeroItem == null &&
                  _defaultHeroItem(appState)?.uniqueKey == key))) {
        setState(() => _focusedHeroItem = updated);
      }
    } catch (_) {
    } finally {
      _hydratingKeys.remove(key);
    }
  }

  void _onCardFocused(MediaItem item) {
    _heroDebounce?.cancel();
    _heroDebounce = Timer(const Duration(milliseconds: 70), () {
      if (!mounted) return;
      final effective = _hydratedCache[item.uniqueKey] ?? item;
      if (_focusedHeroItem?.uniqueKey != effective.uniqueKey ||
          _focusedHeroItem?.clearlogo != effective.clearlogo) {
        setState(() => _focusedHeroItem = effective);
      }
      if (effective.clearlogo.isEmpty || effective.duration == 0) {
        unawaited(_hydrateHeroItemIfNeeded(effective));
      }
    });
  }

  Future<void> _loadCategoryCarousels() async {
    final appState = AppStateScope.of(context);
    if (!appState.settings.hasTmdbKey) {
      setState(() {
        _catalogError = 'Zadejte TMDB API klíč v Nastavení účtu.';
        _catalogLoading = false;
        _catalogLoaded = true;
      });
      return;
    }

    setState(() {
      _catalogLoading = true;
      _catalogError = null;
    });

    final isTv = widget.mode == HomeViewMode.tv;
    final mediaType = isTv ? 'tv' : 'movie';
    final prefix = isTv ? 'tv_cat' : 'mov_cat';

    try {
      final baseResults = await Future.wait([
        appState.tmdb
            .fetchFeed(appState.settings, mediaType: mediaType, feed: 'popular'),
        appState.tmdb.fetchFeed(
          appState.settings,
          mediaType: mediaType,
          feed: isTv ? 'on_the_air' : 'new_releases',
        ),
        appState.tmdb.fetchFeed(
            appState.settings, mediaType: mediaType, feed: 'top_rated'),
        appState.tmdb
            .fetchFeed(appState.settings, mediaType: mediaType, feed: 'cz_sk'),
        appState.tmdb
            .fetchFeed(appState.settings, mediaType: mediaType, feed: 'kids'),
      ]);

      final rows = <_HomeRowSpec>[
        if (baseResults[0].items.isNotEmpty)
          _HomeRowSpec(
            title: 'Populární',
            scopeKey: '${prefix}_pop',
            items: baseResults[0].items.take(20).toList(),
          ),
        if (baseResults[1].items.isNotEmpty)
          _HomeRowSpec(
            title: 'Novinky',
            scopeKey: '${prefix}_new',
            items: baseResults[1].items.take(20).toList(),
          ),
        if (baseResults[2].items.isNotEmpty)
          _HomeRowSpec(
            title: 'Nejlépe hodnocené',
            scopeKey: '${prefix}_top',
            items: baseResults[2].items.take(20).toList(),
          ),
        if (baseResults[3].items.isNotEmpty)
          _HomeRowSpec(
            title: 'CZ / SK tvorba',
            scopeKey: '${prefix}_czsk',
            items: baseResults[3].items.take(20).toList(),
          ),
        if (baseResults[4].items.isNotEmpty)
          _HomeRowSpec(
            title: 'Pro děti a rodinu',
            scopeKey: '${prefix}_kids',
            items: baseResults[4].items.take(20).toList(),
          ),
      ];

      if (!mounted) return;
      setState(() {
        _catalogRows = rows;
        _catalogLoading = false;
        _catalogLoaded = true;
        if (rows.isNotEmpty && rows.first.items.isNotEmpty) {
          _focusedHeroItem = rows.first.items.first;
          unawaited(_hydrateHeroItemIfNeeded(_focusedHeroItem!));
        }
      });

      for (final r in rows.take(2)) {
        _prewarmRowLogos(r.items);
      }

      unawaited(_loadExtraCatalogRows(mediaType, prefix));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _catalogError = e.toString().replaceFirst('Exception: ', '');
        _catalogLoading = false;
        _catalogLoaded = true;
      });
    }
  }

  Future<void> _loadExtraCatalogRows(String mediaType, String prefix) async {
    final appState = AppStateScope.of(context);
    final extraRows = <_HomeRowSpec>[];

    if (appState.settings.hasWebshareCreds) {
      try {
        final dub = await appState.tmdb.collectDubbedReleases(
          appState.settings,
          mediaType,
        );
        if (dub.items.isNotEmpty) {
          extraRows.add(
            _HomeRowSpec(
              title: 'Dabované novinky',
              scopeKey: '${prefix}_dub',
              items: dub.items,
            ),
          );
        }
      } catch (_) {}
    }

    try {
      var genres = mediaType == 'tv' ? appState.tvGenres : appState.movieGenres;
      if (genres.isEmpty) {
        genres = await appState.tmdb.getGenres(
          appState.settings,
          mediaType: mediaType,
        );
        if (mediaType == 'tv') {
          appState.tvGenres = genres;
        } else {
          appState.movieGenres = genres;
        }
      }

      final topGenres = genres.take(6).toList();
      final genreFeeds = await Future.wait(
        topGenres.map((g) => appState.tmdb
            .fetchFeed(
              appState.settings,
              mediaType: mediaType,
              feed: 'genre',
              genreId: g.id.toString(),
            )
            .catchError((_) => const FeedPageResult(items: [], page: 1))),
      );

      for (int i = 0; i < topGenres.length; i++) {
        final items = genreFeeds[i].items;
        if (items.isNotEmpty) {
          extraRows.add(
            _HomeRowSpec(
              title: topGenres[i].name,
              scopeKey: '${prefix}_g_${topGenres[i].id}',
              items: items.take(20).toList(),
            ),
          );
        }
      }
    } catch (_) {}

    if (!mounted || extraRows.isEmpty) return;

    final updated = List<_HomeRowSpec>.from(_catalogRows);
    final dubbed = extraRows.where((r) => r.scopeKey.endsWith('_dub')).toList();
    final genresRows =
        extraRows.where((r) => !r.scopeKey.endsWith('_dub')).toList();

    if (dubbed.isNotEmpty) {
      final insertIdx = updated.length >= 2 ? 2 : updated.length;
      updated.insertAll(insertIdx, dubbed);
    }
    updated.addAll(genresRows);

    setState(() => _catalogRows = updated);
  }

  MediaItem? _defaultHeroItem(AppState appState) {
    if (widget.mode != HomeViewMode.home) {
      if (_catalogRows.isNotEmpty && _catalogRows.first.items.isNotEmpty) {
        return _catalogRows.first.items.first;
      }
      return null;
    }
    if (appState.heroItem != null) return appState.heroItem;
    if (appState.trending.isNotEmpty) return appState.trending.first;
    if (appState.popularMovies.isNotEmpty) return appState.popularMovies.first;
    if (appState.history.isNotEmpty) return appState.history.first;
    return null;
  }

  void _playItem(MediaItem item) {
    if (item.mediaType == 'tv' &&
        (item.season == null || item.episode == null)) {
      showTitleDetailModal(
        context,
        item.mediaType,
        item.id,
        fallback: item,
      );
    } else {
      showStreamPickerSheet(context, PlayContext.fromMediaItem(item));
    }
  }

  void _openDetail(MediaItem item) {
    showTitleDetailModal(
      context,
      item.mediaType,
      item.id,
      fallback: item,
    );
  }

  List<_HomeRowSpec> _buildHomeRows(AppState appState) {
    return <_HomeRowSpec>[
      if (appState.history.isNotEmpty)
        _HomeRowSpec(
          title: 'Rozkoukané',
          scopeKey: 'home_hist',
          items: appState.history,
          portrait: false,
          showProgress: true,
        ),
      if (appState.watchlist.isNotEmpty)
        _HomeRowSpec(
          title: 'Můj seznam',
          scopeKey: 'home_wl',
          items: appState.watchlist,
        ),
      if (appState.trending.isNotEmpty)
        _HomeRowSpec(
          title: 'TOP 10 Právě letí',
          scopeKey: 'home_top10',
          items: appState.trending,
          rankedTop10: true,
        ),
      if (appState.newReleases.isNotEmpty)
        _HomeRowSpec(
          title: 'Novinky',
          scopeKey: 'home_new',
          items: appState.newReleases,
        ),
      if (appState.dubbedReleases.isNotEmpty)
        _HomeRowSpec(
          title: 'Novinky dabované',
          scopeKey: 'home_dub',
          items: appState.dubbedReleases,
        ),
      if (appState.popularMovies.isNotEmpty)
        _HomeRowSpec(
          title: 'Populární filmy',
          scopeKey: 'home_popm',
          items: appState.popularMovies,
        ),
      if (appState.popularTv.isNotEmpty)
        _HomeRowSpec(
          title: 'Populární seriály',
          scopeKey: 'home_poptv',
          items: appState.popularTv,
        ),
      if (appState.csfdTips.isNotEmpty)
        _HomeRowSpec(
          title: 'ČSFD TV tipy dne',
          scopeKey: 'home_csfd',
          items: appState.csfdTips,
          portrait: false,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final heroHeight = (screenH * 0.46).clamp(228.0, 345.0);

    final isHome = widget.mode == HomeViewMode.home;
    final isLoading = isHome
        ? (appState.loadingHome && appState.trending.isEmpty)
        : (_catalogLoading && _catalogRows.isEmpty);
    final errorMsg = isHome
        ? (appState.homeError != null && appState.trending.isEmpty
            ? appState.homeError
            : null)
        : (_catalogError != null && _catalogRows.isEmpty
            ? _catalogError
            : null);

    if (isLoading) {
      return _buildHomeShimmer(heroHeight);
    }

    if (!appState.settings.hasTmdbKey) {
      return _buildNoTmdbKeyState(appState);
    }

    if (errorMsg != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                errorMsg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: NetflixTheme.textSecondary,
                  fontSize: 14,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 16),
              TvActionButton(
                autofocus: true,
                primary: true,
                icon: CupertinoIcons.refresh,
                label: 'Zkusit znovu',
                onMoveLeft: widget.onOpenSidebar,
                onPressed: () {
                  if (isHome) {
                    appState.loadHome(forceRefresh: true);
                  } else {
                    _loadCategoryCarousels();
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    final rows = isHome ? _buildHomeRows(appState) : _catalogRows;

    if (isHome && rows.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final r in rows.take(3)) {
          _prewarmRowLogos(r.items);
        }
      });
    }

    final baseHero = _focusedHeroItem ?? _defaultHeroItem(appState);
    final heroDisplay = baseHero != null
        ? (_hydratedCache[baseHero.uniqueKey] ?? baseHero)
        : null;

    if (heroDisplay != null && heroDisplay.clearlogo.isEmpty) {
      unawaited(_hydrateHeroItemIfNeeded(heroDisplay));
    }

    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: Column(
        children: [
          if (heroDisplay != null)
            HeroBillboard(
              item: heroDisplay,
              height: heroHeight,
              playFocusNode: _heroPlayFocusNode,
              onMoveLeft: widget.onOpenSidebar,
              onMoveDown: rows.isNotEmpty
                  ? () {
                      _firstRowCardFocusNode.requestFocus();
                      return KeyEventResult.handled;
                    }
                  : null,
              onPlay: _playItem,
              onInfo: _openDetail,
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(top: 4, bottom: 24),
              physics: const BouncingScrollPhysics(),
              itemCount: rows.length,
              itemBuilder: (context, rIdx) {
                final spec = rows[rIdx];
                return _buildCarouselRow(
                  spec,
                  isFirstRow: rIdx == 0,
                  hasHeroAbove: heroDisplay != null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCarouselRow(
    _HomeRowSpec spec, {
    required bool isFirstRow,
    required bool hasHeroAbove,
  }) {
    final cardWidth = spec.portrait
        ? TvScale.portraitCardWidth(context)
        : TvScale.landscapeCardWidth(context);
    final cardHeight =
        spec.portrait ? (cardWidth * 1.5) : (cardWidth * 9.0 / 16.0);
    final listHeight = cardHeight + (spec.rankedTop10 ? 18.0 : 12.0);

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.only(top: isFirstRow ? 2.0 : 11.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NetflixTheme.tvOverscanH,
              ),
              child: Text(
                spec.title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: listHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: NetflixTheme.tvOverscanH,
                  vertical: 5,
                ),
                itemCount: spec.items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final it = spec.items[idx];
                  return MediaCard(
                    item: it,
                    focusNode:
                        (isFirstRow && idx == 0) ? _firstRowCardFocusNode : null,
                    autofocus: isFirstRow && idx == 0,
                    width: cardWidth,
                    portrait: spec.portrait,
                    showProgress: spec.showProgress,
                    rankNumber:
                        (spec.rankedTop10 && idx < 10) ? idx + 1 : null,
                    scrollAlignment: 0.28,
                    onMoveLeft: idx == 0 ? widget.onOpenSidebar : null,
                    onMoveUp: (isFirstRow && hasHeroAbove)
                        ? () {
                            _heroPlayFocusNode.requestFocus();
                            return KeyEventResult.handled;
                          }
                        : null,
                    onFocused: () => _onCardFocused(it),
                    onTap: () {
                      if (spec.showProgress &&
                          ((it.mediaType == 'tv' &&
                                  it.season != null &&
                                  it.episode != null) ||
                              it.mediaType == 'movie')) {
                        showStreamPickerSheet(
                          context,
                          PlayContext.fromMediaItem(it),
                        );
                      } else {
                        _openDetail(it);
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeShimmer(double heroHeight) {
    final cardWidth = TvScale.portraitCardWidth(context);
    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: heroHeight,
            margin: const EdgeInsets.fromLTRB(
              NetflixTheme.tvOverscanH,
              16,
              NetflixTheme.tvOverscanH,
              10,
            ),
            child: const ShimmerSkeleton(
              aspectRatio: 16 / 9,
              borderRadius: 14,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NetflixTheme.tvOverscanH,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(
                  7,
                  (i) => Padding(
                    padding: EdgeInsets.only(right: i == 6 ? 0 : 10),
                    child: SizedBox(
                      width: cardWidth,
                      child: const ShimmerSkeleton(aspectRatio: 2 / 3),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoTmdbKeyState(AppState appState) {
    return Padding(
      padding: const EdgeInsets.all(NetflixTheme.tvOverscanH),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: NetflixTheme.bgSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: NetflixTheme.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vítejte v KinoPlus TV',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pro načtení katalogu zadejte svůj TMDB API klíč v Nastavení účtu.',
                  style: TextStyle(
                    color: NetflixTheme.textSecondary,
                    fontSize: 13.5,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 14),
                TvActionButton(
                  autofocus: true,
                  primary: true,
                  icon: CupertinoIcons.gear,
                  label: 'Otevřít Nastavení',
                  onMoveLeft: widget.onOpenSidebar,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (appState.csfdTips.isNotEmpty) ...[
            const SizedBox(height: 16),
            Expanded(
              child: _buildCarouselRow(
                _HomeRowSpec(
                  title: 'ČSFD TV tipy dne',
                  scopeKey: 'home_nokey_csfd',
                  items: appState.csfdTips,
                  portrait: false,
                ),
                isFirstRow: false,
                hasHeroAbove: false,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HomeRowSpec {
  final String title;
  final String scopeKey;
  final List<MediaItem> items;
  final bool portrait;
  final bool showProgress;
  final bool rankedTop10;

  const _HomeRowSpec({
    required this.title,
    required this.scopeKey,
    required this.items,
    this.portrait = true,
    this.showProgress = false,
    this.rankedTop10 = false,
  });
}