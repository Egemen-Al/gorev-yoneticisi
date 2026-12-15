-- Rapor sorguları (8 adet)
-- Supabase → SQL Editor → istediğin sorguyu fareyle seçip Ctrl+Enter ile çalıştır.
-- SQL Editor yönetici yetkisiyle çalıştığı için tüm kullanıcıların verisini görür;
-- uygulamada ise RLS sayesinde herkes yalnızca kendi verisini görür.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.
-- Okuma sırası: FROM/JOIN → WHERE → GROUP BY → HAVING → SELECT → ORDER BY
--
-- Kullanılan teknikler:
--   JOIN ............ 1, 2, 3, 4, 7, 8
--   GROUP BY+HAVING . 3, 4
--   CASE ............ 5, 8
--   Alt sorgu ....... 6
--   CTE (WITH) ...... 7, 8
--   View ............ 8 (v_kategori_raporu)


-- 1) JOIN: Görevler, kategorileri ve sahiplerinin e-postasıyla birlikte
select                                                                       -- Gösterilecek sütunlar:
  t.id,                                                                      -- görev numarası
  t.title        as gorev,                                                   -- başlık, "gorev" adıyla
  k.ad           as kategori,                                                -- kategori adı (kategoriler tablosundan)
  m.email        as sahibi,                                                  -- sahibin e-postası (kullanici_mailleri'nden)
  t.priority     as oncelik,                                                 -- öncelik
  t.son_tarih,                                                               -- son tarih
  t.is_done      as tamamlandi                                               -- bitti mi
from public.tasks t                                                          -- Ana tablo: tasks (kısa adı t)
join public.kullanici_mailleri m on m.user_id = t.user_id                   -- JOIN: görevin sahibini e-posta tablosundan bul
left join public.kategoriler k   on k.id = t.kategori_id                    -- LEFT JOIN: kategoriyi bul; kategorisi yoksa görev yine listelenir
order by m.email, k.ad nulls last, t.son_tarih nulls last;                  -- Sırala: e-posta, kategori, son tarih (boşlar en sona)


-- 2) LEFT JOIN + GROUP BY: Her görevin yorum sayısı ve son yorum tarihi (yorumu olmayanlar da listelenir)
select                                                                       -- Gösterilecek sütunlar:
  t.title                 as gorev,                                          -- görev başlığı
  count(y.id)             as yorum_sayisi,                                   -- gruptaki yorumları say (yorum yoksa 0)
  max(y.created_at)::date as son_yorum_tarihi                                -- en son yorumun tarihi
from public.tasks t                                                          -- Ana tablo: tasks
left join public.yorumlar y on y.gorev_id = t.id                            -- LEFT JOIN: her görevin yorumlarını getir; yorumsuz görev de kalır
group by t.id, t.title                                                       -- GROUP BY: her görev tek satır olsun
order by yorum_sayisi desc, t.title;                                         -- En çok yorumu olan en üstte


-- 3) GROUP BY + HAVING: En az 3 görevi olan kategoriler ve tamamlanma oranları
select                                                                       -- Gösterilecek sütunlar:
  k.ad                                                   as kategori,        -- kategori adı
  count(t.id)                                            as gorev_sayisi,    -- kategorideki görev sayısı
  count(t.id) filter (where t.is_done)                   as tamamlanan,      -- yalnızca bitmiş görevleri say
  round(100.0 * count(t.id) filter (where t.is_done) / count(t.id), 1) as tamamlanma_yuzdesi -- bitmiş / toplam × 100, 1 basamak
from public.kategoriler k                                                    -- Ana tablo: kategoriler
join public.tasks t on t.kategori_id = k.id                                 -- JOIN: her kategorinin görevlerini getir
group by k.id, k.ad                                                          -- GROUP BY: her kategori tek satır
having count(t.id) >= 3                                                      -- HAVING: yalnızca 3 ya da daha fazla görevi olan GRUPLAR kalsın
order by gorev_sayisi desc;                                                  -- En kalabalık kategori üstte


-- 4) GROUP BY + HAVING: Bekleyen yüksek öncelikli görevi 2'den fazla olan kullanıcılar
select                                                                       -- Gösterilecek sütunlar:
  m.email,                                                                   -- kullanıcının e-postası
  count(*) as bekleyen_yuksek_oncelikli                                      -- kalan satırların sayısı
from public.tasks t                                                          -- Ana tablo: tasks
join public.kullanici_mailleri m on m.user_id = t.user_id                   -- JOIN: görevin sahibinin e-postası
where t.priority = 'yuksek' and not t.is_done                               -- WHERE: gruplamadan ÖNCE yalnızca yüksek öncelikli ve bitmemiş SATIRLAR kalsın
group by m.email                                                             -- GROUP BY: kullanıcı başına bir satır
having count(*) > 2                                                          -- HAVING: gruplamadan SONRA 2'den fazla görevi olan GRUPLAR kalsın
order by bekleyen_yuksek_oncelikli desc;                                     -- En çok bekleyen üstte


-- 5) CASE: Görevlerin son tarihe göre durumu ve Türkçe öncelik adı
select                                                                       -- Gösterilecek sütunlar:
  title as gorev,                                                            -- görev başlığı
  case priority                                                              -- CASE (basit biçim): priority sütununun değerine bak
    when 'yuksek' then 'Yüksek'                                              -- yuksek → Yüksek
    when 'orta'   then 'Orta'                                                -- orta → Orta
    else 'Düşük'                                                             -- diğer durumda → Düşük
  end as oncelik,                                                            -- sonucu "oncelik" adıyla göster
  son_tarih,                                                                 -- son tarih
  case                                                                       -- CASE (koşullu biçim): ilk doğru olan koşulun sonucu yazılır
    when is_done                       then 'Tamamlandı'                     -- bitmişse
    when son_tarih is null             then 'Tarihsiz'                       -- son tarih yoksa
    when son_tarih <  current_date     then 'Gecikti (' || (current_date - son_tarih) || ' gün)' -- geçmişse, kaç gün geçtiğini de yaz (|| = metin birleştirme)
    when son_tarih =  current_date     then 'Bugün'                          -- bugünse
    when son_tarih <= current_date + 7 then 'Bu hafta'                       -- 7 gün içindeyse
    else 'İleride'                                                           -- hiçbiri değilse
  end as durum                                                               -- sonucu "durum" adıyla göster
from public.tasks                                                            -- Tablo: tasks
order by is_done, son_tarih nulls last;                                      -- Önce bitmemişler, sonra son tarihe göre


-- 6) Alt sorgu: Kategori başına ortalama görev sayısından daha fazla görevi olan kategoriler
select k.ad as kategori, count(*) as gorev_sayisi                            -- Kategori adı ve görev sayısı
from public.tasks t                                                          -- Ana tablo: tasks
join public.kategoriler k on k.id = t.kategori_id                           -- JOIN: görevin kategorisi
group by k.ad                                                                -- GROUP BY: kategori başına bir satır
having count(*) > (                                                          -- HAVING: görev sayısı, şu alt sorgunun sonucundan büyük olan kategoriler:
  select avg(adet)                                                           --   ALT SORGU: aşağıdaki sayıların ortalaması
  from (select count(*) as adet from public.tasks where kategori_id is not null group by kategori_id) as kategori_basina --   her kategorinin görev sayısı (iç içe ikinci alt sorgu)
);                                                                           -- Ortalama elle yazılmadı; veri değişince kendisi güncellenir

-- 7) CTE (WITH): Kategori istatistiklerini hesapla, sonra kategorileri sırala
with kategori_istatistik as (                                                -- 1. ADIM (CTE): adı "kategori_istatistik" olan geçici sonuç
  select                                                                     -- her kategori için:
    k.id,                                                                    -- kategori numarası
    k.ad,                                                                    -- kategori adı
    count(t.id)                                       as toplam,             -- toplam görev
    count(t.id) filter (where t.is_done)              as tamamlanan,         -- bitmiş görev
    count(t.id) filter (where not t.is_done and t.son_tarih < current_date) as geciken -- bitmemiş ve tarihi geçmiş görev
  from public.kategoriler k                                                  -- tablo: kategoriler
  left join public.tasks t on t.kategori_id = k.id                          -- LEFT JOIN: görevi olmayan kategori de kalsın
  group by k.id, k.ad                                                        -- kategori başına bir satır
),                                                                           -- 1. adım bitti
oranli as (                                                                  -- 2. ADIM (CTE): 1. adımın üzerine yüzdeyi ekle
  select *,                                                                  -- 1. adımdaki tüm sütunlar +
         case when toplam = 0 then 0                                         -- görevi yoksa yüzde 0 (sıfıra bölmeyi önler)
              else round(100.0 * tamamlanan / toplam, 1) end as tamamlanma_yuzdesi -- yoksa tamamlanan / toplam × 100
  from kategori_istatistik                                                   -- 1. adımın sonucundan oku
)                                                                            -- 2. adım bitti
select                                                                       -- SON ADIM:
  rank() over (order by tamamlanma_yuzdesi desc) as sira,                    -- RANK: yüzdeye göre sıra numarası ver (eşitler aynı sırayı alır)
  ad as kategori, toplam, tamamlanan, geciken, tamamlanma_yuzdesi            -- diğer sütunlar
from oranli                                                                  -- 2. adımın sonucundan oku
where toplam > 0                                                             -- görevi olmayan kategorileri gösterme
order by sira;                                                               -- sıra numarasına göre diz


-- 8) CTE + View + CASE: Kullanıcı başına genel özet ve performans notu
with kullanici_ozet as (                                                     -- CTE: adı "kullanici_ozet" olan geçici sonuç
  select                                                                     -- her kullanıcı için:
    r.user_id,                                                               -- kullanıcı
    sum(r.toplam)     as toplam,                                             -- tüm kategorilerdeki toplam görev
    sum(r.tamamlanan) as tamamlanan,                                         -- tüm kategorilerdeki bitmiş görev
    sum(r.geciken)    as geciken                                             -- tüm kategorilerdeki geciken görev
  from public.v_kategori_raporu r                                            -- VIEW'dan oku (kategori başına hazır rapor)
  group by r.user_id                                                         -- kategori satırlarını kullanıcı başına topla
)                                                                            -- CTE bitti
select                                                                       -- Gösterilecek sütunlar:
  m.email,                                                                   -- kullanıcının e-postası
  o.toplam,                                                                  -- toplam görev
  o.tamamlanan,                                                              -- bitmiş görev
  o.geciken,                                                                 -- geciken görev
  round(100.0 * o.tamamlanan / nullif(o.toplam, 0), 1) as tamamlanma_yuzdesi, -- yüzde; nullif → toplam 0 ise sıfıra bölme hatası yerine boş döner
  case                                                                       -- CASE: geciken sayısına göre değerlendirme notu
    when o.geciken = 0 and o.tamamlanan = o.toplam then 'Mükemmel'           -- hiç gecikme yok ve hepsi bitmiş
    when o.geciken <= 2                           then 'İyi'                 -- en fazla 2 geciken
    when o.geciken <= 5                           then 'Dikkat'              -- 3-5 geciken
    else 'Gecikmeler var'                                                    -- 5'ten fazla
  end as degerlendirme                                                       -- sonucu "degerlendirme" adıyla göster
from kullanici_ozet o                                                        -- CTE'nin sonucundan oku (kısa adı o)
join public.kullanici_mailleri m on m.user_id = o.user_id                   -- JOIN: kullanıcının e-postasını bul
order by tamamlanma_yuzdesi desc nulls last;                                 -- En yüksek yüzde üstte
