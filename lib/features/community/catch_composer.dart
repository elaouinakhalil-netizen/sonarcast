import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/data/encyclopedia_data.dart';
import '../../core/engine/lunar_engine.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/community.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/services/location_service.dart';
import '../../core/services/spot_conditions_service.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/glass_card.dart';
import 'community_controller.dart';
import 'community_widgets.dart';

/// Asks for a display name once, with the community rules.
Future<bool> ensureDisplayName(BuildContext context) async {
  final c = context.read<CommunityController>();
  if (c.hasName) return true;
  final l = context.l10n;
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t(P.displayName)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            maxLength: 30,
            decoration: InputDecoration(hintText: l.t(P.displayNameHint)),
          ),
          Text(l.t(P.communityRules), style: Theme.of(ctx).textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t(M.cancel))),
        FilledButton(
          onPressed: () {
            if (controller.text.trim().isNotEmpty) Navigator.pop(ctx, true);
          },
          child: Text(l.t(P.continueBtn)),
        ),
      ],
    ),
  );
  final name = controller.text;
  controller.dispose();
  if (ok == true) {
    await c.setDisplayName(name);
    return true;
  }
  return false;
}

class CatchComposerScreen extends StatefulWidget {
  const CatchComposerScreen({super.key});

  @override
  State<CatchComposerScreen> createState() => _CatchComposerScreenState();
}

class _CatchComposerScreenState extends State<CatchComposerScreen> {
  final _picker = ImagePicker();
  final _otherSpecies = TextEditingController();
  final _weight = TextEditingController();
  final _length = TextEditingController();
  final _bait = TextEditingController();
  final _tackle = TextEditingController();
  final _caption = TextEditingController();
  final _spot = TextEditingController();
  Uint8List? _photo;
  String? _speciesId;
  CatchConditions? _conditions;
  bool _logging = true;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _logConditions();
  }

  Future<void> _logConditions() async {
    final location = context.read<LocationService>();
    final service = context.read<SpotConditionsService>();
    final moon = LunarEngine.illumination(DateTime.now().toUtc());
    var conditions = CatchConditions(moonPhase: moon.phase, moonIllumination: moon.fraction);
    try {
      final loc = await location.current();
      if (loc.ok) {
        final placeFuture = location.placeFor(loc.latitude!, loc.longitude!);
        final snap = await service.fetch(loc.latitude!, loc.longitude!, WaterType.saltwater);
        final c = snap.conditions;
        conditions = CatchConditions(
          airTemp: c.airTemp,
          waterTemp: c.waterTemp,
          windSpeed: c.windSpeed,
          windDirection: c.windDirection,
          pressure: c.pressure,
          pressureTrend: c.pressureTrend3h,
          waveHeight: c.waveHeight,
          tideHeight: snap.tideNow,
          tideRising: snap.tideRate == null ? null : snap.tideRate! >= 0,
          moonPhase: moon.phase,
          moonIllumination: moon.fraction,
        );
        final place = await placeFuture;
        if (_spot.text.isEmpty && place?.locality != null) _spot.text = place!.locality!;
      }
    } catch (_) {
      // Keep moon-only conditions.
    }
    if (!mounted) return;
    setState(() {
      _conditions = conditions;
      _logging = false;
    });
  }

  Future<void> _pick(ImageSource source) async {
    final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 82);
    if (file == null) return;
    final raw = await file.readAsBytes();
    final bytes = await compute(_stripMetadata, raw);
    if (mounted) setState(() => _photo = bytes);
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '.').trim());

  Future<void> _post() async {
    final l = context.l10n;
    final community = context.read<CommunityController>();
    final metric = context.read<SettingsController>().formatter.isMetric;
    if (!await ensureDisplayName(context)) return;
    setState(() => _posting = true);
    final species = _speciesId == null ? null : speciesLibrary.where((s) => s.id == _speciesId).firstOrNull;
    final weight = _num(_weight);
    final length = _num(_length);
    final draft = CatchDraft(
      conditions: _conditions ?? const CatchConditions(),
      speciesId: species?.id,
      speciesName: species?.name ?? (_otherSpecies.text.trim().isEmpty ? null : _otherSpecies.text.trim()),
      weightKg: weight == null ? null : (metric ? weight : weight * 0.453592),
      lengthCm: length == null ? null : (metric ? length : length * 2.54),
      bait: _bait.text.trim().isEmpty ? null : _bait.text.trim(),
      tackle: _tackle.text.trim().isEmpty ? null : _tackle.text.trim(),
      caption: _caption.text.trim().isEmpty ? null : _caption.text.trim(),
      spotName: _spot.text.trim().isEmpty ? null : _spot.text.trim(),
    );
    try {
      await community.postCatch(draft, photo: _photo);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _posting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.t(P.postFailed))));
    }
  }

  @override
  void dispose() {
    for (final c in [_otherSpecies, _weight, _length, _bait, _tackle, _caption, _spot]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final units = context.watch<SettingsController>().formatter;

    InputDecoration deco(String label, {String? hint, String? suffix}) => InputDecoration(
          labelText: label,
          hintText: hint,
          suffixText: suffix,
          filled: true,
          fillColor: p.glassFill,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t(P.newCatch)),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: _posting ? null : _post,
              child: _posting
                  ? SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.onAccent))
                  : Text(l.t(P.post)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          GestureDetector(
            onTap: () => _pick(ImageSource.gallery),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: p.glassFill,
                  border: Border.all(color: p.glassBorder),
                ),
                child: _photo != null
                    ? Image.memory(_photo!, fit: BoxFit.cover)
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_rounded, size: 40, color: p.accent),
                          const SizedBox(height: 8),
                          Text(l.t(P.addPhoto), style: textTheme.titleSmall),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_rounded),
                  label: Text(l.t(P.takePhoto)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_rounded),
                  label: Text(l.t(P.choosePhoto)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            value: _speciesId,
            isExpanded: true,
            decoration: deco(l.t(P.speciesField)),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(l.t(P.otherSpecies))),
              for (final s in speciesLibrary) DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
            ],
            onChanged: (v) => setState(() => _speciesId = v),
          ),
          if (_speciesId == null) ...[
            const SizedBox(height: 10),
            TextField(controller: _otherSpecies, decoration: deco(l.t(P.speciesField), hint: l.t(P.otherSpeciesHint))),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _weight,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: deco(l.t(P.weight), suffix: units.isMetric ? 'kg' : 'lb'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _length,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: deco(l.t(P.length), suffix: units.isMetric ? 'cm' : 'in'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(controller: _bait, decoration: deco(l.t(P.baitUsed))),
          const SizedBox(height: 10),
          TextField(controller: _tackle, decoration: deco(l.t(P.tackleSetup), hint: l.t(P.tackleHint))),
          const SizedBox(height: 10),
          TextField(controller: _spot, decoration: deco(l.t(P.spotLabel), hint: l.t(P.spotPrivacyHint))),
          const SizedBox(height: 10),
          TextField(controller: _caption, maxLines: 3, maxLength: 500, decoration: deco(l.t(P.caption), hint: l.t(P.captionHint))),
          const SizedBox(height: 6),
          GlassCard(
            glowColor: p.accent,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.sensors_rounded, color: p.sonar, size: 18),
                    const SizedBox(width: 8),
                    Text(l.t(P.loggedConditions), style: textTheme.titleSmall),
                  ],
                ),
                const SizedBox(height: 8),
                if (_logging)
                  Row(
                    children: [
                      SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                      const SizedBox(width: 8),
                      Text(l.t(P.logging), style: textTheme.bodySmall),
                    ],
                  )
                else
                  ConditionsStrip(conditions: _conditions ?? const CatchConditions(), units: units),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TopicComposerScreen extends StatefulWidget {
  const TopicComposerScreen({super.key});

  @override
  State<TopicComposerScreen> createState() => _TopicComposerScreenState();
}

class _TopicComposerScreenState extends State<TopicComposerScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _posting = false;

  Future<void> _post() async {
    final l = context.l10n;
    final community = context.read<CommunityController>();
    if (_title.text.trim().isEmpty) return;
    if (!await ensureDisplayName(context)) return;
    setState(() => _posting = true);
    try {
      await community.postTopic(_title.text, _body.text);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _posting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.t(P.postFailed))));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t(P.newTopic)),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(onPressed: _posting ? null : _post, child: Text(l.t(P.post))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            maxLength: 120,
            decoration: InputDecoration(labelText: l.t(P.topicTitle), border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _body,
            maxLines: 8,
            maxLength: 2000,
            decoration: InputDecoration(labelText: l.t(P.topicBody), border: const OutlineInputBorder()),
          ),
          Text(l.t(P.communityRules), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Re-encodes the photo without EXIF metadata, so GPS coordinates hidden in
/// the file never reach the community (the spot stays secret).
Uint8List _stripMetadata(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    final upright = img.bakeOrientation(decoded);
    upright.exif = img.ExifData();
    return Uint8List.fromList(img.encodeJpg(upright, quality: 82));
  } catch (_) {
    return bytes;
  }
}
