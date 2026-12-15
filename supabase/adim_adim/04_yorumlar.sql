-- 04 · yorumlar tablosu: PK/FK (görev + kullanıcı), CHECK kuralı, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

create table if not exists public.yorumlar (                                -- Yorumlar tablosunu oluştur
  id          bigint generated always as identity primary key,               -- PK: kendiliğinden artan yorum numarası
  gorev_id    bigint not null references public.tasks (id) on delete cascade, -- FK: yorumun ait olduğu görev; görev silinirse yorumları da silinir (1-N)
  user_id     uuid not null default auth.uid()                               -- Yorumu yazan; yazılmazsa giriş yapan kullanıcı
              references public.kullanici_mailleri (user_id) on delete cascade, -- FK: kullanici_mailleri'ne bağlı; kullanıcı silinirse yorumları da silinir
  icerik      text not null,                                                  -- Yorum metni, boş olamaz
  created_at  timestamptz not null default now(),                            -- Yazılma zamanı
  constraint yorumlar_icerik_check check (char_length(btrim(icerik)) between 1 and 500) -- CHECK: boşluklar atıldıktan sonra 1-500 karakter
);                                                                           -- Tablo tanımı bitti

create index if not exists yorumlar_gorev_id_idx on public.yorumlar (gorev_id); -- İndeks: bir görevin yorumları hızlı bulunsun
create index if not exists yorumlar_user_id_idx on public.yorumlar (user_id); -- İndeks: kullanıcının yorumları hızlı bulunsun

revoke all on public.yorumlar from anon;                                    -- Giriş yapmamış ziyaretçiden tüm izinleri al
grant select, insert, update, delete on public.yorumlar to authenticated;  -- Giriş yapmış kullanıcıya 4 işlem izni (satırları RLS sınırlar)

alter table public.yorumlar enable row level security;                      -- RLS'i aç

drop policy if exists "Kullanici kendi yorumlarini okur" on public.yorumlar; -- Eski politika varsa kaldır
create policy "Kullanici kendi yorumlarini okur"                             -- Okuma politikası:
  on public.yorumlar for select to authenticated                             -- SELECT işleminde
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi yorumları görünür

drop policy if exists "Kullanici kendi gorevine yorum ekler" on public.yorumlar; -- Eski politika varsa kaldır
create policy "Kullanici kendi gorevine yorum ekler"                         -- Ekleme politikası (iki şart birden):
  on public.yorumlar for insert to authenticated                             -- INSERT işleminde
  with check (                                                               -- eklenen satır şunları sağlamalı:
    (select auth.uid()) = user_id                                            -- 1) yorumu yazan giriş yapan kişi olmalı
    and exists (                                                             -- 2) VE şu alt sorgu en az bir satır bulmalı:
      select 1 from public.tasks t                                           --    tasks tablosunda
      where t.id = gorev_id and t.user_id = (select auth.uid())             --    bu görev var ve sahibi giriş yapan kişi → yalnızca KENDİ görevine yorum
    )                                                                        -- alt sorgu bitti
  );                                                                         -- with check bitti

drop policy if exists "Kullanici kendi yorumunu gunceller" on public.yorumlar; -- Eski politika varsa kaldır
create policy "Kullanici kendi yorumunu gunceller"                           -- Güncelleme politikası:
  on public.yorumlar for update to authenticated                             -- UPDATE işleminde
  using ((select auth.uid()) = user_id)                                      -- yalnızca kendi yorumunu değiştirebilir
  with check ((select auth.uid()) = user_id);                                -- değişiklikten sonra da sahibi kendisi kalmalı

drop policy if exists "Kullanici kendi yorumunu siler" on public.yorumlar; -- Eski politika varsa kaldır
create policy "Kullanici kendi yorumunu siler"                               -- Silme politikası:
  on public.yorumlar for delete to authenticated                             -- DELETE işleminde
  using ((select auth.uid()) = user_id);                                     -- yalnızca kendi yorumunu silebilir
