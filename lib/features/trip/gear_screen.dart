import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/section_header.dart';
import 'gear_controller.dart';

P categoryLabel(GearCategory c) => switch (c) {
      GearCategory.tackle => P.catTackle,
      GearCategory.bait => P.catBait,
      GearCategory.safety => P.catSafety,
      GearCategory.clothing => P.catClothing,
      GearCategory.other => P.catOther,
    };

IconData categoryIcon(GearCategory c) => switch (c) {
      GearCategory.tackle => Icons.phishing_rounded,
      GearCategory.bait => Icons.set_meal_rounded,
      GearCategory.safety => Icons.health_and_safety_rounded,
      GearCategory.clothing => Icons.checkroom_rounded,
      GearCategory.other => Icons.inventory_2_rounded,
    };

class GearScreen extends StatefulWidget {
  const GearScreen({super.key});

  @override
  State<GearScreen> createState() => _GearScreenState();
}

class _GearScreenState extends State<GearScreen> {
  final _input = TextEditingController();
  GearCategory _category = GearCategory.tackle;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add() {
    context.read<GearController>().addCustom(_input.text, _category);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final gear = context.watch<GearController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final total = gear.items.length;
    final packed = gear.packedCount;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t(P.gearTitle)),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          PopupMenuButton<int>(
            onSelected: (v) => v == 0 ? gear.uncheckAll() : gear.restoreDefaults(),
            itemBuilder: (_) => [
              PopupMenuItem(value: 0, child: Text(l.t(P.resetChecklist))),
              PopupMenuItem(value: 1, child: Text(l.t(P.restoreDefaults))),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: GlassCard(
              glowColor: packed == total && total > 0 ? p.sonar : null,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t(P.packed, {'a': '$packed', 'b': '$total'}), style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : packed / total,
                      minHeight: 8,
                      color: packed == total ? p.sonar : p.accent,
                      backgroundColor: p.glassBorder,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                for (final entry in gear.grouped.entries) ...[
                  SectionHeader(title: l.t(categoryLabel(entry.key))),
                  GlassCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (final item in entry.value)
                          Dismissible(
                            key: ValueKey(item.id),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => gear.remove(item.id),
                            background: Container(
                              alignment: AlignmentDirectional.centerEnd,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              color: p.danger.withValues(alpha: 0.3),
                              child: Icon(Icons.delete_outline_rounded, color: p.danger),
                            ),
                            child: CheckboxListTile(
                              value: item.checked,
                              onChanged: (_) => gear.toggle(item.id),
                              activeColor: p.sonar,
                              checkColor: Colors.black,
                              secondary: Icon(categoryIcon(item.category), color: item.checked ? p.sonar : p.textSecondary),
                              title: Text(
                                item.label(l),
                                style: TextStyle(
                                  decoration: item.checked ? TextDecoration.lineThrough : null,
                                  color: item.checked ? p.textSecondary : p.textPrimary,
                                ),
                              ),
                              subtitle: item.suggested
                                  ? Text('★ ${l.t(P.suggested)}', style: textTheme.bodySmall?.copyWith(color: p.alert))
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                children: [
                  PopupMenuButton<GearCategory>(
                    initialValue: _category,
                    onSelected: (c) => setState(() => _category = c),
                    itemBuilder: (_) => [
                      for (final c in GearCategory.values)
                        PopupMenuItem(
                          value: c,
                          child: Row(children: [Icon(categoryIcon(c), size: 18), const SizedBox(width: 8), Text(l.t(categoryLabel(c)))]),
                        ),
                    ],
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.glassFill, border: Border.all(color: p.glassBorder)),
                      child: Icon(categoryIcon(_category), color: p.accent),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      onSubmitted: (_) => _add(),
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: l.t(P.addItemHint),
                        filled: true,
                        fillColor: p.glassFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: p.glassBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: p.glassBorder)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: _add, tooltip: l.t(P.addItem), icon: const Icon(Icons.add_rounded)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
