import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';
import 'entitlement_controller.dart';
import 'paywall_screen.dart';

Future<void> showPaywall(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const PaywallScreen()),
    );

/// Shows [child] to Premium users; others see a blurred preview with an unlock button.
class PremiumGate extends StatelessWidget {
  const PremiumGate({super.key, required this.child, required this.feature, this.minHeight = 120});

  final Widget child;
  final String feature;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final premium = context.watch<EntitlementController>().isPremium;
    if (premium) return child;
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Stack(
        children: [
          IgnorePointer(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
              child: Opacity(opacity: 0.55, child: child),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.alert.withValues(alpha: 0.18),
                        border: Border.all(color: p.alert),
                        boxShadow: [BoxShadow(color: p.alert.withValues(alpha: 0.5), blurRadius: 16)],
                      ),
                      child: Icon(Icons.lock_rounded, color: p.alert),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.t(P.lockedFeature, {'feature': feature}),
                      textAlign: TextAlign.center,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: () => showPaywall(context),
                      style: FilledButton.styleFrom(backgroundColor: p.alert, foregroundColor: Colors.black),
                      icon: const Icon(Icons.workspace_premium_rounded),
                      label: Text(l.t(P.unlockPremium)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
