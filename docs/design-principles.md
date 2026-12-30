# sirchr 설계 원칙 (마지막 수정 2026-12-30)

원칙은 구체적인 지시가 아니라 선택을 가리는 판단 기준이다. 근거가 있는 항목만 유효한 원칙으로 둔다. 한 번만 나온 결정은 관찰 메모에 둔다.

## 유효한 원칙

### P1. 창을 열 때 사용자를 앱 폴더 읽기로 기다리게 하지 않는다.
- 이유: 창을 여는 순간 메인 스레드가 앱 폴더를 다시 읽으면 입력이 멈춘다. 첫 헤드는 동기 스캔으로 되돌리는 변이를 테스트가 잡지 못했고, 스캔 중 갱신도 버려져 반려됐다.
- 확인 방법: 창을 열 때 `fs_usage`로 메인 스레드의 `/Applications` 읽기가 0건인지 본다. `AppIndexCache` 테스트와 스캔 중 갱신 재실행 테스트를 돌린다.
- 근거 종류: 검증 반려 / 검증 통과 / 병합 PR
- 근거: [PR #17](https://github.com/hangs0908/sirchr/pull/17) 첫 헤드 반려 — 메인 스레드 동기 앱 스캔으로 되돌리는 변이를 테스트가 잡지 못함, 스캔 중 갱신 유실. 최종 통과 — 창을 열 때 메인 스레드 `/Applications` 읽기 0건. 병합 커밋 `dace709`.
- 확인 날짜: 2026-12-25

### P2. 검색 입력은 같은 검색을 메인 스레드에서 반복하지 않는다.
- 이유: 같은 검색이 입력마다 다시 돌면 첫 글자 반영이 늦어진다. 결과를 재사용한 뒤 첫 `a` 반영 중앙값이 줄었다.
- 확인 방법: 기록 50건·200건에서 첫 `a`가 반영되기까지 걸린 시간의 중앙값을 base와 같은 조건에서 잰다. 검색 중 복사·고정·삭제·비우기·범위 전환 때 결과가 바로 바뀌는지 본다.
- 근거 종류: 병합 PR / 검증 통과
- 근거: [PR #12](https://github.com/hangs0908/sirchr/pull/12) 검증 통과(2026-12-21, 헤드 `a9c3698`) — 기록 50건 106.5ms → 48.3ms, 200건 129.6ms → 48.7ms. 결과 13개가 base와 같음.
- 확인 날짜: 2026-12-21

### P3. 검색 확장은 관련 없는 결과를 늘리지 않는다.
- 이유: 오타 허용을 넓히면 짧은 검색어가 앱을 잔뜩 끌어온다. 첫 헤드는 변이 생존과 결과 폭증으로 반려됐다.
- 확인 방법: 실제 앱·설정 목록에서 `map`·`set`·`abc`·`ㄱ` 결과 수가 base와 같은지 본다. 자모 한 글자는 맞추지 않는지, 다른 일치가 있을 때 오타 허용이 꺼지는지 `SearchRegressionTests`로 본다.
- 근거 종류: 검증 반려 / 검증 통과 / 병합 PR
- 근거: [PR #19](https://github.com/hangs0908/sirchr/pull/19) 첫 헤드 `6e6f570` 반려 — 핵심 변이 12개 중 5개 생존, `map` 1→23, `ㄱ` 0→32. 2회차 `c4e984c` 통과(2026-12-25) — 오타 허용은 다른 일치가 없을 때만, 자모 한 글자는 맞추지 않음. `map`/`set`/`abc`/`ㄱ` 결과 수는 base와 같음.
- 확인 날짜: 2026-12-25

### P4. 클립보드 이미지 미리보기는 디코딩 메모리를 제한하고, 복사·붙여넣기는 저장된 원본을 쓴다.
- 이유: 전체 해상도 동기 캐시는 큰 이미지를 스크롤할 때 메모리가 커진다. 첫 헤드는 새 strict-concurrency 경고와 변이 생존으로 반려됐다.
- 확인 방법: 4000×4000 PNG 20장을 넣고 스크롤한 뒤 `phys_footprint`와 peak를 잰다. 복사 결과의 크기와 내용이 원본과 같은지 본다. 캐시 축출 테스트를 돌린다.
- 근거 종류: 검증 반려 / 검증 통과 / 병합 PR
- 근거: [PR #18](https://github.com/hangs0908/sirchr/pull/18) 첫 헤드 `15f5cc9` 반려 — 새 strict-concurrency 경고 4건, 변이 2개 생존. 최종 `4ee076c` 통과 — footprint 1102MB → 102MB, peak 1164MB → 105MB. 작성자가 적은 110→57MB는 쓰지 않는다.
- 확인 날짜: 2026-12-25

### P5. 고정한 클립보드 항목은 목록 맨 위에 두고, 가장 최근에 고정한 항목이 먼저이며, 일반 항목과는 얇은 구분선으로 나눈다.
- 이유: 고정은 남겨 두려는 항목이다. 순서가 흔들리면 고정한 항목을 바로 고를 수 없다.
- 확인 방법: `ClipboardListOrder` 테스트와 UI에서 고정 묶음, 구분선, 방향키가 구분선을 건너뛰는지 본다. 저장 후 다시 읽어도 `pinnedAt` 순서가 같은지 본다.
- 근거 종류: 오너 결정 / 병합 PR
- 근거: 오너 결정 — 고정 항목은 맨 위, 최근 고정이 먼저, 얇은 구분선. [PR #16](https://github.com/hangs0908/sirchr/pull/16) 검증 통과, 변이 5개 모두 잡힘. 병합 커밋 `2905908`.
- 확인 날짜: 2026-12-25

### P6. 업데이트는 설정의 「업데이트 확인」으로 앱 안에서 하고, `brew upgrade`를 업데이트 경로로 쓰지 않는다.
- 이유: 설치는 Homebrew로 해도, 이미 깔린 앱의 업데이트는 설정에서 받는다.
- 확인 방법: README와 설정 일반 탭의 「업데이트 확인」이 같은 경로인지 본다. 업데이트 코드가 `brew upgrade`를 호출하지 않는지 본다.
- 근거 종류: 오너 결정 / 병합 PR
- 근거: 오너 결정 — 업데이트는 설정의 「업데이트 확인」, `brew upgrade`는 쓰지 않음. [PR #13](https://github.com/hangs0908/sirchr/pull/13), [PR #14](https://github.com/hangs0908/sirchr/pull/14), README 설치 절.
- 확인 날짜: 2026-12-24

### P7. 배포는 무료이며, 개인 Homebrew tap의 cask와 GitHub 릴리스 DMG로 한다.
- 이유: 권장 설치는 Homebrew이고, Homebrew를 쓰지 않으면 DMG로 받는다.
- 확인 방법: README의 설치 절과 릴리스 자산 `sirchr-<버전>.zip`, `sirchr-<버전>.dmg`가 있는지 본다. `Scripts/make-release.sh`가 zip과 DMG를 만드는지 본다.
- 근거 종류: 오너 결정 / 병합 PR
- 근거: 오너 결정 — 무료 배포, 개인 tap의 Homebrew cask와 DMG. [PR #14](https://github.com/hangs0908/sirchr/pull/14), [PR #15](https://github.com/hangs0908/sirchr/pull/15).
- 확인 날짜: 2026-12-25

### P8. 업데이트 화면의 진행 표시는 실제 전송량과 설치 단계를 따른다.
- 이유: 받은 바이트와 다른 퍼센트, 압축을 푸는 동안 남는 「다운로드하는 중」은 사용자가 멈춘 줄 알게 한다.
- 확인 방법: 느린 서버에서 퍼센트가 실제 전송을 따라가는지, zip이 도착한 뒤 압축 해제 전에 「설치하는 중」이 보이는지 본다. 크기를 모르거나 0바이트면 퍼센트 없이 표시하는지 본다.
- 근거 종류: 병합 PR / 검증 통과
- 근거: [PR #20](https://github.com/hangs0908/sirchr/pull/20) 검증 통과(헤드 `ffc9208`) — 실제 바이트 진행률, zip 도착 뒤 압축 해제 전에 설치 표시. 느린 서버 UI 36%→82%.
- 확인 날짜: 2026-12-25

### P9. 받은 업데이트 앱은 실행 중인 앱과 같은 서명 요구사항을 만족할 때만 설치한다.
- 이유: 다른 서명의 앱을 덮어쓰면 설치본이 바뀌고, 손쉬운 사용 허용과도 어긋날 수 있다.
- 확인 방법: 다른 서명 zip은 설치를 거부하고 기존 버전이 남는지 본다. 같은 서명의 새 버전은 설치되고 다시 켜지는지 본다.
- 근거 종류: 병합 PR / 검증 통과
- 근거: [PR #13](https://github.com/hangs0908/sirchr/pull/13) — 압축을 푼 앱과 스테이징 앱을 실행 중인 앱의 designated requirement로 검사. [PR #20](https://github.com/hangs0908/sirchr/pull/20) — 다른 서명이면 설치를 거부하고 기존 버전이 유지됨.
- 확인 날짜: 2026-12-25

### P10. 앱이 실제로 쓰는 권한만 보여 주고, 권한이 없어도 검색과 복사는 쓸 수 있게 한다.
- 이유: 쓰지 않는 권한을 보여 주면 허용 범위가 흐려진다. 권한이 없다고 앱 전체를 막으면 기본 동작이 끊긴다.
- 확인 방법: 설정 권한 카드와 첫 실행 안내에 손쉬운 사용·클립보드 접근만 있는지 본다. 권한을 건너뛰어도 검색 창이 열리는지 본다.
- 근거 종류: 병합 PR
- 근거: [PR #3](https://github.com/hangs0908/sirchr/pull/3) — 권한 카드에 실제 쓰는 권한만. [PR #10](https://github.com/hangs0908/sirchr/pull/10) — 같은 두 권한만 안내하고, 건너뛰어도 검색과 복사는 됨.
- 확인 날짜: 2026-12-20

### P11. 같은 서명으로 다시 빌드해도 designated requirement가 바뀌지 않게 하고, 인증서와 개인키는 저장소와 CI에 넣지 않는다.
- 이유: ad-hoc 서명은 내용이 바뀌면 요구사항이 바뀌어, 이전 손쉬운 사용 허용과 다른 코드로 보인다.
- 확인 방법: 같은 identity로 내용만 바꾼 뒤 `codesign -d -r-` 결과가 같은지 본다. 저장소와 CI에 인증서·개인키·비밀번호가 없는지 본다.
- 근거 종류: 병합 PR
- 근거: [PR #4](https://github.com/hangs0908/sirchr/pull/4) — identity가 있으면 그걸로 서명하고, 없으면 ad-hoc. 인증서와 개인키는 넣지 않음. [PR #9](https://github.com/hangs0908/sirchr/pull/9) — 인증서·개인키·비밀번호·계정 정보는 저장소와 CI에 넣지 않음.
- 확인 날짜: 2026-12-20

### P12. 기존 기록 파일은 계속 읽혀야 하고, 읽을 수 없는 파일은 다음 저장이 덮어쓰지 않는다.
- 이유: 고정 필드가 없던 기록과 손상된 파일을 버리면 사용자가 남긴 항목이 사라진다.
- 확인 방법: `pinned`가 없는 `history.json`이 고정되지 않은 항목으로 읽히는지, `pinnedAt`이 없으면 `copiedAt`을 쓰는지 테스트한다. 디코드할 수 없는 파일은 옆으로 옮긴 뒤 새 파일에 저장하는지 본다.
- 근거 종류: 병합 PR
- 근거: [PR #5](https://github.com/hangs0908/sirchr/pull/5) — 손상된 `history.json`을 옮긴 뒤 새 파일에 저장. [PR #6](https://github.com/hangs0908/sirchr/pull/6) — `pinned`가 없으면 고정되지 않은 항목. [PR #16](https://github.com/hangs0908/sirchr/pull/16) — `pinnedAt`이 없으면 `copiedAt`.
- 확인 날짜: 2026-12-25

### P13. 실패한 동작은 조용히 넘기지 않고 사용자에게 알린다.
- 이유: 이미지 파일이 없는데 창만 닫히면 복사가 된 줄 안다. 업데이트 실패도 카드에 남아야 다시 시도할 수 있다.
- 확인 방법: 이미지 파일을 읽지 못하면 창을 닫지 않고 안내가 뜨는지 본다. 업데이트의 네트워크·자산 없음·서명 불일치·쓰기 권한 실패가 설정 카드에 한국어로 남는지 본다.
- 근거 종류: 병합 PR
- 근거: [PR #5](https://github.com/hangs0908/sirchr/pull/5) — 이미지 데이터를 쓰지 못하면 창을 닫지 않고 「복사하지 못했어요」. [PR #8](https://github.com/hangs0908/sirchr/pull/8) — ⌘C 복사도 같은 실패 안내. README — 업데이트 실패는 카드에 남음.
- 확인 날짜: 2026-12-20

### P14. 바꾼 동작은 테스트가 변이를 잡아야 하고, 테스트 타깃 밖이라 못 잡은 변이는 기록한다.
- 이유: 테스트가 통과해도 동작을 되돌리는 변이가 살아 있으면 회귀를 놓친다.
- 확인 방법: 바꾼 동작에 변이를 넣고 `swift test`가 실패하는지 본다. 살아남은 변이와 그 이유(테스트 타깃 밖 등)를 PR에 적는다.
- 근거 종류: 검증 반려 / 검증 통과 / 병합 PR
- 근거: [PR #17](https://github.com/hangs0908/sirchr/pull/17) 첫 헤드 반려 — 동기 스캔 변이를 테스트가 잡지 못함. [PR #18](https://github.com/hangs0908/sirchr/pull/18) 첫 헤드 반려 — 변이 2개 생존. [PR #19](https://github.com/hangs0908/sirchr/pull/19) 첫 헤드 반려 — 핵심 변이 12개 중 5개 생존. [PR #20](https://github.com/hangs0908/sirchr/pull/20) — m8은 `App/AppUpdater.swift`가 테스트 타깃 밖이라 생존, 기록으로 남김. 상시 품질 게이트.
- 확인 날짜: 2026-12-25

### P15. 새 strict-concurrency 경고를 늘리지 않는다.
- 이유: 동시성 경고가 늘면 메인 스레드와 백그라운드 경계가 다시 흐려진다.
- 확인 방법: base와 head를 같은 `-strict-concurrency` 설정으로 빌드해 경고 수를 비교한다. 새 경고가 있으면 통과로 보지 않는다.
- 근거 종류: 검증 반려 / 검증 통과
- 근거: [PR #18](https://github.com/hangs0908/sirchr/pull/18) 첫 헤드 `15f5cc9` 반려 — 새 strict-concurrency 경고 4건. [PR #20](https://github.com/hangs0908/sirchr/pull/20) 통과 — 경고 71 대 71, 새 경고 없음. 상시 품질 게이트.
- 확인 날짜: 2026-12-25

### P16. 병합 후보는 반복 테스트, 스레드 검사, 린트, 앱 패키징, 현재 main과 합친 테스트를 통과해야 한다.
- 이유: 한 번의 테스트만으로는 간헐 실패와 병합 충돌을 놓친다.
- 확인 방법: `swift test`를 여러 번, TSan, `swiftlint --strict` 위반 0, `Scripts/make-app.sh` 성공, 현재 main과 합친 뒤 테스트를 확인한다.
- 근거 종류: 검증 통과 / 병합 PR
- 근거: 상시 품질 게이트. [PR #16](https://github.com/hangs0908/sirchr/pull/16) `swift test` 10회. [PR #17](https://github.com/hangs0908/sirchr/pull/17) 5회와 TSan. [PR #18](https://github.com/hangs0908/sirchr/pull/18) 5회와 TSan 3회. [PR #19](https://github.com/hangs0908/sirchr/pull/19) 5회, TSan 2회, main과 합쳐 테스트. [PR #20](https://github.com/hangs0908/sirchr/pull/20) `swift test` 121/0 ×5, TSan 121/0 ×2, swiftlint 0.
- 확인 날짜: 2026-12-25

## 원칙 후보 (오너 확인 대기)

- 없음. 두 번 이상 쓰였거나, 반려 사유가 되었거나, 오너가 정한 항목은 유효한 원칙에 올렸다.

## 관찰 메모 (한 번만 나온 결정)

- 기록 금지 표시가 있는 복사는 저장하지 않고, 시스템 클립보드는 바꾸지 않는다 — 병합 PR, [PR #6](https://github.com/hangs0908/sirchr/pull/6)
- 메뉴 막대 아이콘은 배경 없는 템플릿 이미지이고, PNG 해시를 테스트로 고정한다 — 병합 PR, [PR #2](https://github.com/hangs0908/sirchr/pull/2)
- 클립보드 기록 폴더와 파일은 소유자만 읽고 쓸 수 있게 한다 — 병합 PR, [PR #9](https://github.com/hangs0908/sirchr/pull/9)
- `history.json`의 이미지 파일 이름은 `UUID.bin`만 읽고, 경로 탈출은 막는다 — 병합 PR, [PR #9](https://github.com/hangs0908/sirchr/pull/9)
- 검색 결과 섹션 순서는 앱 → 시스템 설정 → 클립보드로 고정한다 — 오너 결정, [DESIGN.md](../DESIGN.md), [docs/flow.md](flow.md)
- 이미지는 내용으로 검색하지 않고, 빈 검색의 최근 목록에서 찾는다 — 오너 결정, [DESIGN.md](../DESIGN.md), README
- 기본 단축키 ⌥Space는 손쉬운 사용 없이 동작한다 — 오너 결정, README, [docs/platform-findings.md](platform-findings.md)
- 화면 문구는 한국어다 — 병합 PR, [PR #7](https://github.com/hangs0908/sirchr/pull/7), README
- 앱·설정 행의 ⌥↵는 아무 동작도 하지 않는다 — 병합 PR, [PR #5](https://github.com/hangs0908/sirchr/pull/5)
- 부분 문자열 결과가 있으면 오타 허용을 끄므로, 1글자 빠진 오타 일부는 숨는다 — 검증 통과, [PR #19](https://github.com/hangs0908/sirchr/pull/19) (1867개 중 2개: Cess→Chess, Aps→Apps)

## 폐기한 원칙

- 없음
