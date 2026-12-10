# 하모쌤의 스노우 파크 — GitHub · Render · Supabase 배포 가이드

## 구조

| 역할 | 서비스 | 위치 |
|---|---|---|
| 소스 코드 / 웹 빌드 보관 | GitHub | 이 저장소 (`docs/` 가 웹 빌드) |
| 게임 웹 호스팅 | Render (Static Site) | `render.yaml`, `staticPublishPath: ./docs` |
| 점수판 DB + 실시간 PvP 중계 | Supabase | `supabase/migrations/0001_snow_park_scores.sql` |

## 1. GitHub 에 올리기

```bash
cd snow-game-main
git init -b main
git add .
git commit -m "Initial commit: snow park game"
gh repo create snow-park --private --source=. --push
```

`docs/index.html` 과 `docs/index.pck`, `docs/index.wasm` 까지 함께 커밋되어야 합니다.
(`.gitignore` 에 `/index.*` 는 루트 기준이라 `docs/` 는 제외되지 않습니다.)

## 2. Supabase 설정

1. supabase.com 에서 프로젝트 생성
2. 이미 적용됨: 프로젝트 `poebpikxbnzvbzrccvzt` 에 `snow_park_scores` 테이블과 `snow_park_top_scores` 뷰가 있습니다. 새 프로젝트에서 다시 하려면 SQL 파일을 SQL Editor 에 붙여넣고 Run
3. **Project Settings > API** 에서 다음 두 값을 복사
   - Project URL (예: `https://xxxx.supabase.co`)
   - `anon` / publishable 키 (공개되어도 되는 키입니다. `service_role` 키는 절대 게임에 넣지 마세요)

## 3. Render 배포

1. render.yaml 의 `repo:` 를 실제 GitHub 주소로 수정하고 커밋
2. Render 대시보드 > **New > Blueprint** > GitHub 저장소 선택
3. 배포가 끝나면 `https://snow-park.onrender.com` 형태의 주소가 생깁니다.

코드를 바꾼 뒤에는 Godot 에디터에서 **Project > Export > Web** 으로 `docs/index.html` 을 다시 내보내고
(Export Project 할 때 프리셋 경로가 `docs/index.html` 인지 확인), `git push` 하면 Render 가 자동으로 다시 배포합니다.

## 4. 코드에서 쓰는 Supabase 연결

- `scripts/supabase_config.gd`: URL과 publishable 키
- `scripts/supabase_realtime_client.gd`: PvP 방 메시지를 Supabase Realtime 채널로 중계 (기존 공개 MQTT 브로커 대체)
- `scripts/score_api.gd`: 캠페인/무한 모드 게임 오버 시 점수 저장, 상위 5명 표시

웹 빌드(`docs/`)에는 Godot 에디터에서 Export 하기 전까지 이 변경이 반영되지 않습니다.

## 보안 메모

- `HOST_CREATE_PASSWORD` 가 `scripts/snowball_game_manager.gd` 에 그대로 들어 있어, 웹 빌드를 열면 누구나 볼 수 있습니다. 중요한 비밀번호라면 서버 쪽 검증으로 옮겨야 합니다.
- 점수 insert 와 Realtime 채널이 익명으로 열려 있으므로 악의적인 점수 등록을 막으려면 나중에 Edge Function 이나 RPC 로 검증 단계를 넣는 것을 권장합니다.
