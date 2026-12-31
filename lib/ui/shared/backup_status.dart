import '../../data/supabase_backup_settings.dart';
import '../../data/supabase_operation_status.dart';

String _formatIso(String? value) {
  if (value == null || value.isEmpty) return '없음';
  return _formatDate(DateTime.tryParse(value));
}

String _formatDate(DateTime? value) {
  if (value == null) return '';
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

enum BackupStatusTone { neutral, progress, success, warning, error }

({String label, BackupStatusTone tone}) _syncBadge(
  SupabaseBackupSettings settings,
  SupabaseOperationStatus status,
) {
  if (!settings.isTableSyncConfigured) {
    return (label: '미설정', tone: BackupStatusTone.neutral);
  }
  return switch (status.fullSyncResult) {
    SyncOperationResult.none => (label: '확인 전', tone: BackupStatusTone.neutral),
    SyncOperationResult.running => (
      label: '동기화 중',
      tone: BackupStatusTone.progress,
    ),
    SyncOperationResult.success => (
      label: '정상',
      tone: BackupStatusTone.success,
    ),
    SyncOperationResult.authRequired => (
      label: '로그인 필요',
      tone: BackupStatusTone.warning,
    ),
    SyncOperationResult.failure => (label: '오류', tone: BackupStatusTone.error),
  };
}

({String label, BackupStatusTone tone}) _storageBadge(
  SupabaseBackupSettings settings,
  SupabaseOperationStatus status,
) {
  if (!settings.isConfigured) {
    return (label: '미설정', tone: BackupStatusTone.neutral);
  }
  return switch (status.storageCheckResult) {
    StorageCheckResult.unknown => (
      label: '확인 전',
      tone: BackupStatusTone.neutral,
    ),
    StorageCheckResult.exists => (
      label: '백업 있음',
      tone: BackupStatusTone.success,
    ),
    StorageCheckResult.missing => (
      label: '백업 없음',
      tone: BackupStatusTone.warning,
    ),
    StorageCheckResult.failure => (
      label: '연결 오류',
      tone: BackupStatusTone.error,
    ),
  };
}

String _syncResultLabel(SyncOperationResult result) => switch (result) {
  SyncOperationResult.none => '기록 없음',
  SyncOperationResult.running => '실행 중',
  SyncOperationResult.success => '성공',
  SyncOperationResult.failure => '실패',
  SyncOperationResult.authRequired => '로그인 필요',
};

String _dbConnectionLabel(
  SupabaseOperationStatus status,
) => switch (status.dbConnectionResult) {
  DbConnectionResult.unknown => '확인 전',
  DbConnectionResult.success =>
    '정상 (${status.dbConnectionTableCount ?? 0}개, ${_formatIso(status.dbConnectionCheckedAt)})',
  DbConnectionResult.failure => '오류 (${status.dbConnectionError ?? '원인 불명'})',
};

String _storageResultLabel(StorageCheckResult result) => switch (result) {
  StorageCheckResult.unknown => '확인 전',
  StorageCheckResult.exists => 'latest.json 있음',
  StorageCheckResult.missing => 'latest.json 없음',
  StorageCheckResult.failure => '확인 실패',
};

({String label, BackupStatusTone tone, List<String> lines}) syncStatus(
  SupabaseBackupSettings settings,
  SupabaseOperationStatus status,
) {
  final badge = _syncBadge(settings, status);
  final lines = <String>[
    '설정: ${settings.isTableSyncConfigured ? '완료' : '미설정'}',
    '동작: 앱 시작·복귀 시 전체 동기화, 데이터 변경 시 자동 업로드',
    '최근 전체 동기화: ${_syncResultLabel(status.fullSyncResult)}',
    '실행 시각: ${_formatIso(status.fullSyncAttemptedAt)}',
    '최근 성공: ${_formatIso(status.fullSyncSucceededAt)}',
    '전송: 업로드 ${status.fullSyncUploaded}건 / 다운로드 ${status.fullSyncDownloaded}건',
    '최근 자동 업로드: ${_syncResultLabel(status.autoUploadResult)}',
    '자동 업로드 시각: ${_formatIso(status.autoUploadAttemptedAt)}',
    '자동 업로드: ${status.autoUploadCount}건',
    '업로드 대기: ${status.pendingUploadCount == null ? '집계되지 않음' : '${status.pendingUploadCount}건'}',
    'DB 연결 확인: ${_dbConnectionLabel(status)}',
  ];
  final stage = [
    status.fullSyncErrorTable,
    status.fullSyncErrorStage,
  ].whereType<String>().where((value) => value.isNotEmpty).join(' / ');
  if (stage.isNotEmpty) lines.add('실패 단계: $stage');
  if (status.fullSyncError != null) {
    lines.add('오류: ${status.fullSyncError}');
  }
  if (status.autoUploadError != null) {
    lines.add('자동 업로드 오류: ${status.autoUploadError}');
  }

  return (label: badge.label, tone: badge.tone, lines: lines);
}

({String label, BackupStatusTone tone, List<String> lines}) backupStatus(
  SupabaseBackupSettings settings,
  SupabaseOperationStatus status,
) {
  final badge = _storageBadge(settings, status);
  final lines = <String>[
    'Storage 설정: ${settings.isConfigured ? '사용 가능' : '미설정'}',
    '파일: ${settings.normalized().pathPrefix}/latest.json',
    '원격 백업: ${_storageResultLabel(status.storageCheckResult)}',
    '상태 확인: ${_formatIso(status.storageCheckedAt)}',
    '원격 수정: ${_formatIso(status.storageRemoteUpdatedAt)}',
    '마지막 JSON 백업: ${_formatIso(settings.lastBackupAt)}',
    '마지막 JSON 복원: ${_formatIso(settings.lastRestoreAt)}',
  ];
  if (status.storageError != null) {
    lines.add('Storage 오류: ${status.storageError}');
  }
  return (label: badge.label, tone: badge.tone, lines: lines);
}
