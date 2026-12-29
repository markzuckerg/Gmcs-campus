import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v6_models.dart';
import '../services/campus_utilities_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Anonymous Notes & PYQ Vault + 75% Attendance Calculator
/// ----------------------------------------------------------------------------
class NotesVaultScreen extends StatefulWidget {
  const NotesVaultScreen({
    super.key,
    required this.myUid,
    required this.myFakeName,
  });

  final String myUid;
  final String myFakeName;

  @override
  State<NotesVaultScreen> createState() => _NotesVaultScreenState();
}

class _NotesVaultScreenState extends State<NotesVaultScreen> {
  final CampusUtilitiesService _service = CampusUtilitiesService();
  String _subject = 'All';
  bool _pyqOnly = false;
  Set<String> _bookmarks = const {};
  Set<String> _upvotedIds = const {};
  StreamSubscription<Set<String>>? _upvoteSub;

  @override
  void initState() {
    super.initState();
    _loadBookmarks();
    _upvoteSub = _service.watchMyUpvotedNoteIds().listen((ids) {
      if (mounted) setState(() => _upvotedIds = ids);
    });
  }

  @override
  void dispose() {
    _upvoteSub?.cancel();
    super.dispose();
  }

  Future<void> _loadBookmarks() async {
    final ids = await _service.loadBookmarkedNoteIds();
    if (mounted) setState(() => _bookmarks = ids);
  }

  void _openPublishSheet() {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String subject = CampusUtilitiesService.mbbsSubjects.first;
    String prof = CampusUtilitiesService.profYears.first;
    bool isPyq = true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Drop Notes or Viva PYQ', style: display(22)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(subject),
                        initialValue: subject,
                        dropdownColor: C.surfaceElevated,
                        style: body(14, color: C.fg),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: C.surface2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: CampusUtilitiesService.mbbsSubjects
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => subject = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(prof),
                        initialValue: prof,
                        dropdownColor: C.surfaceElevated,
                        style: body(14, color: C.fg),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: C.surface2,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: CampusUtilitiesService.profYears
                            .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setModal(() => prof = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: C.brass,
                  title: Text('Tag as Viva / Previous-Year Question (PYQ)',
                      style: body(14, color: C.fg),),
                  value: isPyq,
                  onChanged: (v) => setModal(() => isPyq = v),
                ),
                TextField(
                  controller: titleCtrl,
                  style: body(15, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'Title (e.g. Brachial Plexus 5-Mark Diagram Key)',
                    hintStyle: body(13, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 4,
                  style: body(14, color: C.fg),
                  decoration: InputDecoration(
                    hintText: 'Paste key points, high-yield mnemonics, or examiner viva traps...',
                    hintStyle: body(13, color: C.muted),
                    filled: true,
                    fillColor: C.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: C.brass,
                      foregroundColor: C.brassInk,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      if (titleCtrl.text.trim().length < 6 ||
                          bodyCtrl.text.trim().length < 25) {
                        return;
                      }
                      await _service.publishNoteDrop(
                        subject: subject,
                        profYear: prof,
                        title: titleCtrl.text.trim(),
                        contentSummary: bodyCtrl.text.trim(),
                        uploaderName: widget.myFakeName,
                        isPyq: isPyq,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Publish to Vault'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      bodyCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ['All', ...CampusUtilitiesService.mbbsSubjects];
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('Notes & PYQ Vault', style: display(24)),
        actions: [
          TextButton.icon(
            onPressed: _openPublishSheet,
            icon: Icon(Icons.upload_file_outlined, color: C.brass, size: 18),
            label: Text('Drop', style: body(14, color: C.brass)),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              itemCount: subjects.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final s = subjects[idx];
                final active = s == _subject;
                return ChoiceChip(
                  label: Text(s),
                  selected: active,
                  selectedColor: C.brass,
                  backgroundColor: C.surface,
                  labelStyle: body(12, color: active ? C.brassInk : C.fg),
                  onSelected: (_) => setState(() => _subject = s),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Viva & PYQs Only'),
                  selected: _pyqOnly,
                  selectedColor: C.brassSoft,
                  checkmarkColor: C.brass,
                  labelStyle: body(12, color: _pyqOnly ? C.brass : C.muted),
                  onSelected: (v) => setState(() => _pyqOnly = v),
                ),
                const Spacer(),
                Text('${_bookmarks.length} bookmarked',
                    style: body(12, color: C.muted),),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<CampusNoteDrop>>(
              stream: _service.watchNotes(
                subjectFilter: _subject,
                pyqOnly: _pyqOnly,
              ),
              builder: (context, snap) {
                final notes = snap.data ?? const [];
                if (notes.isEmpty) {
                  return Center(
                    child: Text(
                      'No notes dropped for $_subject yet. Be the first!',
                      style: body(14, color: C.muted),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                  itemCount: notes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, idx) {
                    final n = notes[idx];
                    final upvoted = _upvotedIds.contains(n.id) || n.isUpvotedBy(widget.myUid);
                    final saved = _bookmarks.contains(n.id);
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: n.isPyq ? C.brass.withValues(alpha: 0.5) : C.line,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text('${n.subject} • ${n.profYear}',
                                  style: body(11, color: C.brass),),
                              const Spacer(),
                              if (n.isPyq)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: C.brassSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text('PYQ', style: body(10, color: C.brass)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(n.title, style: display(20)),
                          const SizedBox(height: 6),
                          Text(n.contentSummary, style: body(14, color: C.muted)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  _service.toggleNoteUpvote(n);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: upvoted ? C.brassSoft : C.surface2,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.arrow_upward_rounded,
                                        size: 16,
                                        color: upvoted ? C.brass : C.muted,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${n.upvotes}',
                                        style: body(
                                          12,
                                          color: upvoted ? C.brass : C.fg,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              IconButton(
                                icon: Icon(
                                  saved ? Icons.bookmark : Icons.bookmark_border,
                                  color: saved ? C.brass : C.muted,
                                  size: 20,
                                ),
                                onPressed: () async {
                                  final next =
                                      await _service.toggleNoteBookmark(n.id);
                                  if (mounted) setState(() => _bookmarks = next);
                                },
                              ),
                              const Spacer(),
                              Text('by ${n.uploaderName}',
                                  style: body(12, color: C.muted),),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Private On-Device 75% Attendance & Bunk Calculator Screen.
class AttendanceCalculatorScreen extends StatefulWidget {
  const AttendanceCalculatorScreen({super.key});

  @override
  State<AttendanceCalculatorScreen> createState() =>
      _AttendanceCalculatorScreenState();
}

class _AttendanceCalculatorScreenState
    extends State<AttendanceCalculatorScreen> {
  final CampusUtilitiesService _service = CampusUtilitiesService();
  List<SubjectAttendance> _subjects = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _service.loadAttendanceSubjects();
    if (mounted) setState(() => _subjects = list);
  }

  Future<void> _persist(List<SubjectAttendance> next) async {
    setState(() => _subjects = next);
    await _service.saveAttendanceSubjects(next);
  }

  void _markClass(int index, {required bool present}) {
    HapticFeedback.selectionClick();
    final cur = _subjects[index];
    final updated = cur.copyWith(
      attended: cur.attended + (present ? 1 : 0),
      totalHeld: cur.totalHeld + 1,
    );
    final next = List<SubjectAttendance>.from(_subjects)..[index] = updated;
    _persist(next);
  }

  void _openAddSubjectDialog() {
    final nameCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surfaceElevated,
        title: Text('Add Subject', style: display(22)),
        content: TextField(
          controller: nameCtrl,
          style: body(15, color: C.fg),
          decoration: InputDecoration(
            hintText: 'e.g. Pathology Practical',
            hintStyle: body(13, color: C.muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final n = nameCtrl.text.trim();
              if (n.isNotEmpty) {
                final next = List<SubjectAttendance>.from(_subjects)
                  ..add(SubjectAttendance(
                    id: 'sub_${DateTime.now().millisecondsSinceEpoch}',
                    subjectName: n,
                    attended: 0,
                    totalHeld: 0,
                  ),);
                _persist(next);
              }
              Navigator.of(ctx).pop();
            },
            child: Text('Add', style: body(14, color: C.brass)),
          ),
        ],
      ),
    ).whenComplete(nameCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        backgroundColor: C.bg,
        elevation: 0,
        title: Text('75% Bunk Calculator', style: display(24)),
        actions: [
          IconButton(
            onPressed: _openAddSubjectDialog,
            icon: Icon(Icons.add_circle_outline, color: C.brass),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        itemCount: _subjects.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, idx) {
          final s = _subjects[idx];
          final safe = s.isSafe;
          final accent = safe ? C.online : C.danger;
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(s.subjectName, style: display(20))),
                    Text(
                      '${s.currentPercent.toStringAsFixed(1)}%',
                      style: display(22, color: accent),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${s.attended} / ${s.totalHeld} classes attended • '
                  '${safe ? "Can safely bunk ${s.safeBunksAvailable} next" : "Attend next ${s.classesNeededToRecover} in a row"}',
                  style: body(13, color: C.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: C.online,
                          side: BorderSide(color: C.online),
                        ),
                        onPressed: () => _markClass(idx, present: true),
                        child: const Text('+ Attended'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: C.danger,
                          side: BorderSide(color: C.danger),
                        ),
                        onPressed: () => _markClass(idx, present: false),
                        child: const Text('+ Bunked'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
