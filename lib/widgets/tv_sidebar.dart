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

  const TvSidebarItemData({
    required this.id,
    required this.label,
    required this.icon,
    required this.activeIcon,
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

  static const List<TvSidebarItemData> items = [
    TvSidebarItemData(
      id: 'search',
      label: 'Hledat',
      icon: CupertinoIcons.search,
      activeIcon: CupertinoIcons.search,
    ),
    TvSidebarItemData(
      id: 'home',
      label: 'Domů',
      icon: CupertinoIcons.house,
      activeIcon: CupertinoIcons.house_fill,
    ),
    TvSidebarItemData(
      id: 'news',
      label: 'Novinky',
      icon: CupertinoIcons.flame,
      activeIcon: CupertinoIcons.flame_fill,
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
          duration: const Duration(milliseconds: 210),
          curve: Curves.easeOutCubic,
          width: expanded
              ? NetflixTheme.tvSidebarExpandedWidth
              : NetflixTheme.tvSidebarCollapsedWidth,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: expanded
                  ? [
                      const Color(0xFA0A0A0C),
                      const Color(0xF00A0A0C),
                      const Color(0xBF0A0A0C),
                      const Color(0x000A0A0C),
                    ]
                  : [
                      const Color(0xF20A0A0C),
                      const Color(0xCC0A0A0C),
                      const Color(0x660A0A0C),
                    ],
              stops: expanded
                  ? const [0.0, 0.55, 0.85, 1.0]
                  : const [0.0, 0.72, 1.0],
            ),
          ),
          child: SafeArea(
            right: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Horní profil / značka KinoPlus
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(
                      children: [
                        ProfileHeaderActions.buildAvatarWidget(
                          profile: profile,
                          size: 34,
                          fontSize: 13,
                          borderRadius: 9,
                          showActiveBorder: expanded,
                        ),
                        if (expanded) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  profile.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                                const Text(
                                  'KinoPlus TV',
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: NetflixTheme.netflixRed,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Hlavní navigační ikony s červenou podtrhávací linkou u aktivní sekce
                  ...List.generate(TvSidebar.items.length, (idx) {
                    final item = TvSidebar.items[idx];
                    final isSelected = widget.selectedIndex == idx;
                    final isFocused = _focusedItemIdx == idx;
                    final node = widget.itemFocusNodes[idx];

                    return Focus(
                      focusNode: node,
                      onFocusChange: (f) => _handleItemFocus(idx, f),
                      onKeyEvent: (_, event) {
                        if (event is! KeyDownEvent) {
                          return KeyEventResult.ignored;
                        }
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
                            margin: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: isFocused
                                  ? Colors.white.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isFocused
                                    ? Colors.white.withValues(alpha: 0.72)
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 26,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isSelected
                                            ? item.activeIcon
                                            : item.icon,
                                        color: isSelected || isFocused
                                            ? Colors.white
                                            : const Color(0xFF9A9AA8),
                                        size: 21,
                                      ),
                                      const SizedBox(height: 5),
                                      // Charakteristická krátká červená podtrhávací linka pod aktivní ikonou (Netflix TV styl)
                                      AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        curve: Curves.easeOutCubic,
                                        width: isSelected ? 18 : 0,
                                        height: 2.5,
                                        decoration: BoxDecoration(
                                          color: NetflixTheme.netflixRed,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (expanded) ...[
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: isSelected || isFocused
                                            ? Colors.white
                                            : const Color(0xFFB5B5C3),
                                        fontSize: 15,
                                        fontWeight: isSelected || isFocused
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        letterSpacing: -0.2,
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
                  }),

                  const Spacer(),

                  // Spodní decentní značka
                  if (expanded)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Image.asset(
                        'assets/logo.png',
                        height: 18,
                        fit: BoxFit.contain,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}