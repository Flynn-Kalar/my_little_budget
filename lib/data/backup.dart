import 'dart:convert';

import 'database.dart';
import 'sync_metadata.dart';
import 'tag_category_links.dart';

/// SPEC §5.2 — 백업 JSON 모델 + 파싱.

const backupVersion = 1;
const backupAppName = 'my_little_budget';

class Backup {
  const Backup({
    required this.exportedAt,
    required this.accounts,
    required this.categories,
    required this.budgetGroups,
    required this.budgetGroupCategories,
    required this.transactions,
    required this.investments,
    required this.tags,
    required this.transactionTags,
    required this.monthlyIncome,
    required this.recurringTransactions,
    this.transactionPresets = const [],
    this.notes = const [],
    this.noteChecklistItems = const [],
    this.calendarEvents = const [],
    this.reminderSeries = const [],
    this.reminderOccurrences = const [],
    this.calendarOccurrences = const [],
  });

  final String exportedAt;
  final List<Account> accounts;
  final List<Category> categories;
  final List<BudgetGroup> budgetGroups;
  final List<BudgetGroupCategoryLink> budgetGroupCategories;
  final List<Transaction> transactions;
  final List<Investment> investments;
  final List<Tag> tags;
  final List<TransactionTagLink> transactionTags;
  final List<MonthlyIncomeRow> monthlyIncome;
  final List<RecurringTransaction> recurringTransactions;
  final List<TransactionPreset> transactionPresets;
  final List<Note> notes;
  final List<NoteChecklistItem> noteChecklistItems;
  final List<CalendarEvent> calendarEvents;
  final List<Map<String, dynamic>> reminderSeries;
  final List<Map<String, dynamic>> reminderOccurrences;
  final List<Map<String, dynamic>> calendarOccurrences;

  Map<String, dynamic> toJson() => {
    'version': backupVersion,
    'appName': backupAppName,
    'exportedAt': exportedAt,
    'data': {
      'accounts': accounts.map((e) => e.toJson()).toList(),
      'categories': categories.map((e) => e.toJson()).toList(),
      'budgetGroups': budgetGroups.map((e) => e.toJson()).toList(),
      'budgetGroupCategories': budgetGroupCategories
          .map((e) => e.toJson())
          .toList(),
      'transactions': transactions.map((e) => e.toJson()).toList(),
      'investments': investments.map((e) => e.toJson()).toList(),
      'tags': tags.map((e) => e.toJson()).toList(),
      'transactionTags': transactionTags.map((e) => e.toJson()).toList(),
      'monthlyIncome': monthlyIncome.map((e) => e.toJson()).toList(),
      'recurringTransactions': recurringTransactions
          .map((e) => e.toJson())
          .toList(),
      'transactionPresets': transactionPresets.map((e) => e.toJson()).toList(),
      'notes': notes.map(_noteBackupJson).toList(),
      'noteChecklistItems': noteChecklistItems.map((e) => e.toJson()).toList(),
      'calendarEvents': calendarEvents.map((e) => e.toJson()).toList(),
      'reminderSeries': reminderSeries,
      'reminderOccurrences': reminderOccurrences,
      'calendarOccurrences': calendarOccurrences,
    },
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());
}

class BackupParseResult {
  const BackupParseResult.ok(Backup this.backup) : error = null;
  const BackupParseResult.fail(String this.error) : backup = null;

  final Backup? backup;
  final String? error;

  bool get isOk => backup != null;
}

/// SPEC §5.2 — JSON 문자열 → Backup. boolish(0/1↔true/false) 호환 정규화 포함.
BackupParseResult parseBackup(String jsonString) {
  late final dynamic raw;
  try {
    raw = jsonDecode(jsonString);
  } catch (_) {
    return const BackupParseResult.fail('올바른 JSON 파일이 아닙니다');
  }
  if (raw is! Map) return const BackupParseResult.fail('백업 파일 형식이 올바르지 않습니다');

  if (raw['version'] != backupVersion) {
    return BackupParseResult.fail('지원하지 않는 버전입니다 (${raw['version']})');
  }
  if (raw['appName'] != backupAppName) {
    return const BackupParseResult.fail('이 앱의 백업이 아닙니다');
  }

  final data = raw['data'];
  if (data is! Map) return const BackupParseResult.fail('data 필드가 없습니다');

  try {
    return BackupParseResult.ok(
      Backup(
        exportedAt: raw['exportedAt'] as String? ?? '',
        reminderSeries: _list(data['reminderSeries']),
        reminderOccurrences: _list(data['reminderOccurrences']),
        calendarOccurrences: _list(data['calendarOccurrences']),
        accounts: _list(data['accounts'])
            .map(
              (j) => Account.fromJson(
                _withSyncFields(
                  _bools(j, const ['excludeFromTotal', 'isInvestment']),
                ),
              ),
            )
            .toList(),
        categories: _list(
          data['categories'],
        ).map((j) => Category.fromJson(_withSyncFields(j))).toList(),
        budgetGroups: _list(data['budgetGroups'])
            .map(
              (j) => BudgetGroup.fromJson(
                _withSyncFields(
                  _bools(
                    {'includeInTotal': true, ...j},
                    const ['carryForward', 'includeInTotal'],
                  ),
                ),
              ),
            )
            .toList(),
        budgetGroupCategories: _list(
          data['budgetGroupCategories'],
        ).map(BudgetGroupCategoryLink.fromJson).toList(),
        transactions: _list(
          data['transactions'],
        ).map((j) => Transaction.fromJson(_withSyncFields(j))).toList(),
        investments: _list(
          data['investments'],
        ).map((j) => Investment.fromJson(_withSyncFields(j))).toList(),
        tags: _list(
          data['tags'],
        ).map((j) => Tag.fromJson(_withSyncFields(_tagJson(j)))).toList(),
        transactionTags: _list(
          data['transactionTags'],
        ).map(TransactionTagLink.fromJson).toList(),
        monthlyIncome: _list(
          data['monthlyIncome'],
        ).map((j) => MonthlyIncomeRow.fromJson(_withSyncFields(j))).toList(),
        recurringTransactions: _list(data['recurringTransactions'])
            .map(
              (j) => RecurringTransaction.fromJson(
                _withSyncFields(_recurringJson(j)),
              ),
            )
            .toList(),
        transactionPresets: _list(
          data['transactionPresets'],
        ).map((j) => TransactionPreset.fromJson(_withSyncFields(j))).toList(),
        notes: _list(
          data['notes'],
        ).map((j) => Note.fromJson(_noteJson(j))).toList(),
        noteChecklistItems: _list(data['noteChecklistItems'])
            .map(
              (j) => NoteChecklistItem.fromJson(_bools(j, const ['isChecked'])),
            )
            .toList(),
        calendarEvents: _list(data['calendarEvents'])
            .map(
              (j) => CalendarEvent.fromJson(
                _withSyncFields(_calendarEventJson(j)),
              ),
            )
            .toList(),
      ),
    );
  } catch (e) {
    return BackupParseResult.fail('파일 형식 오류: $e');
  }
}

/// SPEC §5.2 — 백업 파일명: my_little_budget-backup-YYYYMMDD-HHMMSS.json
String buildBackupFilename({DateTime? now}) {
  final d = now ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return 'my_little_budget-backup-${d.year}${two(d.month)}${two(d.day)}-'
      '${two(d.hour)}${two(d.minute)}${two(d.second)}.json';
}

List<Map<String, dynamic>> _list(Object? v) =>
    (v is List ? v : const []).cast<Map<String, dynamic>>();

/// 백업 JSON 의 bool 필드는 SQLite 시절(int 0/1) 또는 신규(true/false) 둘 다 허용.
/// drift fromJson 은 bool 만 받으므로 미리 정규화.
Map<String, Object?> _bools(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is int) m[k] = v != 0;
  }
  return m;
}

Map<String, Object?> _tagJson(Map<String, dynamic> m) {
  m['categoryIdsJson'] ??= '[]';
  m['categoryIdsJson'] = encodeTagCategoryIds(
    readTagCategoryIds(m['categoryIdsJson'] as String),
  );
  m['usageCount'] ??= 0;
  m['isPinned'] ??= false;
  return _bools(m, const ['isPinned']);
}

Map<String, Object?> _recurringJson(Map<String, dynamic> m) {
  m['sortOrder'] ??= 0;
  m['includeNonBusinessDays'] ??= true;
  m['monthlyMode'] ??= 'day';
  m['nonBusinessDayAdjustment'] ??= 'same';
  return _bools(m, const ['active', 'includeNonBusinessDays']);
}

Map<String, Object?> _noteJson(Map<String, dynamic> m) {
  _withSyncFields(m);
  m['scheduleType'] ??= m['reminderAt'] == null ? 'none' : 'once';
  m['notificationEnabled'] ??= m['reminderAt'] != null;
  m['notificationDaysBefore'] ??= 0;
  m['notificationExtraDaysBefore'] ??= '';
  m['notificationLeadMinutes'] ??= '';
  m['snoozeMinutes'] ??= 0;
  m['alarmSoundKind'] ??= 'system';
  m['alarmClipStartMs'] ??= 0;
  m['alarmVibrationEnabled'] ??= true;
  m['showOnCalendar'] ??= false;
  m['sortOrder'] ??= 0;
  return _bools(m, const [
    'completed',
    'pinned',
    'notificationEnabled',
    'alarmVibrationEnabled',
    'showOnCalendar',
  ]);
}

Map<String, Object?> _noteBackupJson(Note note) {
  final json = note.toJson();
  if (note.alarmSoundKind == 'custom') {
    json['alarmSoundKind'] = 'system';
    json['alarmSoundUri'] = null;
    json['alarmSoundName'] = null;
    json['alarmClipStartMs'] = 0;
    json['alarmClipEndMs'] = null;
  }
  return json;
}

Map<String, Object?> _calendarEventJson(Map<String, dynamic> m) {
  m['scheduleData'] ??= '{}';
  m['scheduleType'] ??= 'none';
  m['notificationLeadMinutes'] ??= '';
  m['notificationEnabled'] ??= false;
  return _bools(m, const ['allDay', 'notificationEnabled']);
}

Map<String, Object?> _withSyncFields(Map<String, dynamic> m) {
  m['uuid'] ??= newSyncUuid();
  m['updatedAt'] ??=
      m['createdAt'] as String? ?? DateTime.now().toUtc().toIso8601String();
  m['syncStatus'] ??= syncStatusPending;
  return m;
}
