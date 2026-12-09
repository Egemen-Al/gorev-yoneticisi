-- Görev Yöneticisi veritabanı şeması
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run
-- Dosya tekrar çalıştırılabilir (mevcut veriler silinmez).

-- =========================================================
-- 1) kullanici_mailleri: kayıtlı kullanıcıların e-posta adresleri
-- =========================================================
create table if not exists public.kullanici_mailleri (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  email       text not null unique,
  created_at  timestamptz not null default now()
);

-- Yeni kayıt olan kullanıcının e-postasını otomatik olarak tabloya yazar,
-- e-posta değişirse günceller.
create or replace function public.kullanici_mail_senkronla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email is null then
    return new;
  end if;

  insert into public.kullanici_mailleri (user_id, email)
  values (new.id, new.email)
  on conflict (user_id) do update set email = excluded.email;

  return new;
end;
$$;

drop trigger if exists kullanici_mail_eklendi on auth.users;
create trigger kullanici_mail_eklendi
  after insert or update of email on auth.users
  for each row execute function public.kullanici_mail_senkronla();

-- Daha önce kayıt olmuş kullanıcıları tabloya aktar
insert into public.kullanici_mailleri (user_id, email, created_at)
select id, email, created_at
from auth.users
where email is not null
on conflict (user_id) do update set email = excluded.email;

-- =========================================================
-- 2) tasks: kullanıcıların görevleri
-- =========================================================
create table if not exists public.tasks (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid(),
  title       text not null check (char_length(title) between 1 and 200),
  priority    text not null default 'orta' check (priority in ('dusuk', 'orta', 'yuksek')),
  is_done     boolean not null default false,
  created_at  timestamptz not null default now()
);

-- tasks.user_id → kullanici_mailleri.user_id (bir kullanıcının çok görevi olur: 1-N)
alter table public.tasks drop constraint if exists tasks_user_id_fkey;
alter table public.tasks
  add constraint tasks_user_id_fkey
  foreign key (user_id) references public.kullanici_mailleri (user_id) on delete cascade;

create index if not exists tasks_user_id_idx on public.tasks (user_id);

-- =========================================================
-- 3) Data API izinleri
-- =========================================================
revoke all on public.kullanici_mailleri from anon, authenticated;
grant select on public.kullanici_mailleri to authenticated;

revoke all on public.tasks from anon;
grant select, insert, update, delete on public.tasks to authenticated;

-- Tetikleyici fonksiyonu yalnızca veritabanı tarafından çağrılmalı
revoke execute on function public.kullanici_mail_senkronla() from public, anon, authenticated;

-- =========================================================
-- 4) Row Level Security (RLS)
-- =========================================================
alter table public.kullanici_mailleri enable row level security;
alter table public.tasks enable row level security;

-- kullanici_mailleri: kullanıcı yalnızca kendi e-posta kaydını okur.
-- Ekleme/güncelleme/silme politikası yoktur; tabloya yalnızca tetikleyici yazar.
drop policy if exists "Kullanici kendi mailini okur" on public.kullanici_mailleri;
create policy "Kullanici kendi mailini okur"
  on public.kullanici_mailleri for select to authenticated
  using ((select auth.uid()) = user_id);

-- tasks: kullanıcı yalnızca kendi görevlerini okur/ekler/günceller/siler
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
