import 'dart:async';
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

  final FocusNode _heroPlayFocusNode =
      FocusNode(debugLabel: 'home_hero_play');
  final FocusNode _firstRowCardFocusNode =
      FocusNode(debugLabel: 'home_first_card');

  // Stav pro pohledy Filmy / Seriály (6-sloupcová TV mřížka)
  final ScrollController _gridScroll = ScrollController();
  String _catalogFeed = 'popular';
  int? _selectedGenreId;
  List<MediaItem> _gridItems = [];
  int _gridPage = 1;
  int _gridTmdbPage = 1;
  bool _gridHasNext = false;
  bool _gridLoading = false;
  String? _gridError;
  bool _catalogInitialized = false;

  @override
  void initState() {
    super.initState();
    _gridScroll.addListener(_onGridScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.mode != HomeViewMode.home && !_catalogInitialized) {
      _catalogInitialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCatalogGrid(append: false);
      });
    }
  }

  @override
  void dispose() {
    _heroDebounce?.cancel();
    _heroPlayFocusNode.dispose();
    _firstRowCardFocusNode.dispose();
    _gridScroll.dispose();
    super.dispose();
  }

  void _onGridScroll() {
    if (widget.mode == HomeViewMode.home || _gridLoading || !_gridHasNext) {
      return;
    }
    if (_gridScroll.position.pixels >=
        _gridScroll.position.maxScrollExtent - 420) {
      _loadCatalogGrid(append: true);
    }
  }

  void _onCardFocused(MediaItem item) {
    _heroDebounce?.cancel();
    _heroDebounce = Timer(const Duration(milliseconds: 90), () {
      if (!mounted) return;
      if (_focusedHeroItem?.uniqueKey != item.uniqueKey ||
          _focusedHeroItem?.title != item.title) {
        setState(() => _focusedHeroItem = item);
      }
    });
  }

  Future<void> _selectCatalogFeed(String feed, {int? genreId}) async {
    AppHaptics.selection();
    setState(() {
      _catalogFeed = feed;
      if (genreId != null) _selectedGenreId = genreId;
      _gridItems = [];
      _gridPage = 1;
      _gridTmdbPage = 1;
      _gridHasNext = false;
      _gridError = null;
    });
    await _loadCatalogGrid(append: false);
  }

  Future<void> _loadCatalogGrid({required bool append}) async {
    final appState = AppStateScope.of(context);
    if (_gridLoading) return;
    if (!appState.settings.hasTmdbKey) {
      setState(() {
        _gridError = 'Zadejte TMDB API klíč v Nastavení účtu.';
        _gridLoading = false;
      });
      return;
    }

    setState(() {
      _gridLoading = true;
      if (!append) _gridError = null;
    });

    final mediaType = widget.mode == HomeViewMode.tv ? 'tv' : 'movie';

    try {
      if (_catalogFeed == 'genre') {
        if (appState.movieGenres.isEmpty || appState.tvGenres.isEmpty) {
          final res = await Future.wait([
            appState.tmdb.getGenres(appState.settings, mediaType: 'movie'),
            appState.tmdb.getGenres(appState.settings, mediaType: 'tv'),
          ]);
          if (!mounted) return;
          appState.movieGenres = res[0];
          appState.tvGenres = res[1];
        }
        final genres =
            mediaType == 'tv' ? appState.tvGenres : appState.movieGenres;
        if (_selectedGenreId == null && genres.isNotEmpty) {
          _selectedGenreId = genres.first.id;
        }
      }

      final res = await appState.tmdb.fetchFeed(
        appState.settings,
        mediaType: mediaType,
        feed: _catalogFeed,
        page: _gridPage,
        tmdbPage: _gridTmdbPage,
        genreId: (_selectedGenreId ?? '').toString(),
      );

      var newItems = res.items;
      if (_catalogFeed != 'new_dubbed' && appState.settings.hasWebshareCreds) {
        newItems = await appState.webshare
            .enrichLanguagesParallel(appState.settings, newItems);
      }

      if (!mounted) return;
      setState(() {
        _gridItems = append ? [..._gridItems, ...newItems] : newItems;
        _gridPage++;
        _gridTmdbPage = res.nextTmdbPage ?? (_gridTmdbPage + 1);
        _gridHasNext = res.hasNext;
        _gridLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _gridError = e.toString().replaceFirst('Exception: ', '');
        _gridLoading = false;
      });
    }
  }

  MediaItem? _defaultHeroItem(AppState appState) {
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

  void _openDetail(MediaItem item, {String? heroTag}) {
    showTitleDetailModal(
      context,
      item.mediaType,
      item.id,
      fallback: item,
      heroTag: heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    if (widget.mode != HomeViewMode.home) {
      return _buildCatalogView(appState);
    }
    return _buildHomeTvView(appState);
  }

  Widget _buildHomeTvView(AppState appState) {
    final screenH = MediaQuery.sizeOf(context).height;
    final heroHeight = (screenH * 0.48).clamp(248.0, 390.0);

    if (appState.loadingHome && appState.trending.isEmpty) {
      return _buildHomeShimmer(heroHeight);
    }

    if (!appState.settings.hasTmdbKey) {
      return _buildNoTmdbKeyState(appState);
    }

    if (appState.homeError != null && appState.trending.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                appState.homeError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: NetflixTheme.textSecondary,
                  fontSize: 15,
                  decoration: TextDecoration.none,
                ),
              ),
              const SizedBox(height: 18),
              TvActionButton(
                autofocus: true,
                primary: true,
                icon: CupertinoIcons.refresh,
                label: 'Zkusit znovu',
                onMoveLeft: widget.onOpenSidebar,
                onPressed: () => appState.loadHome(forceRefresh: true),
              ),
            ],
          ),
        ),
      );
    }

    final heroDisplay = _focusedHeroItem ?? _defaultHeroItem(appState);
    final rows = <_HomeRowSpec>[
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
              onInfo: (it) => _openDetail(it),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(top: 6, bottom: 26),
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
    final listHeight = cardHeight + (spec.rankedTop10 ? 20.0 : 12.0);

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.only(top: isFirstRow ? 4.0 : 14.0),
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
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: Colors.white,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: listHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: NetflixTheme.tvOverscanH,
                  vertical: 6,
                ),
                itemCount: spec.items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, idx) {
                  final it = spec.items[idx];
                  final heroTag = '${spec.scopeKey}_${idx}_${it.uniqueKey}';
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
                    heroTag: heroTag,
                    scrollAlignment: 0.30,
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
                        _openDetail(it, heroTag: heroTag);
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
              20,
              NetflixTheme.tvOverscanH,
              12,
            ),
            child: const ShimmerSkeleton(
              aspectRatio: 16 / 9,
              borderRadius: 16,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NetflixTheme.tvOverscanH,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(
                  6,
                  (i) => Padding(
                    padding: EdgeInsets.only(right: i == 5 ? 0 : 12),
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
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: NetflixTheme.bgSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: NetflixTheme.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vítejte v KinoPlus TV',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Aplikace běží 100% lokálně v Google TV / Android TV bez serveru. Pro načtení katalogu zadejte TMDB API klíč v Nastavení účtu.',
                  style: TextStyle(
                    color: NetflixTheme.textSecondary,
                    fontSize: 14.5,
                    height: 1.45,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 16),
                TvActionButton(
                  autofocus: true,
                  primary: true,
                  icon: CupertinoIcons.gear_solid,
                  label: 'Otevřít Nastavení',
                  onMoveLeft: widget.onOpenSidebar,
                  onPressed: () {
                    Navigator.of(context).push(
                      CupertinoPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (appState.csfdTips.isNotEmpty) ...[
            const SizedBox(height: 20),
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

  // --- Pohledy pro sekce Filmy a Seriály (6 sloupců + D-Pad filtry) ---
  Widget _buildCatalogView(AppState appState) {
    final isTv = widget.mode == HomeViewMode.tv;
    final title = isTv ? 'Seriály' : 'Filmy';
    final genres = isTv ? appState.tvGenres : appState.movieGenres;
    final cols = TvScale.gridColumns(landscapeCards: false);

    final feedPills = <(String, String)>[
      ('popular', 'Populární'),
      (isTv ? 'on_the_air' : 'new_releases', 'Novinky'),
      ('new_dubbed', 'Dabované'),
      ('top_rated', 'Nejlépe hodnocené'),
      ('cz_sk', 'CZ / SK'),
      ('kids', 'Pro děti'),
      ('genre', 'Žánry'),
    ];

    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NetflixTheme.tvOverscanH,
              NetflixTheme.tvOverscanV,
              NetflixTheme.tvOverscanH,
              10,
            ),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      clipBehavior: Clip.none,
                      itemCount: feedPills.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, idx) {
                        final p = feedPills[idx];
                        return TvPillButton(
                          label: p.$2,
                          active: _catalogFeed == p.$1,
                          onMoveLeft: idx == 0 ? widget.onOpenSidebar : null,
                          onTap: () => _selectCatalogFeed(p.$1),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_catalogFeed == 'genre' && genres.isNotEmpty)
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: NetflixTheme.tvOverscanH,
                ),
                itemCount: genres.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final g = genres[idx];
                  return TvPillButton(
                    label: g.name,
                    active: g.id == _selectedGenreId,
                    onMoveLeft: idx == 0 ? widget.onOpenSidebar : null,
                    onTap: () => _selectCatalogFeed('genre', genreId: g.id),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: _gridLoading && _gridItems.isEmpty
                ? GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      NetflixTheme.tvOverscanH,
                      10,
                      NetflixTheme.tvOverscanH,
                      28,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      childAspectRatio: 2.0 / 3.0,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 18,
                    ),
                    itemCount: 18,
                    itemBuilder: (_, __) => const ShimmerSkeleton(),
                  )
                : _gridError != null && _gridItems.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _gridError!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: NetflixTheme.textSecondary,
                                fontSize: 15,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            const SizedBox(height: 14),
                            TvActionButton(
                              primary: true,
                              icon: CupertinoIcons.refresh,
                              label: 'Zkusit znovu',
                              onMoveLeft: widget.onOpenSidebar,
                              onPressed: () => _loadCatalogGrid(append: false),
                            ),
                          ],
                        ),
                      )
                    : GridView.builder(
                        controller: _gridScroll,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          NetflixTheme.tvOverscanH,
                          10,
                          NetflixTheme.tvOverscanH,
                          32,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: 2.0 / 3.0,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 18,
                        ),
                        itemCount: _gridItems.length + (_gridLoading ? 6 : 0),
                        itemBuilder: (context, idx) {
                          if (idx >= _gridItems.length) {
                            return const ShimmerSkeleton();
                          }
                          final it = _gridItems[idx];
                          final heroTag =
                              'cat_${widget.mode.name}_${_catalogFeed}_${idx}_${it.uniqueKey}';
                          return MediaCard(
                            item: it,
                            portrait: true,
                            heroTag: heroTag,
                            autofocus: idx == 0,
                            onMoveLeft:
                                (idx % cols == 0) ? widget.onOpenSidebar : null,
                            onFocused: () {
                              if (_gridHasNext &&
                                  !_gridLoading &&
                                  idx >= _gridItems.length - cols * 2) {
                                _loadCatalogGrid(append: true);
                              }
                            },
                            onTap: () => _openDetail(it, heroTag: heroTag),
                          );
                        },
                      ),
          ),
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