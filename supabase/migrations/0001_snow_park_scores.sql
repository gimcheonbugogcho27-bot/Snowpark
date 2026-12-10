-- 하모쌤의 스노우 파크 점수판 (Supabase / Postgres)
-- 적용 프로젝트: poebpikxbnzvbzrccvzt (uri-ban-photo-gallery 프로젝트 안에 같이 둠, 테이블 이름에 snow_park_ 접두사)
-- Supabase 대시보드 > SQL Editor 에 붙여넣고 Run 하거나, Supabase CLI로 적용합니다.

create table if not exists public.snow_park_scores (
  id           bigint generated always as identity primary key,
  nickname     text        not null check (char_length(nickname) between 1 and 12),
  score        integer     not null check (score >= 0 and score < 10000000),
  round_reached integer    not null default 1 check (round_reached between 1 and 99),
  kills        integer     not null default 0 check (kills >= 0),
  mode         text        not null default 'campaign' check (mode in ('campaign', 'endless', 'pvp')),
  created_at   timestamptz not null default now()
);

create index if not exists snow_park_scores_score_desc_idx on public.snow_park_scores (score desc);

-- RLS: 누구나(익명 키) 상위 점수를 읽고 점수를 등록할 수 있습니다. 수정/삭제는 불가.
alter table public.snow_park_scores enable row level security;

drop policy if exists "snow_park_scores readable" on public.snow_park_scores;
create policy "snow_park_scores readable"
  on public.snow_park_scores for select
  to anon, authenticated
  using (true);

drop policy if exists "snow_park_scores insertable" on public.snow_park_scores;
create policy "snow_park_scores insertable"
  on public.snow_park_scores for insert
  to anon, authenticated
  with check (true);

-- 상위 20명만 가져오는 뷰 (클라이언트는 이 뷰를 읽으면 됨)
create or replace view public.snow_park_top_scores as
  select nickname, score, round_reached, kills, mode, created_at
  from public.snow_park_scores
  order by score desc, created_at asc
  limit 20;

grant select on public.snow_park_top_scores to anon, authenticated;
