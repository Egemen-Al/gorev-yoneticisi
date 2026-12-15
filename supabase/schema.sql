-- Görev Yöneticisi veritabanı şeması
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run
-- Dosya tekrar çalıştırılabilir (mevcut veriler silinmez).
--
-- Tablolar (4):  kullanici_mailleri, kategoriler, tasks, yorumlar
-- View'lar (2):  v_gorev_detay, v_kategori_raporu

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

-- =========================================================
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

-- =========================================================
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
create index if not exists kategoriler_user_id_idx on public.kategoriler (user_id);
create index if not exists yorumlar_user_id_idx on public.yorumlar (user_id);

-- =========================================================
-- 5) View'lar (security_invoker: View, sorgulayan kullanıcının RLS kurallarıyla çalışır)
-- =========================================================

-- Görev listesi: kategori adı/rengi, yorum sayısı ve hesaplanan durum ile
create or replace view public.v_gorev_detay
with (security_invoker = true) as
select
  t.id,
  t.user_id,
  t.title,
  t.priority,
  t.is_done,
  t.son_tarih,
  t.created_at,
  t.kategori_id,
  k.ad   as kategori_adi,
  k.renk as kategori_renk,
  (select count(*) from public.yorumlar y where y.gorev_id = t.id)::int as yorum_sayisi,
  case
    when t.is_done                       then 'tamamlandi'
    when t.son_tarih is null             then 'tarihsiz'
    when t.son_tarih <  current_date     then 'gecikti'
    when t.son_tarih =  current_date     then 'bugun'
    when t.son_tarih <= current_date + 7 then 'bu_hafta'
    else 'ileride'
  end as durum
from public.tasks t
left join public.kategoriler k on k.id = t.kategori_id;

-- Rapor: kategori başına görev istatistikleri (kategorisi olmayanlar "Kategorisiz")
create or replace view public.v_kategori_raporu
with (security_invoker = true) as
select
  t.user_id,
  t.kategori_id,
  coalesce(k.ad, 'Kategorisiz')   as kategori_adi,
  coalesce(k.renk, '#A9B2BB')     as kategori_renk,
  count(*)::int                                                       as toplam,
  count(*) filter (where t.is_done)::int                              as tamamlanan,
  count(*) filter (where not t.is_done)::int                          as aktif,
  count(*) filter (where not t.is_done and t.son_tarih < current_date)::int as geciken,
  count(*) filter (where not t.is_done and t.priority = 'yuksek')::int      as acil,
  round(100.0 * count(*) filter (where t.is_done) / count(*))::int          as tamamlanma_yuzdesi
from public.tasks t
left join public.kategoriler k on k.id = t.kategori_id
group by t.user_id, t.kategori_id, k.ad, k.renk;

-- =========================================================
-- 6) Data API izinleri
-- =========================================================
revoke all on public.kullanici_mailleri from anon, authenticated;
grant select on public.kullanici_mailleri to authenticated;

revoke all on public.kategoriler, public.tasks, public.yorumlar from anon;
grant select, insert, update, delete on public.kategoriler, public.tasks, public.yorumlar to authenticated;

revoke all on public.v_gorev_detay, public.v_kategori_raporu from anon;
grant select on public.v_gorev_detay, public.v_kategori_raporu to authenticated;

-- Tetikleyici fonksiyonu yalnızca veritabanı tarafından çağrılmalı
revoke execute on function public.kullanici_mail_senkronla() from public, anon, authenticated;

-- =========================================================
-- 7) Row Level Security (RLS): her tabloda açık, herkes yalnızca kendi verisini görür
-- =========================================================
alter table public.kullanici_mailleri enable row level security;
alter table public.kategoriler enable row level security;
alter table public.tasks enable row level security;
alter table public.yorumlar enable row level security;

-- kullanici_mailleri: yalnızca kendi kaydını okur; yazma politikası yok (tabloya tetikleyici yazar)
drop policy if exists "Kullanici kendi mailini okur" on public.kullanici_mailleri;
create policy "Kullanici kendi mailini okur"
  on public.kullanici_mailleri for select to authenticated
  using ((select auth.uid()) = user_id);

-- kategoriler: kendi kategorilerini okur/ekler/günceller/siler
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

-- tasks: kendi görevlerini okur/ekler/günceller/siler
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

-- yorumlar: kendi yorumlarını okur/siler; yalnızca kendi görevine yorum ekleyebilir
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
