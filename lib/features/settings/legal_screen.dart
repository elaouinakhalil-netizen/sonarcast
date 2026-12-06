import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';

/// Publisher details used in the Privacy Policy and Terms of Use.
/// Set them at build time, e.g.
///   --dart-define=PUBLISHER_NAME="Atlas Fishing Apps SARL"
///   --dart-define=SUPPORT_EMAIL=support@yourdomain.com
///   --dart-define=GOVERNING_LAW="Morocco"
///   --dart-define=PRIVACY_URL=https://you.github.io/sonarcast/privacy.html
///   --dart-define=TERMS_URL=https://you.github.io/sonarcast/terms.html
abstract final class LegalConfig {
  static const publisher = String.fromEnvironment('PUBLISHER_NAME', defaultValue: 'the SonarCast publisher');
  static const supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: 'the support address shown on our App Store / Google Play page',
  );
  static const governingLaw = String.fromEnvironment(
    'GOVERNING_LAW',
    defaultValue: 'the country where the publisher is established',
  );
  static const lastUpdated = '6 December 2026';
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL');
  static const termsUrl = String.fromEnvironment('TERMS_URL');
}

enum LegalDoc { privacy, terms }

/// Opens the hosted page when a URL is configured, otherwise the copy bundled in the app.
Future<void> openLegal(BuildContext context, LegalDoc doc) async {
  final url = doc == LegalDoc.privacy ? LegalConfig.privacyUrl : LegalConfig.termsUrl;
  if (url.isNotEmpty && await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalScreen(doc: doc)));
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  Future<String> _load() async {
    final raw = await rootBundle.loadString(doc == LegalDoc.privacy ? 'assets/legal/privacy.md' : 'assets/legal/terms.md');
    return raw
        .replaceAll('{COMPANY}', LegalConfig.publisher)
        .replaceAll('{SUPPORT_EMAIL}', LegalConfig.supportEmail)
        .replaceAll('{GOVERNING_LAW}', LegalConfig.governingLaw)
        .replaceAll('{DATE}', LegalConfig.lastUpdated);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t(doc == LegalDoc.privacy ? P.privacyPolicy : P.termsOfUse)),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: FutureBuilder<String>(
        future: _load(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          return Directionality(
            textDirection: TextDirection.ltr, // the binding text is English
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
              children: _MarkdownLite.render(context, snap.data!),
            ),
          );
        },
      ),
    );
  }
}

/// Enough Markdown for the legal pages: headings, bullets, tables, bold and links.
abstract final class _MarkdownLite {
  static String _clean(String s) => s
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)]+)\)'), (m) => '${m[1]} (${m[2]})')
      .replaceAll('**', '')
      .replaceAllMapped(RegExp(r'(?<![\w@.])_([^_]+)_(?![\w@.])'), (m) => m[1]!);

  static List<Widget> render(BuildContext context, String md) {
    final t = Theme.of(context).textTheme;
    final out = <Widget>[];
    for (final raw in md.split('\n')) {
      final line = raw.trimRight();
      if (line.isEmpty) continue;
      if (line.startsWith('# ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(_clean(line.substring(2)), style: t.headlineSmall)));
      } else if (line.startsWith('## ')) {
        out.add(Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: Text(_clean(line.substring(3)), style: t.titleMedium)));
      } else if (line.startsWith('|')) {
        if (RegExp(r'^\|[\s\-|]+\|$').hasMatch(line)) continue;
        final cells = line.split('|').map((c) => _clean(c.trim())).where((c) => c.isNotEmpty).toList();
        out.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(cells.join('  ·  '), style: t.bodySmall),
        ));
      } else if (line.startsWith('- ')) {
        out.add(Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('•  '),
            Expanded(child: Text(_clean(line.substring(2)), style: t.bodyMedium)),
          ]),
        ));
      } else {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_clean(line), style: t.bodyMedium)));
      }
    }
    return out;
  }
}

/// First-launch safety & fishing-rules notice (shown once, then from Settings).
abstract final class SafetyNotice {
  static const _key = 'safety.accepted.v1';

  static Future<void> showIfNeeded(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_key) ?? false) return;
    if (!context.mounted) return;
    await show(context, requireAccept: true);
    await prefs.setBool(_key, true);
  }

  static Future<void> show(BuildContext context, {bool requireAccept = false}) {
    final l = context.l10n;
    final p = context.palette;
    return showDialog<void>(
      context: context,
      barrierDismissible: !requireAccept,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.health_and_safety_rounded, color: p.alert, size: 36),
        title: Text(l.t(P.safetyTitle)),
        content: SingleChildScrollView(child: Text(l.t(P.safetyBody))),
        actions: [
          TextButton(onPressed: () => openLegal(ctx, LegalDoc.terms), child: Text(l.t(P.termsOfUse))),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(l.t(P.safetyAccept))),
        ],
      ),
    );
  }
}
