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

enum _NoteFilter {
  all('전체'),
  important('중요'),
  plain('내 메모'),
  checklist('체크리스트'),
  inProgress('진행 중'),
  completed('완료');

  const _NoteFilter(this.label);
  final String label;
}

enum _NoteSort {
  manual('사용자 순서'),
  created('생성일 최신순'),
  updated('수정일 최신순'),
  title('제목순');

  const _NoteSort(this.label);
  final String label;
}

const _green = Color(0xff00bc55);
Color _accent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xff55df98)
    : const Color(0xff008641);

String _section(NoteWithChecklist? entry) => entry == null
    ? '내 메모'
    : entry.hasChecklist
    ? '체크리스트'
    : entry.note.scheduleType != 'none'
    ? '일정'
    : '내 메모';

DateTime? _timestamp(String raw) {
  final sqlite = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(raw);
  return DateTime.tryParse(
    sqlite ? '${raw.replaceFirst(' ', 'T')}Z' : raw,
  )?.toLocal();
}

String _created(Note note, {bool full = false}) {
  final d = _timestamp(note.createdAt);
  if (d == null) return '';
  final date = '${full ? d.year : d.year % 100}. ${d.month}. ${d.day}.';
  return full
      ? '생성 일시  $date ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}'
      : date;
}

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
  bool _grid = true;
  _NoteSort _sort = _NoteSort.manual;

  int _compare(NoteWithChecklist a, NoteWithChecklist b) {
    final x = a.note, y = b.note;
    if (x.pinned != y.pinned) return x.pinned ? -1 : 1;
    int time(String raw) => _timestamp(raw)?.millisecondsSinceEpoch ?? 0;
    final result = switch (_sort) {
      _NoteSort.created => time(y.createdAt).compareTo(time(x.createdAt)),
      _NoteSort.updated => time(y.updatedAt).compareTo(time(x.updatedAt)),
      _NoteSort.title => x.title.compareTo(y.title),
      _NoteSort.manual => 0,
    };
    return result != 0 ? result : y.id.compareTo(x.id);
  }

  Widget _tools(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in _NoteFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Semantics(
                      selected: _filter == f,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _filter == f
                              ? _accent(context)
                              : colors.onSurfaceVariant,
                          side: BorderSide(
                            color: _filter == f
                                ? _green
                                : colors.outlineVariant,
                          ),
                          minimumSize: const Size(52, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(fontSize: 13),
                        ),
                        onPressed: () => setState(() => _filter = f),
                        child: Text(f.label),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<_NoteSort>(
          tooltip: '메모 정렬',
          initialValue: _sort,
          onSelected: (sort) => setState(() => _sort = sort),
          itemBuilder: (_) => [
            for (final sort in _NoteSort.values)
              PopupMenuItem(value: sort, child: Text(sort.label)),
          ],
          child: Row(
            children: [
              Text(_sort.label, style: const TextStyle(fontSize: 13)),
              const Icon(Icons.arrow_drop_down, size: 18),
            ],
          ),
        ),
        for (final grid in [true, false])
          IconButton(
            tooltip: grid ? '격자 보기' : '목록 보기',
            icon: Icon(
              grid ? Icons.grid_view_outlined : Icons.view_headline,
              size: 19,
            ),
            color: _grid == grid ? colors.onSurface : colors.outline,
            onPressed: () => setState(() => _grid = grid),
          ),
        const SizedBox(width: 8),
        SizedBox(
          width: isCompactDesktop(context) ? 174 : 248,
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: '메모 검색',
              filled: true,
              fillColor: colors.surfaceContainerLow,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              suffixIconConstraints: const BoxConstraints.tightFor(
                width: 36,
                height: 34,
              ),
              suffixIcon: _search.text.isEmpty
                  ? const Icon(Icons.search, size: 18)
                  : IconButton(
                      tooltip: '검색 지우기',
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.clear, size: 16),
                    ),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(24)),
                borderSide: BorderSide.none,
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(24)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
      ],
    );
  }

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
        _NoteFilter.all => true,
        _NoteFilter.important => note.pinned,
        _NoteFilter.plain => !entry.hasChecklist && note.scheduleType == 'none',
        _NoteFilter.checklist => entry.hasChecklist,
        _NoteFilter.inProgress =>
          entry.hasChecklist && entry.hasIncompleteItems,
        _NoteFilter.completed => entry.isChecklistComplete,
      };
      return matchesQuery && matchesFilter;
    }).toList();
    if (_sort != _NoteSort.manual) filtered.sort(_compare);
    return InlineOrderEditor<NoteWithChecklist>(
      prefix: 'notes-order',
      enabled: !bulkSelectionIsBusy(ref, BulkEntity.notes),
      onStart: () =>
          ref.read(bulkSelectionProvider(BulkEntity.notes).notifier).state =
              null,
      items: value,
      fill: true,
      idOf: (e) => e.note.id,
      titleOf: (e) => e.note.title,
      groupOf: (e) => e.note.pinned ? '고정 메모' : '일반 메모',
      onSave: (ordered) => ref.read(appDatabaseProvider).transaction(() async {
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
          LayoutBuilder(
            builder: (context, box) {
              final header = Row(
                children: [
                  const Expanded(
                    child: Text(
                      '메모장',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (value.length > 1 && _sort == _NoteSort.manual)
                    orderButton,
                  TextButton.icon(
                    key: const ValueKey('desktop-notes-calendar-button'),
                    onPressed: () => context.go('/calendar'),
                    icon: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text('캘린더'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent(context),
                      foregroundColor: Theme.of(context).colorScheme.surface,
                    ),
                    onPressed: () => _NoteDialog.show(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('새 메모'),
                  ),
                ],
              );
              return box.maxWidth < 430
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: 430, child: header),
                    )
                  : header;
            },
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth < 620
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: 720, child: _tools(context)),
                  )
                : _tools(context),
          ),
          const Divider(height: 20),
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
          if (notes.isLoading && value.isEmpty)
            const LinearProgressIndicator()
          else if (notes.hasError)
            Text('메모를 불러오지 못했습니다: ${notes.error}')
          else if (filtered.isEmpty)
            const Expanded(child: _EmptyNotes())
          else
            Expanded(
              child: GridView.builder(
                key: ValueKey((_grid, _filter, _sort)),
                gridDelegate: _grid
                    ? const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 270,
                        mainAxisExtent: 270,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      )
                    : const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 1,
                        mainAxisExtent: 188,
                        mainAxisSpacing: 8,
                      ),
                itemCount: filtered.length,
                itemBuilder: (context, index) => _NoteCard(
                  entry: filtered[index],
                  onOpen: () => _NoteDialog.show(
                    context,
                    entry: filtered[index],
                    siblings: filtered,
                  ),
                ),
              ),
            ),
        ],
      ),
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
  const _NoteCard({required this.entry, required this.onOpen});
  final VoidCallback onOpen;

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
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: colors.outlineVariant, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                note.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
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
                        maxLines: 10,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.48,
                          color: colors.onSurface.withValues(alpha: 0.88),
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
              const Divider(height: 10, thickness: 0.6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_section(entry)} · ${_created(note)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: note.pinned ? '고정 해제' : '상단 고정',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => ref
                        .read(notesDaoProvider)
                        .setPinned(note.id, !note.pinned),
                    icon: Icon(
                      note.pinned
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 18,
                      color: note.pinned ? colors.onSurface : colors.outline,
                    ),
                  ),
                ],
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

Future<bool> _confirmDelete(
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
  if (confirmed == true && context.mounted) {
    await ref.read(notesDaoProvider).deleteNote(note.id);
    refreshReminderBadge(ref);
    await rebuildNoteNotifications(ref);
    return true;
  }
  return false;
}
