-- RLS (Row Level Security) kontrolü – 4 tablo + 2 View
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run
-- İki kullanıcıyı (A ve B) taklit ederek politikaları dener.
-- B kullanıcısı ya da B'nin kategori/görev/yorumu yoksa test için geçici olarak oluşturulur ve sonunda silinir.
-- Test için yapılan tüm değişiklikler geri alınır; veritabanında hiçbir şey değişmez.
-- Sonuç tablosunda her satırın "durum" sütunu GEÇTİ olmalıdır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

-- Yardımcı fonksiyon: verilen rol/kullanıcı olarak bir sorgu çalıştırır, sonucu metin olarak döndürür,
-- yaptığı değişikliği de geri alır.
create or replace function pg_temp.dene(rol text, uid uuid, sorgu text)       -- Geçici yardımcı fonksiyon 'dene' (pg_temp = oturum bitince silinir)
returns text                                                                  -- Sonucu metin olarak döndürür
language plpgsql                                                              -- PostgreSQL'in programlama dili
as $f$                                                                        -- Fonksiyon gövdesi başlıyor
declare                                                                       -- Değişkenler:
  n bigint;                                                                   -- etkilenen/sayılan satır sayısı
  sonuc text;                                                                 -- döndürülecek sonuç metni
begin                                                                         -- Blok başı
  perform set_config('request.jwt.claims',                                    -- Giriş yapmış kullanıcıyı TAKLİT ET: auth.uid() artık bu kullanıcının id'sini döndürür
    case when uid is null then '' else json_build_object('sub', uid, 'role', rol)::text end, true); -- uid boşsa kimse giriş yapmamış gibi davran
  execute format('set local role %I', rol);                                   -- Rolü değiştir: 'anon' (ziyaretçi) ya da 'authenticated' (giriş yapmış) → RLS ve izinler devreye girer
  begin                                                                       -- İç blok: hata olursa yakalanacak
    if sorgu ~* '^\s*select' then                                             -- Sorgu SELECT ile başlıyorsa
      execute sorgu into n;                                                   -- çalıştır ve sonucu (sayıyı) n'ye koy
      sonuc := n::text;                                                       -- sonuç = o sayı
    else                                                                      -- değilse (INSERT / UPDATE / DELETE)
      execute sorgu;                                                          -- sorguyu çalıştır
      get diagnostics n = row_count;                                          -- kaç satırın etkilendiğini n'ye koy
      sonuc := n || ' satır';                                                 -- sonuç = 'N satır'
    end if;                                                                   -- if bitti
    raise exception using errcode = 'P0001', message = 'geri al';             -- Bilerek hata at → bu iç bloktaki her değişiklik GERİ ALINIR (veri bozulmasın)
  exception                                                                   -- Hata yakalama:
    when sqlstate 'P0001' then null;                                          -- bizim attığımız 'geri al' hatasıysa sorun yok
    when insufficient_privilege then sonuc := 'engellendi';                   -- izin hatası (RLS ya da GRANT engelledi) → 'engellendi'
    when foreign_key_violation then sonuc := 'engellendi';                    -- yabancı anahtar hatası (FK engelledi) → 'engellendi'
    when others then sonuc := 'beklenmeyen hata: ' || sqlerrm;                -- başka bir hata → mesajını yaz
  end;                                                                        -- İç blok bitti
  execute 'reset role';                                                       -- Rolü eski haline getir (yönetici)
  perform set_config('request.jwt.claims', '', true);                         -- Taklit edilen kullanıcıyı temizle
  return sonuc;                                                               -- Sonucu döndür
end;                                                                          -- Blok sonu
$f$;                                                                          -- Fonksiyon gövdesi bitti

drop table if exists rls_sonuclari;                                           -- Eski sonuç tablosu varsa sil
create temp table rls_sonuclari (                                             -- Sonuçların yazılacağı geçici tablo:
  sira      int,                                                              -- test numarası
  test      text,                                                             -- testin adı
  beklenen  text,                                                             -- beklenen sonuç
  sonuc     text,                                                             -- gerçekleşen sonuç
  durum     text                                                              -- GEÇTİ / KALDI
);                                                                            -- Tablo tanımı bitti

do $$                                                                         -- İsimsiz kod bloğu başlıyor
declare                                                                       -- Değişkenler:
  a uuid;  b uuid;                                                            -- A ve B kullanıcılarının id'leri
  a_gorev bigint;  b_gorev bigint;  b_kategori bigint;                        -- A'nın bir görevi; B'nin bir görevi ve kategorisi
  a_gorev_sayisi text;  a_kategori_sayisi text;  a_yorum_sayisi text;  a_rapor_sayisi text; -- A'nın gerçek kayıt sayıları (beklenen değerler)
  gecici_b boolean := false;                                                  -- B'yi biz mi oluşturduk? (sonda silmek için)
  gecici_kategori boolean := false;  gecici_gorev boolean := false;  gecici_yorum boolean := false; -- B'nin kategori/görev/yorumunu biz mi oluşturduk?
  i int := 0;                                                                 -- test sayacı
  t record;                                                                   -- döngüde sırayla okunan test satırı
begin                                                                         -- Blok başı
  -- A: en çok görevi olan kullanıcı, B: diğerlerinden biri (yoksa geçici oluşturulur)
  select m.user_id into a                                                     -- A'yı seç:
  from public.kullanici_mailleri m left join public.tasks x on x.user_id = m.user_id -- kullanıcıları görevleriyle birleştir (LEFT JOIN)
  group by m.user_id order by count(x.id) desc, m.user_id limit 1;            -- en çok görevi olan kullanıcı A olsun

  if a is null then                                                           -- Hiç kullanıcı yoksa
    raise exception 'Test için en az bir kayıtlı kullanıcı gerekir.';         -- hata ver ve dur
  end if;                                                                     -- if bitti

  select user_id into b from public.kullanici_mailleri where user_id <> a order by created_at limit 1; -- B = A dışındaki ilk kullanıcı
  if b is null then                                                           -- Başka kullanıcı yoksa
    insert into auth.users (id, email, aud, role)                             -- geçici bir B kullanıcısı oluştur
    values (gen_random_uuid(), 'rls-test-b@ornek.com', 'authenticated', 'authenticated') -- rastgele id, test e-postası
    returning id into b;                                                      -- id'sini b'ye koy
    gecici_b := true;                                                         -- sonda silinecek
  end if;                                                                     -- if bitti

  -- B'nin kategori, görev ve yorumu (yoksa geçici)
  select id into b_kategori from public.kategoriler where user_id = b limit 1; -- B'nin bir kategorisini bul
  if b_kategori is null then                                                  -- yoksa
    insert into public.kategoriler (user_id, ad) values (b, 'RLS test kategorisi') returning id into b_kategori; -- geçici kategori oluştur
    gecici_kategori := true;                                                  -- sonda silinecek
  end if;                                                                     -- if bitti

  select id into b_gorev from public.tasks where user_id = b limit 1;         -- B'nin bir görevini bul
  if b_gorev is null then                                                     -- yoksa
    insert into public.tasks (user_id, title) values (b, 'RLS test görevi') returning id into b_gorev; -- geçici görev oluştur
    gecici_gorev := true;                                                     -- sonda silinecek
  end if;                                                                     -- if bitti

  if not exists (select 1 from public.yorumlar where user_id = b) then        -- B'nin hiç yorumu yoksa
    insert into public.yorumlar (gorev_id, user_id, icerik) values (b_gorev, b, 'RLS test yorumu'); -- geçici yorum oluştur
    gecici_yorum := true;                                                     -- sonda silinecek
  end if;                                                                     -- if bitti

  select id into a_gorev from public.tasks where user_id = a limit 1;         -- A'nın bir görevini bul (yorum ve kategori testleri için)
  if a_gorev is null then                                                     -- A'nın görevi yoksa
    raise exception 'A kullanıcısının en az bir görevi olmalı (önce ornek_veri.sql çalıştır).'; -- hata ver
  end if;                                                                     -- if bitti

  a_gorev_sayisi    := (select count(*) from public.tasks where user_id = a)::text; -- A'nın gerçek görev sayısı (yönetici olarak sayıldı)
  a_kategori_sayisi := (select count(*) from public.kategoriler where user_id = a)::text; -- A'nın gerçek kategori sayısı
  a_yorum_sayisi    := (select count(*) from public.yorumlar where user_id = a)::text; -- A'nın gerçek yorum sayısı
  a_rapor_sayisi    := (select count(*) from public.v_kategori_raporu where user_id = a)::text; -- A'nın rapor View'ındaki satır sayısı

  for t in                                                                    -- Aşağıdaki her test satırı için döngü:
    select * from (values                                                     -- her satır: (test adı, kim çalıştırıyor, çalıştırılacak sorgu, beklenen sonuç)
      -- Giriş yapmamış ziyaretçi (anon)
      ('Ziyaretçi görevleri göremez',              'anon', 'select count(*) from public.tasks',              'engellendi'),
      ('Ziyaretçi mailleri göremez',               'anon', 'select count(*) from public.kullanici_mailleri', 'engellendi'),
      ('Ziyaretçi kategorileri göremez',           'anon', 'select count(*) from public.kategoriler',        'engellendi'),
      ('Ziyaretçi yorumları göremez',              'anon', 'select count(*) from public.yorumlar',           'engellendi'),
      ('Ziyaretçi rapor View''ını göremez',        'anon', 'select count(*) from public.v_kategori_raporu',  'engellendi'),
      -- A yalnızca kendi verisini görür
      ('A yalnızca kendi görevlerini görür',       'A', 'select count(*) from public.tasks',                 a_gorev_sayisi),
      ('A yalnızca kendi mail kaydını görür',      'A', 'select count(*) from public.kullanici_mailleri',    '1'),
      ('A yalnızca kendi kategorilerini görür',    'A', 'select count(*) from public.kategoriler',           a_kategori_sayisi),
      ('A yalnızca kendi yorumlarını görür',       'A', 'select count(*) from public.yorumlar',              a_yorum_sayisi),
      ('v_gorev_detay yalnızca A''nın görevleri',  'A', 'select count(*) from public.v_gorev_detay',         a_gorev_sayisi),
      ('v_kategori_raporu yalnızca A''nın verisi', 'A', 'select count(*) from public.v_kategori_raporu',     a_rapor_sayisi),
      -- A, B'nin verisine dokunamaz
      ('A, B''nin görevini güncelleyemez',         'A', format('update public.tasks set title = ''x'' where id = %s', b_gorev),        '0 satır'),
      ('A, B''nin görevini silemez',               'A', format('delete from public.tasks where id = %s', b_gorev),                     '0 satır'),
      ('A, B adına görev ekleyemez',               'A', format('insert into public.tasks (user_id, title) values (%L, ''x'')', b),    'engellendi'),
      ('A, B''nin kategorisini silemez',           'A', format('delete from public.kategoriler where id = %s', b_kategori),            '0 satır'),
      ('A, görevini B''nin kategorisine bağlayamaz','A', format('update public.tasks set kategori_id = %s where id = %s', b_kategori, a_gorev), 'engellendi'),
      ('A, B''nin görevine yorum yazamaz',         'A', format('insert into public.yorumlar (gorev_id, icerik) values (%s, ''x'')', b_gorev), 'engellendi'),
      ('A, mail tablosuna kayıt ekleyemez',        'A', format('insert into public.kullanici_mailleri (user_id, email) values (%L, ''x@x.com'')', b), 'engellendi'),
      -- A kendi verisini yönetebilir
      ('A kendine görev ekleyebilir',              'A', 'insert into public.tasks (title) values (''RLS deneme'')',             '1 satır'),
      ('A kendine kategori ekleyebilir',           'A', 'insert into public.kategoriler (ad) values (''RLS deneme'')',          '1 satır'),
      ('A kendi görevine yorum yazabilir',         'A', format('insert into public.yorumlar (gorev_id, icerik) values (%s, ''RLS deneme'')', a_gorev), '1 satır')
    ) as v(test, kim, sorgu, beklenen)                                        -- geçici tablonun sütun adları
  loop                                                                        -- döngü gövdesi:
    i := i + 1;                                                               -- test numarasını 1 artır
    insert into rls_sonuclari (sira, test, beklenen, sonuc)                   -- sonucu tabloya yaz:
    values (i, t.test, t.beklenen,                                            -- numara, ad, beklenen
            pg_temp.dene(case when t.kim = 'anon' then 'anon' else 'authenticated' end, -- ve testi 'dene' fonksiyonuyla çalıştır: anon ise ziyaretçi rolü, değilse giriş yapmış rolü
                         case when t.kim = 'A' then a end,                    -- A ise A'nın id'si (anon için boş)
                         t.sorgu));                                           -- çalıştırılacak sorgu
  end loop;                                                                   -- döngü bitti

  update rls_sonuclari                                                        -- Sonuçları değerlendir:
  set durum = case when sonuc = beklenen                                      -- gerçekleşen = beklenen ise
                     or (beklenen = 'engellendi' and sonuc in ('engellendi', '0')) -- (ziyaretçi için 0 satır görmek de 'engellendi' sayılır)
                   then 'GEÇTİ' else 'KALDI' end;                             -- GEÇTİ, değilse KALDI

  -- Geçici test verilerini sil
  if gecici_yorum    then delete from public.yorumlar    where user_id = b and icerik = 'RLS test yorumu'; end if; -- Geçici yorumu sil
  if gecici_gorev    then delete from public.tasks       where id = b_gorev; end if; -- Geçici görevi sil
  if gecici_kategori then delete from public.kategoriler where id = b_kategori; end if; -- Geçici kategoriyi sil
  if gecici_b        then delete from auth.users         where id = b; end if; -- Geçici B kullanıcısını sil
end;                                                                          -- Blok sonu
$$;                                                                           -- Kod bloğu bitti

select sira, test, beklenen, sonuc, durum                                     -- Sonuç tablosunu göster
from rls_sonuclari                                                            -- geçici sonuç tablosundan
order by sira;                                                                -- test numarasına göre
