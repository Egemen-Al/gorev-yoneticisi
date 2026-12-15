-- 03 · tasks tablosu: PK/FK (kullanıcı + kategori), CHECK kuralları, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.

-- 3) tasks: kullanıcıların görevleri
-- =========================================================
create table if not exists public.tasks (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid(),
  title       text not null check (char_length(title) between 1 and 200),
  priority    text not null default 'orta' check (priority in ('dusuk', 'orta', 'yuksek')),
  is_done     boolean not null default false,
  created_at  timestamptz not null default now()
);

alter table public.tasks add column if not exists kategori_id bigint;
alter table public.tasks add column if not exists son_tarih date;

-- tasks.user_id → kullanici_mailleri.user_id (bir kullanıcının çok görevi olur: 1-N)
alter table public.tasks drop constraint if exists tasks_user_id_fkey;
alter table public.tasks
  add constraint tasks_user_id_fkey
  foreign key (user_id) references public.kullanici_mailleri (user_id) on delete cascade;

-- tasks.kategori_id → kategoriler.id (bir kategoride çok görev olur: 1-N)
-- (kategori_id, user_id) birlikte kontrol edilir: görev yalnızca sahibinin kategorisine bağlanabilir.
-- Kategori silinirse görev silinmez, kategorisi boşalır.
alter table public.tasks drop constraint if exists tasks_kategori_fkey;
alter table public.tasks
  add constraint tasks_kategori_fkey
  foreign key (kategori_id, user_id) references public.kategoriler (id, user_id)
  on delete set null (kategori_id);


create index if not exists tasks_user_id_idx on public.tasks (user_id);
create index if not exists tasks_kategori_id_idx on public.tasks (kategori_id);

revoke all on public.tasks from anon;
grant select, insert, update, delete on public.tasks to authenticated;

alter table public.tasks enable row level security;

drop policy if exists "Kullanici kendi gorevlerini okur" on public.tasks;
create policy "Kullanici kendi gorevlerini okur"
  on public.tasks for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendine gorev ekler" on public.tasks;
create policy "Kullanici kendine gorev ekler"
  on public.tasks for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi gorevini gunceller" on public.tasks;
create policy "Kullanici kendi gorevini gunceller"
  on public.tasks for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi gorevini siler" on public.tasks;
create policy "Kullanici kendi gorevini siler"
  on public.tasks for delete to authenticated
  using ((select auth.uid()) = user_id);

