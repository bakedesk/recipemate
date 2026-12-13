-- =====================================================================
-- 烘焙工作室管理系統｜Supabase 一鍵建表與權限隔離 (RLS) SQL
-- 請將整段複製並貼到 Supabase 左側選單「SQL Editor」→ 點擊「Run」即可完成！
-- =====================================================================

-- 1. 建立各工作室專屬的雲端資料表（每位登入使用者各自獨立一筆加密隔離空間）
create table if not exists public.studio_workspaces (
  user_id uuid primary key references auth.users(id) on delete cascade,
  studio_name text not null default '我的烘焙工作室',
  state_json jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- 2. 自動更新 updated_at 時間戳記
create or replace function public.handle_studio_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_studio_workspaces_updated_at on public.studio_workspaces;
create trigger trg_studio_workspaces_updated_at
  before update on public.studio_workspaces
  for each row
  execute function public.handle_studio_updated_at();

-- 3. 啟用 Row Level Security (RLS)：確保每間烘焙工作室「只能讀取與修改自己的資料」
alter table public.studio_workspaces enable row level security;

-- 開放已登入使用者（authenticated）存取資料表並封鎖未登入訪客（anon）；實際讀寫範圍仍受下方 RLS 嚴格隔離
grant usage on schema public to authenticated;
grant select, insert, update, delete on table public.studio_workspaces to authenticated;
grant execute on function public.handle_studio_updated_at() to authenticated;
revoke all on table public.studio_workspaces from anon;

drop policy if exists "Users can view own studio workspace" on public.studio_workspaces;
create policy "Users can view own studio workspace"
  on public.studio_workspaces
  for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert own studio workspace" on public.studio_workspaces;
create policy "Users can insert own studio workspace"
  on public.studio_workspaces
  for insert
  with check (auth.uid() = user_id);

drop policy if exists "Users can update own studio workspace" on public.studio_workspaces;
create policy "Users can update own studio workspace"
  on public.studio_workspaces
  for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Users can delete own studio workspace" on public.studio_workspaces;
create policy "Users can delete own studio workspace"
  on public.studio_workspaces
  for delete
  using (auth.uid() = user_id);

-- 4. （選用）建立私密營養標示照片儲存空間（依使用者 UID 分資料夾隔離）
insert into storage.buckets (id, name, public)
values ('nutrition-labels', 'nutrition-labels', false)
on conflict (id) do nothing;

drop policy if exists "Users can manage own nutrition photos" on storage.objects;
create policy "Users can manage own nutrition photos"
  on storage.objects
  for all
  using (
    bucket_id = 'nutrition-labels'
    and auth.uid()::text = (storage.foldername(name))[1]
  )
  with check (
    bucket_id = 'nutrition-labels'
    and auth.uid()::text = (storage.foldername(name))[1]
  );
