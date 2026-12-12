import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/species.dart';
import '../../core/services/species_photo_service.dart';
import '../../core/theme/sonar_palette.dart';
import 'fish_art.dart';

/// Real photo of a species (bundled asset → Wikimedia Commons), with the
/// vector illustration as placeholder and offline fallback.
class SpeciesPhotoView extends StatelessWidget {
  const SpeciesPhotoView({
    super.key,
    required this.species,
    required this.width,
    required this.height,
    this.radius = 14,
    this.showCredit = false,
    this.glow,
  });

  final Species species;
  final double width;
  final double height;
  final double radius;
  final bool showCredit;
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final service = context.read<SpeciesPhotoService>();
    final lang = Localizations.localeOf(context).languageCode;
    final p = context.palette;
    final art = Center(child: FishArt(shape: species.shape, glow: glow, height: height * 0.6));
    // Decode pictures at the size they are shown: far less memory and work
    // than decoding full photos for small list thumbnails.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodeWidth = (width.isFinite ? width * dpr : 1080).round().clamp(64, 1440).toInt();
    final bundled = service.bundledCredit(species.id);

    Widget online() {
      return FutureBuilder<SpeciesPhoto?>(
        future: service.photoFor(species, lang),
        initialData: service.cached(species, lang),
        builder: (context, snap) {
          final photo = snap.data;
          if (photo == null) return art;
          return Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: photo.imageUrl,
                httpHeaders: const {'User-Agent': SpeciesPhotoService.userAgent},
                fit: BoxFit.cover,
                memCacheWidth: decodeWidth,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (_, __) => art,
                errorWidget: (_, __, ___) => art,
              ),
              if (showCredit) Positioned(left: 0, right: 0, bottom: 0, child: PhotoCredit(photo: photo)),
            ],
          );
        },
      );
    }

    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(color: p.backgroundDeep),
          child: bundled == null
              ? online()
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/species/${species.id}.jpg',
                      fit: BoxFit.cover,
                      cacheWidth: decodeWidth,
                      gaplessPlayback: true,
                      errorBuilder: (context, _, __) => online(),
                    ),
                    if (showCredit) Positioned(left: 0, right: 0, bottom: 0, child: PhotoCredit(photo: bundled)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// "Photo: author · licence" bar, linking to the Commons file page.
class PhotoCredit extends StatelessWidget {
  const PhotoCredit({super.key, required this.photo});

  final SpeciesPhoto photo;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final author = photo.author ?? 'Wikimedia Commons';
    final license = photo.license ?? 'CC';
    return GestureDetector(
      onTap: photo.filePageUrl == null
          ? null
          : () => launchUrl(Uri.parse(photo.filePageUrl!), mode: LaunchMode.externalApplication),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xAA000000)],
          ),
        ),
        child: Text(
          '📷 ${l.t(P.photoCredit, {'author': author, 'license': license})}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 10, shadows: [Shadow(blurRadius: 4)]),
        ),
      ),
    );
  }
}

/// Localized Wikipedia description of the species, with its source link.
class SpeciesAbout extends StatelessWidget {
  const SpeciesAbout({super.key, required this.species});

  final Species species;

  @override
  Widget build(BuildContext context) {
    final service = context.read<SpeciesPhotoService>();
    final lang = Localizations.localeOf(context).languageCode;
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return FutureBuilder<SpeciesPhoto?>(
      future: service.photoFor(species, lang),
      builder: (context, snap) {
        final extract = snap.data?.extract;
        if (extract == null || extract.trim().isEmpty) return const SizedBox.shrink();
        final article = snap.data?.articleUrl;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Text(l.t(P.aboutFish), style: textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(extract, style: textTheme.bodyMedium),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: article == null ? null : () => launchUrl(Uri.parse(article), mode: LaunchMode.externalApplication),
              child: Text(l.t(P.wikiSource), style: textTheme.bodySmall?.copyWith(color: p.accent)),
            ),
          ],
        );
      },
    );
  }
}
