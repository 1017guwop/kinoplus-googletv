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
  int _segment = 0; // 0 = Trendy, 1 = Novinky, 2 = ČSFD tipy

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final List<MediaItem> items = _segment == 0
        ? appState.trending
        : (_segment == 1 ? appState.newReleases : appState.csfdTips);
    final isCsfd = _segment == 2;
    final cols = TvScale.gridColumns(landscapeCards: isCsfd);
    final ratio = isCsfd ? (16.0 / 9.0) : (2.0 / 3.0);

    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Horní TV lišta se segmenty
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NetflixTheme.tvOverscanH,
              NetflixTheme.tvOverscanV,
              NetflixTheme.tvOverscanH,
              12,
            ),
            child: Row(
              children: [
                const Text(
                  'Novinky a trendy',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: Colors.white,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(width: 24),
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
                const SizedBox(width: 10),
                TvPillButton(
                  icon: CupertinoIcons.film_fill,
                  label: 'Novinky',
                  active: _segment == 1,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _segment = 1);
                  },
                ),
                const SizedBox(width: 10),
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

          // Vzdušná 6-sloupcová mřížka (bez obřích karet!)
          Expanded(
            child: appState.loadingHome && items.isEmpty
                ? GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      NetflixTheme.tvOverscanH,
                      10,
                      NetflixTheme.tvOverscanH,
                      32,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      childAspectRatio: ratio,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 18,
                    ),
                    itemCount: 18,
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
                            fontSize: 15.5,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      )
                    : GridView.builder(
                        key: ValueKey('news_tv_grid_$_segment'),
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          NetflixTheme.tvOverscanH,
                          10,
                          NetflixTheme.tvOverscanH,
                          32,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: ratio,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 18,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, idx) {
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