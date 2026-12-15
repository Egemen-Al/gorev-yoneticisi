-- 03 · tasks tablosu: PK/FK (kullanıcı + kategori), CHECK kuralları, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

create table if not exists public.tasks (                                   -- Görevler tablosunu oluştur (zaten varsa dokunma)
  id          bigint generated always as identity primary key,               -- PK: kendiliğinden artan görev numarası
  user_id     uuid not null default auth.uid(),                              -- Görevin sahibi; yazılmazsa giriş yapan kullanıcı
  title       text not null check (char_length(title) between 1 and 200),    -- Görev başlığı; CHECK: 1-200 karakter
  priority    text not null default 'orta' check (priority in ('dusuk', 'orta', 'yuksek')), -- Öncelik; CHECK: yalnızca bu 3 değer, varsayılan "orta"
  is_done     boolean not null default false,                                -- Tamamlandı mı? (true/false), başta false
  created_at  timestamptz not null default now()                             -- Oluşturulma zamanı
);                                                                           -- Tablo tanımı bitti

alter table public.tasks add column if not exists kategori_id bigint;      -- Sonradan eklenen sütun: görevin kategorisi (boş olabilir)
alter table public.tasks add column if not exists son_tarih date;          -- Sonradan eklenen sütun: son tarih (boş olabilir)

alter table public.tasks drop constraint if exists tasks_user_id_fkey;     -- Eski kullanıcı FK'si varsa kaldır (yeniden tanımlamak için)
alter table public.tasks                                                    -- tasks tablosuna
  add constraint tasks_user_id_fkey                                         -- "tasks_user_id_fkey" adlı kısıt ekle:
  foreign key (user_id) references public.kullanici_mailleri (user_id) on delete cascade; -- FK: user_id → kullanici_mailleri; kullanıcı silinirse görevleri de silinir (1-N)

alter table public.tasks drop constraint if exists tasks_kategori_fkey;    -- Eski kategori FK'si varsa kaldır
alter table public.tasks                                                    -- tasks tablosuna
  add constraint tasks_kategori_fkey                                        -- "tasks_kategori_fkey" adlı kısıt ekle:
  foreign key (kategori_id, user_id) references public.kategoriler (id, user_id) -- Bileşik FK: kategori + sahip birlikte eşleşmeli → görev yalnızca KENDİ kategorine bağlanır (1-N)
  on delete set null (kategori_id);                                         -- Kategori silinirse görev silinmez, yalnızca kategori_id boşalır

create index if not exists tasks_user_id_idx on public.tasks (user_id);    -- İndeks: kullanıcının görevleri hızlı bulunsun
create index if not exists tasks_kategori_id_idx on public.tasks (kategori_id); -- İndeks: kategorinin görevleri hızlı bulunsun

revoke all on public.tasks from anon;                                       -- Giriş yapmamış ziyaretçiden tüm izinleri al
grant select, insert, update, delete on public.tasks to authenticated;     -- Giriş yapmış kullanıcıya 4 işlem izni (hangi satırlar olduğunu RLS belirler)

alter table public.tasks enable row level security;                         -- RLS'i aç

drop policy if exists "Kullanici kendi gorevlerini okur" on public.tasks;  -- Eski politika varsa kaldır
create policy "Kullanici kendi gorevlerini okur"                             -- Okuma politikası:
  on public.tasks for select to authenticated                                -- SELECT işleminde, giriş yapmış kullanıcılar için
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi görevleri görünür

drop policy if exists "Kullanici kendine gorev ekler" on public.tasks;     -- Eski politika varsa kaldır
create policy "Kullanici kendine gorev ekler"                                -- Ekleme politikası:
  on public.tasks for insert to authenticated                                -- INSERT işleminde
  with check ((select auth.uid()) = user_id);                                -- yeni görevin sahibi giriş yapan kişi olmalı

drop policy if exists "Kullanici kendi gorevini gunceller" on public.tasks; -- Eski politika varsa kaldır
create policy "Kullanici kendi gorevini gunceller"                           -- Güncelleme politikası:
  on public.tasks for update to authenticated                                -- UPDATE işleminde
  using ((select auth.uid()) = user_id)                                      -- yalnızca kendi görevini değiştirebilir
  with check ((select auth.uid()) = user_id);                                -- değişiklikten sonra da sahibi kendisi kalmalı

drop policy if exists "Kullanici kendi gorevini siler" on public.tasks;    -- Eski politika varsa kaldır
create policy "Kullanici kendi gorevini siler"                               -- Silme politikası:
  on public.tasks for delete to authenticated                                -- DELETE işleminde
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi görevini silebilir
