import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../settings/legal_screen.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/purchase_service.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/glass_card.dart';
import '../home/widgets/hero_banner.dart';
import 'entitlement_controller.dart';

/// "≈ €2.08 / month" for a yearly price, in the store's currency.
String monthlyEquivalent(PlanOffer offer, String locale) {
  try {
    final f = NumberFormat.simpleCurrency(locale: locale, name: offer.currencyCode);
    return f.format(offer.price / 12);
  } catch (_) {
    return '';
  }
}

String storeName() {
  if (kIsWeb) return 'store';
  return Platform.isAndroid ? 'Google Play' : 'Apple ID';
}

Uri manageSubscriptionsUri(String? fromRevenueCat) {
  if (fromRevenueCat != null && fromRevenueCat.isNotEmpty) return Uri.parse(fromRevenueCat);
  if (!kIsWeb && Platform.isAndroid) return Uri.parse('https://play.google.com/store/account/subscriptions');
  return Uri.parse('https://apps.apple.com/account/subscriptions');
}

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  PlanKind _selected = PlanKind.yearly;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<EntitlementController>().loadOffers());
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _buy(PlanOffer offer) async {
    final l = context.l10n;
    final ent = context.read<EntitlementController>();
    final outcome = await ent.purchase(offer);
    if (!mounted) return;
    switch (outcome) {
      case PurchaseOutcome.success:
        _snack(l.t(P.purchaseSuccess));
        Navigator.of(context).pop();
      case PurchaseOutcome.cancelled:
        break;
      case PurchaseOutcome.pending:
        _snack(l.t(P.purchasePending));
      case PurchaseOutcome.failed:
        _snack(l.t(P.purchaseError));
    }
  }

  Future<void> _restore() async {
    final l = context.l10n;
    final ok = await context.read<EntitlementController>().restore();
    if (!mounted) return;
    _snack(ok ? l.t(P.restoreDone) : l.t(P.restoreNone));
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ent = context.watch<EntitlementController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final offers = ent.offers;
    PlanOffer? offer(PlanKind k) {
      for (final o in offers) {
        if (o.kind == k) return o;
      }
      return null;
    }

    final yearly = offer(PlanKind.yearly);
    final lifetime = offer(PlanKind.lifetime);
    final chosen = _selected == PlanKind.yearly ? yearly : lifetime;
    final trial = yearly?.trialDays;

    final features = <(IconData, P)>[
      (Icons.travel_explore_rounded, P.featAtlas),
      (Icons.radar, P.featSonar),
      (Icons.bolt_rounded, P.featSolunar),
      (Icons.waves_rounded, P.featForecast),
      (Icons.add_location_alt_rounded, P.featSpots),
      (Icons.sensors_rounded, P.featLive),
      (Icons.menu_book_rounded, P.featRigging),
    ];

    String ctaLabel() {
      if (_selected == PlanKind.lifetime) return l.t(P.buyLifetime);
      return trial != null ? l.t(P.startTrial) : l.t(P.continueBtn);
    }

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: AnimatedHeroScene()),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.32, 0.55],
                  colors: [Colors.black.withValues(alpha: 0.2), p.background.withValues(alpha: 0.85), p.background],
                ),
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 70),
                Icon(Icons.workspace_premium_rounded, size: 44, color: p.alert),
                const SizedBox(height: 8),
                Text(l.t(P.premiumTitle), textAlign: TextAlign.center, style: textTheme.headlineMedium),
                Text(l.t(P.premiumSubtitle), textAlign: TextAlign.center, style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
                const SizedBox(height: 18),
                for (final (icon, key) in features)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Icon(icon, color: p.accent, size: 20),
                        const SizedBox(width: 12),
                        Expanded(child: Text(l.t(key), style: textTheme.bodyLarge)),
                        Icon(Icons.check_rounded, color: p.sonar, size: 18),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                const _CompareTable(),
                const SizedBox(height: 18),
                if (ent.isPremium)
                  GlassCard(
                    glowColor: p.sonar,
                    child: Row(
                      children: [
                        Icon(Icons.verified_rounded, color: p.sonar),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ent.isLifetime ? l.t(P.premiumLifetimeActive) : l.t(P.premiumActive),
                            style: textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (ent.loadingOffers)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else if (offers.isEmpty)
                  GlassCard(
                    child: Row(
                      children: [
                        Icon(Icons.storefront_rounded, color: p.alert),
                        const SizedBox(width: 10),
                        Expanded(child: Text(l.t(P.storeUnavailable), style: textTheme.bodyMedium)),
                      ],
                    ),
                  )
                else ...[
                  if (yearly != null)
                    _PlanCard(
                      selected: _selected == PlanKind.yearly,
                      title: l.t(P.yearly),
                      price: l.t(P.perYear, {'price': yearly.priceString}),
                      sub: () {
                        final m = monthlyEquivalent(yearly, Localizations.localeOf(context).toLanguageTag());
                        return m.isEmpty ? null : l.t(P.perMonth, {'price': m});
                      }(),
                      badge: trial != null ? l.t(P.freeTrialBadge, {'n': '$trial'}) : l.t(P.bestValue),
                      onTap: () => setState(() => _selected = PlanKind.yearly),
                    ),
                  const SizedBox(height: 10),
                  if (lifetime != null)
                    _PlanCard(
                      selected: _selected == PlanKind.lifetime,
                      title: l.t(P.lifetime),
                      price: l.t(P.oneTime, {'price': lifetime.priceString}),
                      onTap: () => setState(() => _selected = PlanKind.lifetime),
                    ),
                  if (_selected == PlanKind.yearly && yearly != null && trial != null) ...[
                    const SizedBox(height: 14),
                    _TrialTimeline(days: trial, price: yearly.priceString),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: chosen == null || ent.busy ? null : () => _buy(chosen),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      textStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    child: ent.busy
                        ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onAccent))
                        : Text(ctaLabel()),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _selected == PlanKind.yearly && yearly != null
                        ? (trial != null
                            ? l.t(P.trialTerms, {'n': '$trial', 'price': yearly.priceString, 'store': storeName()})
                            : l.t(P.renewTerms, {'price': yearly.priceString, 'store': storeName()}))
                        : l.t(P.lifetimeTerms),
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  children: [
                    TextButton(onPressed: ent.busy ? null : _restore, child: Text(l.t(P.restore))),
                    TextButton(
                      onPressed: () => launchUrl(
                        manageSubscriptionsUri(ent.status.managementUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(l.t(P.manageSub)),
                    ),
                    TextButton(
                      onPressed: () => openLegal(context, LegalDoc.terms),
                      child: Text(l.t(P.terms)),
                    ),
                    TextButton(
                      onPressed: () => openLegal(context, LegalDoc.privacy),
                      child: Text(l.t(P.privacy)),
                    ),
                  ],
                ),
                if (kDebugMode)
                  TextButton.icon(
                    onPressed: ent.toggleDebugPremium,
                    icon: const Icon(Icons.bug_report_rounded),
                    label: Text('${l.t(P.debugUnlock)} (${ent.debugOverride ? 'ON' : 'OFF'})'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.selected, required this.title, required this.price, required this.onTap, this.badge, this.sub});

  final bool selected;
  final String title;
  final String price;
  final String? badge;
  final String? sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: selected ? p.accent.withValues(alpha: 0.14) : p.glassFill,
          border: Border.all(color: selected ? p.accent : p.glassBorder, width: selected ? 2 : 1),
          boxShadow: selected ? [BoxShadow(color: p.accent.withValues(alpha: 0.35), blurRadius: 20, spreadRadius: -4)] : null,
        ),
        child: Row(
          children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? p.accent : p.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleMedium),
                  Text(price, style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
                  if (sub != null) Text(sub!, style: textTheme.bodySmall?.copyWith(color: p.sonar, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            if (badge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: p.alert, borderRadius: BorderRadius.circular(12)),
                child: Text(badge!, style: textTheme.labelSmall?.copyWith(color: Colors.black, fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Free vs Premium side by side, so the value of the upgrade is concrete.
class _CompareTable extends StatelessWidget {
  const _CompareTable();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final rows = <(String, String, String)>[
      (l.t(P.rowSpots), l.t(P.rowSpotsFree, {'n': '${EntitlementController.freeAtlasSpots}'}), l.t(P.rowSpotsPrem)),
      (l.t(P.rowLive), l.t(P.rowLiveFree, {'n': '${EntitlementController.freeLiveSpots}'}), l.t(P.unlimited)),
      (l.t(P.rowCustom), '${EntitlementController.freeCustomSpots}', l.t(P.unlimited)),
      (l.t(P.rowSonar), '—', '✓'),
    ];
    Widget cell(String text, {Color? color, bool bold = false, TextAlign align = TextAlign.center}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Text(text, textAlign: align, style: t.bodySmall?.copyWith(color: color, fontWeight: bold ? FontWeight.w800 : null)),
        );
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(2.2), 1: FlexColumnWidth(1.2), 2: FlexColumnWidth(1.2)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [
            const SizedBox.shrink(),
            cell(l.t(P.compareFree), color: p.textSecondary, bold: true),
            cell(l.t(P.comparePremium), color: p.alert, bold: true),
          ]),
          for (final (label, free, prem) in rows)
            TableRow(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.glassBorder))),
              children: [
                cell(label, align: TextAlign.start),
                cell(free, color: p.textSecondary),
                cell(prem, color: p.sonar, bold: true),
              ],
            ),
        ],
      ),
    );
  }
}

/// Honest trial timeline: what happens today, and when billing starts.
class _TrialTimeline extends StatelessWidget {
  const _TrialTimeline({required this.days, required this.price});

  final int days;
  final String price;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final steps = <(IconData, Color, String)>[
      (Icons.lock_open_rounded, p.sonar, l.t(P.trialToday)),
      (Icons.notifications_active_rounded, p.accent, l.t(P.trialCancel, {'store': storeName()})),
      (Icons.event_available_rounded, p.alert, l.t(P.trialBill, {'n': '$days', 'price': price})),
    ];
    return Column(
      children: [
        for (final (i, (icon, color, text)) in steps.indexed)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(children: [
                Icon(icon, size: 20, color: color),
                if (i < steps.length - 1) Container(width: 2, height: 18, color: p.glassBorder),
              ]),
              const SizedBox(width: 10),
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 1), child: Text(text, style: t.bodySmall))),
            ],
          ),
      ],
    );
  }
}
