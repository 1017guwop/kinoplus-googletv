import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/stream_sheet.dart';
import '../widgets/tv_focus.dart';

class MyNetflixScreen extends StatelessWidget {
  final KeyEventResult Function()? onOpenSidebar;

  const MyNetflixScreen({super.key, this.onOpenSidebar});

  Future<void> _openSelectiveDeleteModal(
    BuildContext context, {
    required String title,
    required List<MediaItem> items,
    required bool isHistory,
    required Future<void> Function(Set<String> keys) onConfirmDelete,
  }) async {
    if (items.isEmpty) return;
    AppHaptics.light();

    String keyOf(MediaItem it) => isHistory ? it.historyKey : it.uniqueKey;
    final selected = <String>{};

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final allKeys = items.map(keyOf).toSet();
          final allSelected =
              allKeys.isNotEmpty && selected.length == allKeys.length;
          final mq = MediaQuery.of(ctx);

          return Focus(
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  (event.logicalKey == LogicalKeyboardKey.escape ||
                      event.logicalKey == LogicalKeyboardKey.goBack)) {
                Navigator.of(ctx).pop();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  width: (mq.size.width * 0.64).clamp(440.0, 740.0),
                  height: (mq.size.height * 0.80).clamp(340.0, 580.0),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0E13),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: FocusScope(
                    autofocus: true,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 18, 18, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Vymazat z: $title',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      selected.isEmpty
                                          ? 'Vyberte položky ke smazání'
                                          : 'Vybráno: ${selected.length} z ${items.length}',
                                      style: const TextStyle(
                                        color: NetflixTheme.textMuted,
                                        fontSize: 13,
                                        decoration: TextDecoration.none,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              TvPillButton(
                                icon: allSelected
                                    ? CupertinoIcons.checkmark_circle_fill
                                    : CupertinoIcons.circle,
                                label:
                                    allSelected ? 'Zrušit výběr' : 'Vybrat vše',
                                active: allSelected,
                                onTap: () {
                                  AppHaptics.selection();
                                  setModalState(() {
                                    if (allSelected) {
                                      selected.clear();
                                    } else {
                                      selected
                                        ..clear()
                                        ..addAll(allKeys);
                                    }
                                  });
                                },
                              ),
                              const SizedBox(width: 8),
                              TvPillButton(
                                icon: CupertinoIcons.xmark,
                                label: 'Zavřít',
                                active: false,
                                onTap: () => Navigator.of(ctx).pop(),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final it = items[idx];
                              final key = keyOf(it);
                              final isSelected = selected.contains(key);
                              final thumbUrl =
                                  isHistory ? it.bestBackdrop : it.bestPoster;

                              return TvFocusable(
                                autofocus: idx == 0,
                                borderRadius: 12,
                                focusScale: 1.02,
                                borderWidth: 2.2,
                                onPressed: () {
                                  AppHaptics.selection();
                                  setModalState(() {
                                    if (isSelected) {
                                      selected.remove(key);
                                    } else {
                                      selected.add(key);
                                    }
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFF232338)
                                        : NetflixTheme.bgSurface,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isSelected
                                            ? CupertinoIcons
                                                .checkmark_circle_fill
                                            : CupertinoIcons.circle,
                                        color: isSelected
                                            ? NetflixTheme.iosAmber
                                            : NetflixTheme.textMuted,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 12),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(7),
                                        child: SizedBox(
                                          width: isHistory ? 84 : 44,
                                          height: isHistory ? 48 : 64,
                                          child: thumbUrl.isNotEmpty
                                              ? CachedNetworkImage(
                                                  imageUrl: thumbUrl,
                                                  fit: BoxFit.cover,
                                                  memCacheWidth: 200,
                                                  errorWidget: (_, __, ___) =>
                                                      Image.asset(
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
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Text(
                                          it.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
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
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                          decoration: const BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                color: NetflixTheme.borderSubtle,
                                width: 0.7,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TvActionButton(
                                primary: selected.isNotEmpty,
                                icon: CupertinoIcons.trash,
                                label: selected.isEmpty
                                    ? 'Vyberte položky'
                                    : 'Smazat vybrané (${selected.length})',
                                onPressed: () async {
                                  if (selected.isEmpty) return;
                                  AppHaptics.medium();
                                  final toDelete = Set<String>.from(selected);
                                  Navigator.of(ctx).pop();
                                  await onConfirmDelete(toDelete);
                                  if (context.mounted) {
                                    NetflixTheme.showIosToast(
                                      context,
                                      'Smazáno ${toDelete.length} položek',
                                    );
                                  }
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
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final activeProf = appState.activeProfile;
    final landscapeW = TvScale.landscapeCardWidth(context);
    final landscapeH = landscapeW * 9.0 / 16.0;
    final cols = TvScale.gridColumns(landscapeCards: false);

    return ColoredBox(
      color: NetflixTheme.bgBlack,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                NetflixTheme.tvOverscanH,
                NetflixTheme.tvOverscanV,
                NetflixTheme.tvOverscanH,
                18,
              ),
              child: Row(
                children: [
                  Text(
                    'Můj seznam • ${activeProf.name}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: Colors.white,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 1. Rozkoukané
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NetflixTheme.tvOverscanH,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Rozkoukané (${appState.history.length})',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        if (appState.history.isNotEmpty)
                          TvPillButton(
                            icon: CupertinoIcons.trash,
                            label: 'Správa historie',
                            active: false,
                            onTap: () => _openSelectiveDeleteModal(
                              context,
                              title: 'Rozkoukané',
                              items: appState.history,
                              isHistory: true,
                              onConfirmDelete: appState.removeHistoryKeys,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (appState.history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: NetflixTheme.tvOverscanH,
                      ),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: NetflixTheme.bgSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: NetflixTheme.borderSubtle),
                        ),
                        child: const Text(
                          'Tento profil zatím nemá žádné rozkoukané tituly.',
                          style: TextStyle(
                            color: NetflixTheme.textMuted,
                            fontSize: 14,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: landscapeH + 14,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        clipBehavior: Clip.none,
                        padding: const EdgeInsets.symmetric(
                          horizontal: NetflixTheme.tvOverscanH,
                          vertical: 6,
                        ),
                        itemCount: appState.history.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, idx) {
                          final it = appState.history[idx];
                          final heroTag =
                              'mn_hist_${activeProf.id}_${idx}_${it.uniqueKey}';
                          return MediaCard(
                            item: it,
                            width: landscapeW,
                            portrait: false,
                            showProgress: true,
                            autofocus: idx == 0,
                            onMoveLeft: idx == 0 ? onOpenSidebar : null,
                            heroTag: heroTag,
                            onTap: () => showStreamPickerSheet(
                              context,
                              PlayContext.fromMediaItem(it),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 2. Můj seznam (6-sloupcová mřížka)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                NetflixTheme.tvOverscanH,
                0,
                NetflixTheme.tvOverscanH,
                12,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Můj seznam / Chci vidět (${appState.watchlist.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (appState.watchlist.isNotEmpty)
                    TvPillButton(
                      icon: CupertinoIcons.trash,
                      label: 'Upravit seznam',
                      active: false,
                      onTap: () => _openSelectiveDeleteModal(
                        context,
                        title: 'Můj seznam',
                        items: appState.watchlist,
                        isHistory: false,
                        onConfirmDelete: appState.removeWatchlistKeys,
                      ),
                    ),
                ],
              ),
            ),
          ),

          if (appState.watchlist.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NetflixTheme.tvOverscanH,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: NetflixTheme.bgSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: NetflixTheme.borderSubtle),
                  ),
                  child: const Text(
                    'Seznam Chci vidět je prázdný. Přidejte titul tlačítkem + Můj seznam.',
                    style: TextStyle(
                      color: NetflixTheme.textMuted,
                      fontSize: 14,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                NetflixTheme.tvOverscanH,
                6,
                NetflixTheme.tvOverscanH,
                34,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  childAspectRatio: 2.0 / 3.0,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 18,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, idx) {
                    final it = appState.watchlist[idx];
                    final heroTag =
                        'mn_wl_${activeProf.id}_${idx}_${it.uniqueKey}';
                    return MediaCard(
                      item: it,
                      portrait: true,
                      autofocus: appState.history.isEmpty && idx == 0,
                      onMoveLeft: (idx % cols == 0) ? onOpenSidebar : null,
                      heroTag: heroTag,
                      onTap: () => showTitleDetailModal(
                        context,
                        it.mediaType,
                        it.id,
                        fallback: it,
                        heroTag: heroTag,
                      ),
                    );
                  },
                  childCount: appState.watchlist.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}