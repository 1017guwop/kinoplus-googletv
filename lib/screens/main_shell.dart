import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/tv_sidebar.dart';
import 'home_screen.dart';
import 'my_netflix_screen.dart';
import 'news_hot_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // 0: Hledat, 1: Domů, 2: Novinky, 3: Filmy, 4: Seriály, 5: Můj seznam, 6: Nastavení
  int _tabIndex = 1;
  bool _sidebarExpanded = false;

  late final List<FocusNode> _sidebarNodes = List.generate(
    TvSidebar.items.length,
    (i) => FocusNode(debugLabel: 'sidebar_item_$i'),
  );

  late final List<FocusScopeNode> _contentScopes = List.generate(
    TvSidebar.items.length,
    (i) => FocusScopeNode(debugLabel: 'tab_scope_$i'),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppStateScope.of(context).loadHome();
      _focusActiveContent();
    });
  }

  @override
  void dispose() {
    for (final n in _sidebarNodes) {
      n.dispose();
    }
    for (final s in _contentScopes) {
      s.dispose();
    }
    super.dispose();
  }

  void _openSidebar() {
    if (!mounted) return;
    setState(() => _sidebarExpanded = true);
    _sidebarNodes[_tabIndex].requestFocus();
  }

  void _focusActiveContent() {
    if (!mounted) return;
    setState(() => _sidebarExpanded = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _contentScopes[_tabIndex].requestFocus();
    });
  }

  void _selectTab(int idx) {
    if (_tabIndex == idx) return;
    AppHaptics.selection();
    setState(() => _tabIndex = idx);
  }

  KeyEventResult _handleMoveToSidebar() {
    _openSidebar();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tabs = <Widget>[
      SearchScreen(
        onOpenSidebar: _handleMoveToSidebar,
      ),
      HomeScreen(
        mode: HomeViewMode.home,
        onOpenSearchTab: () => _selectTab(0),
        onOpenSidebar: _handleMoveToSidebar,
      ),
      NewsHotScreen(
        onOpenSidebar: _handleMoveToSidebar,
      ),
      HomeScreen(
        mode: HomeViewMode.movies,
        onOpenSearchTab: () => _selectTab(0),
        onOpenSidebar: _handleMoveToSidebar,
      ),
      HomeScreen(
        mode: HomeViewMode.tv,
        onOpenSearchTab: () => _selectTab(0),
        onOpenSidebar: _handleMoveToSidebar,
      ),
      MyNetflixScreen(
        onOpenSidebar: _handleMoveToSidebar,
      ),
      SettingsScreen(
        embeddedInShell: true,
        onOpenSidebar: _handleMoveToSidebar,
      ),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!_sidebarExpanded) {
          _openSidebar();
        } else if (_tabIndex != 1) {
          _selectTab(1);
          _focusActiveContent();
        } else {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: NetflixTheme.bgBlack,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Hlavní obsah odsazený o šířku sbaleného navigačního pruhu
            Positioned.fill(
              left: NetflixTheme.tvSidebarCollapsedWidth,
              child: IndexedStack(
                index: _tabIndex,
                children: List.generate(tabs.length, (idx) {
                  final isCurrent = _tabIndex == idx;
                  return ExcludeFocus(
                    excluding: !isCurrent,
                    child: FocusScope(
                      node: _contentScopes[idx],
                      child: ColoredBox(
                        color: NetflixTheme.bgBlack,
                        child: tabs[idx],
                      ),
                    ),
                  );
                }),
              ),
            ),

            // Ztmavení obsahu při vysunutém levém panelu
            IgnorePointer(
              ignoring: !_sidebarExpanded,
              child: AnimatedOpacity(
                opacity: _sidebarExpanded ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: GestureDetector(
                  onTap: _focusActiveContent,
                  child: const ColoredBox(color: Color(0x73000000)),
                ),
              ),
            ),

            // Levý sbalitelný Netflix TV Sidebar
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: TvSidebar(
                selectedIndex: _tabIndex,
                expanded: _sidebarExpanded,
                onExpandedChanged: (exp) {
                  if (_sidebarExpanded != exp && mounted) {
                    setState(() => _sidebarExpanded = exp);
                  }
                },
                onSelect: _selectTab,
                onRequestContentFocus: _focusActiveContent,
                itemFocusNodes: _sidebarNodes,
              ),
            ),
          ],
        ),
      ),
    );
  }
}