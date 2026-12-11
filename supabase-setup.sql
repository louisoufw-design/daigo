-- 家庭代購清單：資料庫變更的歷史紀錄，只往後加
-- ===== v1：資料表、權限、照片空間、即時同步 =====

-- 家庭鑰匙：前端完全讀不到，只有 daigo_join() 會比對
create table daigo_secret (
  id boolean primary key default true check (id),
  key text not null default replace(gen_random_uuid()::text, '-', '')
);
insert into daigo_secret default values;

create table daigo_people (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(trim(name)) between 1 and 20),
  created_at timestamptz not null default now()
);

-- 一台裝置一筆（匿名登入的 user_id）
create table daigo_members (
  user_id uuid primary key references auth.users on delete cascade,
  person_id uuid references daigo_people on delete set null,
  joined_at timestamptz not null default now()
);

create table daigo_trips (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 60),
  buyer uuid references daigo_people on delete set null,
  start_date date,
  end_date date,
  archived_at timestamptz,
  created_at timestamptz not null default now()
);

create table daigo_items (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references daigo_trips on delete cascade,
  name text not null check (char_length(name) between 1 and 100),
  qty text check (char_length(qty) <= 40),
  note text check (char_length(note) <= 1000),
  store text check (char_length(store) <= 100),
  map_url text check (map_url ~ '^https://' and char_length(map_url) <= 2000),
  photos text[] not null default '{}' check (cardinality(photos) <= 4),
  status text not null default 'open' check (status in ('open','bought','unavailable')),
  requested_by uuid references daigo_people on delete set null,
  bought_by uuid references daigo_people on delete set null,
  bought_at timestamptz,
  created_at timestamptz not null default now()
);
create index daigo_items_trip_idx on daigo_items (trip_id);

alter table daigo_secret enable row level security;
alter table daigo_people enable row level security;
alter table daigo_members enable row level security;
alter table daigo_trips enable row level security;
alter table daigo_items enable row level security;

revoke all on daigo_secret, daigo_people, daigo_members, daigo_trips, daigo_items from anon, authenticated;
grant select on daigo_members to authenticated;
grant select, insert on daigo_people to authenticated;
grant select, insert, update, delete on daigo_trips, daigo_items to authenticated;

create function daigo_is_member() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from daigo_members where user_id = auth.uid());
$$;

-- 用家庭鑰匙加入
create function daigo_join(p_key text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from daigo_secret where key = p_key) then raise exception 'bad key'; end if;
  insert into daigo_members (user_id) values (auth.uid()) on conflict do nothing;
end $$;

-- 選「我是誰」
create function daigo_pick_person(p_person uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update daigo_members set person_id = p_person where user_id = auth.uid();
  if not found then raise exception 'not a member'; end if;
end $$;

revoke execute on function daigo_is_member(), daigo_join(text), daigo_pick_person(uuid) from public, anon;
grant execute on function daigo_is_member(), daigo_join(text), daigo_pick_person(uuid) to authenticated;

create policy "daigo members read own" on daigo_members for select to authenticated using (user_id = (select auth.uid()));
create policy "daigo people read" on daigo_people for select to authenticated using ((select daigo_is_member()));
create policy "daigo people insert" on daigo_people for insert to authenticated with check ((select daigo_is_member()));
create policy "daigo trips all" on daigo_trips for all to authenticated
  using ((select daigo_is_member())) with check ((select daigo_is_member()));
create policy "daigo items all" on daigo_items for all to authenticated
  using ((select daigo_is_member())) with check ((select daigo_is_member()));

-- 照片：公開讀取（檔名是隨機 UUID），只有家人能上傳、列出、刪除
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('daigo-photos', 'daigo-photos', true, 2097152, array['image/jpeg']);
create policy "daigo photos read" on storage.objects for select to authenticated
  using (bucket_id = 'daigo-photos' and (select public.daigo_is_member()));
create policy "daigo photos insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'daigo-photos' and (select public.daigo_is_member()));
create policy "daigo photos delete" on storage.objects for delete to authenticated
  using (bucket_id = 'daigo-photos' and (select public.daigo_is_member()));

alter publication supabase_realtime add table daigo_people, daigo_trips, daigo_items;
