import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/tv_focus.dart';
import 'person_screen.dart';

class _GenreTile {
  final int id;
  final String name;
  final List<Color> colors;
  final IconData icon;
  const _GenreTile(this.id, this.name, this.colors, this.icon);
}

class SearchScreen extends StatefulWidget {
  final KeyEventResult Function()? onOpenSidebar;

  const SearchScreen({super.key, this.onOpenSidebar});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const List<String> _tvKeys = [
    'A', 'B', 'C', 'D', 'E', 'F',
    'G', 'H', 'I', 'J', 'K', 'L',
    'M', 'N', 'O', 'P', 'Q', 'R',
    'S', 'T', 'U', 'V', 'W', 'X',
    'Y', 'Z', '0', '1', '2', '3',
    '4', '5', '6', '7', '8', '9',
  ];

  static final List<_GenreTile> _genreTiles = [
    _GenreTile(
      28,
      'Akční',
      [const Color(0xFF2E1214), const Color(0xFF141418)],
      CupertinoIcons.flame_fill,
    ),
    _GenreTile(
      878,
      'Sci-Fi',
      [const Color(0xFF10213E), const Color(0xFF141418)],
      CupertinoIcons.sparkles,
    ),
    _GenreTile(
      35,
      'Komedie',
      [const Color(0xFF332310), const Color(0xFF141418)],
      CupertinoIcons.smiley_fill,
    ),
    _GenreTile(
      27,
      'Horory',
      [const Color(0xFF281236), const Color(0xFF141418)],
      CupertinoIcons.moon_stars_fill,
    ),
    _GenreTile(
      53,
      'Thrillery',
      [const Color(0xFF0F2B2B), const Color(0xFF141418)],
      CupertinoIcons.eye_fill,
    ),
    _GenreTile(
      16,
      'Animované',
      [const Color(0xFF361226), const Color(0xFF141418)],
      CupertinoIcons.wand_stars,
    ),
    _GenreTile(
      80,
      'Krimi',
      [const Color(0xFF1C242E), const Color(0xFF141418)],
      CupertinoIcons.shield_lefthalf_fill,
    ),
    _GenreTile(
      12,
      'Dobrodružné',
      [const Color(0xFF102E1B), const Color(0xFF141418)],
      CupertinoIcons.compass_fill,
    ),
    _GenreTile(
      14,
      'Fantasy',
      [const Color(0xFF24153E), const Color(0xFF141418)],
      CupertinoIcons.bolt_fill,
    ),
    _GenreTile(
      10749,
      'Romantické',
      [const Color(0xFF38121E), const Color(0xFF141418)],
      CupertinoIcons.heart_fill,
    ),
  ];

  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _searchTileNode = FocusNode(debugLabel: 'search_input_tile');
  final FocusNode _searchInputNode = FocusNode(debugLabel: 'search_input_text');
  final FocusNode _firstKeyFocusNode =
      FocusNode(debugLabel: 'search_first_key');
  final FocusNode _firstResultFocusNode =
      FocusNode(debugLabel: 'search_first_result');
  final FocusScopeNode _rightScopeNode =
      FocusScopeNode(debugLabel: 'search_right_scope');
  Timer? _debounce;

  bool _searchTileFocused = false;
  bool _editingSearch = false;
  String _mode = 'multi';
  bool _loading = false;
  String? _error;
  List<MediaItem> _mediaResults = [];
  List<PersonSearchItem> _peopleResults = [];
  int _page = 1;
  bool _hasNext = false;
  _GenreTile? _activeGenre;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _searchInputNode.addListener(_onInputFocusChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchInputNode.removeListener(_onInputFocusChanged);
    _ctrl.dispose();
    _scroll.dispose();
    _searchTileNode.dispose();
    _searchInputNode.dispose();
    _firstKeyFocusNode.dispose();
    _firstResultFocusNode.dispose();
    _rightScopeNode.dispose();
    super.dispose();
  }

  void _onInputFocusChanged() {
    if (!_searchInputNode.hasFocus && _editingSearch && mounted) {
      setState(() => _editingSearch = false);
    }
  }

  void _startSearchEditing() {
    AppHaptics.selection();
    setState(() => _editingSearch = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingSearch) {
        _searchInputNode.requestFocus();
      }
    });
  }

  void _stopSearchEditing() {
    if (!_editingSearch) return;
    _searchInputNode.unfocus();
    setState(() => _editingSearch = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchTileNode.requestFocus();
    });
  }

  void _onScroll() {
    if (_loading || !_hasNext || _mode == 'person') return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 420) {
      if (_activeGenre != null) {
        _openGenre(_activeGenre!, append: true);
      } else {
        _runSearch(append: true, recordHistory: false);
      }
    }
  }

  void _appendChar(String ch) {
    AppHaptics.selection();
    final next = '${_ctrl.text}$ch';
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _onQueryChanged(next);
  }

  void _backspace() {
    if (_ctrl.text.isEmpty) return;
    AppHaptics.selection();
    final next = _ctrl.text.substring(0, _ctrl.text.length - 1);
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _onQueryChanged(next);
  }

  void _clearAllQuery() {
    AppHaptics.light();
    _ctrl.clear();
    setState(() {
      _activeGenre = null;
      _mediaResults = [];
      _peopleResults = [];
      _error = null;
      _hasNext = false;
    });
  }

  void _onQueryChanged(String val) {
    setState(() {});
    _debounce?.cancel();
    final q = val.trim();
    if (q.isEmpty) {
      setState(() {
        _mediaResults = [];
        _peopleResults = [];
        _error = null;
        _hasNext = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _runSearch(append: false, recordHistory: false);
    });
  }

  Future<void> _openGenre(_GenreTile tile, {bool append = false}) async {
    final appState = AppStateScope.of(context);
    AppHaptics.selection();
    if (!append) {
      setState(() {
        _activeGenre = tile;
        _mode = 'movie';
        _page = 1;
        _mediaResults = [];
        _peopleResults = [];
        _hasNext = false;
        _error = null;
      });
    }
    setState(() => _loading = true);
    try {
      final res = await appState.tmdb.fetchFeed(
        appState.settings,
        mediaType: 'movie',
        feed: 'genre',
        genreId: tile.id.toString(),
        page: _page,
      );
      var items = res.items;
      if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
        items = await appState.webshare
            .enrichLanguagesParallel(appState.settings, items);
      }
      if (!mounted) return;
      setState(() {
        _mediaResults = append ? [..._mediaResults, ...items] : items;
        _page++;
        _hasNext = res.hasNext;
        _loading = false;
      });
      if (!append && items.isNotEmpty) {
        appState.tmdb.preloadLogosForCatalog(
          appState.settings,
          items,
          context: context,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _runSearch({
    bool append = false,
    bool recordHistory = true,
  }) async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    final appState = AppStateScope.of(context);

    if (!append) {
      if (recordHistory) {
        await appState.addSearchHistory(_mode, q);
      }
      if (!mounted) return;
      setState(() {
        _activeGenre = null;
        _page = 1;
        _mediaResults = [];
        _peopleResults = [];
        _hasNext = false;
        _error = null;
      });
    }

    setState(() => _loading = true);
    try {
      if (_mode == 'person') {
        final people = await appState.tmdb.searchPeople(appState.settings, q);
        if (!mounted) return;
        setState(() {
          _peopleResults = people;
          _hasNext = false;
          _loading = false;
        });
      } else {
        final res = await appState.tmdb.searchMedia(
          appState.settings,
          mode: _mode,
          query: q,
          page: _page,
        );
        var items = res.items;
        if (appState.settings.hasWebshareCreds && items.isNotEmpty) {
          items = await appState.webshare
              .enrichLanguagesParallel(appState.settings, items);
        }
        if (!mounted) return;
        setState(() {
          _mediaResults = append ? [..._mediaResults, ...items] : items;
          _page++;
          _hasNext = res.hasNext;
          _loading = false;
        });
        if (!append && items.isNotEmpty) {
          appState.tmdb.preloadLogosForCatalog(
            appState.settings,
            items,
            context: context,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  KeyEventResult _focusRightResults() {
    _rightScopeNode.requestFocus();
    if (_firstResultFocusNode.canRequestFocus) {
      _firstResultFocusNode.requestFocus();
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _focusLeftKeyboard() {
    _firstKeyFocusNode.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final hasResults =
        _mediaResults.isNotEmpty || _peopleResults.isNotEmpty;

    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          NetflixTheme.tvOverscanH,
          NetflixTheme.tvOverscanV,
          NetflixTheme.tvOverscanH,
          16,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // LEVÝ KOMPAKTNÍ PANEL: TV vstup (OK = klávesnice) + D-Pad klávesnice + filtry
            SizedBox(
              width: 270,
              child: FocusTraversalGroup(
                policy: OrderedTraversalPolicy(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Focus(
                      focusNode: _searchTileNode,
                      onFocusChange: (f) {
                        if (_searchTileFocused != f) {
                          setState(() => _searchTileFocused = f);
                        }
                      },
                      onKeyEvent: (_, event) {
                        if (event is! KeyDownEvent) {
                          return KeyEventResult.ignored;
                        }
                        final key = event.logicalKey;
                        if (_editingSearch) {
                          if (key == LogicalKeyboardKey.escape ||
                              key == LogicalKeyboardKey.goBack) {
                            _stopSearchEditing();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        }
                        if (key == LogicalKeyboardKey.arrowLeft &&
                            widget.onOpenSidebar != null) {
                          return widget.onOpenSidebar!();
                        }
                        if (key == LogicalKeyboardKey.arrowRight) {
                          return _focusRightResults();
                        }
                        if (key == LogicalKeyboardKey.select ||
                            key == LogicalKeyboardKey.enter ||
                            key == LogicalKeyboardKey.numpadEnter ||
                            key == LogicalKeyboardKey.gameButtonA) {
                          _startSearchEditing();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _startSearchEditing,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (_searchTileFocused || _editingSearch)
                                ? const Color(0xFF262632)
                                : NetflixTheme.bgSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (_searchTileFocused || _editingSearch)
                                  ? Colors.white.withValues(alpha: 0.75)
                                  : Colors.transparent,
                              width: 1.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                CupertinoIcons.search,
                                color: NetflixTheme.textMuted,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ExcludeFocus(
                                  excluding: !_editingSearch,
                                  child: IgnorePointer(
                                    ignoring: !_editingSearch,
                                    child: CupertinoTextField(
                                      controller: _ctrl,
                                      focusNode: _searchInputNode,
                                      placeholder: 'OK = psát název...',
                                      placeholderStyle: const TextStyle(
                                        color: NetflixTheme.textMuted,
                                        fontSize: 12.5,
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      cursorColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      decoration: const BoxDecoration(),
                                      onChanged: _onQueryChanged,
                                      onSubmitted: (_) {
                                        _debounce?.cancel();
                                        _runSearch(
                                          append: false,
                                          recordHistory: true,
                                        );
                                        _stopSearchEditing();
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: _TvKeyButton(
                            label: 'Mezera',
                            onMoveLeft: widget.onOpenSidebar,
                            onPressed: () => _appendChar(' '),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _TvKeyButton(
                            label: '⌫',
                            onPressed: _backspace,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _TvKeyButton(
                            label: 'Vymazat',
                            onMoveRight: _focusRightResults,
                            onPressed: _clearAllQuery,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 6,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
                        childAspectRatio: 1.15,
                      ),
                      itemCount: _tvKeys.length,
                      itemBuilder: (_, idx) {
                        final ch = _tvKeys[idx];
                        final col = idx % 6;
                        return _TvKeyButton(
                          focusNode: idx == 0 ? _firstKeyFocusNode : null,
                          autofocus: idx == 0,
                          label: ch,
                          onMoveLeft: col == 0 ? widget.onOpenSidebar : null,
                          onMoveRight: col == 5 ? _focusRightResults : null,
                          onPressed: () => _appendChar(ch.toLowerCase()),
                        );
                      },
                    ),

                    const SizedBox(height: 10),

                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        _modePill('multi', 'Vše', isLeftEdge: true),
                        _modePill('movie', 'Filmy'),
                        _modePill('tv', 'Seriály'),
                        _modePill('person', 'Herci'),
                      ],
                    ),

                    if (appState.searchHistory.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Nedávná hledání',
                            style: TextStyle(
                              color: NetflixTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          TvFocusable(
                            borderRadius: 6,
                            focusScale: 1.04,
                            borderWidth: 1.5,
                            onPressed: () => appState.clearSearchHistory(),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Text(
                                'Smazat',
                                style: TextStyle(
                                  color: NetflixTheme.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          itemCount: appState.searchHistory.take(5).length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 3),
                          itemBuilder: (_, idx) {
                            final h = appState.searchHistory[idx];
                            final q = h['query'] ?? '';
                            final m = h['mode'] ?? 'multi';
                            return TvFocusable(
                              borderRadius: 8,
                              focusScale: 1.02,
                              borderWidth: 1.6,
                              onMoveLeft: widget.onOpenSidebar,
                              onMoveRight: _focusRightResults,
                              onPressed: () {
                                AppHaptics.selection();
                                setState(() => _mode = m);
                                _ctrl.text = q;
                                _runSearch(
                                  append: false,
                                  recordHistory: false,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: NetflixTheme.bgSurface,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      CupertinoIcons.clock,
                                      size: 12,
                                      color: NetflixTheme.textMuted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        q,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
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
                  ],
                ),
              ),
            ),

            const SizedBox(width: 20),

            // PRAVÁ ČÁST: Mřížka výsledků (6 sloupců)
            Expanded(
              child: FocusScope(
                node: _rightScopeNode,
                child: _buildRightPanel(appState, hasResults),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modePill(String mode, String label, {bool isLeftEdge = false}) {
    return TvPillButton(
      label: label,
      active: _mode == mode,
      onMoveLeft: isLeftEdge ? widget.onOpenSidebar : null,
      onTap: () {
        AppHaptics.selection();
        setState(() => _mode = mode);
        if (_ctrl.text.trim().isNotEmpty) {
          _runSearch(append: false, recordHistory: false);
        }
      },
    );
  }

  Widget _buildRightPanel(AppState appState, bool hasResults) {
    const int cols = 6;

    if (_loading && !hasResults) {
      return GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          childAspectRatio: 2.0 / 3.0,
          crossAxisSpacing: 10,
          mainAxisSpacing: 14,
        ),
        itemCount: 18,
        itemBuilder: (_, __) => const ShimmerSkeleton(),
      );
    }

    if (_error != null && !hasResults) {
      return Center(
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: NetflixTheme.textSecondary,
            fontSize: 14,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }

    if (!hasResults && _ctrl.text.trim().isEmpty && _activeGenre == null) {
      return _buildDiscoveryPanel(appState);
    }

    if (!hasResults && _ctrl.text.trim().isNotEmpty && !_loading) {
      return const Center(
        child: Text(
          'Nebyly nalezeny žádné výsledky.',
          style: TextStyle(
            color: NetflixTheme.textSecondary,
            fontSize: 15,
            decoration: TextDecoration.none,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              if (_activeGenre != null) ...[
                TvPillButton(
                  icon: CupertinoIcons.chevron_back,
                  label: 'Zpět',
                  active: false,
                  onMoveLeft: _focusLeftKeyboard,
                  onTap: () {
                    setState(() {
                      _activeGenre = null;
                      _mediaResults = [];
                    });
                  },
                ),
                const SizedBox(width: 12),
                Text(
                  _activeGenre!.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                  ),
                ),
              ] else
                Text(
                  'Výsledky pro „${_ctrl.text.trim()}“',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _mode == 'person'
              ? GridView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(top: 4, bottom: 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: 0.74,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: _peopleResults.length,
                  itemBuilder: (context, idx) {
                    final p = _peopleResults[idx];
                    return TvFocusable(
                      focusNode: idx == 0 ? _firstResultFocusNode : null,
                      borderRadius: 11,
                      focusScale: 1.05,
                      borderWidth: 2.0,
                      onMoveLeft:
                          (idx % cols == 0) ? _focusLeftKeyboard : null,
                      onPressed: () {
                        AppHaptics.selection();
                        if (_ctrl.text.trim().isNotEmpty) {
                          appState.addSearchHistory(_mode, _ctrl.text.trim());
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PersonScreen(
                              personId: p.id,
                              initialName: p.name,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Column(
                          children: [
                            Expanded(
                              child: LayoutBuilder(
                                builder: (_, c) => PersonInitialsAvatar(
                                  name: p.name,
                                  imageUrl: p.poster,
                                  size: c.maxWidth.clamp(56.0, 88.0),
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              p.name,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                                decoration: TextDecoration.none,
                              ),
                            ),
                            Text(
                              p.department,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: NetflixTheme.textMuted,
                                fontSize: 10,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )
              : GridView.builder(
                  controller: _scroll,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(top: 4, bottom: 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: 2.0 / 3.0,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: _mediaResults.length + (_loading ? cols : 0),
                  itemBuilder: (context, idx) {
                    if (idx >= _mediaResults.length) {
                      return const ShimmerSkeleton();
                    }
                    final it = _mediaResults[idx];
                    return MediaCard(
                      focusNode: idx == 0 ? _firstResultFocusNode : null,
                      item: it,
                      portrait: true,
                      onMoveLeft:
                          (idx % cols == 0) ? _focusLeftKeyboard : null,
                      onFocused: () {
                        if (_hasNext &&
                            !_loading &&
                            idx >= _mediaResults.length - cols * 2) {
                          if (_activeGenre != null) {
                            _openGenre(_activeGenre!, append: true);
                          } else {
                            _runSearch(append: true, recordHistory: false);
                          }
                        }
                      },
                      onTap: () {
                        if (_ctrl.text.trim().isNotEmpty) {
                          appState.addSearchHistory(_mode, _ctrl.text.trim());
                        }
                        showTitleDetailModal(
                          context,
                          it.mediaType,
                          it.id,
                          fallback: it,
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDiscoveryPanel(AppState appState) {
    final trending = appState.trending;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        if (trending.isNotEmpty) ...[
          const Text(
            'Právě nejhledanější',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16.5,
              letterSpacing: -0.2,
              decoration: TextDecoration.none,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 180,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: trending.take(12).length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, idx) {
                final it = trending[idx];
                return MediaCard(
                  focusNode: idx == 0 ? _firstResultFocusNode : null,
                  item: it,
                  width: 108,
                  portrait: true,
                  onMoveLeft: idx == 0 ? _focusLeftKeyboard : null,
                  onTap: () => showTitleDetailModal(
                    context,
                    it.mediaType,
                    it.id,
                    fallback: it,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Text(
          'Procházet žánry',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 16.5,
            letterSpacing: -0.2,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            childAspectRatio: 1.8,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: _genreTiles.length,
          itemBuilder: (_, idx) {
            final g = _genreTiles[idx];
            return TvFocusable(
              borderRadius: 11,
              focusScale: 1.05,
              borderWidth: 2.0,
              onMoveLeft: (idx % 5 == 0) ? _focusLeftKeyboard : null,
              onPressed: () => _openGenre(g),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: g.colors,
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                    width: 0.6,
                  ),
                ),
                child: Stack(
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        g.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Opacity(
                        opacity: 0.22,
                        child: Icon(
                          g.icon,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TvKeyButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final bool autofocus;
  final KeyEventResult Function()? onMoveLeft;
  final KeyEventResult Function()? onMoveRight;

  const _TvKeyButton({
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
    this.onMoveLeft,
    this.onMoveRight,
  });

  @override
  State<_TvKeyButton> createState() => _TvKeyButtonState();
}

class _TvKeyButtonState extends State<_TvKeyButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      borderRadius: 7,
      focusScale: 1.08,
      borderWidth: 1.8,
      autoScrollIntoView: false,
      onMoveLeft: widget.onMoveLeft,
      onMoveRight: widget.onMoveRight,
      onFocusChanged: (f) => setState(() => _focused = f),
      onPressed: widget.onPressed,
      child: Container(
        height: 32,
        decoration: BoxDecoration(
          color: _focused ? Colors.white : const Color(0xFF171720),
          borderRadius: BorderRadius.circular(5.5),
        ),
        alignment: Alignment.center,
        child: Text(
          widget.label,
          maxLines: 1,
          style: TextStyle(
            color: _focused ? Colors.black : Colors.white,
            fontSize: widget.label.length > 2 ? 11 : 13,
            fontWeight: FontWeight.w700,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}