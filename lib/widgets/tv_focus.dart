import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/netflix_theme.dart';

/// Responzivní výpočty měřítka karet pro 10-foot Google TV / Android TV UI.
/// Zaručuje 6–7 elegantních karet v řádku a 6 sloupců v mřížkách bez obřích plakátů.
class TvScale {
  static double availableRowWidth(
    BuildContext context, {
    bool withSidebar = true,
  }) {
    final w = MediaQuery.sizeOf(context).width;
    final leftReserve =
        withSidebar ? NetflixTheme.tvSidebarCollapsedWidth : 0.0;
    return (w - leftReserve - NetflixTheme.tvOverscanH * 2)
        .clamp(480.0, 2400.0);
  }

  /// Šířka portrétní karty (2:3) tak, aby se vedle sebe vešlo 6–7 karet.
  static double portraitCardWidth(
    BuildContext context, {
    bool withSidebar = true,
  }) {
    final avail = availableRowWidth(context, withSidebar: withSidebar);
    return ((avail - 6 * 12.0) / 6.5).clamp(104.0, 152.0);
  }

  /// Šířka širokoúhlé 16:9 karty (Rozkoukané / ČSFD TV tipy / Epizody).
  static double landscapeCardWidth(
    BuildContext context, {
    bool withSidebar = true,
  }) {
    final avail = availableRowWidth(context, withSidebar: withSidebar);
    return ((avail - 4 * 14.0) / 4.25).clamp(174.0, 248.0);
  }

  /// Počet sloupců v mřížkách (6 pro plakáty, 4 pro 16:9 karty).
  static int gridColumns({bool landscapeCards = false}) =>
      landscapeCards ? 4 : 6;
}

/// Vysoce optimalizovaný D-Pad fokus obal (Apple TV / Netflix TV 60fps styl).
class TvFocusable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChanged;
  final KeyEventResult Function()? onMoveLeft;
  final KeyEventResult Function()? onMoveRight;
  final KeyEventResult Function()? onMoveUp;
  final KeyEventResult Function()? onMoveDown;
  final FocusNode? focusNode;
  final bool autofocus;
  final double borderRadius;
  final double focusScale;
  final double borderWidth;
  final Color focusBorderColor;
  final Color? glowColor;
  final bool showBorderOnFocus;
  final bool showGlowOnFocus;
  final bool autoScrollIntoView;
  final double scrollAlignment;
  final bool allowSpaceKey;

  const TvFocusable({
    super.key,
    required this.child,
    this.onPressed,
    this.onLongPress,
    this.onFocusChanged,
    this.onMoveLeft,
    this.onMoveRight,
    this.onMoveUp,
    this.onMoveDown,
    this.focusNode,
    this.autofocus = false,
    this.borderRadius = 12.0,
    this.focusScale = 1.06,
    this.borderWidth = 2.5,
    this.focusBorderColor = Colors.white,
    this.glowColor,
    this.showBorderOnFocus = true,
    this.showGlowOnFocus = true,
    this.autoScrollIntoView = true,
    this.scrollAlignment = 0.35,
    this.allowSpaceKey = true,
  });

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  FocusNode? _internalNode;
  bool _focused = false;
  bool _hovered = false;
  bool _pressed = false;

  FocusNode get _node =>
      widget.focusNode ?? (_internalNode ??= FocusNode());

  @override
  void dispose() {
    _internalNode?.dispose();
    super.dispose();
  }

  void _handleFocusChange(bool hasFocus) {
    if (_focused == hasFocus) return;
    setState(() => _focused = hasFocus);
    widget.onFocusChanged?.call(hasFocus);
    if (hasFocus && widget.autoScrollIntoView) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: widget.scrollAlignment,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        );
      });
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA ||
        (widget.allowSpaceKey && key == LogicalKeyboardKey.space)) {
      if (widget.onPressed != null) {
        widget.onPressed!();
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.arrowLeft && widget.onMoveLeft != null) {
      return widget.onMoveLeft!();
    }
    if (key == LogicalKeyboardKey.arrowRight && widget.onMoveRight != null) {
      return widget.onMoveRight!();
    }
    if (key == LogicalKeyboardKey.arrowUp && widget.onMoveUp != null) {
      return widget.onMoveUp!();
    }
    if (key == LogicalKeyboardKey.arrowDown && widget.onMoveDown != null) {
      return widget.onMoveDown!();
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final active = _focused || _hovered;
    final double scale = _pressed
        ? 0.96
        : (_focused ? widget.focusScale : (_hovered ? 1.03 : 1.0));

    return MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Focus(
        focusNode: _node,
        autofocus: widget.autofocus,
        onFocusChange: _handleFocusChange,
        onKeyEvent: _handleKeyEvent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onPressed == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: () {
            if (widget.onPressed != null) {
              if (!_node.hasFocus) _node.requestFocus();
              widget.onPressed!();
            }
          },
          onLongPress: widget.onLongPress,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: widget.showBorderOnFocus
                    ? Border.all(
                        color: _focused
                            ? widget.focusBorderColor
                            : (_hovered
                                ? Colors.white.withValues(alpha: 0.42)
                                : Colors.transparent),
                        width: widget.borderWidth,
                      )
                    : null,
                boxShadow: (widget.showGlowOnFocus && active)
                    ? [
                        BoxShadow(
                          color: (widget.glowColor ?? Colors.white).withValues(
                            alpha: _focused ? 0.22 : 0.10,
                          ),
                          blurRadius: _focused ? 18 : 10,
                          spreadRadius: _focused ? 1.5 : 0.0,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.55),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// TV pilulka pro filtry, žánry, série a segmenty s jasným D-Pad fokusem.
class TvPillButton extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;
  final FocusNode? focusNode;
  final bool autofocus;
  final KeyEventResult Function()? onMoveLeft;

  const TvPillButton({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.focusNode,
    this.autofocus = false,
    this.onMoveLeft,
  });

  @override
  State<TvPillButton> createState() => _TvPillButtonState();
}

class _TvPillButtonState extends State<TvPillButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    return TvFocusable(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onPressed: widget.onTap,
      onMoveLeft: widget.onMoveLeft,
      onFocusChanged: (f) => setState(() => _focused = f),
      borderRadius: 999,
      focusScale: 1.06,
      borderWidth: 2.0,
      showGlowOnFocus: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? Colors.white
              : (_focused
                  ? Colors.white.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.10)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? Colors.white
                : Colors.white.withValues(alpha: _focused ? 0.55 : 0.18),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.icon != null) ...[
              Icon(
                widget.icon,
                size: 14,
                color: active ? Colors.black : Colors.white,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: active ? Colors.black : Colors.white,
                fontSize: 13,
                fontWeight: active || _focused ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: -0.15,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hlavní TV akční tlačítko (Přehrát / Více info / Můj seznam / Trailer).
class TvActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final bool active;
  final bool autofocus;
  final FocusNode? focusNode;
  final KeyEventResult Function()? onMoveLeft;
  final KeyEventResult Function()? onMoveDown;

  const TvActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.active = false,
    this.autofocus = false,
    this.focusNode,
    this.onMoveLeft,
    this.onMoveDown,
  });

  @override
  State<TvActionButton> createState() => _TvActionButtonState();
}

class _TvActionButtonState extends State<TvActionButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final isPrimary = widget.primary;
    final bg = isPrimary
        ? Colors.white
        : (_focused
            ? Colors.white.withValues(alpha: 0.28)
            : (widget.active
                ? Colors.white.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.14)));
    final fg = isPrimary ? Colors.black : Colors.white;

    return TvFocusable(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onPressed: widget.onPressed,
      onMoveLeft: widget.onMoveLeft,
      onMoveDown: widget.onMoveDown,
      onFocusChanged: (f) => setState(() => _focused = f),
      borderRadius: 10,
      focusScale: 1.06,
      borderWidth: 2.5,
      focusBorderColor: isPrimary ? NetflixTheme.netflixRed : Colors.white,
      glowColor: isPrimary ? Colors.white : Colors.white,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: !isPrimary
              ? Border.all(
                  color: Colors.white.withValues(alpha: _focused ? 0.65 : 0.22),
                  width: 0.8,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(widget.icon, color: fg, size: 18),
            const SizedBox(width: 8),
            Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: fg,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}