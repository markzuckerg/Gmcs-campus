import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../models/models.dart';
import 'campus_widgets.dart';

/// Interactive campus poll card with animated vote percentage bars.
class CampusPollCard extends StatelessWidget {
  const CampusPollCard({
    super.key,
    required this.poll,
    required this.myVoteIndex,
    required this.onVote,
    this.isOwner = false,
    this.onDelete,
  });

  final CampusPoll poll;
  final int? myVoteIndex;
  final void Function(int optionIndex) onVote;
  final bool isOwner;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final voted = myVoteIndex != null;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: C.brass.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'POLL · ${poll.createdByName.toUpperCase()} · ${prettyTime(poll.createdAt)}',
                  style: label(),
                ),
              ),
              if (isOwner && onDelete != null)
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: C.danger,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(poll.question, style: display(19)),
          const SizedBox(height: 12),
          for (var i = 0; i < poll.options.length; i++) ...[
            _PollOptionTile(
              text: poll.options[i],
              count: i < poll.counts.length ? poll.counts[i] : 0,
              totalVotes: poll.totalVotes,
              selected: myVoteIndex == i,
              showResults: voted,
              onTap: voted
                  ? null
                  : () {
                      unawaited(HapticFeedback.lightImpact());
                      onVote(i);
                    },
            ),
            if (i + 1 < poll.options.length) const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
          Text(
            poll.totalVotes == 1
                ? '1 vote'
                : '${poll.totalVotes} votes${voted ? '' : ' · Tap an option to vote'}',
            style: body(12, color: C.muted),
          ),
        ],
      ),
    );
  }
}

class _PollOptionTile extends StatelessWidget {
  const _PollOptionTile({
    required this.text,
    required this.count,
    required this.totalVotes,
    required this.selected,
    required this.showResults,
    required this.onTap,
  });

  final String text;
  final int count;
  final int totalVotes;
  final bool selected;
  final bool showResults;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pct = totalVotes > 0 ? (count / totalVotes) : 0.0;
    final pctLabel = '${(pct * 100).round()}%';
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: C.surface2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? C.brass : C.line),
          ),
          child: Stack(
            children: [
              if (showResults)
                AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                  widthFactor: pct.clamp(0.0, 1.0),
                  heightFactor: 1.0,
                  alignment: Alignment.centerLeft,
                  child: Container(
                    color: selected
                        ? C.brass.withValues(alpha: 0.35)
                        : C.fg.withValues(alpha: 0.08),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: body(
                          14.5,
                          color: selected ? C.brass : C.fg,
                          weight: selected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (showResults)
                      Text(
                        pctLabel,
                        style: body(
                          13,
                          color: selected ? C.brass : C.muted,
                          weight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal sheet to launch a new 2–4 option campus poll.
Future<void> showCreatePollSheet(
  BuildContext context, {
  required Future<String?> Function(String question, List<String> options)
      onCreate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    barrierColor: C.scrim,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _CreatePollSheet(onCreate: onCreate),
  );
}

class _CreatePollSheet extends StatefulWidget {
  const _CreatePollSheet({required this.onCreate});
  final Future<String?> Function(String question, List<String> options) onCreate;

  @override
  State<_CreatePollSheet> createState() => _CreatePollSheetState();
}

class _CreatePollSheetState extends State<_CreatePollSheet> {
  final TextEditingController _question = TextEditingController();
  final List<TextEditingController> _opts = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  bool _busy = false;
  String _error = '';

  @override
  void dispose() {
    _question.dispose();
    for (final c in _opts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final options = _opts.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
    final err = await widget.onCreate(_question.text, options);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PhoneFrame(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          14 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Drop a campus poll', style: display(24)),
                const SizedBox(height: 12),
                TextField(
                  controller: _question,
                  maxLength: 140,
                  style: body(16),
                  decoration: const InputDecoration(
                    hintText: 'Ask something spicy…',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < _opts.length; i++) ...[
                  TextField(
                    controller: _opts[i],
                    maxLength: 48,
                    style: body(15),
                    decoration: InputDecoration(
                      hintText: i < 2
                          ? 'Option ${i + 1}'
                          : 'Option ${i + 1} (optional)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error, style: body(14, color: C.danger)),
                  ),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Posting…' : 'Launch poll'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
