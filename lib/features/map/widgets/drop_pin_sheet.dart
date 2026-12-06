import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/fishing_spot.dart';
import '../../../core/services/spot_conditions_service.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/geo.dart';
import '../../../shared/widgets/glass_sheet.dart';
import '../spot_labels.dart';
import '../spots_controller.dart';
import 'live_panel.dart';

/// Opens the "drop a pin" form for [latitude]/[longitude].
/// Resolves to the saved spot, or null if cancelled.
Future<FishingSpot?> showDropPinSheet(BuildContext context, {required double latitude, required double longitude}) async {
  FishingSpot? saved;
  await showGlassSheet(
    context,
    title: context.l10n.t(M.dropPinTitle),
    builder: (ctx) => _DropPinForm(
      latitude: latitude,
      longitude: longitude,
      onSaved: (spot) => saved = spot,
    ),
  );
  return saved;
}

class _DropPinForm extends StatefulWidget {
  const _DropPinForm({required this.latitude, required this.longitude, required this.onSaved});

  final double latitude;
  final double longitude;
  final ValueChanged<FishingSpot> onSaved;

  @override
  State<_DropPinForm> createState() => _DropPinFormState();
}

class _DropPinFormState extends State<_DropPinForm> {
  final _name = TextEditingController();
  final _notes = TextEditingController();
  WaterType _water = WaterType.saltwater;
  WaterEnvironment _environment = WaterEnvironment.sea;
  TerrainType _terrain = TerrainType.mixed;
  SpotVisibility _visibility = SpotVisibility.private;
  bool _userPickedWater = false;
  bool _saving = false;
  String? _nameError;
  late Future<SpotSnapshot> _live;

  @override
  void initState() {
    super.initState();
    _fetch();
    // Suggest freshwater automatically when the ocean model has no data here.
    _live.then((snap) {
      if (!mounted || _userPickedWater || snap.conditions.hasMarine) return;
      _setWater(WaterType.freshwater, byUser: false);
    }).catchError((_) {});
  }

  void _fetch() {
    _live = context.read<SpotsController>().snapshot(widget.latitude, widget.longitude, _water);
  }

  void _setWater(WaterType water, {required bool byUser}) {
    if (water == _water) return;
    setState(() {
      _water = water;
      _userPickedWater = _userPickedWater || byUser;
      _environment = water == WaterType.saltwater ? WaterEnvironment.sea : WaterEnvironment.lake;
      _fetch();
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = l.t(M.nameRequired));
      return;
    }
    setState(() => _saving = true);
    final spot = await context.read<SpotsController>().addSpot(
          name: _name.text,
          latitude: widget.latitude,
          longitude: widget.longitude,
          environment: _environment,
          terrain: _terrain,
          visibility: _visibility,
          notes: _notes.text,
        );
    widget.onSaved(spot);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final units = context.watch<SettingsController>().formatter;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    InputDecoration deco(String label, String hint, {String? error}) => InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          filled: true,
          fillColor: p.glassFill,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.glassBorder)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.glassBorder)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.accent, width: 1.6)),
        );

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(text, style: textTheme.titleSmall),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.place_rounded, size: 16, color: p.alert),
              const SizedBox(width: 6),
              Expanded(
                child: Text(Geo.formatCoordinates(widget.latitude, widget.longitude), style: textTheme.bodySmall),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 60,
            decoration: deco(l.t(M.spotName), l.t(M.spotNameHint), error: _nameError),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          label(l.t(M.waterType)),
          SegmentedButton<WaterType>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: WaterType.saltwater, icon: const Icon(Icons.waves_rounded), label: Text(l.t(M.saltwater))),
              ButtonSegment(value: WaterType.freshwater, icon: const Icon(Icons.water_drop_rounded), label: Text(l.t(M.freshwater))),
            ],
            selected: {_water},
            onSelectionChanged: (s) => _setWater(s.first, byUser: true),
          ),
          label(l.t(M.environment)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final env in WaterEnvironment.forWater(_water))
                ChoiceChip(
                  avatar: Icon(environmentIcon(env), size: 16),
                  label: Text(l.t(environmentLabel(env))),
                  selected: _environment == env,
                  onSelected: (_) => setState(() => _environment = env),
                  selectedColor: waterColor(p, _water).withValues(alpha: 0.25),
                ),
            ],
          ),
          label(l.t(M.terrain)),
          for (final t in TerrainType.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _terrain = t),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: _terrain == t ? terrainColor(p, t).withValues(alpha: 0.14) : p.glassFill,
                    border: Border.all(color: _terrain == t ? terrainColor(p, t) : p.glassBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(terrainIcon(t), color: terrainColor(p, t), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.t(terrainLabel(t)), style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                            if (_terrain == t) ...[
                              const SizedBox(height: 4),
                              Text(l.t(terrainTip(t)), style: textTheme.bodySmall),
                            ],
                          ],
                        ),
                      ),
                      if (_terrain == t) Icon(Icons.check_circle_rounded, color: terrainColor(p, t), size: 20),
                    ],
                  ),
                ),
              ),
            ),
          label(l.t(M.visibility)),
          Row(
            children: [
              for (final v in SpotVisibility.values) ...[
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _visibility = v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: _visibility == v ? (v == SpotVisibility.private ? p.alert : p.uv).withValues(alpha: 0.14) : p.glassFill,
                        border: Border.all(
                          color: _visibility == v ? (v == SpotVisibility.private ? p.alert : p.uv) : p.glassBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            v == SpotVisibility.private ? Icons.lock_rounded : Icons.public_rounded,
                            color: v == SpotVisibility.private ? p.alert : p.uv,
                            size: 20,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            l.t(v == SpotVisibility.private ? M.private : M.public),
                            style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            l.t(v == SpotVisibility.private ? M.privateBody : M.publicBody),
                            style: textTheme.bodySmall?.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (v == SpotVisibility.private) const SizedBox(width: 8),
              ],
            ],
          ),
          if (_visibility == SpotVisibility.public)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l.t(M.publicNote), style: textTheme.bodySmall?.copyWith(fontSize: 11)),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _notes,
            maxLines: 2,
            maxLength: 280,
            decoration: deco(l.t(M.notes), l.t(M.notesHint)),
          ),
          const SizedBox(height: 4),
          LivePanel(future: _live, waterType: _water, units: units),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: Text(l.t(M.cancel)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  icon: _saving
                      ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent))
                      : const Icon(Icons.add_location_alt_rounded),
                  label: Text(l.t(M.saveSpot)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
