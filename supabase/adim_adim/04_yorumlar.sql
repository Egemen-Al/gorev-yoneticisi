-- 04 · yorumlar tablosu: PK/FK (görev + kullanıcı), CHECK kuralı, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.

-- 4) yorumlar: görevlere yazılan notlar / yorumlar
-- =========================================================
create table if not exists public.yorumlar (
  id          bigint generated always as identity primary key,
  gorev_id    bigint not null references public.tasks (id) on delete cascade,
  user_id     uuid not null default auth.uid()
              references public.kullanici_mailleri (user_id) on delete cascade,
  icerik      text not null,
  created_at  timestamptz not null default now(),
  constraint yorumlar_icerik_check check (char_length(btrim(icerik)) between 1 and 500)
);

create index if not exists yorumlar_gorev_id_idx on public.yorumlar (gorev_id);
create index if not exists yorumlar_user_id_idx on public.yorumlar (user_id);

revoke all on public.yorumlar from anon;
grant select, insert, update, delete on public.yorumlar to authenticated;

alter table public.yorumlar enable row level security;

drop policy if exists "Kullanici kendi yorumlarini okur" on public.yorumlar;
create policy "Kullanici kendi yorumlarini okur"
  on public.yorumlar for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi gorevine yorum ekler" on public.yorumlar;
create policy "Kullanici kendi gorevine yorum ekler"
  on public.yorumlar for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.tasks t
      where t.id = gorev_id and t.user_id = (select auth.uid())
    )
  );

drop policy if exists "Kullanici kendi yorumunu gunceller" on public.yorumlar;
create policy "Kullanici kendi yorumunu gunceller"
  on public.yorumlar for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Kullanici kendi yorumunu siler" on public.yorumlar;
create policy "Kullanici kendi yorumunu siler"
  on public.yorumlar for delete to authenticated
  using ((select auth.uid()) = user_id);

