part of 'notes_screen.dart';

class _NoteDialog extends ConsumerStatefulWidget {
  const _NoteDialog({super.key, this.entry, this.previous, this.next});
  final NoteWithChecklist? entry;
  final VoidCallback? previous;
  final VoidCallback? next;

  static Future<void> show(
    BuildContext context, {
    NoteWithChecklist? entry,
    List<NoteWithChecklist> siblings = const [],
  }) {
    var index = entry == null ? -1 : siblings.indexOf(entry);
    var current = entry;
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.30),
      builder: (_) => StatefulBuilder(
        builder: (context, setPage) {
          Future<void> move(int to) async {
            final updated = await ProviderScope.containerOf(
              context,
              listen: false,
            ).read(notesDaoProvider).getNoteWithChecklist(siblings[to].note.id);
            if (context.mounted && updated != null) {
              setPage(() {
                index = to;
                current = updated;
              });
            }
          }

          return _NoteDialog(
            key: ValueKey(current?.note.id),
            entry: current,
            previous: index > 0 ? () => move(index - 1) : null,
            next: index >= 0 && index + 1 < siblings.length
                ? () => move(index + 1)
                : null,
          );
        },
      ),
    );
  }

  @override
  ConsumerState<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends ConsumerState<_NoteDialog> {
  late NoteWithChecklist? _entry = widget.entry;
  Note? get _note => _entry?.note;

  late final _title = TextEditingController(text: _note?.title ?? '');
  late final _richController = QuillController(
    document: _note == null ? Document() : documentForUnifiedNoteEditor(_note!),
    selection: const TextSelection.collapsed(offset: 0),
  );
  late final _goalDraft = NoteGoalDraft(null);
  final _richFocus = FocusNode();
  final _richScroll = ScrollController();
  late final _dayOfMonth = TextEditingController(
    text: '${_note?.resetDayOfMonth ?? 1}',
  );
  late final _intervalDays = TextEditingController(
    text: '${_note?.intervalDays ?? 7}',
  );
  late final _notificationDaysBefore = TextEditingController(
    text: '${_note?.notificationDaysBefore ?? 0}',
  );
  late final _notificationExtraDaysBefore = TextEditingController(
    text: parseNoteIntList(_note?.notificationExtraDaysBefore).join(', '),
  );
  late final _notificationLeadMinutes = TextEditingController(
    text: parseNoteIntList(_note?.notificationLeadMinutes).join(', '),
  );
  late final _snoozeMinutes = TextEditingController(
    text: '${_note?.snoozeMinutes ?? 0}',
  );
  late NoteScheduleType _scheduleType = _note == null
      ? NoteScheduleType.none
      : NoteScheduleTypeStorage.parse(_note!.scheduleType);
  late DateTime? _oneTimeAt = _note == null ? null : noteReminderDate(_note!);
  late String _resetTime = _note?.resetTime ?? '00:00';
  late String _notificationTime = _note?.notificationTime ?? '09:00';
  late bool _notificationEnabled = _note?.notificationEnabled ?? false;
  late int _weekday = _note?.resetWeekday ?? DateTime.monday;
  late Set<int> _weekdays = parseNoteIntList(_note?.resetWeekdays).toSet();
  late DateTime _anchorDate =
      parseNoteDate(_note?.anchorDate) ?? DateTime.now();
  late bool _pinned = _note?.pinned ?? false;
  late bool _showOnCalendar = _note?.showOnCalendar ?? false;
  late NoteAlarmSettings _alarmSettings = _note == null
      ? const NoteAlarmSettings()
      : noteAlarmSettingsFromNote(_note!);
  int? _audioDurationMs;
  bool _busy = false;
  bool _expanded = false;
  late bool _editing = _entry == null;
  String? _error;

  @override
  void initState() {
    super.initState();
    final uri = _alarmSettings.soundUri;
    if (uri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final duration = await ref
            .read(noteNotificationServiceProvider)
            .audioDuration(uri);
        if (mounted) setState(() => _audioDurationMs = duration);
      });
    }
  }

  @override
  void dispose() {
    unawaited(_editSession.currentState?.flushDraft() ?? Future<void>.value());
    _goalDraft.dispose();
    _title.dispose();
    _richController.dispose();
    _richFocus.dispose();
    _richScroll.dispose();
    _dayOfMonth.dispose();
    _intervalDays.dispose();
    _notificationDaysBefore.dispose();
    _notificationExtraDaysBefore.dispose();
    _notificationLeadMinutes.dispose();
    _snoozeMinutes.dispose();
    super.dispose();
  }

  Future<void> _pickOneTime() async {
    final initial = _oneTimeAt ?? DateTime.now().add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: _force24HourTimePicker,
    );
    if (time == null) return;
    setState(() {
      _oneTimeAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickTime({required bool notification}) async {
    final raw = notification ? _notificationTime : _resetTime;
    final parsed = parseNoteTime(raw) ?? (0, 0);
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parsed.$1, minute: parsed.$2),
      builder: _force24HourTimePicker,
    );
    if (selected == null) return;
    final value = noteTimeKey(
      DateTime(2000, 1, 1, selected.hour, selected.minute),
    );
    setState(() {
      if (notification) {
        _notificationTime = value;
      } else {
        _resetTime = value;
      }
    });
  }

  Future<void> _pickAnchorDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _anchorDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (selected != null) setState(() => _anchorDate = selected);
  }

  Future<void> _pickSystemSound() async {
    final picked = await ref
        .read(noteNotificationServiceProvider)
        .pickSystemAlarmSound();
    if (picked == null || !mounted) return;
    setState(() {
      _alarmSettings = NoteAlarmSettings(
        soundKind: NoteAlarmSoundKind.system,
        soundUri: picked.uri,
        soundName: picked.name,
        vibrationEnabled: _alarmSettings.vibrationEnabled,
        snoozeMinutes: _alarmSettings.snoozeMinutes,
      );
      _audioDurationMs = picked.durationMs;
    });
  }

  Future<void> _pickCustomSound() async {
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    final sourcePath = picked?.files.single.path;
    if (sourcePath == null) return;
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}note_alarm_audio',
    );
    await directory.create(recursive: true);
    final originalName = picked!.files.single.name;
    final extension = originalName.contains('.')
        ? '.${originalName.split('.').last}'
        : '';
    final target = File(
      '${directory.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}$extension',
    );
    await File(sourcePath).copy(target.path);
    final uri = target.uri.toString();
    final duration = await ref
        .read(noteNotificationServiceProvider)
        .audioDuration(uri);
    if (!mounted) return;
    setState(() {
      _audioDurationMs = duration;
      _alarmSettings = NoteAlarmSettings(
        soundKind: NoteAlarmSoundKind.custom,
        soundUri: uri,
        soundName: originalName,
        clipEndMs: duration,
        vibrationEnabled: _alarmSettings.vibrationEnabled,
        snoozeMinutes: _alarmSettings.snoozeMinutes,
      );
    });
  }

  void _restoreDraftAndEdit() {
    final entry = _entry;
    if (entry == null) return;
    final note = entry.note;
    setState(() {
      _restoredReminderOptions = null;
      _goalDraft.restore(null);
      _title.text = note.title;
      _richController.document = documentForUnifiedNoteEditor(note);
      _dayOfMonth.text = '${note.resetDayOfMonth ?? 1}';
      _intervalDays.text = '${note.intervalDays ?? 7}';
      _notificationDaysBefore.text = '${note.notificationDaysBefore}';
      _notificationExtraDaysBefore.text = parseNoteIntList(
        note.notificationExtraDaysBefore,
      ).join(', ');
      _notificationLeadMinutes.text = parseNoteIntList(
        note.notificationLeadMinutes,
      ).join(', ');
      _snoozeMinutes.text = '${note.snoozeMinutes}';
      _scheduleType = NoteScheduleTypeStorage.parse(note.scheduleType);
      _oneTimeAt = noteReminderDate(note);
      _resetTime = note.resetTime ?? '00:00';
      _notificationTime = note.notificationTime ?? '09:00';
      _notificationEnabled = note.notificationEnabled;
      _weekday = note.resetWeekday ?? DateTime.monday;
      _weekdays = parseNoteIntList(note.resetWeekdays).toSet();
      _anchorDate = parseNoteDate(note.anchorDate) ?? DateTime.now();
      _pinned = note.pinned;
      _showOnCalendar = note.showOnCalendar;
      _alarmSettings = noteAlarmSettingsFromNote(note);
      _audioDurationMs = null;
      _error = null;
      _editing = true;
    });
    _richFocus.requestFocus();
  }

  NoteScheduleDraft _schedule() {
    return NoteScheduleDraft(
      type: _scheduleType,
      oneTimeAt: _oneTimeAt,
      resetTime: _resetTime,
      notificationEnabled: _notificationEnabled,
      notificationTime: _notificationTime,
      notificationDaysBefore: _scheduleType == NoteScheduleType.daily
          ? 0
          : int.tryParse(_notificationDaysBefore.text) ?? 0,
      notificationExtraDaysBefore: _scheduleType == NoteScheduleType.daily
          ? const []
          : parseNoteIntList(_notificationExtraDaysBefore.text),
      notificationLeadMinutes: parseNoteIntList(_notificationLeadMinutes.text),
      weekday: _weekday,
      weekdays: _weekdays.toList()..sort(),
      dayOfMonth: int.tryParse(_dayOfMonth.text),
      intervalDays: int.tryParse(_intervalDays.text),
      anchorDate: noteDateKey(_anchorDate),
      snoozeMinutes: int.tryParse(_snoozeMinutes.text) ?? 0,
    );
  }

  Future<void> _save({bool asCopy = false}) async {
    final session = _editSession.currentState;
    if (_busy || session == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.prepareSave();
      final document = Document.fromJson(
        _richController.document.toDelta().toJson(),
      );
      final wasNew = _entry == null || asCopy;
      if (_title.text.trim().isEmpty) {
        setState(() => _error = '제목을 입력하세요.');
        return;
      }
      final goalError = _goalDraft.validationError;
      if (goalError != null) {
        setState(() => _error = goalError);
        return;
      }
      final schedule = _schedule();
      final scheduleError = validateNoteSchedule(schedule);
      if (scheduleError != null) {
        setState(() => _error = scheduleError);
        return;
      }
      if (!_alarmSettings.hasValidClip) {
        setState(() => _error = '알림 음원 구간은 1초 이상이어야 합니다.');
        return;
      }

      final service = ref.read(noteNotificationServiceProvider);
      final needsSystemNotification =
          service.isSupported &&
          ((schedule.type == NoteScheduleType.once &&
                  schedule.notificationEnabled) ||
              (schedule.isRepeating && schedule.notificationEnabled));
      if (needsSystemNotification) {
        final permission = await service.requestPermissions();
        if (!permission.granted) {
          setState(() => _error = '알림과 정확한 알람 권한을 모두 허용하세요.');
          return;
        }
        if (!permission.canShowAlarmScreen) {
          setState(() => _error = '전체 화면 알람 권한을 허용하세요.');
          return;
        }
      }

      final noteId = await ref.read(appDatabaseProvider).transaction(() async {
        await session.checkVersion(asCopy: asCopy);
        final savedId = await ref
            .read(notesDaoProvider)
            .saveNote(
              id: asCopy ? null : _note?.id,
              title: _title.text,
              content: plainTextFromDocument(document),
              richContent: encodeDocument(document),
              amountGoal: Value(_goalDraft.goal),
              schedule: schedule,
              checklistItems: [
                for (final item in checklistFromDocument(document)) item,
              ],
              pinned: _pinned,
              showOnCalendar: _showOnCalendar,
              alarmSettings: _alarmSettings,
            );
        if (_restoredReminderOptions != null) {
          await ReminderStore(
            ref.read(appDatabaseProvider),
          ).saveOptions(savedId, _restoredReminderOptions!);
        }
        await session.deleteSavedDraft();
        return savedId;
      });
      refreshReminderBadge(ref);
      if (!mounted) return;
      session.saved();
      if (wasNew) {
        unawaited(rebuildNoteNotifications(ref));
        await session.closeRoute();
      } else {
        final updated = await ref
            .read(notesDaoProvider)
            .getNoteWithChecklist(noteId);
        if (updated != null && mounted) {
          setState(() {
            _entry = updated;
            _editing = false;
          });
        }
        unawaited(rebuildNoteNotifications(ref));
      }
    } catch (error) {
      if (mounted) setState(() => _error = session.saveError(error));
    } finally {
      session.finishSave();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleChecklistItem(int checklistIndex, bool isChecked) async {
    final entry = _entry;
    if (entry == null ||
        checklistIndex < 0 ||
        checklistIndex >= entry.items.length) {
      return;
    }
    await ref
        .read(notesDaoProvider)
        .toggleChecklistItem(entry.items[checklistIndex].id, isChecked);
    refreshReminderBadge(ref);
    unawaited(rebuildNoteNotifications(ref));
    final updated = await ref
        .read(notesDaoProvider)
        .getNoteWithChecklist(entry.note.id);
    if (updated != null && mounted) setState(() => _entry = updated);
  }

  Widget _alarmSoundControls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 28),
        Text('알림 소리', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<NoteAlarmSoundKind>(
          segments: const [
            ButtonSegment(
              value: NoteAlarmSoundKind.system,
              label: Text('시스템 음원'),
            ),
            ButtonSegment(
              value: NoteAlarmSoundKind.custom,
              label: Text('내 파일'),
            ),
          ],
          selected: {_alarmSettings.soundKind},
          onSelectionChanged: (value) => setState(() {
            _alarmSettings = _alarmSettings.copyWith(soundKind: value.first);
          }),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.music_note),
          title: Text(
            _alarmSettings.soundName ??
                (_alarmSettings.soundKind == NoteAlarmSoundKind.system
                    ? '기본 알림음'
                    : '음원 파일을 선택하세요'),
          ),
          trailing: TextButton(
            onPressed: _alarmSettings.soundKind == NoteAlarmSoundKind.system
                ? _pickSystemSound
                : _pickCustomSound,
            child: const Text('선택'),
          ),
        ),
        if (_alarmSettings.soundKind == NoteAlarmSoundKind.custom &&
            _audioDurationMs != null &&
            _audioDurationMs! >= 1000) ...[
          Text(
            '재생 구간 ${_formatDuration(_alarmSettings.clipStartMs)} - '
            '${_formatDuration(_alarmSettings.clipEndMs ?? _audioDurationMs!)}',
          ),
          RangeSlider(
            min: 0,
            max: _audioDurationMs!.toDouble(),
            divisions: (_audioDurationMs! ~/ 500).clamp(2, 1000),
            values: RangeValues(
              _alarmSettings.clipStartMs.toDouble().clamp(
                0.0,
                (_audioDurationMs! - 1000).toDouble(),
              ),
              (_alarmSettings.clipEndMs ?? _audioDurationMs!).toDouble().clamp(
                1000.0,
                _audioDurationMs!.toDouble(),
              ),
            ),
            onChanged: (values) => setState(() {
              final start = values.start.round();
              final end = values.end.round();
              if (end - start >= 1000) {
                _alarmSettings = _alarmSettings.copyWith(
                  clipStartMs: start,
                  clipEndMs: end,
                );
              }
            }),
          ),
        ],
        Row(
          children: [
            OutlinedButton.icon(
              onPressed:
                  _alarmSettings.soundKind == NoteAlarmSoundKind.system ||
                      _alarmSettings.soundUri != null
                  ? () => ref
                        .read(noteNotificationServiceProvider)
                        .preview(_alarmSettings)
                  : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('미리듣기'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () =>
                  ref.read(noteNotificationServiceProvider).stopPreview(),
              child: const Text('정지'),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _alarmSettings.vibrationEnabled,
          onChanged: (value) => setState(() {
            _alarmSettings = _alarmSettings.copyWith(vibrationEnabled: value);
          }),
          title: const Text('진동'),
        ),
      ],
    );
  }

  ReminderOptions? _restoredReminderOptions;
  final _editSession = GlobalKey<NoteEditingSessionState>();

  Map<String, dynamic> _captureEditorDraft() => {
    'version': 1,
    'title': _title.text,
    'rich': _richController.document.toDelta().toJson(),
    'textFields': {
      'day': _dayOfMonth.text,
      'interval': _intervalDays.text,
      'daysBefore': _notificationDaysBefore.text,
      'extraDays': _notificationExtraDaysBefore.text,
      'leadMinutes': _notificationLeadMinutes.text,
      'snooze': _snoozeMinutes.text,
    },
    'goal': {
      'enabled': _goalDraft.enabled,
      'target': _goalDraft.target.text,
      'current': _goalDraft.current.text,
      'addition': _goalDraft.addition.text,
      'start': _goalDraft.start.toIso8601String(),
      'due': _goalDraft.due?.toIso8601String(),
    },
    'settings': {
      'scheduleType': _scheduleType.name,
      'oneTimeAt': _oneTimeAt?.toIso8601String(),
      'resetTime': _resetTime,
      'notificationTime': _notificationTime,
      'notificationEnabled': _notificationEnabled,
      'weekday': _weekday,
      'weekdays': _weekdays.toList()..sort(),
      'anchor': _anchorDate.toIso8601String(),
      'pinned': _pinned,
      'calendar': _showOnCalendar,
      'soundKind': _alarmSettings.soundKind.name,
      'soundUri': _alarmSettings.soundUri,
      'soundName': _alarmSettings.soundName,
      'clipStart': _alarmSettings.clipStartMs,
      'clipEnd': _alarmSettings.clipEndMs,
      'vibration': _alarmSettings.vibrationEnabled,
      'alarmSnooze': _alarmSettings.snoozeMinutes,
    },
    'reminderOptions': _restoredReminderOptions == null
        ? null
        : {
            'dueDate': _restoredReminderOptions!.dueDate,
            'every': _restoredReminderOptions!.every,
            'until': _restoredReminderOptions!.until,
            'timeZone': _restoredReminderOptions!.timeZone,
            'alarmMode': _restoredReminderOptions!.alarmMode,
            'anchorDate': _restoredReminderOptions!.anchorDate,
          },
  };

  void _applyEditorDraft(Map<String, dynamic> payload) {
    final document = Document.fromJson(payload['rich'] as List);
    final text = Map<String, String>.from(payload['textFields'] as Map);
    final goal = Map<String, dynamic>.from(payload['goal'] as Map);
    final settings = Map<String, dynamic>.from(payload['settings'] as Map);
    final start = DateTime.parse(goal['start'] as String);
    final due = goal['due'] == null
        ? null
        : DateTime.parse(goal['due'] as String);
    final anchor = DateTime.parse(settings['anchor'] as String);
    final oneTime = settings['oneTimeAt'] == null
        ? null
        : DateTime.parse(settings['oneTimeAt'] as String);
    final weekdays = List<int>.from(settings['weekdays'] as List).toSet();
    final alarm = NoteAlarmSettings(
      soundKind: NoteAlarmSoundKind.values.byName(
        settings['soundKind'] as String,
      ),
      soundUri: settings['soundUri'] as String?,
      soundName: settings['soundName'] as String?,
      clipStartMs: settings['clipStart'] as int,
      clipEndMs: settings['clipEnd'] as int?,
      vibrationEnabled: settings['vibration'] as bool,
      snoozeMinutes: settings['alarmSnooze'] as int,
    );
    setState(() {
      _title.text = payload['title'] as String;
      _richController.document = document;
      _dayOfMonth.text = text['day']!;
      _intervalDays.text = text['interval']!;
      _notificationDaysBefore.text = text['daysBefore']!;
      _notificationExtraDaysBefore.text = text['extraDays']!;
      _notificationLeadMinutes.text = text['leadMinutes']!;
      _snoozeMinutes.text = text['snooze']!;
      _goalDraft.enabled = goal['enabled'] as bool;
      _goalDraft.target.text = goal['target'] as String;
      _goalDraft.current.text = goal['current'] as String;
      _goalDraft.addition.text = goal['addition'] as String;
      _goalDraft.start = start;
      _goalDraft.due = due;
      _goalDraft.refresh();
      migrateLegacyGoalDraft(_richController, _goalDraft);
      _scheduleType = NoteScheduleTypeStorage.parse(
        settings['scheduleType'] as String,
      );
      _oneTimeAt = oneTime;
      _resetTime = settings['resetTime'] as String;
      _notificationTime = settings['notificationTime'] as String;
      _notificationEnabled = settings['notificationEnabled'] as bool;
      _weekday = settings['weekday'] as int;
      _weekdays = weekdays;
      _anchorDate = anchor;
      _pinned = settings['pinned'] as bool;
      _showOnCalendar = settings['calendar'] as bool;
      _alarmSettings = alarm;
      final options = payload['reminderOptions'] as Map?;
      _restoredReminderOptions = options == null
          ? null
          : ReminderOptions(
              dueDate: options['dueDate'] as String?,
              every: options['every'] as int,
              until: options['until'] as String?,
              timeZone: options['timeZone'] as String?,
              alarmMode: options['alarmMode'] as bool,
              anchorDate: options['anchorDate'] as String?,
            );
    });
  }

  @override
  Widget build(BuildContext context) => NoteEditingSession(
    key: _editSession,
    database: ref.read(appDatabaseProvider),
    note: _note,
    editing: _editing,
    busy: _busy,
    snapshot: _captureEditorDraft,
    restore: _applyEditorDraft,
    changes: Listenable.merge([
      _title,
      _richController,
      _goalDraft,
      _goalDraft.addition,
      _dayOfMonth,
      _intervalDays,
      _notificationDaysBefore,
      _notificationExtraDaysBefore,
      _notificationLeadMinutes,
      _snoozeMinutes,
    ]),
    onSave: (asCopy) => _save(asCopy: asCopy),

    builder: (session) => _buildContent(context, session),
  );

  Widget _buildContent(BuildContext context, NoteEditingSessionState session) {
    final notificationSupported = ref
        .watch(noteNotificationServiceProvider)
        .isSupported;
    final showAlarmControls =
        notificationSupported &&
        _notificationEnabled &&
        (_scheduleType == NoteScheduleType.once || _scheduleType.isRepeating);
    final colors = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 1080;
    final note = _note;
    final editing = _editing;
    final titleStyle = TextStyle(
      fontSize: 28,
      height: 1.3,
      fontWeight: FontWeight.w700,
      color: colors.onSurface,
    );
    final body = SingleChildScrollView(
      key: ValueKey(editing),
      padding: EdgeInsets.symmetric(
        horizontal: _expanded
            ? 40
            : wide
            ? 90
            : 28,
        vertical: 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.circle, size: 6, color: Color(0xfff2c500)),
              const SizedBox(width: 8),
              Text(_section(_entry), style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 16),
              Expanded(
                child: editing
                    ? session.status(error: _error, alignEnd: true)
                    : Text(
                        _created(note!, full: true),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (editing)
            TextField(
              controller: _title,
              autofocus: note == null,
              maxLength: 120,
              maxLines: null,
              style: titleStyle,
              decoration: const InputDecoration(
                labelText: '제목',
                counterText: '',
                isCollapsed: true,
                filled: false,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            )
          else
            Text(note!.title, style: titleStyle),
          const SizedBox(height: 18),
          if (!editing) ...[
            if (note!.goalTargetAmount != null)
              NoteGoalSummary(goal: NoteAmountGoal.fromNote(note)!),
            RichNoteViewer(
              document: documentFromNote(note),
              onTap: _restoreDraftAndEdit,
              onChecklistToggle: _toggleChecklistItem,
              minHeight: 110,
              bordered: false,
              scrollable: false,
              contentPadding: EdgeInsets.zero,
              lineHeight: 1.5,
              baseFontSize: 14,
            ),
            if (note.scheduleType != 'none') ...[
              const Divider(height: 28),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(noteScheduleSummary(note)),
                subtitle: note.notificationEnabled
                    ? Text(
                        '${noteNotificationSummary(note)} · ${note.alarmSoundName ?? '기본 알람음'} · ${note.alarmVibrationEnabled ? '진동 켜짐' : '진동 꺼짐'}',
                      )
                    : null,
              ),
            ],
          ] else ...[
            RichNoteEditor(
              controller: _richController,
              focusNode: _richFocus,
              scrollController: _richScroll,
              minHeight: 420,
              showToolbar: false,
              bordered: false,
              scrollable: false,
              contentPadding: EdgeInsets.zero,
              lineHeight: 1.5,
              baseFontSize: 14,
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              title: const Text('추가 설정'),
              subtitle: Text(noteScheduleLabel(_scheduleType)),
              children: [
                DropdownButtonFormField<NoteScheduleType>(
                  initialValue: _scheduleType,
                  decoration: const InputDecoration(labelText: '일정 유형'),
                  items: [
                    for (final type in NoteScheduleType.values)
                      DropdownMenuItem(
                        value: type,
                        child: Text(noteScheduleLabel(type)),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(
                          () => _scheduleType = value ?? NoteScheduleType.none,
                        ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _showOnCalendar,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _showOnCalendar = value),
                  title: const Text('캘린더에 표시'),
                  subtitle: const Text('꺼두면 알림이나 반복 설정이 있어도 캘린더에는 보이지 않습니다.'),
                ),
                if (_scheduleType == NoteScheduleType.once) ...[
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.notifications_outlined),
                    title: Text(
                      _oneTimeAt == null
                          ? '알림 날짜와 시간 선택'
                          : formatNoteReminder(_oneTimeAt!),
                    ),
                    onTap: _busy ? null : _pickOneTime,
                    trailing: const Icon(Icons.chevron_right),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: notificationSupported && _notificationEnabled,
                    onChanged: notificationSupported
                        ? (value) =>
                              setState(() => _notificationEnabled = value)
                        : null,
                    title: const Text('Android 시스템 알림'),
                    subtitle: Text(
                      notificationSupported
                          ? '이 기기에서만 알림을 보냅니다. 알람 설정은 동기화하지 않습니다.'
                          : 'Android 기기에서만 지원합니다.',
                    ),
                  ),
                  if (notificationSupported && _notificationEnabled) ...[
                    TextField(
                      controller: _notificationLeadMinutes,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(
                        labelText: '추가 사전 알림',
                        helperText: '분 단위, 쉼표로 구분. 예: 10, 60, 1440',
                      ),
                    ),
                    TextField(
                      controller: _snoozeMinutes,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '스누즈',
                        suffixText: '분',
                      ),
                    ),
                  ],
                ],
                if (_scheduleType.isRepeating) ...[
                  const SizedBox(height: 8),
                  _TimeTile(
                    label: '리셋 시각',
                    value: _resetTime,
                    icon: Icons.restart_alt,
                    onTap: () => _pickTime(notification: false),
                  ),
                  if (_scheduleType == NoteScheduleType.weekly)
                    DropdownButtonFormField<int>(
                      initialValue: _weekday,
                      decoration: const InputDecoration(labelText: '리셋 요일'),
                      items: [
                        for (var day = 1; day <= 7; day++)
                          DropdownMenuItem(
                            value: day,
                            child: Text(noteWeekdayLabel(day)),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _weekday = value ?? DateTime.monday),
                    ),
                  if (_scheduleType == NoteScheduleType.weekly) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (var day = 1; day <= 7; day++)
                            FilterChip(
                              selected: _weekdays.contains(day),
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  _weekdays.add(day);
                                } else {
                                  _weekdays.remove(day);
                                }
                              }),
                              label: Text(noteWeekdayLabel(day)),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_scheduleType == NoteScheduleType.monthly)
                    TextField(
                      controller: _dayOfMonth,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '매월 리셋 날짜',
                        suffixText: '일',
                      ),
                    ),
                  if (_scheduleType == NoteScheduleType.yearly) ...[
                    TextField(
                      controller: _dayOfMonth,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '매년 리셋 날짜',
                        suffixText: '일',
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('매년 기준 월'),
                      subtitle: Text('${_anchorDate.month}월'),
                      trailing: const Icon(Icons.calendar_month_outlined),
                      onTap: _pickAnchorDate,
                    ),
                  ],
                  if (_scheduleType == NoteScheduleType.interval) ...[
                    TextField(
                      controller: _intervalDays,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '반복 간격',
                        suffixText: '일',
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('반복 기준일'),
                      subtitle: Text(noteDateKey(_anchorDate)),
                      trailing: const Icon(Icons.calendar_month_outlined),
                      onTap: _pickAnchorDate,
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: notificationSupported && _notificationEnabled,
                    onChanged: notificationSupported
                        ? (value) =>
                              setState(() => _notificationEnabled = value)
                        : null,
                    title: const Text('Android 시스템 알림'),
                    subtitle: Text(
                      notificationSupported
                          ? '이 기기에서만 알림을 보냅니다. 정확한 알람 권한이 필요합니다.'
                          : 'Android 기기에서만 지원합니다.',
                    ),
                  ),
                  if (notificationSupported &&
                      _notificationEnabled &&
                      _scheduleType != NoteScheduleType.daily)
                    TextField(
                      controller: _notificationDaysBefore,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '리셋 며칠 전 알림',
                        suffixText: '일 전',
                      ),
                    ),
                  if (notificationSupported && _notificationEnabled)
                    _TimeTile(
                      label: '알림 시각',
                      value: _notificationTime,
                      icon: Icons.notifications_active_outlined,
                      onTap: () => _pickTime(notification: true),
                    ),
                  if (notificationSupported &&
                      _notificationEnabled &&
                      _scheduleType != NoteScheduleType.daily)
                    TextField(
                      controller: _notificationExtraDaysBefore,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(
                        labelText: '추가 알림일',
                        helperText: '리셋 며칠 전인지 쉼표로 구분. 예: 1, 3, 7',
                      ),
                    ),
                  if (notificationSupported && _notificationEnabled)
                    TextField(
                      controller: _snoozeMinutes,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '스누즈',
                        suffixText: '분',
                      ),
                    ),
                ],
                if (showAlarmControls) _alarmSoundControls(context),
                const SizedBox(height: 8),
              ],
            ),
            Row(
              children: [
                FilterChip(
                  selected: _pinned,
                  onSelected: (value) => setState(() => _pinned = value),
                  avatar: const Icon(Icons.push_pin_outlined, size: 16),
                  label: const Text('상단 고정'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
    final inset = wide && !_expanded ? 74.0 : 12.0;
    final dialog = Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: inset,
        vertical: _expanded ? 8 : 24,
      ),
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: SizedBox(
        width: _expanded ? double.infinity : 900,
        height: _expanded ? double.infinity : 750,
        child: Column(
          children: [
            Material(
              color: colors.surfaceContainerLow,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(10),
              ),
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: _expanded ? '원래 크기' : '확대',
                      icon: Icon(
                        _expanded ? Icons.fullscreen_exit : Icons.open_in_full,
                        size: 16,
                      ),
                      onPressed: () => setState(() => _expanded = !_expanded),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => editing
                                ? session.requestExit()
                                : session.closeRoute(),
                      icon: const Icon(Icons.close, size: 17),
                      label: const Text('닫기'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 46,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  if (editing) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _accent(context),
                        side: const BorderSide(color: _green),
                        minimumSize: const Size(44, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      onPressed: _busy ? null : _save,
                      child: const Text('저장'),
                    ),
                    const VerticalDivider(indent: 10, endIndent: 10, width: 24),
                    Expanded(
                      child: RichNoteToolbar(
                        controller: _richController,
                        compact: false,
                      ),
                    ),
                    IconButton(
                      tooltip: _pinned ? '고정 해제' : '상단 고정',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _pinned = !_pinned),
                      icon: Icon(
                        _pinned
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 21,
                      ),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => session.requestExit(
                              onExit: _entry == null
                                  ? null
                                  : () => setState(() {
                                      _editing = false;
                                      _error = null;
                                    }),
                            ),
                      child: const Text('취소'),
                    ),
                  ] else ...[
                    const Spacer(),
                    IconButton(
                      tooltip: note!.pinned ? '고정 해제' : '상단 고정',
                      onPressed: () => _togglePin(note),
                      icon: Icon(
                        note.pinned
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 21,
                      ),
                    ),
                    IconButton(
                      tooltip: '편집',
                      onPressed: _restoreDraftAndEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: '삭제',
                      onPressed: () async {
                        if (await _confirmDelete(context, ref, note) &&
                            mounted) {
                          await session.closeRoute();
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                  const SizedBox(width: 8),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: editing
                  ? body
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _restoreDraftAndEdit,
                      child: SizedBox.expand(child: body),
                    ),
            ),
          ],
        ),
      ),
    );
    final outside = wide && !_expanded;
    return Stack(
      alignment: Alignment.center,
      children: [
        dialog,
        if (!editing)
          SizedBox(
            width: outside ? 1040 : double.infinity,
            child: Row(
              children: [
                if (widget.previous != null) _arrow(true, outside),
                const Spacer(),
                if (widget.next != null) _arrow(false, outside),
              ],
            ),
          ),
      ],
    );
  }

  Widget _arrow(bool prev, bool outside) => Material(
    type: MaterialType.transparency,
    child: IconButton(
      tooltip: prev ? '이전 메모' : '다음 메모',
      onPressed: prev ? widget.previous : widget.next,
      icon: Icon(
        prev ? Icons.chevron_left : Icons.chevron_right,
        size: outside ? 38 : 20,
        color: outside
            ? Colors.white
            : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Future<void> _togglePin(Note note) async {
    final dao = ref.read(notesDaoProvider);
    await dao.setPinned(note.id, !note.pinned);
    final updated = await dao.getNoteWithChecklist(note.id);
    if (mounted && updated != null) setState(() => _entry = updated);
  }
}

Widget _force24HourTimePicker(BuildContext context, Widget? child) {
  return MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: child ?? const SizedBox.shrink(),
  );
}

String _formatDuration(int milliseconds) {
  final duration = Duration(milliseconds: milliseconds);
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      trailing: TextButton(onPressed: onTap, child: Text(value)),
    );
  }
}
