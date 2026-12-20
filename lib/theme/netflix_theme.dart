import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class NetflixTheme {
  static const Color bgBlack = Color(0xFF0A0A0C);
  static const Color bgDeep = Color(0xFF0A0A0C);
  static const Color bgSurface = Color(0xFF141418);
  static const Color bgElevated = Color(0xFF1C1C22);
  static const Color bgCard = Color(0xFF16161C);
  static const Color netflixRed = Color(0xFFE50914);
  static const Color iosGreen = Color(0xFF30D158);
  static const Color iosBlue = Color(0xFF0A84FF);
  static const Color iosAmber = Color(0xFFFFD60A);
  static const Color matchGreen = Color(0xFF4ADE80);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFD2D2DC);
  static const Color textMuted = Color(0xFF8E8E9E);
  static const Color borderSubtle = Color(0x18FFFFFF);

  // Google TV / Android TV 10-foot UI & Overscan bezpečné okraje
  static const double tvSidebarCollapsedWidth = 72.0;
  static const double tvSidebarExpandedWidth = 220.0;
  static const double tvOverscanH = 28.0;
  static const double tvOverscanV = 20.0;

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      platform: TargetPlatform.android,
      scaffoldBackgroundColor: bgBlack,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      cupertinoOverrideTheme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: netflixRed,
        scaffoldBackgroundColor: bgBlack,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      colorScheme: const ColorScheme.dark(
        primary: netflixRed,
        secondary: Colors.white,
        surface: bgSurface,
        onPrimary: Colors.white,
        onSurface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 0.7,
        space: 1,
      ),
      dividerColor: borderSubtle,
    );
  }

  static void showIosToast(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _TvToastOverlay(
        message: message,
        isError: isError,
        onDone: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  static Color badgeBackground(String tag) {
    switch (tag) {
      case 'CZ':
      case 'CZ dabing':
        return const Color(0xE614532D);
      case 'CZ+Tit':
        return const Color(0xE6365314);
      case 'SK':
        return const Color(0xE6164E63);
      case 'SK+Tit':
      case 'EN+Tit':
      case 'CZ titulky':
        return const Color(0xE6713F12);
      case 'VOD':
        return const Color(0xE60D3B26);
      case 'KINORIP':
      case 'PRE_VOD':
        return const Color(0x44E50914);
      default:
        return const Color(0xE626262E);
    }
  }

  static Color badgeTextColor(String tag) {
    switch (tag) {
      case 'CZ':
      case 'CZ dabing':
        return const Color(0xFF86EFAC);
      case 'CZ+Tit':
        return const Color(0xFFD9F99D);
      case 'SK':
        return const Color(0xFFA5F3FC);
      case 'SK+Tit':
      case 'EN+Tit':
      case 'CZ titulky':
        return const Color(0xFFFEF08A);
      case 'VOD':
        return const Color(0xFF6EE7B7);
      case 'KINORIP':
      case 'PRE_VOD':
        return const Color(0xFFFF6B72);
      default:
        return const Color(0xFFE4E4E7);
    }
  }
}

class _TvToastOverlay extends StatefulWidget {
  final String message;
  final bool isError;
  final VoidCallback onDone;

  const _TvToastOverlay({
    required this.message,
    required this.isError,
    required this.onDone,
  });

  @override
  State<_TvToastOverlay> createState() => _TvToastOverlayState();
}

class _TvToastOverlayState extends State<_TvToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
    Future.delayed(const Duration(milliseconds: 2600), () async {
      if (!mounted) return;
      await _ctrl.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 24,
      right: 32,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.12, 0),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
            ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: widget.isError
                    ? const Color(0xF22D0C12)
                    : const Color(0xF21A1A22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.isError
                      ? NetflixTheme.netflixRed.withValues(alpha: 0.70)
                      : Colors.white.withValues(alpha: 0.22),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.isError
                        ? CupertinoIcons.exclamationmark_circle_fill
                        : CupertinoIcons.checkmark_circle_fill,
                    color: widget.isError
                        ? NetflixTheme.netflixRed
                        : NetflixTheme.iosGreen,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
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