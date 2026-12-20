import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../screens/settings_screen.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import 'liquid_glass.dart';
import 'tv_focus.dart';

/// Sjednocený minimalistický profilový avatar (čistá ikona postavy bez barevných gradientů)
/// a čistě bílý přepínač profilů + D-Pad přátelský PIN dialog.
class ProfileHeaderActions extends StatelessWidget {
  const ProfileHeaderActions({super.key});

  static const List<List<Color>> _avatarGradients = [
    [Color(0xFF1D1D24), Color(0xFF14141A)],
    [Color(0xFF202028), Color(0xFF15151B)],
    [Color(0xFF1A1A22), Color(0xFF121217)],
    [Color(0xFF23232C), Color(0xFF16161C)],
    [Color(0xFF1E1E26), Color(0xFF141419)],
    [Color(0xFF1C1C23), Color(0xFF121218)],
  ];

  static List<Color> gradientForIndex(int idx) =>
      _avatarGradients[idx.abs() % _avatarGradients.length];

  static String extractInitials(String rawName) {
    final parts = rawName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  static Widget buildAvatarWidget({
    required UserProfile profile,
    double size = 34,
    double fontSize = 14,
    double borderRadius = 12,
    bool showActiveBorder = false,
    bool showPersonIcon = true,
  }) {
    final hasPhoto = profile.avatarPath != null &&
        profile.avatarPath!.isNotEmpty &&
        File(profile.avatarPath!).existsSync();

    final Widget inner = hasPhoto
        ? Image.file(
            File(profile.avatarPath!),
            width: size,
            height: size,
            fit: BoxFit.cover,
          )
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              color: const Color(0xFF1C1C22),
            ),
            alignment: Alignment.center,
            child: showPersonIcon
                ? Icon(
                    CupertinoIcons.person,
                    color: Colors.white.withValues(alpha: 0.90),
                    size: (size * 0.54).clamp(15.0, 44.0),
                  )
                : Text(
                    extractInitials(profile.name),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
          );

    if (showActiveBorder) {
      return Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(1.8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (borderRadius - 1.8).clamp(4.0, 999.0),
          ),
          child: inner,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.14),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }

  static Future<void> promptPinAndSwitch(
    BuildContext context,
    AppState appState,
    UserProfile profile,
  ) async {
    if (!profile.hasPin) {
      AppHaptics.selection();
      await appState.switchProfile(profile.id);
      return;
    }
    final pinCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => Focus(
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
              width: 360,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF14141A),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 0.8,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'PIN pro ${profile.name}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 14),
                  CupertinoTextField(
                    controller: pinCtrl,
                    obscureText: true,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    placeholder: 'Zadejte PIN',
                    placeholderStyle: const TextStyle(
                      color: NetflixTheme.textMuted,
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      letterSpacing: 4,
                      fontSize: 16,
                    ),
                    cursorColor: Colors.white,
                    textAlign: TextAlign.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E1E26),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TvPillButton(
                        label: 'Zrušit',
                        active: false,
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      const SizedBox(width: 10),
                      TvPillButton(
                        label: 'Potvrdit',
                        active: true,
                        onTap: () async {
                          final entered = pinCtrl.text.trim();
                          Navigator.of(ctx).pop();
                          if (entered == profile.pin) {
                            AppHaptics.selection();
                            await appState.switchProfile(profile.id);
                          } else if (context.mounted) {
                            AppHaptics.medium();
                            NetflixTheme.showIosToast(
                              context,
                              'Nesprávný PIN profilu',
                              isError: true,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    pinCtrl.dispose();
  }

  static void showSwitchProfilesSheet(BuildContext context) {
    AppHaptics.light();
    final appState = AppStateScope.of(context);

    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: 520,
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            decoration: BoxDecoration(
              color: const Color(0xFF121218),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.8,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Kdo se dívá?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Každý profil má vlastní Rozkoukané, seznam i Trakt.tv.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: NetflixTheme.textMuted,
                    fontSize: 12.5,
                    decoration: TextDecoration.none,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final p in appState.profiles)
                      TvFocusable(
                        borderRadius: 16,
                        focusScale: 1.05,
                        showBorderOnFocus: false,
                        showGlowOnFocus: true,
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          if (p.id != appState.activeProfile.id) {
                            promptPinAndSwitch(context, appState, p);
                          }
                        },
                        child: SizedBox(
                          width: 78,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  buildAvatarWidget(
                                    profile: p,
                                    size: 64,
                                    fontSize: 22,
                                    borderRadius: 16,
                                    showActiveBorder:
                                        p.id == appState.activeProfile.id,
                                  ),
                                  if (p.hasPin)
                                    Positioned(
                                      right: -2,
                                      bottom: -2,
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF24242E),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          CupertinoIcons.lock,
                                          color: Colors.white,
                                          size: 10,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.id == appState.activeProfile.id
                                      ? Colors.white
                                      : NetflixTheme.textMuted,
                                  fontSize: 12.5,
                                  fontWeight: p.id == appState.activeProfile.id
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    TvFocusable(
                      borderRadius: 16,
                      focusScale: 1.05,
                      showBorderOnFocus: false,
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const NewProfileScreen(),
                          ),
                        );
                      },
                      child: SizedBox(
                        width: 78,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1A1A22),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                CupertinoIcons.plus,
                                color: Color(0xFFB5B5C2),
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 7),
                            const Text(
                              'Přidat',
                              maxLines: 1,
                              style: TextStyle(
                                color: NetflixTheme.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                TvActionButton(
                  primary: true,
                  icon: CupertinoIcons.person_2,
                  label: 'Spravovat profily',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const SettingsScreen(initialManageMode: true),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> showManageProfilesModal(BuildContext context) async {
    AppHaptics.light();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsScreen(initialManageMode: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidGlassIconButton(
          icon: CupertinoIcons.person,
          size: 34,
          iconSize: 17,
          onTap: () => showSwitchProfilesSheet(context),
        ),
        const SizedBox(width: 8),
        LiquidGlassIconButton(
          icon: CupertinoIcons.gear,
          size: 34,
          iconSize: 17,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            );
          },
        ),
      ],
    );
  }
}