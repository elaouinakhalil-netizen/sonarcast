import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/localization/locale_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/units.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/section_header.dart';
import '../community/catch_composer.dart';
import '../community/community_controller.dart';
import '../premium/entitlement_controller.dart';
import '../premium/paywall_screen.dart';
import '../premium/premium_gate.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../map/spots_controller.dart';
import 'legal_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final settings = context.watch<SettingsController>();
    final localeCtrl = context.watch<LocaleController>();
    final textTheme = Theme.of(context).textTheme;

    final detectedName = localeCtrl.detectedCountryName ?? localeCtrl.detectedCountryCode ?? '—';
    final detectedLanguage = AppLocalizations.nativeNames[localeCtrl.detectedLocale.languageCode] ?? 'English';

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t(S.settings)),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          SectionHeader(title: l.t(P.premiumSection)),
          const _PremiumCard(),
          SectionHeader(title: l.t(P.accountSection)),
          const _AccountCard(),
          SectionHeader(title: l.t(S.appearance)),
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_rounded), label: Text(l.t(S.themeDark))),
                  ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.wb_sunny_rounded), label: Text(l.t(S.themeLight))),
                  ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto_rounded), label: Text(l.t(S.themeSystem))),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (selection) => settings.setThemeMode(selection.first),
              ),
            ),
          ),
          SectionHeader(title: l.t(F.background)),
          const _BackgroundCard(),
          SectionHeader(title: l.t(S.language)),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _ChoiceTile(
                  title: l.t(S.languageAuto),
                  subtitle: '${l.t(S.languageAutoDetail, {'country': detectedName})} → $detectedLanguage',
                  leading: Icon(Icons.gps_fixed_rounded, color: p.accent),
                  selected: localeCtrl.isAutomatic,
                  onTap: () => localeCtrl.setOverride(null),
                ),
                Divider(height: 1, color: p.glassBorder),
                for (final code in AppLocalizations.supportedLanguageCodes)
                  _ChoiceTile(
                    title: AppLocalizations.nativeNames[code]!,
                    subtitle: code == 'ar' ? 'RTL' : null,
                    leading: SizedBox(
                      width: 24,
                      child: Text(code.toUpperCase(), style: textTheme.labelSmall?.copyWith(color: p.textSecondary)),
                    ),
                    selected: !localeCtrl.isAutomatic && localeCtrl.locale.languageCode == code,
                    onTap: () => localeCtrl.setOverride(Locale(code)),
                  ),
              ],
            ),
          ),
          if (localeCtrl.isInArabCountry)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GlassCard(
                glowColor: p.accent,
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.translate_rounded, color: p.accent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(l.t(S.arabRuleNote), style: textTheme.bodySmall)),
                  ],
                ),
              ),
            ),
          SectionHeader(title: l.t(P.communityTitle)),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              leading: Icon(Icons.badge_rounded, color: p.accent),
              title: Text(l.t(P.displayName)),
              subtitle: Text(
                context.watch<CommunityController>().hasName ? context.watch<CommunityController>().displayName : l.t(P.displayNameHint),
              ),
              trailing: const Icon(Icons.edit_rounded),
              onTap: () async {
                final community = context.read<CommunityController>();
                final previous = community.displayName;
                await community.setDisplayName('');
                if (!context.mounted) return;
                final ok = await ensureDisplayName(context);
                if (!ok) await community.setDisplayName(previous);
              },
            ),
          ),
          SectionHeader(title: l.t(S.units)),
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _ChoiceTile(
                  title: l.t(S.unitsMetric),
                  leading: Icon(Icons.straighten_rounded, color: p.accent),
                  selected: settings.units == UnitSystem.metric,
                  onTap: () => settings.setUnits(UnitSystem.metric),
                ),
                Divider(height: 1, color: p.glassBorder),
                _ChoiceTile(
                  title: l.t(S.unitsImperial),
                  leading: Icon(Icons.square_foot_rounded, color: p.accent),
                  selected: settings.units == UnitSystem.imperial,
                  onTap: () => settings.setUnits(UnitSystem.imperial),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.leading,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Widget leading;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListTile(
      onTap: onTap,
      leading: leading,
      title: Text(title, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: selected
            ? Icon(Icons.check_circle_rounded, key: const ValueKey('on'), color: p.accent)
            : Icon(Icons.circle_outlined, key: const ValueKey('off'), color: p.textSecondary.withValues(alpha: 0.5)),
      ),
    );
  }
}

class _PremiumCard extends StatelessWidget {
  const _PremiumCard();

  @override
  Widget build(BuildContext context) {
    final ent = context.watch<EntitlementController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      glowColor: ent.isPremium ? p.sonar : p.alert,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded, color: ent.isPremium ? p.sonar : p.alert),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ent.isPremium
                      ? (ent.isLifetime ? l.t(P.premiumLifetimeActive) : l.t(P.premiumActive))
                      : l.t(P.premiumTitle),
                  style: textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!ent.isPremium)
                FilledButton.icon(
                  onPressed: () => showPaywall(context),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(l.t(P.unlockPremium)),
                ),
              OutlinedButton(
                onPressed: ent.busy
                    ? null
                    : () async {
                        final ok = await ent.restore();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ok ? l.t(P.restoreDone) : l.t(P.restoreNone))),
                          );
                        }
                      },
                child: Text(l.t(P.restore)),
              ),
              if (ent.isPremium && !ent.isLifetime)
                TextButton(
                  onPressed: () => launchUrl(manageSubscriptionsUri(ent.status.managementUrl), mode: LaunchMode.externalApplication),
                  child: Text(l.t(P.manageSub)),
                ),
              if (kDebugMode)
                TextButton(
                  onPressed: ent.toggleDebugPremium,
                  child: Text('${l.t(P.debugUnlock)} (${ent.debugOverride ? 'ON' : 'OFF'})'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  bool _deleting = false;

  Future<void> _deleteEverything() async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t(P.deleteData)),
        content: Text('${l.t(P.deleteDataBody)}\n\n${l.t(P.deleteDataConfirm)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t(M.cancel))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t(P.deletePost)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _deleting = true);
    final community = context.read<CommunityController>();
    final spots = context.read<SpotsController>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await community.deleteAccount();
      await spots.clearPersonalData();
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      messenger.showSnackBar(SnackBar(content: Text(l.t(P.deleteDataDone))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.t(S.loadError))));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.privacy_tip_outlined, color: p.accent),
            title: Text(l.t(P.privacyPolicy)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => openLegal(context, LegalDoc.privacy),
          ),
          ListTile(
            leading: Icon(Icons.description_outlined, color: p.accent),
            title: Text(l.t(P.termsOfUse)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => openLegal(context, LegalDoc.terms),
          ),
          ListTile(
            leading: Icon(Icons.health_and_safety_outlined, color: p.alert),
            title: Text(l.t(P.safetyRules)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => SafetyNotice.show(context),
          ),
          ListTile(
            leading: _deleting
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.delete_forever_rounded, color: Colors.red.shade400),
            title: Text(_deleting ? l.t(P.deleting) : l.t(P.deleteData), style: TextStyle(color: Colors.red.shade400)),
            onTap: _deleting ? null : _deleteEverything,
          ),
        ],
      ),
    );
  }
}


/// Choose what is behind the main screens: the fishing photo, your own photo
/// (picked from the gallery and copied into the app), or nothing.
class _BackgroundCard extends StatelessWidget {
  const _BackgroundCard();

  Future<void> _pickOwn(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (file == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final target = File('${dir.path}/background_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(file.path).copy(target.path);
    final old = settings.customBackgroundPath;
    await settings.setBackground(BackgroundChoice.custom, path: target.path);
    if (old != null && old != target.path) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final settings = context.watch<SettingsController>();
    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<BackgroundChoice>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: BackgroundChoice.photo, icon: const Icon(Icons.phishing_rounded), label: Text(l.t(F.bgPhoto))),
            ButtonSegment(value: BackgroundChoice.custom, icon: const Icon(Icons.photo_library_rounded), label: Text(l.t(F.bgMine))),
            ButtonSegment(value: BackgroundChoice.none, icon: const Icon(Icons.hide_image_outlined), label: Text(l.t(F.bgNone))),
          ],
          selected: {settings.background},
          onSelectionChanged: (selection) {
            final choice = selection.first;
            if (choice == BackgroundChoice.custom) {
              _pickOwn(context);
            } else {
              settings.setBackground(choice);
            }
          },
        ),
      ),
    );
  }
}
