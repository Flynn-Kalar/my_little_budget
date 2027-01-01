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

enum _MobileNoteFilter {
  all('전체'),
  important('중요'),
  plain('내 메모'),
  checklist('체크리스트'),
  inProgress('진행 중'),
  completed('완료');

  const _MobileNoteFilter(this.label);
  final String label;
}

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
  bool _searching = false;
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
    final colors = Theme.of(context).colorScheme;
    final value = notes.asData?.value ?? const <NoteWithChecklist>[];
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
        _MobileNoteFilter.important => note.pinned,
        _MobileNoteFilter.plain =>
          !entry.hasChecklist && note.scheduleType == 'none',
        _MobileNoteFilter.checklist => entry.hasChecklist,
        _MobileNoteFilter.inProgress =>
          (entry.hasChecklist ||
                  note.scheduleType != 'none' ||
                  ref.watch(reminderOptionsProvider(note.id)).value?.dueDate !=
                      null) &&
              !entry.isComplete,
        _MobileNoteFilter.completed => entry.isComplete,
      };
      return matchesQuery && matchesFilter;
    }).toList();
    return Scaffold(
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            key: const ValueKey('mobile-notes-calendar-button'),
            heroTag: 'notes-calendar',
            tooltip: '캘린더',
            shape: const CircleBorder(),
            elevation: 2,
            backgroundColor: colors.surface,
            foregroundColor: colors.onSurface,
            onPressed: () => context.push('/calendar'),
            child: const Icon(Icons.calendar_month_outlined),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: 'notes-write',
            tooltip: '새 메모',
            shape: const CircleBorder(),
            elevation: 2,
            backgroundColor: colors.onSurface,
            foregroundColor: colors.surface,
            onPressed: () => _MobileNoteSheet.show(context),
            child: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: InlineOrderEditor<NoteWithChecklist>(
        prefix: 'notes-order',
        fill: true,
        enabled: !bulkSelectionIsBusy(ref, BulkEntity.notes),
        onStart: () =>
            ref.read(bulkSelectionProvider(BulkEntity.notes).notifier).state =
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (!_searching) ...[
                  PopupMenuButton<_MobileNoteFilter>(
                    tooltip: '메모 분류',
                    icon: const Icon(Icons.menu),
                    initialValue: _filter,
                    onSelected: (filter) => setState(() => _filter = filter),
                    itemBuilder: (_) => [
                      for (final filter in _MobileNoteFilter.values)
                        PopupMenuItem(value: filter, child: Text(filter.label)),
                    ],
                  ),
                  const Spacer(),
                  if (value.length > 1) orderButton,
                ] else
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: '메모 검색',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: _searching ? '검색 닫기' : '메모 검색',
                  icon: Icon(_searching ? Icons.close : Icons.search),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    if (!_searching) _search.clear();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in _MobileNoteFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Semantics(
                        selected: filter == _filter,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            minimumSize: const Size(52, 38),
                            backgroundColor: filter == _filter
                                ? colors.onSurface
                                : colors.surfaceContainerLow,
                            foregroundColor: filter == _filter
                                ? colors.surface
                                : colors.onSurfaceVariant,
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          onPressed: () => setState(() => _filter = filter),
                          child: Text(filter.label),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BulkSelectionToolbar(
              entity: BulkEntity.notes,
              items: [
                for (final entry in filtered)
                  BulkItem(entry.note.id, entry.note.title),
              ],
            ),
            Expanded(
              child: ListView(
                key: ValueKey(_filter),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 148),
                children: [
                  ref
                      .watch(missedReminderCountProvider)
                      .when(
                        data: (count) => count == 0
                            ? const SizedBox.shrink()
                            : ListTile(
                                leading: const Icon(
                                  Icons.notifications_paused_outlined,
                                ),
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

                  if (notes.hasError)
                    Text('메모를 불러오지 못했습니다: ${notes.error}')
                  else if (notes.isLoading && value.isEmpty)
                    const LinearProgressIndicator()
                  else if (filtered.isEmpty)
                    const EmptyMobileCard('표시할 메모가 없습니다.')
                  else
                    for (final entry in filtered)
                      _MobileNoteCard(
                        key: ValueKey(entry.note.uuid),
                        entry: entry,
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    ).bulkSelectionViewport(BulkEntity.notes);
  }
}

class _MobileNoteCard extends ConsumerWidget {
  const _MobileNoteCard({super.key, required this.entry});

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
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant, width: 0.8),
          borderRadius: BorderRadius.circular(4),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _MobileNoteSheet.show(context, entry: entry),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        note.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (note.pinned)
                      const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFE8AC19),
                        size: 20,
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
                              .setOccurrenceCompleted(
                                note.id,
                                !entry.isComplete,
                              );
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
                      fontSize: 16,
                      height: 1.55,
                      color: colors.onSurface,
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
                const SizedBox(height: 10),
                Text(
                  noteMetadata(entry),
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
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
