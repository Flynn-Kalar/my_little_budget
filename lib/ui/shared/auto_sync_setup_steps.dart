import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class AutoSyncSetupSteps extends StatelessWidget {
  const AutoSyncSetupSteps({
    super.key,
    required this.accent,
    required this.border,
    required this.muted,
  });
  final Color accent;
  final Color border;
  final Color muted;

  static const _supabaseUrl = 'https://supabase.com/';
  static final _tableSyncSql = rootBundle.loadString(
    'supabase/table_sync_v2_schema.sql',
  );

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Theme.of(context).colorScheme.onSurface,
      height: 1.45,
      fontSize: 18,
      fontWeight: FontWeight.w800,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('1. ', style: style),
            InkWell(
              onTap: () => _openSupabase(context),
              child: Text(
                _supabaseUrl,
                style: style.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w800,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
            Text(
              '에서 GitHub 아이디가 있으면 GitHub 연동으로 로그인합니다. GitHub 아이디가 없으면 계정을 생성합니다.',
              style: style,
            ),
          ],
        ),
        const SizedBox(height: 10),
        const _GuideImage(assetName: 'assets/help/supabase-sign-up.png'),
        const SizedBox(height: 10),
        Text(
          '2. 조직 생성 화면에서 Type은 Personal, Plan은 Free 플랜으로 시작하면 됩니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-create-organization.png',
        ),
        const SizedBox(height: 10),
        Text('3. Supabase 프로젝트를 만듭니다.', style: style),
        const SizedBox(height: 10),
        const _GuideImage(assetName: 'assets/help/supabase-create-project.png'),
        const SizedBox(height: 10),
        Text(
          '지역은 Asia-Pacific처럼 아시아 지역으로 지정하는 것이 좋습니다. 비밀번호를 설정해야 Storage bucket 생성이 가능합니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        Text('4. JSON 백업/복원도 사용할 경우에만 Storage bucket을 생성합니다.', style: style),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-create-storage-bucket.png',
        ),
        const SizedBox(height: 10),
        Text(
          '5. 앱 접근용 이메일 사용자 생성: Authentication - Sign In / Providers에서 Email 공급자가 활성화되어 있는지 확인합니다. 이어서 Authentication - Users에서 Add user - Create new user를 눌러 이메일/비밀번호 사용자를 하나 만듭니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-auth-user-create.png',
        ),
        const SizedBox(height: 10),
        Text(
          '중요: 여기서 만드는 이메일과 비밀번호는 my_little_budget 앱이 데이터에 접근할 때 사용하는 Supabase Auth 사용자 로그인 정보입니다. Supabase 대시보드에 로그인하는 계정의 이메일/비밀번호와는 별개이므로, 대시보드 계정 정보를 입력하지 마세요.',
          style: style,
        ),
        const SizedBox(height: 10),
        Text('6. 프로젝트 메인페이지에서 프로젝트 URL을 복사 후 동기화 설정창에 입력합니다.', style: style),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-project-url-copy.png',
        ),
        const SizedBox(height: 10),
        Text(
          '7. Settings - API Keys에서 publishable key(또는 legacy anon public)를 복사해 입력합니다. secret/service_role key는 사용하지 않습니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        const _GuideImage(assetName: 'assets/help/supabase-anon-key-copy.png'),
        const SizedBox(height: 10),
        Text(
          '8. JSON 백업/복원을 사용할 경우에만 앞서 만든 bucket name을 입력합니다. DB 증분 동기화만 쓸 때는 비워둬도 됩니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-storage-bucket-create.png',
        ),
        const SizedBox(height: 10),
        const _GuideImage(
          assetName: 'assets/help/supabase-storage-bucket-name.png',
        ),
        const SizedBox(height: 10),
        Text(
          '9. URL, anon/publishable key, 5단계에서 만든 앱 접근용 Auth 이메일/비밀번호, bucket을 입력하고 설정 저장을 누릅니다. 로그인 성공 후 비밀번호는 저장하지 않고 세션만 보안 저장소에 보관합니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        Text(
          '10. SQL 스키마 설치: 앱에서 설정 저장을 눌러 Auth 로그인을 완료한 뒤 Supabase 대시보드의 SQL Editor에서 새 쿼리 하나를 만듭니다. 아래 SQL 전체를 그대로 붙여넣고 한 번만 실행합니다. 이 SQL이 11개 테이블 설치, 스키마 캐시 갱신, 설치 개수 확인까지 모두 처리합니다. 마지막 결과가 11 / 11인지 확인합니다.',
          style: style,
        ),
        const SizedBox(height: 10),
        const _GuideImage(assetName: 'assets/help/supabase-sql-editor.png'),
        const SizedBox(height: 10),
        FutureBuilder<String>(
          future: _tableSyncSql,
          builder: (context, snapshot) => _SqlCommandBlock(
            border: border,
            muted: muted,
            sql: snapshot.data ?? '-- SQL 명령어를 불러오는 중입니다.',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '11. 별도의 확인 또는 NOTIFY 쿼리를 만들 필요 없이 앱에서 DB 테이블 테스트를 실행합니다. 이후 변경사항은 즉시 업로드되고 앱 시작 시 변경분만 내려옵니다.',
          style: style,
        ),
      ],
    );
  }

  Future<void> _openSupabase(BuildContext context) async {
    final opened = await launchUrl(
      Uri.parse(_supabaseUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Supabase 링크를 열 수 없습니다.')));
    }
  }
}

class _GuideImage extends StatelessWidget {
  const _GuideImage({required this.assetName});

  final String assetName;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showImagePreview(context),
          child: Image.asset(assetName, fit: BoxFit.contain),
        ),
      ),
    );
  }

  void _showImagePreview(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    boundaryMargin: const EdgeInsets.all(1000),
                    minScale: 0.8,
                    maxScale: 8,
                    child: Center(
                      child: Image.asset(assetName, fit: BoxFit.contain),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton.filled(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SqlCommandBlock extends StatefulWidget {
  const _SqlCommandBlock({
    required this.sql,
    required this.border,
    required this.muted,
  });
  final Color border;
  final Color muted;

  final String sql;

  @override
  State<_SqlCommandBlock> createState() => _SqlCommandBlockState();
}

class _SqlCommandBlockState extends State<_SqlCommandBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final codeStyle = TextStyle(
      color: theme.colorScheme.onSurface,
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.35,
    );

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        border: Border.all(color: widget.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: _expanded ? '접기' : '펼치기',
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        _expanded ? 'SQL 명령어 접기' : 'SQL 명령어 펼쳐보기',
                        style: TextStyle(
                          color: widget.muted,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: widget.sql));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('SQL 명령어를 복사했습니다.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('복사'),
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: SelectableText(widget.sql, style: codeStyle),
            ),
          ],
        ],
      ),
    );
  }
}
