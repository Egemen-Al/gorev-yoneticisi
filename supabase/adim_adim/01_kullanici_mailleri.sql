-- 01 · kullanici_mailleri tablosu: e-posta tablosu, kayıt tetikleyicisi, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

create table if not exists public.kullanici_mailleri (                     -- Tabloyu oluştur (zaten varsa dokunma)
  user_id     uuid primary key references auth.users (id) on delete cascade, -- PK + FK: Supabase'in kullanıcı tablosundaki id; kullanıcı silinirse bu satır da silinir (1-1 ilişki)
  email       text not null unique,                                          -- E-posta: boş olamaz, iki kullanıcıda aynı olamaz
  created_at  timestamptz not null default now()                             -- Kaydın oluşturulma zamanı; yazılmazsa şu an
);                                                                           -- Tablo tanımı bitti

create or replace function public.kullanici_mail_senkronla()                -- Tetikleyicinin çalıştıracağı fonksiyon (varsa güncelle)
returns trigger                                                              -- Bu fonksiyon bir tetikleyici fonksiyonudur
language plpgsql                                                             -- PostgreSQL'in kendi programlama dili
security definer                                                             -- Fonksiyon, sahibinin (yönetici) yetkisiyle çalışır; kullanıcı bu tabloya kendisi yazamadığı için gerekli
set search_path = ''                                                         -- Güvenlik: tablo adları hep tam yazılır (public.…), başka şemaya yönlendirilemez
as $$                                                                        -- Fonksiyonun gövdesi başlıyor
begin                                                                        -- Kod bloğu başı
  if new.email is null then                                                  -- "new" = auth.users'a yeni eklenen satır; e-postası yoksa
    return new;                                                              -- hiçbir şey yapmadan çık
  end if;                                                                    -- if bitti

  insert into public.kullanici_mailleri (user_id, email)                     -- E-posta tablosuna ekle:
  values (new.id, new.email)                                                 -- yeni kullanıcının id'si ve e-postası
  on conflict (user_id) do update set email = excluded.email;               -- Bu kullanıcı zaten varsa yeni satır açma, e-postasını güncelle

  return new;                                                                -- Tetikleyici işini bitirdi
end;                                                                         -- Kod bloğu sonu
$$;                                                                          -- Fonksiyon gövdesi bitti

drop trigger if exists kullanici_mail_eklendi on auth.users;                -- Aynı adlı eski tetikleyici varsa kaldır (dosya tekrar çalıştırılabilsin diye)
create trigger kullanici_mail_eklendi                                        -- Tetikleyiciyi oluştur:
  after insert or update of email on auth.users                              -- auth.users'a kayıt eklendikten ya da e-posta değiştikten SONRA
  for each row execute function public.kullanici_mail_senkronla();          -- her satır için yukarıdaki fonksiyonu çalıştır

insert into public.kullanici_mailleri (user_id, email, created_at)          -- Daha önce kayıt olmuş kullanıcıları da tabloya aktar:
select id, email, created_at                                                 -- id, e-posta ve kayıt tarihini al
from auth.users                                                              -- Supabase'in kullanıcı tablosundan
where email is not null                                                      -- yalnızca e-postası olanları
on conflict (user_id) do update set email = excluded.email;                 -- zaten varsa yeniden ekleme, e-postayı güncelle

revoke all on public.kullanici_mailleri from anon, authenticated;           -- Önce tüm izinleri kaldır (anon = giriş yapmamış, authenticated = giriş yapmış)
grant select on public.kullanici_mailleri to authenticated;                 -- Giriş yapmış kullanıcıya yalnızca OKUMA izni ver (yazamaz)
revoke execute on function public.kullanici_mail_senkronla() from public, anon, authenticated; -- Fonksiyonu kimse elle çağıramasın, yalnızca tetikleyici çalıştırsın

alter table public.kullanici_mailleri enable row level security;            -- RLS'i aç: artık her sorguya politikalar uygulanır

drop policy if exists "Kullanici kendi mailini okur" on public.kullanici_mailleri; -- Eski politika varsa kaldır
create policy "Kullanici kendi mailini okur"                                 -- Politika: kullanıcı kendi e-postasını okur
  on public.kullanici_mailleri for select to authenticated                   -- bu tablo için, SELECT (okuma) işleminde, giriş yapmış kullanıcılara
  using ((select auth.uid()) = user_id);                                     -- yalnızca user_id'si giriş yapan kişinin id'sine eşit olan satırlar görünür
