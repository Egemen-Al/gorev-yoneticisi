-- Örnek veri (30+ satır)
-- Supabase → SQL Editor → schema.sql'den SONRA bu dosyayı çalıştır → Run
-- Veriler, aşağıdaki e-postaya sahip kullanıcıya eklenir. Boş bırakılırsa ilk kayıtlı kullanıcı seçilir.
-- Tekrar çalıştırılırsa aynı kayıtları ikinci kez eklemez.
--
-- Eklenen: 5 kategori + 22 görev + 12 yorum = 39 satır

do $$
declare
  hedef_email text := '';   -- örn. 'ornek@gmail.com'
  uid uuid;
begin
  select user_id into uid
  from public.kullanici_mailleri
  where hedef_email = '' or email = hedef_email
  order by created_at
  limit 1;

  if uid is null then
    raise exception 'Kullanıcı bulunamadı. Önce sitede bir hesap oluştur.';
  end if;

  -- ---------- Kategoriler (5) ----------
  insert into public.kategoriler (user_id, ad, renk) values
    (uid, 'Okul',    '#5E7F78'),
    (uid, 'İş',      '#6C7FA8'),
    (uid, 'Ev',      '#C3A86E'),
    (uid, 'Kişisel', '#9A7BA8'),
    (uid, 'Sağlık',  '#B97B72')
  on conflict (user_id, ad) do nothing;

  -- ---------- Görevler (22) ----------
  insert into public.tasks (user_id, kategori_id, title, priority, is_done, son_tarih, created_at)
  select uid, k.id, v.title, v.priority, v.is_done,
         current_date + v.gun,
         now() - make_interval(days => v.olusturma)
  from (values
    ('Okul',    'Veri Tabanı 2 proje raporunu yaz',          'yuksek', false,   3, 20),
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
    ('Sağlık',  'Vitamin al',                                'dusuk',  false,  null, 3)
  ) as v(kategori, title, priority, is_done, gun, olusturma)
  join public.kategoriler k on k.user_id = uid and k.ad = v.kategori
  where not exists (
    select 1 from public.tasks t where t.user_id = uid and t.title = v.title
  );

  -- ---------- Yorumlar (12) ----------
  insert into public.yorumlar (gorev_id, user_id, icerik, created_at)
  select t.id, uid, v.icerik, now() - make_interval(days => v.gun_once)
  from (values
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
  ) as v(gorev, icerik, gun_once)
  join public.tasks t on t.user_id = uid and t.title = v.gorev
  where not exists (
    select 1 from public.yorumlar y where y.gorev_id = t.id and y.icerik = v.icerik
  );
end;
$$;

-- Tablo başına satır sayısı
select 'kullanici_mailleri' as tablo, count(*) as satir from public.kullanici_mailleri
union all select 'kategoriler', count(*) from public.kategoriler
union all select 'tasks',       count(*) from public.tasks
union all select 'yorumlar',    count(*) from public.yorumlar;
