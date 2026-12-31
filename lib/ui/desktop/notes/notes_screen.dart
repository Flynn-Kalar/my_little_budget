import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../../data/database.dart';
import '../../../data/providers.dart';
import '../../../features/notes/checklist.dart';
import '../../../features/notes/note_amount_goal.dart';
import '../../shared/note_amount_goal.dart';
import '../../../features/notes/note_alarm.dart';
import '../../../features/notes/note_format.dart';
import '../../../features/notes/rich_note.dart';
import '../../../features/notes/reminder_store.dart';
import '../../../features/notes/note_schedule.dart';
import 'package:my_little_budget/features/notes/providers.dart';
import '../../shared/rich_note_editor.dart';
import '../../shared/note_editing_session.dart';
import '../../../shell/layout_policy.dart';
import '../../shared/bulk_manage_button.dart';
import '../../shared/inline_order_editor.dart';

part 'note_dialog.dart';

enum _NoteFilter { all, inProgress, completed }

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key, this.openNoteId, this.openRequest});

  final int? openNoteId;
  final String? openRequest;

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  final _search = TextEditingController();
  _NoteFilter _filter = _NoteFilter.all;
  String? _openedRequest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openRequestedNote(List<NoteWithChecklist> notes) {
    final id = widget.openNoteId;
    if (id == null || widget.openRequest == _openedRequest) return;
    final entry = notes.where((item) => item.note.id == id).firstOrNull;
    if (entry == null) return;
    _openedRequest = widget.openRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _NoteDialog.show(context, entry: entry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    final compact = isCompactDesktop(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '메모장',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 4),
                  Text('메모와 반복 미션을 기록하고 정해진 시각에 확인하세요.'),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('desktop-notes-calendar-button'),
              onPressed: () => context.go('/calendar'),
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: const Text('캘린더'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _NoteDialog.show(context),
              icon: const Icon(Icons.add),
              label: const Text('새 메모'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Flexible(
              child: SizedBox(
                width: compact ? 220 : 300,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '제목 또는 내용 검색',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
            ),
            SizedBox(width: compact ? 8 : 16),
            SegmentedButton<_NoteFilter>(
              showSelectedIcon: !compact,
              style: compact
                  ? SegmentedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(40, 36),
                    )
                  : null,
              segments: [
                const ButtonSegment(value: _NoteFilter.all, label: Text('전체')),
                ButtonSegment(
                  value: _NoteFilter.inProgress,
                  label: const Text('진행 중'),
                  icon: compact
                      ? null
                      : const Icon(Icons.notifications_outlined),
                ),
                ButtonSegment(
                  value: _NoteFilter.completed,
                  label: const Text('완료'),
                  icon: compact ? null : const Icon(Icons.check),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (value) {
                setState(() => _filter = value.first);
              },
            ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: notes.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('메모를 불러오지 못했습니다: $error')),
            data: (value) {
              _openRequestedNote(value);
              final query = _search.text.trim().toLowerCase();
              final filtered = value.where((entry) {
                final note = entry.note;
                final matchesQuery =
                    query.isEmpty ||
                    note.title.toLowerCase().contains(query) ||
                    note.content.toLowerCase().contains(query);
                final matchesFilter = switch (_filter) {
                  _NoteFilter.all => true,
                  _NoteFilter.inProgress =>
                    entry.hasChecklist && entry.hasIncompleteItems,
                  _NoteFilter.completed => entry.isChecklistComplete,
                };
                return matchesQuery && matchesFilter;
              }).toList();
              if (filtered.isEmpty) return const _EmptyNotes();
              return InlineOrderEditor<NoteWithChecklist>(
                prefix: 'notes-order',
                enabled: !bulkSelectionIsBusy(ref, BulkEntity.notes),
                onStart: () =>
                    ref
                            .read(
                              bulkSelectionProvider(BulkEntity.notes).notifier,
                            )
                            .state =
                        null,
                items: value,
                fill: true,
                idOf: (e) => e.note.id,
                titleOf: (e) => e.note.title,
                groupOf: (e) => e.note.pinned ? '고정 메모' : '일반 메모',
                onSave: (ordered) =>
                    ref.read(appDatabaseProvider).transaction(() async {
                      for (final pinned in [true, false]) {
                        await ref
                            .read(notesDaoProvider)
                            .updateNoteOrder(
                              pinned,
                              ordered
                                  .where((e) => e.note.pinned == pinned)
                                  .map((e) => e.note.id)
                                  .toList(),
                            );
                      }
                    }),
                builder: (context, orderButton) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: orderButton),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: BulkSelectionToolbar(
                        entity: BulkEntity.notes,
                        items: [
                          for (final entry in filtered)
                            BulkItem(entry.note.id, entry.note.title),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: GridView.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: compact ? 600 : 330,
                          mainAxisExtent: 212,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) =>
                            _NoteCard(entry: filtered[index]),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ).bulkSelectionViewport(BulkEntity.notes);
  }
}

class _EmptyNotes extends StatelessWidget {
  const _EmptyNotes();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.note_alt_outlined, size: 48),
          SizedBox(height: 12),
          Text('표시할 메모가 없습니다.'),
        ],
      ),
    );
  }
}

class _NoteCard extends ConsumerWidget {
  const _NoteCard({required this.entry});

  final NoteWithChecklist entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final note = entry.note;
    final overdue = isNoteOverdue(
      note,
      hasIncompleteItems: entry.hasIncompleteItems,
    );
    final nextReset = noteNextResetDate(note);
    final colors = Theme.of(context).colorScheme;
    final scheduleLines = [
      if (note.scheduleType != 'none')
        (
          icon: overdue ? Icons.notification_important : Icons.restart_alt,
          text: noteScheduleSummary(note),
          color: overdue ? colors.error : colors.primary,
        ),
      if (note.scheduleType != 'none' && nextReset != null)
        (
          icon: Icons.update,
          text: '다음 리셋 ${formatNoteReminder(nextReset)}',
          color: colors.onSurfaceVariant,
        ),
      if (note.scheduleType != 'none' && note.notificationEnabled)
        (
          icon: Icons.notifications_active_outlined,
          text: noteNotificationSummary(note),
          color: colors.onSurfaceVariant,
        ),
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _NoteDialog.show(context, entry: entry),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: note.pinned ? '고정 해제' : '상단 고정',
                    onPressed: () async {
                      await ref
                          .read(notesDaoProvider)
                          .setPinned(note.id, !note.pinned);
                    },
                    icon: Icon(
                      note.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                      size: 19,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: note.goalTargetAmount != null
                    ? SingleChildScrollView(
                        child: NoteGoalSummary(
                          goal: NoteAmountGoal.fromNote(note)!,
                          compact: true,
                        ),
                      )
                    : Text(
                        note.content.isEmpty ? '내용 없음' : noteBodyPreview(note),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          height: 1.45,
                          color: colors.onSurface.withValues(alpha: 0.72),
                        ),
                      ),
              ),
              if (entry.hasChecklist)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${entry.checkedCount}/${entry.totalCount} 완료',
                    style: TextStyle(
                      color: entry.isChecklistComplete
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              for (final line in scheduleLines.take(2))
                _ScheduleLine(
                  icon: line.icon,
                  text: line.text,
                  color: line.color,
                ),
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: '삭제',
                  onPressed: () => _confirmDelete(context, ref, note),
                  icon: const Icon(Icons.delete_outline, size: 19),
                ),
              ),
            ],
          ),
        ),
      ),
    ).bulkSelectable(BulkEntity.notes, note.id);
  }
}

class _ScheduleLine extends StatelessWidget {
  const _ScheduleLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  Note note,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('메모 삭제'),
      content: Text('“${note.title}” 메모를 삭제할까요?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('삭제'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await ref.read(notesDaoProvider).deleteNote(note.id);
    refreshReminderBadge(ref);
    await rebuildNoteNotifications(ref);
  }
}
