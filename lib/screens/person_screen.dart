import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/detail_sheet.dart';
import '../widgets/media_card.dart';
import '../widgets/tv_focus.dart';

class PersonScreen extends StatefulWidget {
  final int personId;
  final String initialName;

  const PersonScreen({
    super.key,
    required this.personId,
    this.initialName = '',
  });

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  PersonProfile? _profile;
  bool _loading = true;
  String? _error;
  int _tab = 0;
  bool _bioExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final appState = AppStateScope.of(context);
    try {
      final p = await appState.tmdb.getPersonProfileAndCredits(
        appState.settings,
        widget.personId,
      );
      if (!mounted) return;
      setState(() {
        _profile = p;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Widget _buildBiography(String bio) {
    const bioStyle = TextStyle(
      color: NetflixTheme.textSecondary,
      fontSize: 14,
      height: 1.45,
      decoration: TextDecoration.none,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: bio, style: bioStyle),
          maxLines: 3,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: constraints.maxWidth);
        final isOverflowing = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bio,
              maxLines: _bioExpanded ? null : 3,
              overflow:
                  _bioExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: bioStyle,
            ),
            if (isOverflowing)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TvFocusable(
                  borderRadius: 6,
                  focusScale: 1.04,
                  borderWidth: 1.8,
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() => _bioExpanded = !_bioExpanded);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Text(
                      _bioExpanded ? 'Zobrazit méně' : 'Zobrazit více',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final cols = TvScale.gridColumns(landscapeCards: false);
    final items = p == null
        ? const <MediaItem>[]
        : (_tab == 0 ? p.known : (_tab == 1 ? p.movies : p.tv));
    final screenW = MediaQuery.sizeOf(context).width;

    return Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack)) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: NetflixTheme.bgBlack,
        body: _loading
            ? const Center(child: CupertinoActivityIndicator(radius: 16))
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: NetflixTheme.textSecondary,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 16),
                        TvPillButton(
                          autofocus: true,
                          icon: CupertinoIcons.chevron_back,
                          label: 'Zpět',
                          active: true,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (p!.fanart.isNotEmpty)
                        Positioned(
                          left: screenW * 0.25,
                          right: 0,
                          top: 0,
                          height: MediaQuery.sizeOf(context).height * 0.55,
                          child: CachedNetworkImage(
                            imageUrl: p.fanart,
                            memCacheWidth: 1100,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Image.asset(
                              'assets/fanart.jpg',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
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
                                  Color(0xD90A0A0C),
                                  Color(0x440A0A0C),
                                ],
                                stops: [0.0, 0.26, 0.55, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  NetflixTheme.bgBlack,
                                  NetflixTheme.bgBlack,
                                  Color(0x000A0A0C),
                                ],
                                stops: [0.0, 0.45, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                      CustomScrollView(
                        physics: const BouncingScrollPhysics(),
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(40, 24, 40, 18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TvPillButton(
                                    icon: CupertinoIcons.chevron_back,
                                    label: 'Zpět',
                                    active: false,
                                    onTap: () => Navigator.of(context).pop(),
                                  ),
                                  const SizedBox(height: 20),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      PersonInitialsAvatar(
                                        name: p.name.isNotEmpty
                                            ? p.name
                                            : widget.initialName,
                                        imageUrl: p.profile,
                                        size: 96,
                                        borderWidth: 2,
                                      ),
                                      const SizedBox(width: 20),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              p.name.isNotEmpty
                                                  ? p.name
                                                  : widget.initialName,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 30,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: -0.6,
                                                decoration: TextDecoration.none,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Wrap(
                                              spacing: 12,
                                              children: [
                                                if (p.department.isNotEmpty)
                                                  Text(
                                                    p.department,
                                                    style: const TextStyle(
                                                      color: NetflixTheme
                                                          .textSecondary,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                if (p.birthday.isNotEmpty)
                                                  Text(
                                                    'Narození: ${p.birthday}',
                                                    style: const TextStyle(
                                                      color: NetflixTheme
                                                          .textMuted,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                                if (p.placeOfBirth.isNotEmpty)
                                                  Text(
                                                    p.placeOfBirth,
                                                    style: const TextStyle(
                                                      color: NetflixTheme
                                                          .textMuted,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (p.biography.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth:
                                            (screenW * 0.65).clamp(420.0, 780.0),
                                      ),
                                      child: _buildBiography(p.biography),
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      TvPillButton(
                                        label: 'Nejznámější (${p.known.length})',
                                        active: _tab == 0,
                                        onTap: () => setState(() => _tab = 0),
                                      ),
                                      const SizedBox(width: 10),
                                      TvPillButton(
                                        label: 'Filmy (${p.movies.length})',
                                        active: _tab == 1,
                                        onTap: () => setState(() => _tab = 1),
                                      ),
                                      const SizedBox(width: 10),
                                      TvPillButton(
                                        label: 'Seriály (${p.tv.length})',
                                        active: _tab == 2,
                                        onTap: () => setState(() => _tab = 2),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(40, 6, 40, 36),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                childAspectRatio: 2.0 / 3.0,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 18,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (context, idx) {
                                  final it = items[idx];
                                  final heroTag =
                                      'person_${widget.personId}_${_tab}_${idx}_${it.uniqueKey}';
                                  return MediaCard(
                                    item: it,
                                    portrait: true,
                                    autofocus: idx == 0,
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
                                childCount: items.length,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}