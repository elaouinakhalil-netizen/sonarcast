import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';

/// Credit of the default background photo (Wikimedia Commons, CC BY-SA 3.0).
const kDefaultBackgroundCredit = 'Photo: Lsuff · CC BY-SA 3.0 · Wikimedia Commons';
const kDefaultBackgroundAsset = 'assets/images/hero/background.jpg';

/// The photo behind the main screens: an angler fighting a fish at sea by
/// default, or the user's own photo. A soft dark (or light) veil on top keeps
/// every text and card easy to read.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final decodeWidth = (size.width * MediaQuery.devicePixelRatioOf(context)).round().clamp(480, 1440).toInt();

    final plain = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.background, p.backgroundDeep],
        ),
      ),
    );

    final Widget? photo = switch (settings.background) {
      BackgroundChoice.none => null,
      BackgroundChoice.custom when settings.customBackgroundPath != null => Image.file(
          File(settings.customBackgroundPath!),
          fit: BoxFit.cover,
          cacheWidth: decodeWidth,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => plain,
        ),
      _ => Image.asset(
          kDefaultBackgroundAsset,
          fit: BoxFit.cover,
          alignment: const Alignment(0.2, 0),
          cacheWidth: decodeWidth,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => plain,
        ),
    };
    if (photo == null) return plain;

    final veil = dark ? p.backgroundDeep : p.background;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: p.backgroundDeep),
        photo,
        // Photo clearly visible at the top, calmer behind the content below.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.32, 0.62, 1],
              colors: [
                veil.withValues(alpha: dark ? 0.30 : 0.20),
                veil.withValues(alpha: dark ? 0.55 : 0.55),
                veil.withValues(alpha: dark ? 0.82 : 0.82),
                veil.withValues(alpha: 0.94),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
