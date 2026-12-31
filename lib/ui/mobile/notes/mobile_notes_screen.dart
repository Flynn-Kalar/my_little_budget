import '../../shared/bulk_manage_button.dart';
import '../../shared/inline_order_editor.dart';
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../features/notes/reminder_store.dart';
import 'mobile_reminder_options.dart';
import 'mobile_reminder_history.dart';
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
import '../../../features/notes/note_schedule.dart';
import 'package:my_little_budget/features/notes/providers.dart';
import '../../shared/note_editing_session.dart';
import '../mobile_widgets.dart';
import 'mobile_note_detail_page.dart';
import 'mobile_note_editor.dart';
import '../../shared/rich_note_editor.dart';

part 'mobile_note_sheet.dart';

enum _MobileNoteFilter { all, inProgress, completed }

class MobileNotesScreen extends ConsumerStatefulWidget {
  const MobileNotesScreen({super.key, this.openNoteId, this.openRequest});

  final int? openNoteId;
  final String? openRequest;

  @override
  ConsumerState<MobileNotesScreen> createState() => _MobileNotesScreenState();
}

class _MobileNotesScreenState extends ConsumerState<MobileNotesScreen> {
  final _search = TextEditingController();
  _MobileNoteFilter _filter = _MobileNoteFilter.all;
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
      if (mounted) _MobileNoteSheet.show(context, entry: entry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    return MobilePageScaffold(
      title: '메모장',
      actions: [
        FilledButton.tonalIcon(
          key: const ValueKey('mobile-notes-calendar-button'),
          onPressed: () {
            context.push('/calendar');
          },
          icon: const Icon(Icons.calendar_month_outlined, size: 18),
          label: const Text('캘린더'),
        ),
      ],
      onAdd: () => _MobileNoteSheet.show(context),
      addTooltip: '새 메모',
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: '메모 검색',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 10),
        ref
            .watch(missedReminderCountProvider)
            .when(
              data: (count) => count == 0
                  ? const SizedBox.shrink()
                  : ListTile(
                      leading: const Icon(Icons.notifications_paused_outlined),
                      title: Text('놓친 알림 $count개'),
                      subtitle: const Text('지난 알림은 다시 울리지 않습니다.'),
                      trailing: TextButton(
                        child: const Text('확인'),
                        onPressed: () async {
                          await ref
                              .read(appDatabaseProvider)
                              .customStatement(
                                "UPDATE reminder_jobs SET state='dismissed',last_error='missed_acknowledged' WHERE state='missed'",
                              );
                          ref.invalidate(missedReminderCountProvider);
                        },
                      ),
                    ),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
            ),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_MobileNoteFilter>(
            segments: const [
              ButtonSegment(value: _MobileNoteFilter.all, label: Text('전체')),
              ButtonSegment(
                value: _MobileNoteFilter.inProgress,
                label: Text('진행 중'),
              ),
              ButtonSegment(
                value: _MobileNoteFilter.completed,
                label: Text('완료'),
              ),
            ],
            selected: {_filter},
            onSelectionChanged: (value) =>
                setState(() => _filter = value.first),
          ),
        ),
        const SizedBox(height: 8),
        MobileAsync(
          value: notes,
          builder: (value) {
            _openRequestedNote(value);
            final query = _search.text.trim().toLowerCase();
            final filtered = value.where((entry) {
              final note = entry.note;
              final matchesQuery =
                  query.isEmpty ||
                  note.title.toLowerCase().contains(query) ||
                  note.content.toLowerCase().contains(query);
              final matchesFilter = switch (_filter) {
                _MobileNoteFilter.all => true,
                _MobileNoteFilter.inProgress =>
                  (entry.hasChecklist ||
                          note.scheduleType != 'none' ||
                          ref
                                  .watch(reminderOptionsProvider(note.id))
                                  .value
                                  ?.dueDate !=
                              null) &&
                      !entry.isComplete,
                _MobileNoteFilter.completed => entry.isComplete,
              };
              return matchesQuery && matchesFilter;
            }).toList();
            if (filtered.isEmpty) {
              return const EmptyMobileCard('표시할 메모가 없습니다.');
            }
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
                children: [
                  Align(alignment: Alignment.centerLeft, child: orderButton),
                  BulkSelectionToolbar(
                    entity: BulkEntity.notes,
                    items: [
                      for (final entry in filtered)
                        BulkItem(entry.note.id, entry.note.title),
                    ],
                  ),
                  for (final entry in filtered) _MobileNoteCard(entry: entry),
                ],
              ),
            );
          },
        ),
      ],
    ).bulkSelectionViewport(BulkEntity.notes);
  }
}

class _MobileNoteCard extends ConsumerWidget {
  const _MobileNoteCard({required this.entry});

  final NoteWithChecklist entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final note = entry.note;
    final nextReset = noteNextResetDate(note);
    final ddayDate = noteDdayDate(note);
    final overdue = isNoteOverdue(
      note,
      hasIncompleteItems: entry.hasIncompleteItems,
    );
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MobileCard(
        child: InkWell(
          onTap: () => _MobileNoteSheet.show(context, entry: entry),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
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
                  if (note.scheduleType != 'none' ||
                      ref
                              .watch(reminderOptionsProvider(note.id))
                              .value
                              ?.dueDate !=
                          null)
                    IconButton(
                      tooltip: entry.isComplete ? '이번 회차 완료 취소' : '이번 회차 완료',
                      icon: Icon(
                        entry.isComplete
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                      ),
                      onPressed: () async {
                        await ref
                            .read(notesDaoProvider)
                            .setOccurrenceCompleted(note.id, !entry.isComplete);
                        await rebuildNoteNotifications(ref);
                      },
                    ),
                ],
              ),
              if (note.goalTargetAmount != null)
                NoteGoalSummary(
                  goal: NoteAmountGoal.fromNote(note)!,
                  compact: true,
                ),
              ref
                  .watch(reminderOptionsProvider(note.id))
                  .when(
                    data: (v) => v.dueDate == null
                        ? const SizedBox.shrink()
                        : _MobileScheduleLine(
                            icon: Icons.event_outlined,
                            text: '마감일 ${v.dueDate}',
                            color: colors.onSurfaceVariant,
                          ),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
              if (note.content.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  noteBodyPreview(note),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.4,
                    color: colors.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ],
              if (entry.hasChecklist) ...[
                const SizedBox(height: 10),
                Text(
                  '${entry.checkedCount}/${entry.totalCount} 완료',
                  style: TextStyle(
                    color: entry.isChecklistComplete
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (note.scheduleType != 'none') ...[
                const SizedBox(height: 12),
                if (ddayDate != null)
                  _MobileScheduleLine(
                    icon: Icons.event_available_outlined,
                    text:
                        '${formatNoteDday(ddayDate)} · ${formatNoteReminder(ddayDate)}',
                    color: overdue ? colors.error : colors.primary,
                  ),
                _MobileScheduleLine(
                  icon: overdue
                      ? Icons.notification_important
                      : Icons.restart_alt,
                  text: noteScheduleSummary(note),
                  color: overdue ? colors.error : colors.primary,
                ),
                if (nextReset != null)
                  _MobileScheduleLine(
                    icon: Icons.update,
                    text: '다음 리셋 ${formatNoteReminder(nextReset)}',
                    color: colors.onSurfaceVariant,
                  ),
                if (note.notificationEnabled)
                  _MobileScheduleLine(
                    icon: Icons.notifications_active_outlined,
                    text: noteNotificationSummary(note),
                    color: colors.onSurfaceVariant,
                  ),
                if (note.notificationEnabled)
                  ref
                      .watch(reminderStatusProvider(note.id))
                      .when(
                        data: (status) => _MobileScheduleLine(
                          icon: Icons.info_outline,
                          text: status,
                          color: colors.onSurfaceVariant,
                        ),
                        loading: () => const SizedBox.shrink(),
                        error: (_, _) => const Text('알림 예약 상태 확인 실패'),
                      ),
                MobileReminderHistory(noteId: note.id),
              ],
            ],
          ),
        ),
      ),
    ).bulkSelectable(BulkEntity.notes, note.id);
  }
}

class _MobileScheduleLine extends StatelessWidget {
  const _MobileScheduleLine({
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
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}
