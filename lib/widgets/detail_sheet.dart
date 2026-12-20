import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/detail_screen.dart';
import 'stream_sheet.dart';

Future<void> showTitleDetailModal(
  BuildContext context,
  String mediaType,
  int tmdbId, {
  MediaItem? fallback,
  String? heroTag,
}) {
  if (tmdbId <= 0 && fallback != null) {
    return showStreamPickerSheet(context, PlayContext.fromMediaItem(fallback));
  }

  // Plynulý přechod celé stránky (FadeTransition 180 ms) bez rozbité Hero animace
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, __, ___) => DetailScreen(
        mediaType: mediaType,
        tmdbId: tmdbId,
        fallback: fallback,
      ),
      transitionsBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
          child: child,
        );
      },
    ),
  );
}