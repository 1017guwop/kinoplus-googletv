import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'tv_focus.dart';

class HeroBillboard extends StatelessWidget {
  final MediaItem item;
  final double height;
  final ValueChanged<MediaItem> onPlay;
  final ValueChanged<MediaItem> onInfo;
  final FocusNode? playFocusNode;
  final KeyEventResult Function()? onMoveLeft;
  final KeyEventResult Function()? onMoveDown;

  const HeroBillboard({
    super.key,
    required this.item,
    required this.height,
    required this.onPlay,
    required this.onInfo,
    this.playFocusNode,
    this.onMoveLeft,
    this.onMoveDown,
  });

  Widget _buildEyebrow(MediaItem item) {
    final typeLabel = item.csfdStation.isNotEmpty
        ? 'TV TIP • ${item.csfdStation.toUpperCase()}'
        : (item.mediaType == 'tv' ? 'SERIÁL' : 'FILM');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'K',
          style: TextStyle(
            color: NetflixTheme.netflixRed,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          typeLabel,
          style: const TextStyle(
            color: Color(0xFFD6D6E0),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 2.0,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  Widget _buildMetaPill(String text, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg ?? Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.6,
        ),
      ),
      child: Text(
        text,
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
    final inWl = appState.isInWatchlist(item.mediaType, item.id);
    final bgUrl = item.bestBackdrop;
    final screenW = MediaQuery.sizeOf(context).width;
    final leftColMaxW = (screenW * 0.46).clamp(320.0, 560.0);

    final metaParts = <String>[
      if (item.year.isNotEmpty) item.year,
      if (item.mediaType == 'tv' &&
          item.season != null &&
          item.episode != null)
        'S${item.season.toString().padLeft(2, '0')}E${item.episode.toString().padLeft(2, '0')}'
      else if (item.duration > 0)
        '${(item.duration / 60).round()} min',
      if (item.genres.isNotEmpty) item.genres.take(2).join(' • '),
    ];

    return RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Pravý širokoúhlý backdrop s plynulým crossfade při najetí na jiný titul
            Positioned(
              left: screenW * 0.16,
              right: 0,
              top: 0,
              bottom: 0,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: SizedBox.expand(
                  key: ValueKey('hero_bg_${item.uniqueKey}_$bgUrl'),
                  child: bgUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: bgUrl,
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          memCacheWidth: 1280,
                          fadeInDuration: const Duration(milliseconds: 200),
                          errorWidget: (_, __, ___) => Image.asset(
                            'assets/fanart.jpg',
                            fit: BoxFit.cover,
                          ),
                        )
                      : Image.asset(
                          'assets/fanart.jpg',
                          fit: BoxFit.cover,
                        ),
                ),
              ),
            ),

            // Dvoucestný gradientní přechod: zleva doprava do #0A0A0C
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
                        Color(0xE60A0A0C),
                        Color(0x660A0A0C),
                        Color(0x000A0A0C),
                      ],
                      stops: [0.0, 0.24, 0.44, 0.66, 0.90],
                    ),
                  ),
                ),
              ),
            ),

            // Dvoucestný gradientní přechod: zdola nahoru do #0A0A0C + jemná horní viněta
            const Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        NetflixTheme.bgBlack,
                        Color(0xD90A0A0C),
                        Color(0x330A0A0C),
                        Color(0x000A0A0C),
                        Color(0x55000000),
                      ],
                      stops: [0.0, 0.18, 0.45, 0.80, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            // Levý obsahový sloupec s typografií, odznáčky a TV tlačítky
            Positioned(
              left: NetflixTheme.tvOverscanH,
              top: 16,
              bottom: 14,
              child: SizedBox(
                width: leftColMaxW,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  child: Column(
                    key: ValueKey('hero_meta_${item.uniqueKey}'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _buildEyebrow(item),
                      const SizedBox(height: 5),
                      if (item.clearlogo.isNotEmpty)
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 260,
                            maxHeight: 52,
                          ),
                          child: CachedNetworkImage(
                            imageUrl: item.clearlogo,
                            fit: BoxFit.contain,
                            alignment: Alignment.centerLeft,
                            memCacheWidth: 520,
                            fadeInDuration: const Duration(milliseconds: 180),
                            errorWidget: (_, __, ___) =>
                                _HeroTitleText(item.title),
                          ),
                        )
                      else
                        _HeroTitleText(item.title),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 7,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.rating > 0)
                            Text(
                              '${(item.rating * 10).round()} % shoda',
                              style: const TextStyle(
                                color: NetflixTheme.matchGreen,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          if (metaParts.isNotEmpty)
                            Text(
                              metaParts.join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: NetflixTheme.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          for (final tag in item.langTags.take(2))
                            _buildMetaPill(
                              tag,
                              bg: NetflixTheme.badgeBackground(tag),
                              fg: NetflixTheme.badgeTextColor(tag),
                            ),
                          if (item.showCatalogVodBadge)
                            _buildMetaPill(
                              'VOD',
                              bg: NetflixTheme.badgeBackground('VOD'),
                              fg: NetflixTheme.badgeTextColor('VOD'),
                            ),
                        ],
                      ),
                      if (item.overview.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          item.overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFD6D6E0),
                            fontSize: 13,
                            height: 1.36,
                            fontWeight: FontWeight.w400,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                      const SizedBox(height: 11),
                      FocusTraversalGroup(
                        policy: OrderedTraversalPolicy(),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TvActionButton(
                              focusNode: playFocusNode,
                              primary: true,
                              icon: CupertinoIcons.play_fill,
                              label: 'Přehrát',
                              onMoveLeft: onMoveLeft,
                              onMoveDown: onMoveDown,
                              onPressed: () {
                                AppHaptics.medium();
                                onPlay(item);
                              },
                            ),
                            const SizedBox(width: 10),
                            TvActionButton(
                              icon: CupertinoIcons.info_circle,
                              label: 'Více info',
                              onMoveDown: onMoveDown,
                              onPressed: () {
                                AppHaptics.light();
                                onInfo(item);
                              },
                            ),
                            const SizedBox(width: 10),
                            TvActionButton(
                              icon: inWl
                                  ? CupertinoIcons.checkmark_alt
                                  : CupertinoIcons.plus,
                              label: inWl ? 'V seznamu' : 'Můj seznam',
                              active: inWl,
                              onMoveDown: onMoveDown,
                              onPressed: () {
                                AppHaptics.light();
                                appState.toggleWatchlist(item);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroTitleText extends StatelessWidget {
  final String title;
  const _HeroTitleText(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 30,
        height: 1.08,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.6,
        color: Colors.white,
        decoration: TextDecoration.none,
        shadows: [
          Shadow(color: Colors.black87, blurRadius: 16),
        ],
      ),
    );
  }
}