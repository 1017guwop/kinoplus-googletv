import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/tv_focus.dart';

class NewsHotScreen extends StatefulWidget {
  final KeyEventResult Function()? onOpenSidebar;

  const NewsHotScreen({super.key, this.onOpenSidebar});

  @override
  State<NewsHotScreen> createState() => _NewsHotScreenState();
}

class _NewsHotScreenState extends State<NewsHotScreen> {
  final ScrollController _scroll = ScrollController();
  int _segment = 0; // 0 = Trendy, 1 = Novinky, 2 = ČSFD tipy

  // Stav pro nekonečné načítání dalších stránek (infinite scroll)
  final List<MediaItem> _extraTrending = [];
  int _trendingPage = 2;
  bool _hasNextTrending = true;
  bool _loadingMoreTrending = false;

  final List<MediaItem> _extraNew = [];
  int _newPage = 2;
  bool _hasNextNew = true;
  bool _loadingMoreNew = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_segment == 2) return;
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 380) {
      _loadNextPage();
    }
  }

  List<MediaItem> _combinedItems(AppState appState) {
    if (_segment == 2) return appState.csfdTips;
    final base = _segment == 0 ? appState.trending : appState.newReleases;
    final extra = _segment == 0 ? _extraTrending : _extraNew;
    if (extra.isEmpty) return base;
    final seen = <String>{for (final it in base) it.uniqueKey};
    return [
      ...base,
      ...extra.where((it) => seen.add(it.uniqueKey)),
    ];
  }

  bool get _isLoadingMore =>
      _segment == 0 ? _loadingMoreTrending : (_segment == 1 ? _loadingMoreNew : false);

  bool get _hasNext =>
      _segment == 0 ? _hasNextTrending : (_segment == 1 ? _hasNextNew : false);

  Future<void> _loadNextPage() async {
    final appState = AppStateScope.of(context);
    if (!appState.settings.hasTmdbKey || _segment == 2) return;

    if (_segment == 0) {
      if (_loadingMoreTrending || !_hasNextTrending) return;
      setState(() => _loadingMoreTrending = true);
      try {
        final res = await appState.tmdb.fetchFeed(
          appState.settings,
          mediaType: 'movie',
          feed: 'trending',
          page: _trendingPage,
        );
        var items = res.items;
        if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
          items = await appState.webshare
              .enrichLanguagesParallel(appState.settings, items);
        }
        if (!mounted) return;
        setState(() {
          _extraTrending.addAll(items);
          _trendingPage++;
          _hasNextTrending = res.hasNext;
          _loadingMoreTrending = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loadingMoreTrending = false);
      }
    } else {
      if (_loadingMoreNew || !_hasNextNew) return;
      setState(() => _loadingMoreNew = true);
      try {
        final res = await appState.tmdb.fetchFeed(
          appState.settings,
          mediaType: 'movie',
          feed: 'new_releases',
          page: _newPage,
        );
        var items = res.items;
        if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
          items = await appState.webshare
              .enrichLanguagesParallel(appState.settings, items);
        }
        if (!mounted) return;
        setState(() {
          _extraNew.addAll(items);
          _newPage++;
          _hasNextNew = res.hasNext;
          _loadingMoreNew = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loadingMoreNew = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final items = _combinedItems(appState);
    final isCsfd = _segment == 2;
    final cols = TvScale.gridColumns(landscapeCards: isCsfd);
    final ratio = isCsfd ? (16.0 / 9.0) : (2.0 / 3.0);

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
                const Text(
                  'Novinky a trendy',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 20),
                TvPillButton(
                  icon: CupertinoIcons.flame_fill,
                  label: 'Trendy',
                  active: _segment == 0,
                  onMoveLeft: widget.onOpenSidebar,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _segment = 0);
                  },
                ),
                const SizedBox(width: 8),
                TvPillButton(
                  icon: CupertinoIcons.film_fill,
                  label: 'Novinky',
                  active: _segment == 1,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _segment = 1);
                  },
                ),
                const SizedBox(width: 8),
                TvPillButton(
                  icon: CupertinoIcons.tv_fill,
                  label: 'ČSFD TV tipy',
                  active: _segment == 2,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _segment = 2);
                  },
                ),
                const Spacer(),
                if (isCsfd)
                  TvPillButton(
                    icon: CupertinoIcons.refresh,
                    label: 'Obnovit',
                    active: false,
                    onTap: () {
                      AppHaptics.light();
                      appState.refreshCsfd();
                    },
                  ),
              ],
            ),
          ),

          Expanded(
            child: appState.loadingHome && items.isEmpty
                ? GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      NetflixTheme.tvOverscanH,
                      8,
                      NetflixTheme.tvOverscanH,
                      28,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      childAspectRatio: ratio,
                      crossAxisSpacing: 11,
                      mainAxisSpacing: 14,
                    ),
                    itemCount: 21,
                    itemBuilder: (_, __) => ShimmerSkeleton(aspectRatio: ratio),
                  )
                : items.isEmpty
                    ? Center(
                        child: Text(
                          isCsfd
                              ? 'Žádné TV tipy zatím nejsou načteny.'
                              : 'Zadejte TMDB API klíč v Nastavení účtu.',
                          style: const TextStyle(
                            color: NetflixTheme.textSecondary,
                            fontSize: 14,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      )
                    : GridView.builder(
                        key: ValueKey('news_tv_grid_$_segment'),
                        controller: _scroll,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          NetflixTheme.tvOverscanH,
                          8,
                          NetflixTheme.tvOverscanH,
                          28,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: ratio,
                          crossAxisSpacing: 11,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: items.length + (_isLoadingMore ? cols : 0),
                        itemBuilder: (context, idx) {
                          if (idx >= items.length) {
                            return ShimmerSkeleton(aspectRatio: ratio);
                          }
                          final it = items[idx];
                          final heroTag =
                              'news_${_segment}_${idx}_${it.uniqueKey}';
                          return MediaCard(
                            item: it,
                            portrait: !isCsfd,
                            heroTag: heroTag,
                            autofocus: idx == 0,
                            onMoveLeft:
                                (idx % cols == 0) ? widget.onOpenSidebar : null,
                            onFocused: () {
                              // Automatické načtení další stránky při dojezdu na spodní řádky
                              if (_hasNext &&
                                  !_isLoadingMore &&
                                  idx >= items.length - cols * 2) {
                                _loadNextPage();
                              }
                            },
                            onTap: () => showTitleDetailModal(
                              context,
                              it.mediaType,
                              it.id,
                              fallback: it,
                              heroTag: heroTag,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}