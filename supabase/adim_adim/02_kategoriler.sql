-- 02 · kategoriler tablosu: PK/FK, CHECK kuralları, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

create table if not exists public.kategoriler (                             -- Kategoriler tablosunu oluştur (Okul, İş, Ev ...)
  id          bigint generated always as identity primary key,               -- PK: 1, 2, 3 ... diye kendiliğinden artan numara
  user_id     uuid not null default auth.uid()                               -- Kategorinin sahibi; yazılmazsa giriş yapan kullanıcı
              references public.kullanici_mailleri (user_id) on delete cascade, -- FK: kullanici_mailleri'ne bağlı; kullanıcı silinirse kategorileri de silinir (1-N)
  ad          text not null,                                                  -- Kategori adı, boş olamaz
  renk        text not null default '#5E7F78',                               -- Renk kodu; yazılmazsa yeşilimsi gri
  created_at  timestamptz not null default now(),                            -- Oluşturulma zamanı
  constraint kategoriler_ad_check   check (char_length(btrim(ad)) between 1 and 50), -- CHECK 1: boşluklar atıldıktan sonra ad 1-50 karakter olmalı
  constraint kategoriler_renk_check check (renk ~ '^#[0-9A-Fa-f]{6}$'),      -- CHECK 2: renk "#" + 6 onaltılık rakam olmalı (örn. #FF0000)
  constraint kategoriler_ad_tekil   unique (user_id, ad),                    -- Bir kullanıcı aynı adla iki kategori açamaz
  constraint kategoriler_id_user_tekil unique (id, user_id)                  -- (id, user_id) ikilisi tekil: tasks'taki bileşik FK bu ikiliyi gösterebilsin diye
);                                                                           -- Tablo tanımı bitti

create index if not exists kategoriler_user_id_idx on public.kategoriler (user_id); -- İndeks: "kullanıcının kategorileri" sorgusu hızlı çalışsın

revoke all on public.kategoriler from anon;                                 -- Giriş yapmamış ziyaretçiden tüm izinleri al
grant select, insert, update, delete on public.kategoriler to authenticated; -- Giriş yapmış kullanıcı okuyabilir, ekleyebilir, değiştirebilir, silebilir (hangi satırlar olduğunu RLS belirler)

alter table public.kategoriler enable row level security;                   -- RLS'i aç

drop policy if exists "Kullanici kendi kategorilerini okur" on public.kategoriler; -- Eski politika varsa kaldır
create policy "Kullanici kendi kategorilerini okur"                          -- Okuma politikası:
  on public.kategoriler for select to authenticated                          -- SELECT işleminde, giriş yapmış kullanıcılar için
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi kategorileri görünür

drop policy if exists "Kullanici kendine kategori ekler" on public.kategoriler; -- Eski politika varsa kaldır
create policy "Kullanici kendine kategori ekler"                             -- Ekleme politikası:
  on public.kategoriler for insert to authenticated                          -- INSERT işleminde
  with check ((select auth.uid()) = user_id);                                -- eklenen satırın sahibi giriş yapan kişi olmalı (başkası adına eklenemez)

drop policy if exists "Kullanici kendi kategorisini gunceller" on public.kategoriler; -- Eski politika varsa kaldır
create policy "Kullanici kendi kategorisini gunceller"                       -- Güncelleme politikası:
  on public.kategoriler for update to authenticated                          -- UPDATE işleminde
  using ((select auth.uid()) = user_id)                                      -- yalnızca kendi kategorisini değiştirebilir
  with check ((select auth.uid()) = user_id);                                -- değiştirdikten sonra da sahibi kendisi kalmalı

drop policy if exists "Kullanici kendi kategorisini siler" on public.kategoriler; -- Eski politika varsa kaldır
create policy "Kullanici kendi kategorisini siler"                           -- Silme politikası:
  on public.kategoriler for delete to authenticated                          -- DELETE işleminde
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi kategorisini silebilir
