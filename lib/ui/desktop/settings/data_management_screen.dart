import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/supabase_backup_settings.dart';
import '../../../data/supabase_operation_status.dart';
import '../../shared/auto_sync_setup_steps.dart';
import '../../shared/backup_status.dart';
import '../../shared/data_management_actions.dart';
import '../../shared/local_backup_panel.dart';
import '../../shared/transaction_csv_panel.dart';

class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key});

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen>
    with DataManagementActions<DataManagementScreen> {
  @override
  Widget build(BuildContext context) {
    final supabaseSettings = ref.watch(supabaseBackupSettingsProvider);
    final operationStatus = ref.watch(supabaseOperationStatusProvider);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 900),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: dataBusy ? null : () => context.go('/settings'),
              icon: Icon(Icons.chevron_left),
              label: Text('설정'),
            ),
            SizedBox(height: 8),
            Text(
              '데이터 백업 / 복원',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              '앱 데이터를 JSON으로 저장하거나, 백업 파일로 현재 데이터를 전체 교체할 수 있습니다.',
              style: TextStyle(fontSize: 13, color: context.desktopMuted),
            ),
            SizedBox(height: 24),
            _SyncModeSelector(
              selected: selectedSyncMode,
              onChanged: dataBusy
                  ? null
                  : (mode) => setState(() => selectedSyncMode = mode),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: switch (selectedSyncMode) {
                DataSyncMode.local => _LocalBackupPanel(
                  key: const ValueKey('settings-local-sync-panel'),
                  busy: dataBusy,
                  onExport: exportBackup,
                  onImport: importBackup,
                  onBusyChanged: (value) {
                    if (mounted) setState(() => dataBusy = value);
                  },
                ),
                DataSyncMode.auto => _SupabaseSettingsCard(
                  key: const ValueKey('settings-auto-sync-panel'),
                  urlController: supabaseUrlController,
                  anonKeyController: supabaseAnonKeyController,
                  emailController: supabaseEmailController,
                  passwordController: supabasePasswordController,
                  bucketController: supabaseBucketController,
                  configured:
                      supabaseSettings.isConfigured ||
                      supabaseSettings.isTableSyncConfigured,
                  settings: supabaseSettings,
                  operationStatus: operationStatus,
                  busy: dataBusy,
                  onSave: saveSupabaseSettings,
                  onTest: testSupabaseSettings,
                  onTestTables: testSupabaseTables,
                  onClear: clearSupabaseSettings,
                  onUpload: uploadSupabaseBackup,
                  onRestore: restoreSupabaseBackup,
                  onRefresh: refreshSupabaseRemoteStatus,
                  onSyncNow: syncNow,
                ),
                DataSyncMode.windows => const _WindowsDownloadPanel(
                  key: ValueKey('settings-windows-download-panel'),
                ),
              },
            ),
            if (dataBusy) ...[
              SizedBox(height: 16),
              if (syncProgress != null) ...[
                Text(
                  '${syncProgress!.label} ${syncProgress!.percent}%',
                  key: const ValueKey('settings-supabase-sync-progress-label'),
                ),
                const SizedBox(height: 8),
              ],
              LinearProgressIndicator(
                key: const ValueKey('settings-supabase-sync-progress'),
                minHeight: 3,
                value: syncProgress?.fraction,
              ),
            ],
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.5),
            _ResetDeviceButton(
              key: const ValueKey('settings-data-reset-button'),
              busy: dataBusy,
              onPressed: resetAllData,
            ),
            SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _SyncModeSelector extends StatelessWidget {
  const _SyncModeSelector({required this.selected, required this.onChanged});

  final DataSyncMode selected;
  final ValueChanged<DataSyncMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SyncModeRow(
              mode: DataSyncMode.local,
              selected: selected,
              label: '로컬',
              onChanged: onChanged,
            ),
            const SizedBox(height: 10),
            _SyncModeRow(
              mode: DataSyncMode.auto,
              selected: selected,
              label: '자동 동기화',
              onChanged: onChanged,
            ),
            const SizedBox(height: 10),
            _SyncModeRow(
              mode: DataSyncMode.windows,
              selected: selected,
              label: 'Windows 버전 설치',
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncModeRow extends StatelessWidget {
  const _SyncModeRow({
    required this.mode,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final DataSyncMode mode;
  final DataSyncMode selected;
  final String label;
  final ValueChanged<DataSyncMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected == mode;
    final color = context.desktopAccent;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onChanged == null ? null : () => onChanged!(mode),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? color : context.desktopMuted,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalBackupPanel extends StatelessWidget {
  const _LocalBackupPanel({
    super.key,
    required this.busy,
    required this.onExport,
    required this.onImport,
    required this.onBusyChanged,
  });

  final bool busy;
  final VoidCallback onExport;
  final VoidCallback onImport;
  final ValueChanged<bool> onBusyChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: key,
      children: [
        _ActionCard(
          buttonKey: const ValueKey('settings-backup-export-button'),
          icon: Icons.file_upload_outlined,
          title: 'JSON 백업 내보내기',
          description: '현재 앱 데이터를 하나의 JSON 파일로 저장합니다.',
          buttonLabel: '백업 파일 만들기',
          onPressed: busy ? null : onExport,
        ),
        const SizedBox(height: 12),
        _ActionCard(
          buttonKey: const ValueKey('settings-backup-import-button'),
          icon: Icons.file_download_outlined,
          title: 'JSON 백업 불러오기',
          description: '백업 JSON 파일을 확인한 뒤 현재 데이터를 백업 데이터로 교체합니다.',
          buttonLabel: '백업 파일 선택',
          danger: true,
          onPressed: busy ? null : onImport,
        ),
        const SizedBox(height: 12),
        LocalBackupPanel(enabled: !busy, onBusyChanged: onBusyChanged),
        TransactionCsvPanel(enabled: !busy, onBusyChanged: onBusyChanged),
      ],
    );
  }
}

class _WindowsDownloadPanel extends StatelessWidget {
  const _WindowsDownloadPanel({super.key});

  static const _releasesUrl =
      'https://github.com/Flynn-Kalar/my_little_budget/releases';

  @override
  Widget build(BuildContext context) {
    return Card(
      key: key,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.desktop_windows_outlined,
                  color: context.desktopAccent,
                ),
                const SizedBox(width: 12),
                const Text(
                  '다운로드',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Windows PC 버전은 GitHub Releases에서 받을 수 있습니다.',
              style: TextStyle(color: context.desktopMuted),
            ),
            const SizedBox(height: 12),
            SelectableText(
              'Windows 버전 다운로드\n$_releasesUrl',
              style: TextStyle(
                color: context.desktopAccent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Android 버전은 현재 내부 테스트/직접 설치용으로 제공됩니다.',
              style: TextStyle(color: context.desktopMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResetDeviceButton extends StatelessWidget {
  const _ResetDeviceButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          foregroundColor: context.desktopExpense,
          backgroundColor: context.desktopExpense.withValues(alpha: 0.10),
        ),
        icon: const Icon(Icons.delete_forever_outlined),
        label: const Text('기기 초기화'),
      ),
    );
  }
}

class _SupabaseSettingsCard extends StatelessWidget {
  const _SupabaseSettingsCard({
    super.key,
    required this.urlController,
    required this.anonKeyController,
    required this.emailController,
    required this.passwordController,
    required this.bucketController,
    required this.configured,
    required this.settings,
    required this.operationStatus,
    required this.busy,
    required this.onSave,
    required this.onTest,
    required this.onTestTables,
    required this.onClear,
    required this.onUpload,
    required this.onRestore,
    required this.onRefresh,
    required this.onSyncNow,
  });

  final TextEditingController urlController;
  final TextEditingController anonKeyController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController bucketController;
  final bool configured;
  final SupabaseBackupSettings settings;
  final SupabaseOperationStatus operationStatus;
  final bool busy;
  final VoidCallback onSave;
  final VoidCallback onTest;
  final VoidCallback onTestTables;
  final VoidCallback onClear;
  final VoidCallback onUpload;
  final VoidCallback onRestore;
  final VoidCallback onRefresh;
  final VoidCallback onSyncNow;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_sync_outlined, color: context.desktopAccent),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Supabase 자동 동기화 및 백업',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _AutoSyncSetupGuide(),
            const SizedBox(height: 12),
            Text(
              'DB 동기화는 사용자가 입력한 Supabase Auth 이메일 계정으로 보호됩니다. 비밀번호는 저장하지 않고 로그인 세션만 보안 저장소에 보관합니다. service_role/secret key는 입력하지 마세요.',
              style: TextStyle(fontSize: 13, color: context.desktopMuted),
            ),
            SizedBox(height: 16),
            _AutoSyncStatusPanel(settings: settings, status: operationStatus),
            const SizedBox(height: 12),
            _JsonBackupStatusPanel(settings: settings, status: operationStatus),
            SizedBox(height: 16),
            TextField(
              key: const ValueKey('settings-supabase-url-field'),
              controller: urlController,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Supabase URL',
                hintText: 'https://project-ref.supabase.co',
                prefixIcon: Icon(Icons.link),
              ),
            ),
            SizedBox(height: 12),
            TextField(
              key: const ValueKey('settings-supabase-anon-key-field'),
              controller: anonKeyController,
              enabled: !busy,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'anon / publishable key',
                prefixIcon: Icon(Icons.key_outlined),
              ),
            ),
            SizedBox(height: 12),
            TextField(
              key: const ValueKey('settings-supabase-email-field'),
              controller: emailController,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Supabase Auth 이메일',
                prefixIcon: Icon(Icons.email_outlined),
              ),
            ),
            SizedBox(height: 12),
            TextField(
              key: const ValueKey('settings-supabase-password-field'),
              controller: passwordController,
              enabled: !busy,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Supabase Auth 비밀번호',
                helperText: '비밀번호는 기기에 저장하지 않습니다.',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            SizedBox(height: 12),
            TextField(
              key: const ValueKey('settings-supabase-bucket-field'),
              controller: bucketController,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Storage bucket',
                hintText: 'my-little-budget',
                helperText: 'JSON 백업/복원을 사용할 때만 입력합니다.',
                prefixIcon: Icon(Icons.inventory_2_outlined),
              ),
            ),
            SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('settings-supabase-save-button'),
                  onPressed: busy ? null : onSave,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('설정 저장'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('settings-supabase-test-button'),
                  onPressed: busy ? null : onTest,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Storage 연결 테스트'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('settings-supabase-table-test-button'),
                  onPressed: busy ? null : onTestTables,
                  icon: const Icon(Icons.storage_outlined),
                  label: const Text('DB 테이블 테스트'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('settings-supabase-refresh-button'),
                  onPressed: busy ? null : onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('백업 상태 확인'),
                ),
                FilledButton.icon(
                  key: const ValueKey('settings-supabase-sync-now-button'),
                  onPressed: busy ? null : onSyncNow,
                  icon: const Icon(Icons.sync),
                  label: const Text('지금 동기화'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('settings-supabase-clear-button'),
                  onPressed: busy || !configured ? null : onClear,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('설정 삭제'),
                ),
                FilledButton.icon(
                  key: const ValueKey('settings-supabase-upload-button'),
                  onPressed: busy ? null : onUpload,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('JSON 백업 업로드'),
                ),
                FilledButton.icon(
                  key: const ValueKey('settings-supabase-restore-button'),
                  onPressed: busy ? null : onRestore,
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('JSON 백업 복원'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoSyncSetupGuide extends StatefulWidget {
  const _AutoSyncSetupGuide();

  @override
  State<_AutoSyncSetupGuide> createState() => _AutoSyncSetupGuideState();
}

class _AutoSyncSetupGuideState extends State<_AutoSyncSetupGuide> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('settings-auto-sync-setup-guide'),
      decoration: BoxDecoration(
        border: Border.all(color: context.desktopBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: ExpansionTile(
        initiallyExpanded: _expanded,
        onExpansionChanged: (value) => setState(() => _expanded = value),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: Icon(Icons.help_outline, color: context.desktopAccent),
        title: const Text(
          '자동동기화 설정방법',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        children: [
          AutoSyncSetupSteps(
            accent: context.desktopAccent,
            border: context.desktopBorder,
            muted: context.desktopMuted,
          ),
        ],
      ),
    );
  }
}

class _AutoSyncStatusPanel extends StatelessWidget {
  const _AutoSyncStatusPanel({required this.settings, required this.status});

  final SupabaseBackupSettings settings;
  final SupabaseOperationStatus status;

  @override
  Widget build(BuildContext context) {
    final info = syncStatus(settings, status);
    return _StatusPanel(
      panelKey: const ValueKey('settings-supabase-status-panel'),
      title: '자동 동기화',
      badge: (label: info.label, tone: info.tone),
      lines: info.lines,
    );
  }
}

class _JsonBackupStatusPanel extends StatelessWidget {
  const _JsonBackupStatusPanel({required this.settings, required this.status});

  final SupabaseBackupSettings settings;
  final SupabaseOperationStatus status;

  @override
  Widget build(BuildContext context) {
    final info = backupStatus(settings, status);
    return _StatusPanel(
      panelKey: const ValueKey('settings-json-backup-status-panel'),
      title: 'JSON 백업 / 복원',
      badge: (label: info.label, tone: info.tone),
      lines: info.lines,
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.panelKey,
    required this.title,
    required this.badge,
    required this.lines,
  });

  final Key panelKey;
  final String title;
  final ({String label, BackupStatusTone tone}) badge;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Container(
    key: panelKey,
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            _StatusChip(label: badge.label, tone: badge.tone),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          lines.join('\n'),
          style: TextStyle(
            fontSize: 13,
            color: context.desktopMuted,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.tone});

  final String label;
  final BackupStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      BackupStatusTone.success => context.desktopIncome,
      BackupStatusTone.error => context.desktopExpense,
      BackupStatusTone.progress => context.desktopAccent,
      BackupStatusTone.warning => Theme.of(context).colorScheme.tertiary,
      BackupStatusTone.neutral => context.desktopMuted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.buttonKey,
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
    this.danger = false,
  });

  final Key buttonKey;
  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? context.desktopExpense : context.desktopAccent;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: color),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(fontSize: 13, color: context.desktopMuted),
                  ),
                ],
              ),
            ),
            SizedBox(width: 12),
            FilledButton.icon(
              key: buttonKey,
              onPressed: onPressed,
              icon: Icon(danger ? Icons.restore_outlined : Icons.save_alt),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
