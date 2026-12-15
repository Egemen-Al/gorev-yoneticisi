-- Örnek veri (30+ satır)
-- Supabase → SQL Editor → schema.sql'den SONRA bu dosyayı çalıştır → Run
-- Veriler, aşağıdaki e-postaya sahip kullanıcıya eklenir. Boş bırakılırsa ilk kayıtlı kullanıcı seçilir.
-- Tekrar çalıştırılırsa aynı kayıtları ikinci kez eklemez.
-- Eklenen: 5 kategori + 22 görev + 12 yorum = 39 satır
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.

do $$                                                                        -- İsimsiz bir kod bloğu çalıştır (değişken kullanabilmek için)
declare                                                                      -- Değişkenler:
  hedef_email text := '';   -- örn. 'ornek@gmail.com'                       -- verilerin ekleneceği e-posta (boşsa ilk kullanıcı)
  uid uuid;                                                                  -- seçilen kullanıcının id'si buraya konacak
begin                                                                        -- Blok başı
  select user_id into uid                                                    -- Kullanıcının id'sini uid'e koy:
  from public.kullanici_mailleri                                             -- kullanıcı tablosundan
  where hedef_email = '' or email = hedef_email                              -- e-posta boşsa herkes, değilse yalnızca o e-posta
  order by created_at                                                        -- en eski kayıt önce
  limit 1;                                                                   -- yalnızca bir kullanıcı al

  if uid is null then                                                        -- Kullanıcı bulunamadıysa
    raise exception 'Kullanıcı bulunamadı. Önce sitede bir hesap oluştur.'; -- hata ver ve dur
  end if;                                                                    -- if bitti

  insert into public.kategoriler (user_id, ad, renk) values                 -- 5 KATEGORİ ekle (kullanıcı, ad, renk):
    (uid, 'Okul',    '#5E7F78'),                                             -- Okul
    (uid, 'İş',      '#6C7FA8'),                                             -- İş
    (uid, 'Ev',      '#C3A86E'),                                             -- Ev
    (uid, 'Kişisel', '#9A7BA8'),                                             -- Kişisel
    (uid, 'Sağlık',  '#B97B72')                                              -- Sağlık
  on conflict (user_id, ad) do nothing;                                      -- aynı adlı kategori zaten varsa atla (tekrar çalıştırmaya karşı)

  insert into public.tasks (user_id, kategori_id, title, priority, is_done, son_tarih, created_at) -- 22 GÖREV ekle:
  select uid, k.id, v.title, v.priority, v.is_done,                          -- kullanıcı, kategorinin id'si, başlık, öncelik, bitti mi,
         current_date + v.gun,                                               -- son tarih = bugün + gün sayısı (eksi ise geçmiş tarih → gecikmiş görev)
         now() - make_interval(days => v.olusturma)                          -- oluşturulma = bugünden o kadar gün önce
  from (values                                                               -- Aşağıdaki satırlar geçici bir tablo gibi kullanılıyor:
    ('Okul',    'Veri Tabanı 2 proje raporunu yaz',          'yuksek', false,   3, 20), -- (kategori, başlık, öncelik, bitti mi, son tarih için gün, kaç gün önce oluşturuldu)
    ('Okul',    'ER diyagramını hocaya göster',              'yuksek', true,   -6, 21),
    ('Okul',    'SQL sorgularını test et',                   'orta',   false,   1, 10),
    ('Okul',    'Demo sunumunu hazırla',                     'yuksek', false,   5,  7),
    ('Okul',    'Algoritma ödevini teslim et',               'orta',   true,  -10, 25),
    ('Okul',    'Fizik vize konularını çalış',               'yuksek', false,  -2, 14),
    ('Okul',    'Kütüphaneden kitap iade et',                'dusuk',  false,  -1,  9),
    ('İş',      'Staj başvuru formunu doldur',               'yuksek', false,   0,  6),
    ('İş',      'CV''yi güncelle',                           'orta',   true,   -4, 18),
    ('İş',      'LinkedIn profilini düzenle',                'dusuk',  false,  12,  4),
    ('İş',      'GitHub portfolyosuna proje ekle',           'orta',   false,   8,  3),
    ('Ev',      'Market alışverişi yap',                     'orta',   true,   -3, 12),
    ('Ev',      'Faturaları öde',                            'yuksek', false,  -1, 11),
    ('Ev',      'Çamaşırları yıka',                          'dusuk',  true,   -5, 15),
    ('Ev',      'Oda temizliği',                             'dusuk',  false,   2,  2),
    ('Kişisel', 'Kitap oku: 50 sayfa',                       'dusuk',  false,   6,  5),
    ('Kişisel', 'Doğum günü hediyesi al',                    'orta',   false,   4,  8),
    ('Kişisel', 'Hafta sonu planı yap',                      'dusuk',  true,   -2, 10),
    ('Sağlık',  'Diş randevusu al',                          'orta',   false,  -3, 16),
    ('Sağlık',  'Haftada 3 gün yürüyüş',                     'dusuk',  false,   7,  1),
    ('Sağlık',  'Kan tahlili sonuçlarını al',                'yuksek', true,   -8, 24),
    ('Sağlık',  'Vitamin al',                                'dusuk',  false,  null, 3) -- null → son tarihi yok (tarihsiz görev)
  ) as v(kategori, title, priority, is_done, gun, olusturma)                 -- geçici tablonun adı v, sütun adları bunlar
  join public.kategoriler k on k.user_id = uid and k.ad = v.kategori        -- JOIN: kategori adını, az önce eklenen kategorinin id'sine çevir
  where not exists (                                                         -- Yalnızca daha önce eklenmemiş görevleri ekle:
    select 1 from public.tasks t where t.user_id = uid and t.title = v.title -- aynı başlıklı görev zaten varsa atla
  );                                                                         -- görev ekleme bitti

  insert into public.yorumlar (gorev_id, user_id, icerik, created_at)       -- 12 YORUM ekle:
  select t.id, uid, v.icerik, now() - make_interval(days => v.gun_once)      -- görevin id'si, kullanıcı, yorum metni, kaç gün önce yazıldı
  from (values                                                               -- (görev başlığı, yorum, kaç gün önce)
    ('Veri Tabanı 2 proje raporunu yaz', 'Giriş ve ER bölümü bitti, sorgular kaldı.',          2),
    ('Veri Tabanı 2 proje raporunu yaz', 'Rapor şablonunu hocanın sunumundan aldım.',         5),
    ('ER diyagramını hocaya göster',     'Hoca 4 tablo olmasını istedi.',                      6),
    ('SQL sorgularını test et',          'JOIN ve CTE sorguları çalışıyor.',                   1),
    ('Demo sunumunu hazırla',            'Demo 5 dakika: giriş, görev ekleme, rapor ekranı.',  1),
    ('Fizik vize konularını çalış',      '3. ve 4. bölüm kaldı.',                              3),
    ('Staj başvuru formunu doldur',      'Referans mektubu bekleniyor.',                       2),
    ('Faturaları öde',                   'Elektrik ödendi, internet kaldı.',                   1),
    ('Diş randevusu al',                 'Hastane sistemi açılmadı, yarın tekrar dene.',       4),
    ('Kan tahlili sonuçlarını al',       'Sonuçlar normal çıktı.',                             8),
    ('Doğum günü hediyesi al',           'Kitap ya da kulaklık olabilir.',                     3),
    ('GitHub portfolyosuna proje ekle',  'Görev yöneticisi projesini README ile ekle.',        2)
  ) as v(gorev, icerik, gun_once)                                            -- geçici tablo v: görev başlığı, yorum, gün
  join public.tasks t on t.user_id = uid and t.title = v.gorev              -- JOIN: görev başlığını görevin id'sine çevir
  where not exists (                                                         -- Aynı yorum zaten varsa ekleme:
    select 1 from public.yorumlar y where y.gorev_id = t.id and y.icerik = v.icerik
  );                                                                         -- yorum ekleme bitti
end;                                                                         -- Blok sonu
$$;                                                                          -- Kod bloğu bitti

-- Kontrol: tablo başına satır sayısı (UNION ALL = sonuçları alt alta ekle)
select 'kullanici_mailleri' as tablo, count(*) as satir from public.kullanici_mailleri -- e-posta tablosundaki satır sayısı
union all select 'kategoriler', count(*) from public.kategoriler            -- kategori sayısı
union all select 'tasks',       count(*) from public.tasks                  -- görev sayısı
union all select 'yorumlar',    count(*) from public.yorumlar;              -- yorum sayısı
