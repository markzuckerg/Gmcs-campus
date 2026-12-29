import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'campus_widgets.dart';

/// Opens a stylized dark-mode Confession Share Card preview and exports it
/// as a high-DPI PNG straight to Instagram Stories / WhatsApp Status.
Future<void> showConfessionShareSheet(BuildContext context, Post post) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    barrierColor: C.scrim,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ConfessionShareSheet(post: post),
  );
}

class _ConfessionShareSheet extends StatefulWidget {
  const _ConfessionShareSheet({required this.post});
  final Post post;

  @override
  State<_ConfessionShareSheet> createState() => _ConfessionShareSheetState();
}

class _ConfessionShareSheetState extends State<_ConfessionShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _exporting = false;

  Future<void> _exportAndShare() async {
    setState(() => _exporting = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final name = 'gmcs_confession_${widget.post.id}.png';
      await Share.shareXFiles(
        [
          XFile.fromData(
            bytes,
            mimeType: 'image/png',
            name: name,
          ),
        ],
        text: 'Spotted on GMCS CAMPUS',
      );
    } catch (_) {
      if (mounted) showSnack(context, 'Could not export share card.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tag = ConfessionTag.byId(widget.post.tag);
    return PhoneFrame(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [C.desk, C.surface, C.surface2],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: C.brass.withValues(alpha: 0.6),
                      width: 1.4,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('GMCS CAMPUS · CONFESSION', style: label()),
                          const Spacer(),
                          if (widget.post.tag != 'all')
                            Text(
                              '${tag.emoji} ${tag.label}',
                              style: body(12, color: C.muted),
                            ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        '“${widget.post.text}”',
                        style: display(21, height: 1.35),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            '🔥 ${widget.post.relateCount} related · ${widget.post.replyCount} replies',
                            style: body(12.5, color: C.brass),
                          ),
                          const Spacer(),
                          Text(
                            'nameless on campus',
                            style: body(11.5, color: C.muted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _exporting ? null : _exportAndShare,
                child: Text(
                  _exporting ? 'Rendering card…' : 'Share to Story / Status',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
