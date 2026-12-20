import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'profile_header_actions.dart';

class TvSidebarItemData {
  final String id;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool iconOnly;

  const TvSidebarItemData({
    required this.id,
    required this.label,
    required this.icon,
    required this.activeIcon,
    this.iconOnly = false,
  });
}

class TvSidebar extends StatefulWidget {
  final int selectedIndex;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final ValueChanged<int> onSelect;
  final VoidCallback onRequestContentFocus;
  final List<FocusNode> itemFocusNodes;

  const TvSidebar({
    super.key,
    required this.selectedIndex,
    required this.expanded,
    required this.onExpandedChanged,
    required this.onSelect,
    required this.onRequestContentFocus,
    required this.itemFocusNodes,
  });

  // Přesné pořadí a struktura:
  // 0: Hledat (pouze lupa, bez textu i při rozbalení)
  // --- velký rozestup (Spacer) ---
  // 1: Domů
  // 2: Filmy
  // 3: Seriály
  // 4: Novinky
  // 5: Můj seznam
  // --- velký rozestup (Spacer) ---
  // 6: Nastavení (pouze ozubené kolo, bez textu i při rozbalení)
  static const List<TvSidebarItemData> items = [
    TvSidebarItemData(
      id: 'search',
      label: 'Hledat',
      icon: CupertinoIcons.search,
      activeIcon: CupertinoIcons.search,
      iconOnly: true,
    ),
    TvSidebarItemData(
      id: 'home',
      label: 'Domů',
      icon: CupertinoIcons.house,
      activeIcon: CupertinoIcons.house_fill,
    ),
    TvSidebarItemData(
      id: 'movies',
      label: 'Filmy',
      icon: CupertinoIcons.film,
      activeIcon: CupertinoIcons.film_fill,
    ),
    TvSidebarItemData(
      id: 'tv',
      label: 'Seriály',
      icon: CupertinoIcons.tv,
      activeIcon: CupertinoIcons.tv_fill,
    ),
    TvSidebarItemData(
      id: 'news',
      label: 'Novinky',
      icon: CupertinoIcons.flame,
      activeIcon: CupertinoIcons.flame_fill,
    ),
    TvSidebarItemData(
      id: 'mylist',
      label: 'Můj seznam',
      icon: CupertinoIcons.plus,
      activeIcon: CupertinoIcons.bookmark_fill,
    ),
    TvSidebarItemData(
      id: 'settings',
      label: 'Nastavení',
      icon: CupertinoIcons.gear,
      activeIcon: CupertinoIcons.gear_solid,
      iconOnly: true,
    ),
  ];

  @override
  State<TvSidebar> createState() => _TvSidebarState();
}

class _TvSidebarState extends State<TvSidebar> {
  int _focusedItemIdx = -1;

  void _handleItemFocus(int idx, bool hasFocus) {
    if (hasFocus) {
      setState(() => _focusedItemIdx = idx);
      if (!widget.expanded) widget.onExpandedChanged(true);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final anyFocused = widget.itemFocusNodes.any((n) => n.hasFocus);
        if (!anyFocused) {
          setState(() => _focusedItemIdx = -1);
          if (widget.expanded) widget.onExpandedChanged(false);
        }
      });
    }
  }

  Widget _buildNavItem(int idx) {
    final item = TvSidebar.items[idx];
    final isSelected = widget.selectedIndex == idx;
    final isFocused = _focusedItemIdx == idx;
    final expanded = widget.expanded;
    final showLabel = expanded && !item.iconOnly;
    final node = widget.itemFocusNodes[idx];

    return Focus(
      focusNode: node,
      onFocusChange: (f) => _handleItemFocus(idx, f),
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowRight) {
          widget.onExpandedChanged(false);
          widget.onRequestContentFocus();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowUp) {
          if (idx > 0) {
            widget.itemFocusNodes[idx - 1].requestFocus();
          }
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowDown) {
          if (idx < TvSidebar.items.length - 1) {
            widget.itemFocusNodes[idx + 1].requestFocus();
          }
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.gameButtonA) {
          AppHaptics.selection();
          widget.onSelect(idx);
          widget.onExpandedChanged(false);
          widget.onRequestContentFocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            AppHaptics.selection();
            widget.onSelect(idx);
            widget.onExpandedChanged(false);
            widget.onRequestContentFocus();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isFocused
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              mainAxisSize:
                  showLabel ? MainAxisSize.max : MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected ? item.activeIcon : item.icon,
                        color: isSelected || isFocused
                            ? Colors.white
                            : const Color(0xFF90909E),
                        size: 19,
                      ),
                      const SizedBox(height: 4),
                      // Jediná červená barva v celé aplikaci: krátká podtrhávací linka pod aktivní sekcí
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 190),
                        curve: Curves.easeOutCubic,
                        width: isSelected ? 15 : 0,
                        height: 2.2,
                        decoration: BoxDecoration(
                          color: NetflixTheme.netflixRed,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ],
                  ),
                ),
                if (showLabel) ...[
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected || isFocused
                            ? Colors.white
                            : const Color(0xFFB4B4C2),
                        fontSize: 13.5,
                        fontWeight: isSelected || isFocused
                            ? FontWeight.w700
                            : FontWeight.w500,
                        letterSpacing: -0.15,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final profile = appState.activeProfile;
    final expanded = widget.expanded;

    return MouseRegion(
      onEnter: (_) => widget.onExpandedChanged(true),
      onExit: (_) {
        final anyFocused = widget.itemFocusNodes.any((n) => n.hasFocus);
        if (!anyFocused) widget.onExpandedChanged(false);
      },
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: expanded
              ? NetflixTheme.tvSidebarExpandedWidth
              : NetflixTheme.tvSidebarCollapsedWidth,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: expanded
                  ? const [
                      Color(0xFA0A0A0C),
                      Color(0xF20A0A0C),
                      Color(0xC00A0A0C),
                      Color(0x000A0A0C),
                    ]
                  : const [
                      Color(0xF50A0A0C),
                      Color(0xCC0A0A0C),
                      Color(0x550A0A0C),
                    ],
              stops: expanded
                  ? const [0.0, 0.56, 0.86, 1.0]
                  : const [0.0, 0.72, 1.0],
            ),
          ),
          child: SafeArea(
            right: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Minimalistická ikona profilu nahoře (čistá ikona člověka bez „HP“ a gradientů)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 13),
                    child: Row(
                      children: [
                        ProfileHeaderActions.buildAvatarWidget(
                          profile: profile,
                          size: 32,
                          borderRadius: 10,
                          showActiveBorder: false,
                          showPersonIcon: true,
                        ),
                        if (expanded) ...[
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 0: Hledat (pouze lupa, bez textu)
                  _buildNavItem(0),

                  // Velký rozestup pod ikonou Hledat
                  const Spacer(),

                  // Hlavní sekce těsně pod sebou: Domů, Filmy, Seriály, Novinky, Můj seznam
                  _buildNavItem(1),
                  _buildNavItem(2),
                  _buildNavItem(3),
                  _buildNavItem(4),
                  _buildNavItem(5),

                  // Velký rozestup pod Můj seznam
                  const Spacer(),

                  // 6: Nastavení úplně dole (pouze ozubené kolo, bez textu)
                  _buildNavItem(6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}