-- 02 · kategoriler tablosu: PK/FK, CHECK kuralları, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.

-- 2) kategoriler: kullanıcının görev kategorileri (Okul, İş, Ev ...)
-- =========================================================
create table if not exists public.kategoriler (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid()
              references public.kullanici_mailleri (user_id) on delete cascade,
  ad          text not null,
  renk        text not null default '#5E7F78',
  created_at  timestamptz not null default now(),
  constraint kategoriler_ad_check   check (char_length(btrim(ad)) between 1 and 50),
  constraint kategoriler_renk_check check (renk ~ '^#[0-9A-Fa-f]{6}$'),
  constraint kategoriler_ad_tekil   unique (user_id, ad),
  constraint kategoriler_id_user_tekil unique (id, user_id)
);

create index if not exists kategoriler_user_id_idx on public.kategoriler (user_id);

revoke all on public.kategoriler from anon;
grant select, insert, update, delete on public.kategoriler to authenticated;

alter table public.kategoriler enable row level security;

drop policy if exists "Kullanici kendi kategorilerini okur" on public.kategoriler;
create policy "Kullanici kendi kategorilerini okur"
  on public.kategoriler for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendine kategori ekler" on public.kategoriler;
create policy "Kullanici kendine kategori ekler"
  on public.kategoriler for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi kategorisini gunceller" on public.kategoriler;
create policy "Kullanici kendi kategorisini gunceller"
  on public.kategoriler for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi kategorisini siler" on public.kategoriler;
create policy "Kullanici kendi kategorisini siler"
  on public.kategoriler for delete to authenticated
  using ((select auth.uid()) = user_id);

