# rc.21 Windows 및 Google Play 내부 테스트 배포

Status: ready-for-agent

2026-12-02 사용자 요청: 현재 버전 배포.

- 원격 GitHub 공개 최신 rc.20+69 및 Google Play internal rc.20 (69) completed 확인.
- 현재 작업 트리의 예산 합계 포함 설정, 예정 계좌 거래 접기, 투자 수량 입력 개선을 rc.21+70으로 배포한다.
- DB 29 → 30. 기존 예산 그룹은 합계 포함이 기본이며 백업·동기화·다음 달 복사를 보존한다.
- Windows AppId, Android applicationId 및 기존 서명키를 유지한다.
- 전체 테스트와 앱 소스·테스트 정적 검사, Windows·Android release 빌드를 검증한다.
- 첫 전체 테스트에서 스키마 기대값(29→30) 및 접힌 예정 거래를 먼저 펼쳐야 하는 기존 UI 테스트 2건을 보정했다. 제품 코드는 추가 변경하지 않았다.
- 기본 Android Studio JDK 25.0.3으로 Gradle 초기화 실패. 기존 설치된 JDK 21을 해당 빌드 프로세스에만 적용한다.
- 최종 소스 커밋 이후 scripts/publish_windows_release.ps1로 Setup·Update·AAB·SHA256SUMS를 게시하고 서버 해시와 태그를 확인한다.
- Google Play internal에 rc.21 (70)을 출시하고 별도 edit에서 completed 상태를 검증한다.
- 검증 로그와 최종 배포 결과는 이 디렉터리의 로컬 로그 및 installer/output/release-result.json에 보관한다.
- 최종 전체 Flutter 테스트 719개 통과 (`tests-final.log`). 첫 실행의 2건 실패는 기존 검사 기대값과 예정 거래의 펼치기·스크롤 처리를 수정한 뒤 해소했다.
- `dart analyze lib test` 및 `git diff --check` 통과. 최종 수정한 검사 2개 파일의 집중 테스트 13개도 통과.
- Android release AAB 빌드 성공. bundletool 구조 검증 및 package `com.my_little_budget`, versionName rc.21, versionCode 70 확인. jarsigner 검증 통과 및 rc.20과 동일한 서명 인증서 SHA-256 확인.
