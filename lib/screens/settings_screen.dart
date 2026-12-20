import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../services/app_state.dart';
import '../theme/netflix_theme.dart';
import '../widgets/avatar_crop_screen.dart';
import '../widgets/profile_header_actions.dart';
import '../widgets/tv_focus.dart';

class _SettingsTheme {
  static const Color bg = NetflixTheme.bgBlack;
  static const Color cardBg = Color(0xFF141419);
  static const Color cardBgFocused = Color(0xFF282833);
  static const Color textMuted = NetflixTheme.textMuted;

  static Widget scaffold({
    required BuildContext context,
    required String title,
    required Widget child,
    bool embedded = false,
    Widget? bottomBar,
  }) {
    final body = Focus(
      onKeyEvent: embedded
          ? null
          : (_, event) {
              if (event is KeyDownEvent &&
                  (event.logicalKey == LogicalKeyboardKey.escape ||
                      event.logicalKey == LogicalKeyboardKey.goBack)) {
                Navigator.of(context).maybePop();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
      child: Material(
        color: bg,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NetflixTheme.tvOverscanH,
                    NetflixTheme.tvOverscanV,
                    NetflixTheme.tvOverscanH,
                    10,
                  ),
                  child: Row(
                    children: [
                      if (!embedded) ...[
                        TvPillButton(
                          icon: CupertinoIcons.chevron_back,
                          label: 'Zpět',
                          active: false,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 14),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
                if (bottomBar != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      NetflixTheme.tvOverscanH,
                      8,
                      NetflixTheme.tvOverscanH,
                      NetflixTheme.tvOverscanV,
                    ),
                    child: bottomBar,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return embedded ? body : Scaffold(backgroundColor: bg, body: body);
  }

  static Widget sectionHeading(String title, {double top = 14}) => Padding(
        padding: EdgeInsets.fromLTRB(4, top, 4, 8),
        child: Text(
          title,
          style: const TextStyle(
            color: Color(0xFFB5B5C2),
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            decoration: TextDecoration.none,
          ),
        ),
      );

  /// Čistě bílé primární tlačítko (žádné oranžovo-růžové gradienty, hladké zaoblení bez tvrdého rámečku)
  static Widget primaryButton({
    required String label,
    required VoidCallback onTap,
    bool autofocus = false,
    FocusNode? focusNode,
    KeyEventResult Function()? onMoveLeft,
  }) =>
      _TvWhiteActionTile(
        label: label,
        onTap: onTap,
        primary: true,
        autofocus: autofocus,
        focusNode: focusNode,
        onMoveLeft: onMoveLeft,
      );

  static Widget secondaryButton({
    required String label,
    required VoidCallback onTap,
    FocusNode? focusNode,
    KeyEventResult Function()? onMoveLeft,
  }) =>
      _TvWhiteActionTile(
        label: label,
        onTap: onTap,
        primary: false,
        focusNode: focusNode,
        onMoveLeft: onMoveLeft,
      );

  static Widget card({
    required Widget child,
    EdgeInsetsGeometry padding =
        const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
  }) =>
      Container(
        constraints: const BoxConstraints(minHeight: 54),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: padding,
        child: child,
      );

  static Widget navCard({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    Color iconColor = Colors.white,
    Color titleColor = Colors.white,
    String? trailingText,
    bool showChevron = true,
    bool autofocus = false,
    KeyEventResult Function()? onMoveLeft,
  }) =>
      _SoftSettingsTile(
        autofocus: autofocus,
        onMoveLeft: onMoveLeft,
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Center(child: Icon(icon, color: iconColor, size: 19)),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: textMuted,
                        fontSize: 11.5,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                trailingText,
                style: const TextStyle(
                  color: textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
            if (showChevron) ...[
              const SizedBox(width: 8),
              const Icon(
                CupertinoIcons.chevron_right,
                color: Colors.white54,
                size: 14,
              ),
            ],
          ],
        ),
      );

  static Widget pickerCard({
    required String title,
    required String valueText,
    required VoidCallback onTap,
    IconData? icon,
    String? subtitle,
    bool autofocus = false,
  }) =>
      _SoftSettingsTile(
        autofocus: autofocus,
        onTap: onTap,
        child: Row(
          children: [
            if (icon != null) ...[
              SizedBox(
                width: 26,
                child: Center(
                  child: Icon(icon, color: Colors.white, size: 19),
                ),
              ),
              const SizedBox(width: 13),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: textMuted,
                        fontSize: 11.5,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              valueText,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              CupertinoIcons.chevron_right,
              color: Colors.white54,
              size: 14,
            ),
          ],
        ),
      );

  static Widget switchCard({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
    String? subtitle,
    IconData? icon,
    bool autofocus = false,
  }) =>
      _SoftSettingsTile(
        autofocus: autofocus,
        onTap: () {
          AppHaptics.selection();
          onChanged(!value);
        },
        child: Row(
          children: [
            if (icon != null) ...[
              SizedBox(
                width: 26,
                child: Center(
                  child: Icon(icon, color: Colors.white, size: 19),
                ),
              ),
              const SizedBox(width: 13),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: textMuted,
                        fontSize: 11.5,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            IgnorePointer(
              child: CupertinoSwitch(
                value: value,
                activeTrackColor: Colors.white,
                inactiveTrackColor: const Color(0xFF2B2B34),
                thumbColor: value ? NetflixTheme.bgBlack : Colors.white70,
                onChanged: (_) {},
              ),
            ),
          ],
        ),
      );

  static void showPickerSheet<T>(
    BuildContext context, {
    required String title,
    required T currentValue,
    required Map<T, String> options,
    required ValueChanged<T> onSelected,
  }) {
    AppHaptics.selection();
    showDialog<void>(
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
              width: 400,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF121218),
                borderRadius: BorderRadius.circular(18),
              ),
              child: FocusScope(
                autofocus: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12),
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    ...options.entries.map((entry) {
                      final selected = entry.key == currentValue;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _SoftSettingsTile(
                          autofocus: selected,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            AppHaptics.selection();
                            onSelected(entry.key);
                          },
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.value,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : NetflixTheme.textSecondary,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 14,
                                    decoration: TextDecoration.none,
                                  ),
                                ),
                              ),
                              if (selected)
                                const Icon(
                                  CupertinoIcons.checkmark_alt,
                                  color: Colors.white,
                                  size: 17,
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hladká zaoblená položka Nastavení s jemným zvýrazněním pozadí při fokusu (bez tvrdých rámečků).
class _SoftSettingsTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool autofocus;
  final KeyEventResult Function()? onMoveLeft;

  const _SoftSettingsTile({
    required this.child,
    required this.onTap,
    this.autofocus = false,
    this.onMoveLeft,
  });

  @override
  State<_SoftSettingsTile> createState() => _SoftSettingsTileState();
}

class _SoftSettingsTileState extends State<_SoftSettingsTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      autofocus: widget.autofocus,
      borderRadius: 14,
      focusScale: 1.015,
      showBorderOnFocus: false,
      showGlowOnFocus: false,
      onMoveLeft: widget.onMoveLeft,
      onFocusChanged: (f) => setState(() => _focused = f),
      onPressed: () {
        AppHaptics.light();
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minHeight: 54),
        decoration: BoxDecoration(
          color: _focused ? _SettingsTheme.cardBgFocused : _SettingsTheme.cardBg,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: widget.child,
      ),
    );
  }
}

/// Čistě bílé / neutrální tlačítko bez ostrých okrajů a bez oranžovo-růžových gradientů.
class _TvWhiteActionTile extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool autofocus;
  final FocusNode? focusNode;
  final KeyEventResult Function()? onMoveLeft;

  const _TvWhiteActionTile({
    required this.label,
    required this.onTap,
    required this.primary,
    this.autofocus = false,
    this.focusNode,
    this.onMoveLeft,
  });

  @override
  State<_TvWhiteActionTile> createState() => _TvWhiteActionTileState();
}

class _TvWhiteActionTileState extends State<_TvWhiteActionTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.primary
        ? (_focused ? Colors.white : Colors.white.withValues(alpha: 0.88))
        : (_focused ? const Color(0xFF2B2B36) : const Color(0xFF1A1A22));
    final fg = widget.primary ? NetflixTheme.bgBlack : Colors.white;

    return TvFocusable(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      borderRadius: 14,
      focusScale: 1.02,
      showBorderOnFocus: false,
      showGlowOnFocus: _focused && widget.primary,
      glowColor: Colors.white,
      onMoveLeft: widget.onMoveLeft,
      onFocusChanged: (f) => setState(() => _focused = f),
      onPressed: () {
        AppHaptics.light();
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        height: 46,
        width: double.infinity,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: TextStyle(
            color: fg,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// TV Formulářové textové pole:
/// Klávesnice se otevře AŽ PO STISKU OK/ENTER (šipky ovladače nikdy nezablokují navigaci!).
/// Po potvrzení (Next/Done/Enter) nebo Zpět se fokus čistě vrátí zpět na dlaždici.
class _TvFormTextField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final String placeholder;
  final bool obscure;
  final bool readOnly;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Widget? trailing;
  final bool autofocus;
  final VoidCallback? onSubmittedNext;

  const _TvFormTextField({
    required this.label,
    required this.controller,
    required this.placeholder,
    this.obscure = false,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.done,
    this.trailing,
    this.autofocus = false,
    this.onSubmittedNext,
  });

  @override
  State<_TvFormTextField> createState() => _TvFormTextFieldState();
}

class _TvFormTextFieldState extends State<_TvFormTextField> {
  final FocusNode _tileNode = FocusNode();
  final FocusNode _inputNode = FocusNode();
  bool _tileFocused = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _inputNode.addListener(_onInputFocusChanged);
  }

  @override
  void dispose() {
    _inputNode.removeListener(_onInputFocusChanged);
    _tileNode.dispose();
    _inputNode.dispose();
    super.dispose();
  }

  void _onInputFocusChanged() {
    if (!_inputNode.hasFocus && _editing && mounted) {
      setState(() => _editing = false);
    }
  }

  void _startEditing() {
    if (widget.readOnly) return;
    AppHaptics.selection();
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing) {
        _inputNode.requestFocus();
      }
    });
  }

  void _stopEditing({bool moveNext = false}) {
    if (!_editing) return;
    _inputNode.unfocus();
    setState(() => _editing = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _tileNode.requestFocus();
      if (moveNext) {
        widget.onSubmittedNext?.call();
        if (widget.onSubmittedNext == null) {
          FocusScope.of(context).focusInDirection(TraversalDirection.down);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = _tileFocused || _editing;

    return Row(
      children: [
        Expanded(
          child: Focus(
            focusNode: _tileNode,
            autofocus: widget.autofocus,
            onFocusChange: (f) {
              if (_tileFocused != f) setState(() => _tileFocused = f);
            },
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              final key = event.logicalKey;
              if (_editing) {
                if (key == LogicalKeyboardKey.escape ||
                    key == LogicalKeyboardKey.goBack) {
                  _stopEditing();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              }
              if (key == LogicalKeyboardKey.select ||
                  key == LogicalKeyboardKey.enter ||
                  key == LogicalKeyboardKey.numpadEnter ||
                  key == LogicalKeyboardKey.gameButtonA) {
                _startEditing();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _startEditing,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  color: active
                      ? _SettingsTheme.cardBgFocused
                      : _SettingsTheme.cardBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.label,
                          style: const TextStyle(
                            color: NetflixTheme.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        if (_editing)
                          const Text(
                            'Hotovo / Zpět',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else if (_tileFocused && !widget.readOnly)
                          const Text(
                            'OK = upravit',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ExcludeFocus(
                      excluding: !_editing,
                      child: IgnorePointer(
                        ignoring: !_editing,
                        child: CupertinoTextField(
                          controller: widget.controller,
                          focusNode: _inputNode,
                          obscureText: widget.obscure,
                          readOnly: widget.readOnly,
                          keyboardType: widget.keyboardType,
                          textInputAction: widget.textInputAction,
                          autocorrect: false,
                          enableSuggestions: false,
                          placeholder: widget.placeholder,
                          placeholderStyle: const TextStyle(
                            color: Color(0xFF5A5A66),
                            fontSize: 14,
                          ),
                          style: TextStyle(
                            color: widget.readOnly
                                ? Colors.white54
                                : Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                          cursorColor: Colors.white,
                          padding: EdgeInsets.zero,
                          decoration: const BoxDecoration(),
                          onSubmitted: (_) => _stopEditing(
                            moveNext:
                                widget.textInputAction == TextInputAction.next,
                          ),
                          onEditingComplete: () => _stopEditing(
                            moveNext:
                                widget.textInputAction == TextInputAction.next,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.trailing != null) ...[
          const SizedBox(width: 8),
          widget.trailing!,
        ],
      ],
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final bool initialManageMode;
  final bool embeddedInShell;
  final KeyEventResult Function()? onOpenSidebar;

  const SettingsScreen({
    super.key,
    this.initialManageMode = false,
    this.embeddedInShell = false,
    this.onOpenSidebar,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _manageMode = widget.initialManageMode;

  Widget _buildProfileTile(
    BuildContext context,
    AppState appState,
    UserProfile profile,
    bool isActive, {
    required bool isFirst,
  }) {
    return TvFocusable(
      autofocus: isFirst,
      borderRadius: 16,
      focusScale: 1.05,
      showBorderOnFocus: false,
      showGlowOnFocus: true,
      glowColor: Colors.white,
      onMoveLeft:
          isFirst && widget.embeddedInShell ? widget.onOpenSidebar : null,
      onPressed: () {
        if (_manageMode) {
          AppHaptics.light();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => EditProfileScreen(profileId: profile.id),
            ),
          );
        } else if (!isActive) {
          ProfileHeaderActions.promptPinAndSwitch(context, appState, profile);
        }
      },
      child: Container(
        width: 84,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF141419),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                ProfileHeaderActions.buildAvatarWidget(
                  profile: profile,
                  size: 56,
                  borderRadius: 14,
                  showActiveBorder: !_manageMode && isActive,
                  showPersonIcon: true,
                ),
                if (_manageMode)
                  Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      CupertinoIcons.pencil,
                      color: NetflixTheme.bgBlack,
                      size: 16,
                    ),
                  ),
                if (!_manageMode && profile.hasPin)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: Color(0xFF282832),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        CupertinoIcons.lock,
                        color: Colors.white,
                        size: 9.5,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              profile.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isActive || _manageMode
                    ? Colors.white
                    : _SettingsTheme.textMuted,
                fontSize: 11.5,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddProfileTile(BuildContext context) => TvFocusable(
        borderRadius: 16,
        focusScale: 1.05,
        showBorderOnFocus: false,
        showGlowOnFocus: true,
        glowColor: Colors.white,
        onPressed: () {
          AppHaptics.light();
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const NewProfileScreen()),
          );
        },
        child: Container(
          width: 84,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF141419),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E26),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  CupertinoIcons.plus,
                  color: Color(0xFFB5B5C2),
                  size: 22,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Přidat',
                maxLines: 1,
                style: TextStyle(
                  color: _SettingsTheme.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final activeProf = appState.activeProfile;
    final leftBack = widget.embeddedInShell ? widget.onOpenSidebar : null;

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Nastavení • ${activeProf.name}',
      embedded: widget.embeddedInShell,
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            30,
          ),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  for (int i = 0; i < appState.profiles.length; i++) ...[
                    _buildProfileTile(
                      context,
                      appState,
                      appState.profiles[i],
                      appState.profiles[i].id == activeProf.id,
                      isFirst: i == 0,
                    ),
                    const SizedBox(width: 10),
                  ],
                  _buildAddProfileTile(context),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _manageMode
                ? _SettingsTheme.primaryButton(
                    label: 'Hotovo',
                    onMoveLeft: leftBack,
                    onTap: () => setState(() => _manageMode = false),
                  )
                : _SettingsTheme.secondaryButton(
                    label: 'Spravovat profily',
                    onMoveLeft: leftBack,
                    onTap: () => setState(() => _manageMode = true),
                  ),
            _SettingsTheme.sectionHeading('Nastavení', top: 18),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.person,
              title: 'Nastavení účtu',
              subtitle:
                  'Trakt.tv, TMDB API, Webshare.cz, Přehraj.to, Titulky.com',
              onMoveLeft: leftBack,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AccountSettingsScreen(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.gear,
              title: 'Nastavení aplikace',
              subtitle: 'Přehrávání, jazyk, zvuk, titulky a kvalita videa',
              onMoveLeft: leftBack,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AppSettingsScreen(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.trash,
              iconColor: Colors.white70,
              title: 'Vymazat mezipaměť (Cache)',
              subtitle: 'Uvolnit dočasné soubory a obnovit katalog',
              showChevron: false,
              onMoveLeft: leftBack,
              onTap: () async {
                await appState.clearAllCaches();
                if (context.mounted) {
                  NetflixTheme.showIosToast(
                    context,
                    'Mezipaměť (Cache) byla vymazána',
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class NewProfileScreen extends StatefulWidget {
  const NewProfileScreen({super.key});
  @override
  State<NewProfileScreen> createState() => _NewProfileScreenState();
}

class _NewProfileScreenState extends State<NewProfileScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();
  int _colorIdx = 0;
  String? _pendingAvatarPath;
  bool _usePin = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _colorIdx = AppStateScope.of(context).profiles.length % 6;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndCropAvatar() async {
    AppHaptics.light();
    try {
      final xFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );
      if (xFile != null && mounted) {
        final cropped = await AvatarCropScreen.open(context, xFile.path);
        if (cropped != null && mounted) {
          setState(() => _pendingAvatarPath = cropped);
        }
      }
    } catch (_) {}
  }

  Future<void> _create() async {
    AppHaptics.medium();
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      NetflixTheme.showIosToast(context, 'Zadejte název profilu', isError: true);
      return;
    }
    final pin = _usePin ? _pinCtrl.text.trim() : '';
    if (_usePin && pin.length < 4) {
      NetflixTheme.showIosToast(
        context,
        'PIN musí mít alespoň 4 číslice',
        isError: true,
      );
      return;
    }
    final appState = AppStateScope.of(context);
    final created =
        await appState.addProfile(name, colorIndex: _colorIdx, pin: pin);
    if (_pendingAvatarPath != null && File(_pendingAvatarPath!).existsSync()) {
      await appState.setProfileAvatar(created.id, _pendingAvatarPath!);
    }
    if (!mounted) return;
    NetflixTheme.showIosToast(context, 'Profil „$name“ vytvořen');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final preview = UserProfile(
      id: 'preview',
      name: _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : 'Profil',
      colorIndex: _colorIdx,
      avatarPath: _pendingAvatarPath,
    );

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Nový profil',
      bottomBar: _SettingsTheme.primaryButton(
        label: 'Vytvořit profil',
        onTap: _create,
      ),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            10,
            NetflixTheme.tvOverscanH,
            24,
          ),
          children: [
            Center(
              child: TvFocusable(
                borderRadius: 20,
                focusScale: 1.05,
                showBorderOnFocus: false,
                onPressed: _pickAndCropAvatar,
                child: ProfileHeaderActions.buildAvatarWidget(
                  profile: preview,
                  size: 80,
                  borderRadius: 20,
                  showActiveBorder: true,
                  showPersonIcon: true,
                ),
              ),
            ),
            const SizedBox(height: 18),
            _TvFormTextField(
              autofocus: true,
              label: 'Název profilu',
              controller: _nameCtrl,
              placeholder: 'Zadejte název profilu',
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 10),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.lock,
              title: 'Profilový PIN',
              subtitle: 'Ochrání profil při přepínání',
              value: _usePin,
              onChanged: (v) => setState(() => _usePin = v),
            ),
            if (_usePin) ...[
              const SizedBox(height: 10),
              _TvFormTextField(
                label: 'Číselný PIN (4–6 číslic)',
                controller: _pinCtrl,
                placeholder: 'Např. 1234',
                obscure: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  final String profileId;
  const EditProfileScreen({super.key, required this.profileId});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameCtrl;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final appState = AppStateScope.of(context);
    final prof = appState.profiles.firstWhere(
      (p) => p.id == widget.profileId,
      orElse: () => appState.activeProfile,
    );
    _nameCtrl = TextEditingController(text: prof.name);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _showPinDialog(
    BuildContext context,
    AppState appState,
    UserProfile profile,
  ) async {
    AppHaptics.light();
    final ctrl = TextEditingController(text: profile.pin);
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF14141A),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  profile.hasPin
                      ? 'Upravit PIN (${profile.name})'
                      : 'Nastavit PIN',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                _TvFormTextField(
                  autofocus: true,
                  label: 'PIN (4–6 číslic)',
                  controller: ctrl,
                  placeholder: '1234',
                  obscure: true,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (profile.hasPin) ...[
                      TvPillButton(
                        label: 'Odebrat',
                        active: false,
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await appState.setProfilePin(profile.id, '');
                          if (mounted) {
                            setState(() {});
                            NetflixTheme.showIosToast(
                              context,
                              'PIN profilu odebrán',
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    TvPillButton(
                      label: 'Zrušit',
                      active: false,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: 8),
                    TvPillButton(
                      label: 'Uložit',
                      active: true,
                      onTap: () async {
                        final pin = ctrl.text.trim();
                        Navigator.of(ctx).pop();
                        if (pin.length >= 4) {
                          await appState.setProfilePin(profile.id, pin);
                          if (mounted) {
                            setState(() {});
                            NetflixTheme.showIosToast(
                              context,
                              'PIN profilu uložen',
                            );
                          }
                        } else if (pin.isNotEmpty && mounted) {
                          NetflixTheme.showIosToast(
                            context,
                            'PIN musí mít alespoň 4 číslice',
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
    );
    ctrl.dispose();
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppState appState,
    UserProfile profile,
  ) async {
    AppHaptics.medium();
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF14141A),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Smazat profil?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Opravdu chcete smazat profil „${profile.name}“ včetně jeho historie a seznamů?',
                  style: const TextStyle(
                    color: NetflixTheme.textSecondary,
                    fontSize: 13,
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
                    const SizedBox(width: 8),
                    TvPillButton(
                      label: 'Smazat',
                      active: true,
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await appState.deleteProfile(profile.id);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save(
    BuildContext context,
    AppState appState,
    UserProfile profile,
  ) async {
    AppHaptics.medium();
    final nextName = _nameCtrl.text.trim();
    if (nextName.isEmpty) {
      NetflixTheme.showIosToast(
        context,
        'Název profilu nesmí být prázdný',
        isError: true,
      );
      return;
    }
    await appState.renameProfile(profile.id, nextName);
    if (!context.mounted) return;
    NetflixTheme.showIosToast(context, 'Změny profilu uloženy');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final profile = appState.profiles.firstWhere(
      (p) => p.id == widget.profileId,
      orElse: () => appState.activeProfile,
    );
    final canDelete = appState.profiles.length > 1;

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Upravit profil',
      bottomBar: _SettingsTheme.primaryButton(
        label: 'Uložit změny',
        onTap: () => _save(context, appState, profile),
      ),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            10,
            NetflixTheme.tvOverscanH,
            24,
          ),
          children: [
            Center(
              child: ProfileHeaderActions.buildAvatarWidget(
                profile: profile,
                size: 78,
                borderRadius: 20,
                showActiveBorder: true,
                showPersonIcon: true,
              ),
            ),
            const SizedBox(height: 16),
            _TvFormTextField(
              label: 'Název profilu',
              controller: _nameCtrl,
              placeholder: 'Zadejte název profilu',
            ),
            const SizedBox(height: 10),
            _SettingsTheme.navCard(
              autofocus: true,
              icon: CupertinoIcons.lock,
              title: 'Profilový PIN',
              subtitle: profile.hasPin
                  ? 'Profil je chráněn PINem'
                  : 'Nastavte si PIN pro svůj profil',
              trailingText: profile.hasPin ? 'Zapnuto' : null,
              onTap: () => _showPinDialog(context, appState, profile),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.speaker_2,
              title: 'Jazykové preference',
              subtitle: 'Nastavte si jazyk, zvuk a titulky',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AudioLanguageSettingsPage(),
                ),
              ),
            ),
            if (canDelete) ...[
              const SizedBox(height: 8),
              _SettingsTheme.navCard(
                icon: CupertinoIcons.trash,
                iconColor: Colors.white70,
                title: 'Smazat profil',
                showChevron: false,
                onTap: () => _confirmDelete(context, appState, profile),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class AccountSettingsScreen extends StatelessWidget {
  const AccountSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final prof = appState.activeProfile;
    final s = appState.settings;

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Nastavení účtu',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Účet', top: 4),
            _SettingsTheme.navCard(
              autofocus: true,
              icon: CupertinoIcons.arrow_2_circlepath,
              title: 'Trakt.tv (${prof.name})',
              subtitle: prof.traktSession != null
                  ? 'Připojeno: ${prof.traktSession!.username}'
                  : 'Nepřipojeno • Klikněte pro propojení',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TraktAccountSettingsPage(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.film,
              title: 'TMDB API',
              subtitle: s.tmdbApiKey.trim().isNotEmpty
                  ? 'Aktivní API klíč'
                  : 'API klíč není nastaven',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TmdbAccountSettingsPage(),
                ),
              ),
            ),
            _SettingsTheme.sectionHeading('Zdroje streamů a titulků', top: 18),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.cloud,
              title: 'Webshare.cz',
              subtitle: !s.webshareEnabled
                  ? 'Vypnuto'
                  : (s.hasWebshareCreds
                      ? 'Aktivní (${s.webshareUsername.trim()})'
                      : 'Nepřihlášeno'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WebshareAccountSettingsPage(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.play_rectangle,
              title: 'Přehraj.to',
              subtitle: !s.prehrajtoEnabled
                  ? 'Vypnuto'
                  : (s.hasPrehrajtoCreds
                      ? 'Aktivní (${s.prehrajtoEmail.trim()})'
                      : 'Nepřihlášeno'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PrehrajtoAccountSettingsPage(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.captions_bubble,
              title: 'Titulky.com',
              subtitle: s.hasTitulkyCreds
                  ? 'Aktivní (${s.titulkyUsername.trim()})'
                  : 'Nepřihlášeno (volitelné)',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TitulkyAccountSettingsPage(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TraktAccountSettingsPage extends StatefulWidget {
  const TraktAccountSettingsPage({super.key});
  @override
  State<TraktAccountSettingsPage> createState() =>
      _TraktAccountSettingsPageState();
}

class _TraktAccountSettingsPageState extends State<TraktAccountSettingsPage> {
  String? _userCode;
  String? _verifyUrl;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _startAuth() async {
    AppHaptics.light();
    final appState = AppStateScope.of(context);
    try {
      final res = await appState.trakt.requestDeviceCode(appState.settings);
      final userCode = res['user_code'].toString();
      final deviceCode = res['device_code'].toString();
      final verifyUrl =
          (res['verification_url'] ?? 'https://trakt.tv/activate').toString();
      final intervalSec =
          (int.tryParse(res['interval'].toString()) ?? 5).clamp(3, 15);
      if (!mounted) return;
      setState(() {
        _userCode = userCode;
        _verifyUrl = verifyUrl;
      });
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(Duration(seconds: intervalSec), (t) async {
        try {
          final sess = await appState.trakt
              .pollDeviceToken(appState.settings, deviceCode);
          if (sess != null) {
            t.cancel();
            await appState.setTraktSession(sess);
            await appState.syncTrakt(silent: true);
            if (!mounted) return;
            setState(() {
              _userCode = null;
              _verifyUrl = null;
            });
            NetflixTheme.showIosToast(
              context,
              'Trakt.tv propojeno pro ${appState.activeProfile.name}',
            );
          }
        } catch (_) {}
      });
    } catch (e) {
      if (!mounted) return;
      NetflixTheme.showIosToast(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final prof = appState.activeProfile;
    final s = appState.settings;

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Trakt.tv',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Profil: ${prof.name}', top: 4),
            _SettingsTheme.card(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (prof.traktSession != null) ...[
                    Row(
                      children: [
                        const Icon(
                          CupertinoIcons.checkmark_alt_circle,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Připojeno: ${prof.traktSession!.username}',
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _SettingsTheme.primaryButton(
                            autofocus: true,
                            label: 'Synchronizovat',
                            onTap: () async {
                              await appState.syncTrakt();
                              if (context.mounted) {
                                NetflixTheme.showIosToast(
                                  context,
                                  'Synchronizace dokončena',
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SettingsTheme.secondaryButton(
                            label: 'Odpojit',
                            onTap: () {
                              AppHaptics.light();
                              appState.setTraktSession(null);
                            },
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    const Text(
                      'Propojte Trakt.tv pro automatickou synchronizaci seznamu, rozkoukaných filmů i zhlédnutých epizod.',
                      style: TextStyle(
                        color: _SettingsTheme.textMuted,
                        fontSize: 13,
                        height: 1.4,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _SettingsTheme.primaryButton(
                      autofocus: true,
                      label: 'Propojit Trakt.tv',
                      onTap: _startAuth,
                    ),
                  ],
                  if (_userCode != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0A0C),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () {
                              if (_verifyUrl != null) {
                                launchUrl(
                                  Uri.parse(_verifyUrl!),
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                            child: Text(
                              'Na mobilu/PC otevřete $_verifyUrl a zadejte kód:',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _userCode!,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4,
                              color: Colors.white,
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
            _SettingsTheme.sectionHeading('Chování', top: 18),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.arrow_2_circlepath,
              title: 'Odesílat průběh přehrávání (Scrobble)',
              value: s.traktScrobble,
              onChanged: (v) => appState.updateSettings(
                s.copyWith(traktScrobble: v),
                reloadHome: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TmdbAccountSettingsPage extends StatefulWidget {
  const TmdbAccountSettingsPage({super.key});
  @override
  State<TmdbAccountSettingsPage> createState() =>
      _TmdbAccountSettingsPageState();
}

class _TmdbAccountSettingsPageState extends State<TmdbAccountSettingsPage> {
  late final TextEditingController _ctrl;
  bool _locked = true;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppStateScope.of(context).settings;
    _ctrl = TextEditingController(
      text: s.tmdbApiKey.trim().isNotEmpty ? s.tmdbApiKey : kDefaultTmdbApiKey,
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    AppHaptics.medium();
    final appState = AppStateScope.of(context);
    final raw = _ctrl.text.trim();
    await appState.updateSettings(
      appState.settings.copyWith(
        tmdbApiKey: raw.isNotEmpty ? raw : kDefaultTmdbApiKey,
      ),
      reloadHome: true,
    );
    if (!mounted) return;
    NetflixTheme.showIosToast(context, 'TMDB API klíč uložen');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTheme.scaffold(
      context: context,
      title: 'TMDB API',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('TMDB metadata', top: 4),
            _TvFormTextField(
              label: 'TMDB API klíč',
              controller: _ctrl,
              placeholder: kDefaultTmdbApiKey,
              readOnly: _locked,
              trailing: TvPillButton(
                icon: _locked ? CupertinoIcons.lock : CupertinoIcons.lock_open,
                label: _locked ? 'Odemknout' : 'Zamknout',
                active: !_locked,
                onTap: () {
                  AppHaptics.selection();
                  setState(() => _locked = !_locked);
                },
              ),
            ),
            const SizedBox(height: 18),
            _SettingsTheme.primaryButton(
              autofocus: true,
              label: 'Uložit změny',
              onTap: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class WebshareAccountSettingsPage extends StatefulWidget {
  const WebshareAccountSettingsPage({super.key});
  @override
  State<WebshareAccountSettingsPage> createState() =>
      _WebshareAccountSettingsPageState();
}

class _WebshareAccountSettingsPageState
    extends State<WebshareAccountSettingsPage> {
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  bool _enabled = true;
  bool _showPass = false;
  String _status = '';
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppStateScope.of(context).settings;
    _userCtrl = TextEditingController(text: s.webshareUsername);
    _passCtrl = TextEditingController(text: s.websharePassword);
    _enabled = s.webshareEnabled;
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  AppSettings _draft(AppSettings cur) => cur.copyWith(
        webshareEnabled: _enabled,
        webshareUsername: _userCtrl.text.trim(),
        websharePassword: _passCtrl.text,
      );

  Future<void> _verify() async {
    AppHaptics.light();
    final appState = AppStateScope.of(context);
    setState(() => _status = 'Ověřuji VIP...');
    try {
      final res =
          await appState.webshare.verifyAccount(_draft(appState.settings));
      if (!mounted) return;
      setState(() => _status = '${res['username']}: ${res['info']}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _save() async {
    AppHaptics.medium();
    final appState = AppStateScope.of(context);
    await appState.updateSettings(_draft(appState.settings), reloadHome: false);
    if (!mounted) return;
    NetflixTheme.showIosToast(context, 'Účet Webshare.cz uložen');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTheme.scaffold(
      context: context,
      title: 'Webshare.cz',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Přihlášení Webshare.cz', top: 4),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.cloud,
              title: 'Povolit streamy z Webshare.cz',
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            const SizedBox(height: 8),
            _TvFormTextField(
              autofocus: true,
              label: 'Uživatelské jméno nebo e-mail',
              controller: _userCtrl,
              placeholder: 'Webshare jméno',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            _TvFormTextField(
              label: 'Heslo k účtu',
              controller: _passCtrl,
              placeholder: 'Heslo Webshare',
              obscure: !_showPass,
              textInputAction: TextInputAction.done,
              trailing: TvPillButton(
                icon: _showPass ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
                label: _showPass ? 'Skrýt' : 'Zobrazit',
                active: false,
                onTap: () => setState(() => _showPass = !_showPass),
              ),
            ),
            const SizedBox(height: 10),
            _SettingsTheme.card(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  TvPillButton(
                    label: 'Ověřit VIP účet',
                    active: false,
                    onTap: _verify,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _status.isEmpty ? 'VIP stav neověřen' : _status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _status.isEmpty
                            ? NetflixTheme.textMuted
                            : Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _SettingsTheme.primaryButton(label: 'Uložit změny', onTap: _save),
          ],
        ),
      ),
    );
  }
}

class PrehrajtoAccountSettingsPage extends StatefulWidget {
  const PrehrajtoAccountSettingsPage({super.key});
  @override
  State<PrehrajtoAccountSettingsPage> createState() =>
      _PrehrajtoAccountSettingsPageState();
}

class _PrehrajtoAccountSettingsPageState
    extends State<PrehrajtoAccountSettingsPage> {
  late final TextEditingController _emailCtrl;
  late final TextEditingController _passCtrl;
  bool _enabled = true;
  bool _showPass = false;
  String _status = '';
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppStateScope.of(context).settings;
    _emailCtrl = TextEditingController(text: s.prehrajtoEmail);
    _passCtrl = TextEditingController(text: s.prehrajtoPassword);
    _enabled = s.prehrajtoEnabled;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  AppSettings _draft(AppSettings cur) => cur.copyWith(
        prehrajtoEnabled: _enabled,
        prehrajtoEmail: _emailCtrl.text.trim(),
        prehrajtoPassword: _passCtrl.text,
      );

  Future<void> _verify() async {
    AppHaptics.light();
    final appState = AppStateScope.of(context);
    setState(() => _status = 'Ověřuji...');
    try {
      final res =
          await appState.prehrajto.verifyAccount(_draft(appState.settings));
      if (!mounted) return;
      setState(() => _status = res['info'].toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _save() async {
    AppHaptics.medium();
    final appState = AppStateScope.of(context);
    await appState.updateSettings(_draft(appState.settings), reloadHome: false);
    if (!mounted) return;
    NetflixTheme.showIosToast(context, 'Účet Přehraj.to uložen');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTheme.scaffold(
      context: context,
      title: 'Přehraj.to',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Přihlášení Přehraj.to', top: 4),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.play_rectangle,
              title: 'Povolit streamy z Přehraj.to',
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            const SizedBox(height: 8),
            _TvFormTextField(
              autofocus: true,
              label: 'Přehraj.to e-mail',
              controller: _emailCtrl,
              placeholder: 'Přihlašovací e-mail',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            _TvFormTextField(
              label: 'Heslo k účtu',
              controller: _passCtrl,
              placeholder: 'Heslo Přehraj.to',
              obscure: !_showPass,
              textInputAction: TextInputAction.done,
              trailing: TvPillButton(
                icon: _showPass ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
                label: _showPass ? 'Skrýt' : 'Zobrazit',
                active: false,
                onTap: () => setState(() => _showPass = !_showPass),
              ),
            ),
            const SizedBox(height: 10),
            _SettingsTheme.card(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  TvPillButton(
                    label: 'Ověřit účet',
                    active: false,
                    onTap: _verify,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _status.isEmpty ? 'Stav účtu neověřen' : _status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _status.isEmpty
                            ? NetflixTheme.textMuted
                            : Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _SettingsTheme.primaryButton(label: 'Uložit změny', onTap: _save),
          ],
        ),
      ),
    );
  }
}

class TitulkyAccountSettingsPage extends StatefulWidget {
  const TitulkyAccountSettingsPage({super.key});
  @override
  State<TitulkyAccountSettingsPage> createState() =>
      _TitulkyAccountSettingsPageState();
}

class _TitulkyAccountSettingsPageState
    extends State<TitulkyAccountSettingsPage> {
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  bool _showPass = false;
  String _status = '';
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = AppStateScope.of(context).settings;
    _userCtrl = TextEditingController(text: s.titulkyUsername);
    _passCtrl = TextEditingController(text: s.titulkyPassword);
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  AppSettings _draft(AppSettings cur) => cur.copyWith(
        titulkyUsername: _userCtrl.text.trim(),
        titulkyPassword: _passCtrl.text,
      );

  Future<void> _verify() async {
    AppHaptics.light();
    final appState = AppStateScope.of(context);
    setState(() => _status = 'Ověřuji...');
    try {
      final res =
          await appState.titulky.verifyAccount(_draft(appState.settings));
      if (!mounted) return;
      setState(() => _status = res['info'].toString());
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _save() async {
    AppHaptics.medium();
    final appState = AppStateScope.of(context);
    await appState.updateSettings(_draft(appState.settings), reloadHome: false);
    if (!mounted) return;
    NetflixTheme.showIosToast(context, 'Účet Titulky.com uložen');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTheme.scaffold(
      context: context,
      title: 'Titulky.com',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Přihlášení Titulky.com', top: 4),
            _TvFormTextField(
              autofocus: true,
              label: 'Uživatelské jméno na Titulky.com',
              controller: _userCtrl,
              placeholder: 'Uživatelské jméno',
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            _TvFormTextField(
              label: 'Heslo k účtu',
              controller: _passCtrl,
              placeholder: 'Heslo Titulky.com',
              obscure: !_showPass,
              textInputAction: TextInputAction.done,
              trailing: TvPillButton(
                icon: _showPass ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
                label: _showPass ? 'Skrýt' : 'Zobrazit',
                active: false,
                onTap: () => setState(() => _showPass = !_showPass),
              ),
            ),
            const SizedBox(height: 10),
            _SettingsTheme.card(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  TvPillButton(
                    label: 'Ověřit přihlášení',
                    active: false,
                    onTap: _verify,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _status.isEmpty ? 'Přihlášení neověřeno' : _status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _status.isEmpty
                            ? NetflixTheme.textMuted
                            : Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _SettingsTheme.primaryButton(label: 'Uložit změny', onTap: _save),
          ],
        ),
      ),
    );
  }
}

class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});
  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final s = appState.settings;
    const langNames = {0: 'CZ dabing', 1: 'SK dabing', 2: 'Originál EN'};
    const qualNames = {0: 'Automaticky', 1: '4K UHD', 2: '1080p', 3: '720p'};
    Future<void> save(AppSettings next) =>
        appState.updateSettings(next, reloadHome: false);

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Nastavení aplikace',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Přehrávání videa', top: 4),
            _SettingsTheme.switchCard(
              autofocus: true,
              icon: CupertinoIcons.play_rectangle,
              title: 'Automaticky přehrát další díl',
              value: s.autoPlayNextEpisode,
              onChanged: (v) => save(s.copyWith(autoPlayNextEpisode: v)),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.bolt_fill,
              title: 'Automaticky spustit nejlepší stream',
              subtitle: 'Přeskočí výběr zdroje a rovnou spustí nejlepší shodu',
              value: s.autoPlayBest,
              onChanged: (v) => save(s.copyWith(autoPlayBest: v)),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.arrow_up_left_arrow_down_right,
              title: 'Přiblížení obrazu (Zoom 50–140 %)',
              value: s.enablePinchToZoom,
              onChanged: (v) => save(s.copyWith(enablePinchToZoom: v)),
            ),
            _SettingsTheme.sectionHeading('Jazyk, zvuk a titulky', top: 18),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.speaker_2,
              title: 'Jazyk a zvuk',
              subtitle:
                  'Audio: ${langNames[s.preferredLanguage] ?? 'CZ dabing'}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AudioLanguageSettingsPage(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.captions_bubble,
              title: 'Titulky',
              subtitle: 'Živý náhled, velikost, výška, barva a pozadí',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SubtitlesSettingsPage(),
                ),
              ),
            ),
            _SettingsTheme.sectionHeading('Kvalita videa a filtry', top: 18),
            _SettingsTheme.navCard(
              icon: CupertinoIcons.slider_horizontal_3,
              title: 'Kvalita videa',
              subtitle:
                  '${qualNames[s.preferredQuality] ?? 'Automaticky'} • Filtry DoVi / HDR',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const QualitySourcesSettingsPage(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AudioLanguageSettingsPage extends StatelessWidget {
  const AudioLanguageSettingsPage({super.key});
  static const Map<int, String> _audioLangOptions = {
    0: 'CZ dabing',
    1: 'SK dabing',
    2: 'Originál EN',
  };
  static const Map<int, String> _boostOptions = {
    0: 'Vypnuto (100 %)',
    1: 'Střední (150 %)',
    2: 'Vysoké (200 %)',
  };

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final s = appState.settings;
    Future<void> save(AppSettings next) =>
        appState.updateSettings(next, reloadHome: false);

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Jazyk a zvuk',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Zvukové preference', top: 4),
            _SettingsTheme.pickerCard(
              autofocus: true,
              icon: CupertinoIcons.speaker_2,
              title: 'Primární jazyk audia',
              valueText: _audioLangOptions[s.preferredLanguage] ?? 'CZ dabing',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Primární jazyk audia',
                currentValue: s.preferredLanguage,
                options: _audioLangOptions,
                onSelected: (v) => save(s.copyWith(preferredLanguage: v)),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.pickerCard(
              icon: CupertinoIcons.slider_horizontal_3,
              title: 'Zesílení dialogů',
              valueText: _boostOptions[s.dialogueBoost] ?? 'Vypnuto (100 %)',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Zesílení dialogů',
                currentValue: s.dialogueBoost,
                options: _boostOptions,
                onSelected: (v) => save(s.copyWith(dialogueBoost: v)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SubtitlesSettingsPage extends StatefulWidget {
  const SubtitlesSettingsPage({super.key});
  @override
  State<SubtitlesSettingsPage> createState() => _SubtitlesSettingsPageState();
}

class _SubtitlesSettingsPageState extends State<SubtitlesSettingsPage> {
  static const Map<int, String> _subSizeOptions = {
    0: 'Malé',
    1: 'Střední',
    2: 'Velké',
    3: 'Obří',
  };
  static const Map<int, String> _subColorOptions = {
    0: 'Bílá',
    1: 'Žlutá (kino)',
    2: 'Světle modrá',
  };
  static const Map<int, String> _subFontOptions = {
    0: 'Moderní Sans',
    1: 'Tučné (Bold)',
    2: 'Filmové Serif',
  };
  static const Map<int, String> _subBgOptions = {
    0: 'Stín bez pozadí',
    1: 'Poloprůhledný box',
    2: 'Plný černý box',
  };

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final s = appState.settings;
    Future<void> save(AppSettings next) =>
        appState.updateSettings(next, reloadHome: false);

    final effOffset = s.subBottomOffset.clamp(10.0, 140.0);
    final previewPadBottom = (effOffset * 0.55).clamp(8.0, 80.0);
    final previewSize = switch (s.subFontSizePreset) {
      0 => 15.0,
      2 => 22.0,
      3 => 27.0,
      _ => 18.5,
    };
    final previewColor = switch (s.subColorPreset) {
      1 => const Color(0xFFFFE066),
      2 => const Color(0xFF7DD3FC),
      _ => Colors.white,
    };
    final Color? previewBg = s.subBgPreset == 0
        ? null
        : (s.subBgPreset == 1 ? const Color(0xA6000000) : Colors.black);

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Titulky',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Živý náhled', top: 4),
            Container(
              height: 152,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/fanart.jpg',
                    fit: BoxFit.cover,
                    opacity: const AlwaysStoppedAnimation(0.5),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x22000000), Color(0xAA000000)],
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding:
                          EdgeInsets.fromLTRB(16, 10, 16, previewPadBottom),
                      child: Container(
                        padding: s.subBgPreset == 0
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                        decoration: BoxDecoration(
                          color: previewBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Takhle budou vypadat vaše titulky na televizi.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: previewSize,
                            height: 1.3,
                            color: previewColor,
                            fontWeight: s.subFontPreset == 1
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontFamily:
                                s.subFontPreset == 2 ? 'Georgia' : null,
                            shadows: s.subBgPreset == 0
                                ? const [
                                    Shadow(
                                      color: Colors.black,
                                      blurRadius: 8,
                                      offset: Offset(0, 1.5),
                                    ),
                                  ]
                                : null,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _SettingsTheme.sectionHeading('Automatické zapínání', top: 16),
            _SettingsTheme.switchCard(
              autofocus: true,
              icon: CupertinoIcons.captions_bubble,
              title: 'Auto CZ/SK u cizojazyčného audia',
              value: s.autoSubtitlesForeign,
              onChanged: (v) => save(
                s.copyWith(autoSubtitlesForeign: v, subtitleMode: v ? 0 : 2),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              icon: CupertinoIcons.star,
              title: 'Preferovat české titulky před SK',
              value: s.preferCzSubs,
              onChanged: (v) => save(s.copyWith(preferCzSubs: v)),
            ),
            _SettingsTheme.sectionHeading('Vzhled a výška titulků', top: 16),
            _SettingsTheme.card(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Výška od spodního okraje',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  TvPillButton(
                    label: '-10 px',
                    active: false,
                    onTap: () => save(
                      s.copyWith(
                        subBottomOffset: (effOffset - 10).clamp(10.0, 140.0),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${effOffset.round()} px',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 12),
                  TvPillButton(
                    label: '+10 px',
                    active: false,
                    onTap: () => save(
                      s.copyWith(
                        subBottomOffset: (effOffset + 10).clamp(10.0, 140.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.pickerCard(
              title: 'Velikost písma',
              valueText: _subSizeOptions[s.subFontSizePreset] ?? 'Střední',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Velikost písma',
                currentValue: s.subFontSizePreset,
                options: _subSizeOptions,
                onSelected: (v) => save(s.copyWith(subFontSizePreset: v)),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.pickerCard(
              title: 'Barva písma',
              valueText: _subColorOptions[s.subColorPreset] ?? 'Bílá',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Barva písma',
                currentValue: s.subColorPreset,
                options: _subColorOptions,
                onSelected: (v) => save(s.copyWith(subColorPreset: v)),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.pickerCard(
              title: 'Styl písma',
              valueText: _subFontOptions[s.subFontPreset] ?? 'Moderní Sans',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Styl písma',
                currentValue: s.subFontPreset,
                options: _subFontOptions,
                onSelected: (v) => save(s.copyWith(subFontPreset: v)),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.pickerCard(
              title: 'Pozadí titulků',
              valueText: _subBgOptions[s.subBgPreset] ?? 'Stín bez pozadí',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Pozadí titulků',
                currentValue: s.subBgPreset,
                options: _subBgOptions,
                onSelected: (v) => save(s.copyWith(subBgPreset: v)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QualitySourcesSettingsPage extends StatelessWidget {
  const QualitySourcesSettingsPage({super.key});
  static const Map<int, String> _qualityOptions = {
    0: 'Automaticky',
    1: '4K UHD',
    2: '1080p Full HD',
    3: '720p',
  };

  @override
  Widget build(BuildContext context) {
    final appState = AppStateScope.of(context);
    final s = appState.settings;
    Future<void> save(AppSettings next) =>
        appState.updateSettings(next, reloadHome: false);

    return _SettingsTheme.scaffold(
      context: context,
      title: 'Kvalita videa',
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            NetflixTheme.tvOverscanH,
            6,
            NetflixTheme.tvOverscanH,
            28,
          ),
          children: [
            _SettingsTheme.sectionHeading('Streamy a filtry', top: 4),
            _SettingsTheme.pickerCard(
              autofocus: true,
              icon: CupertinoIcons.film,
              title: 'Preferovaná kvalita videa',
              valueText: _qualityOptions[s.preferredQuality] ?? 'Automaticky',
              onTap: () => _SettingsTheme.showPickerSheet<int>(
                context,
                title: 'Preferovaná kvalita videa',
                currentValue: s.preferredQuality,
                options: _qualityOptions,
                onSelected: (v) => save(s.copyWith(preferredQuality: v)),
              ),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              title: 'Upřednostnit soubory po datu VOD',
              value: s.prioritizePostVod,
              onChanged: (v) => save(s.copyWith(prioritizePostVod: v)),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              title: 'Skrýt Dolby Vision (DoVi)',
              value: s.filterDovi,
              onChanged: (v) => save(s.copyWith(filterDovi: v)),
            ),
            const SizedBox(height: 8),
            _SettingsTheme.switchCard(
              title: 'Skrýt HDR streamy',
              value: s.filterHdr,
              onChanged: (v) => save(s.copyWith(filterHdr: v)),
            ),
          ],
        ),
      ),
    );
  }
}
