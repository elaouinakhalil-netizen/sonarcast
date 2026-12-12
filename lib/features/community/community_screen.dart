import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/community.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_sheet.dart';
import '../../shared/widgets/skeleton.dart';
import 'catch_composer.dart';
import 'community_controller.dart';
import 'community_widgets.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _tab = 0;

  Future<void> _compose() async {
    if (!await ensureDisplayName(context)) return;
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _tab == 0 ? const CatchComposerScreen() : const TopicComposerScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CommunityController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _compose,
          icon: Icon(_tab == 0 ? Icons.add_a_photo_rounded : Icons.edit_note_rounded),
          label: Text(_tab == 0 ? l.t(P.newCatch) : l.t(P.newTopic)),
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.transparent, Colors.transparent],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: p.accent,
              onRefresh: c.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Text(l.t(P.communityTitle), style: textTheme.headlineSmall),
                  const SizedBox(height: 10),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 0, icon: const Icon(Icons.photo_library_rounded), label: Text(l.t(P.feedTab))),
                      ButtonSegment(value: 1, icon: const Icon(Icons.forum_rounded), label: Text(l.t(P.forumTab))),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                  if (!c.isShared)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: GlassCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(Icons.cloud_off_rounded, color: p.alert, size: 18),
                            const SizedBox(width: 10),
                            Expanded(child: Text(l.t(P.localModeBanner), style: textTheme.bodySmall)),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (c.loading && c.catches.isEmpty && c.topics.isEmpty)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Skeleton.feed())
                  else if (c.hasError && c.catches.isEmpty && c.topics.isEmpty)
                    Center(
                      child: Column(
                        children: [
                          Text(l.t(S.loadError), textAlign: TextAlign.center),
                          TextButton(onPressed: c.refresh, child: Text(l.t(S.retry))),
                        ],
                      ),
                    )
                  else if (_tab == 0)
                    ..._feed(context, c)
                  else
                    ..._forum(context, c),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _feed(BuildContext context, CommunityController c) {
    final l = context.l10n;
    if (c.catches.isEmpty) {
      return [_Empty(icon: Icons.phishing_rounded, text: l.t(P.emptyFeed))];
    }
    return [for (final post in c.catches) _CatchCard(post: post)];
  }

  List<Widget> _forum(BuildContext context, CommunityController c) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    if (c.topics.isEmpty) {
      return [_Empty(icon: Icons.forum_rounded, text: l.t(P.emptyForum))];
    }
    return [
      for (final t in c.topics)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GlassCard(
            onTap: () => _openThread(context, parentId: t.id, title: t.title, body: t.body, authorId: t.authorId, kind: 'topic'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuthorAvatar(name: t.authorName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title, style: textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(t.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        '${t.authorName.isEmpty ? l.t(P.anonymous) : t.authorName} · ${timeAgo(context, t.createdAt)} · ${l.t(P.replies, {'n': '${t.replyCount}'})}',
                        style: textTheme.bodySmall?.copyWith(fontSize: 11, color: p.accent),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(icon, size: 56, color: p.accent.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _CatchCard extends StatelessWidget {
  const _CatchCard({required this.post});

  final CatchPost post;

  @override
  Widget build(BuildContext context) {
    final c = context.read<CommunityController>();
    final units = context.watch<SettingsController>().formatter;
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final mine = c.isMine(post.authorId);

    final facts = <String>[
      if (post.weightKg != null) units.isMetric ? '${post.weightKg!.toStringAsFixed(1)} kg' : '${(post.weightKg! / 0.453592).toStringAsFixed(1)} lb',
      if (post.lengthCm != null) units.isMetric ? '${post.lengthCm!.round()} cm' : '${(post.lengthCm! / 2.54).round()} in',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 8),
              child: Row(
                children: [
                  AuthorAvatar(name: post.authorName),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(post.authorName.isEmpty ? l.t(P.anonymous) : post.authorName, style: textTheme.titleSmall),
                        Text(
                          [timeAgo(context, post.createdAt), if (post.spotName != null) l.t(P.atSpot, {'spot': post.spotName!})].join(' · '),
                          style: textTheme.bodySmall?.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  _PostMenu(
                    mine: mine,
                    onDelete: () => c.deleteCatch(post.id),
                    onReport: () => c.report(post.id, 'catch'),
                    onBlock: () => c.block(post.authorId),
                  ),
                ],
              ),
            ),
            AspectRatio(aspectRatio: 4 / 3, child: CatchPhoto(post: post)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          post.speciesName ?? l.t(P.otherSpecies),
                          style: textTheme.titleMedium?.copyWith(color: p.sonar),
                        ),
                      ),
                      if (facts.isNotEmpty) Text(facts.join(' · '), style: textTheme.titleSmall),
                    ],
                  ),
                  if (post.bait != null) _row(context, Icons.phishing_rounded, '${l.t(P.baitUsed)}: ${post.bait}'),
                  if (post.tackle != null) _row(context, Icons.construction_rounded, '${l.t(P.tackleSetup)}: ${post.tackle}'),
                  if (post.caption != null) ...[
                    const SizedBox(height: 6),
                    Text(post.caption!, style: textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 8),
                  ConditionsStrip(conditions: post.conditions, units: units),
                ],
              ),
            ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => c.toggleLike(post),
                  icon: Icon(post.likedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: post.likedByMe ? p.danger : p.textSecondary),
                  label: Text('${post.likeCount}'),
                ),
                TextButton.icon(
                  onPressed: () => _openThread(context, parentId: post.id, title: post.speciesName ?? l.t(P.comments), authorId: post.authorId, kind: 'catch'),
                  icon: Icon(Icons.mode_comment_outlined, color: p.textSecondary),
                  label: Text('${post.commentCount}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: context.palette.accent),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      );
}

class _PostMenu extends StatelessWidget {
  const _PostMenu({required this.mine, required this.onDelete, required this.onReport, required this.onBlock});

  final bool mine;
  final VoidCallback onDelete;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    void snack(String t) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating));
    return PopupMenuButton<int>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) {
        switch (v) {
          case 0:
            onDelete();
          case 1:
            onReport();
            snack(l.t(P.reportDone));
          case 2:
            onBlock();
            snack(l.t(P.blockDone));
        }
      },
      itemBuilder: (_) => [
        if (mine) PopupMenuItem(value: 0, child: Text(l.t(P.deletePost))),
        if (!mine) PopupMenuItem(value: 1, child: Text(l.t(P.report))),
        if (!mine) PopupMenuItem(value: 2, child: Text(l.t(P.blockUser))),
      ],
    );
  }
}

/// Comments under a catch, or replies under a forum topic.
Future<void> _openThread(
  BuildContext context, {
  required String parentId,
  required String title,
  required String authorId,
  required String kind,
  String? body,
}) {
  return showGlassSheet(
    context,
    title: title,
    builder: (ctx) => _Thread(parentId: parentId, body: body, authorId: authorId, kind: kind),
  );
}

class _Thread extends StatefulWidget {
  const _Thread({required this.parentId, required this.authorId, required this.kind, this.body});

  final String parentId;
  final String authorId;
  final String kind;
  final String? body;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  final _input = TextEditingController();
  late Future<List<CommunityComment>> _future = context.read<CommunityController>().comments(widget.parentId);
  bool _sending = false;

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (!await ensureDisplayName(context)) return;
    if (!mounted) return;
    final c = context.read<CommunityController>();
    setState(() => _sending = true);
    try {
      await c.addComment(widget.parentId, text);
      _input.clear();
      setState(() => _future = c.comments(widget.parentId));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CommunityController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final mine = c.isMine(widget.authorId);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.body != null && widget.body!.isNotEmpty) ...[
            Text(widget.body!, style: textTheme.bodyMedium),
            const SizedBox(height: 8),
          ],
          if (widget.kind == 'topic')
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _PostMenu(
                mine: mine,
                onDelete: () {
                  c.deleteTopic(widget.parentId);
                  Navigator.of(context).pop();
                },
                onReport: () {
                  c.report(widget.parentId, 'topic');
                  Navigator.of(context).pop();
                },
                onBlock: () {
                  c.block(widget.authorId);
                  Navigator.of(context).pop();
                },
              ),
            ),
          Text(l.t(P.comments), style: textTheme.titleSmall),
          const SizedBox(height: 8),
          FutureBuilder<List<CommunityComment>>(
            future: _future,
            builder: (context, snap) {
              if (!snap.hasData) {
                return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Skeleton.lines());
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('—', style: textTheme.bodySmall),
                );
              }
              return Column(
                children: [
                  for (final cm in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AuthorAvatar(name: cm.authorName, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${cm.authorName.isEmpty ? l.t(P.anonymous) : cm.authorName} · ${timeAgo(context, cm.createdAt)}',
                                  style: textTheme.labelSmall?.copyWith(color: p.accent),
                                ),
                                Text(cm.body, style: textTheme.bodyMedium),
                              ],
                            ),
                          ),
                          if (!c.isMine(cm.authorId))
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: l.t(P.report),
                              onPressed: () {
                                c.report(cm.id, 'comment');
                                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.t(P.reportDone))));
                              },
                              icon: Icon(Icons.flag_outlined, size: 16, color: p.textSecondary),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    hintText: l.t(P.writeComment),
                    counterText: '',
                    filled: true,
                    fillColor: p.glassFill,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                tooltip: l.t(P.send),
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
