-- Rapor sorguları (8 adet)
-- Supabase → SQL Editor → istediğin sorguyu seçip çalıştır (Run selected / Ctrl+Enter).
-- SQL Editor yönetici yetkisiyle çalıştığı için tüm kullanıcıların verisini görür;
-- uygulamada ise RLS sayesinde herkes yalnızca kendi verisini görür.
--
-- Kullanılan teknikler:
--   JOIN ............ 1, 2, 3, 4, 7, 8
--   GROUP BY+HAVING . 3, 4
--   CASE ............ 5, 8
--   Alt sorgu ....... 6
--   CTE (WITH) ...... 7, 8
--   View ............ 8 (v_kategori_raporu)


-- 1) JOIN: Görevler, kategorileri ve sahiplerinin e-postasıyla birlikte
select
  t.id,
  t.title        as gorev,
  k.ad           as kategori,
  m.email        as sahibi,
  t.priority     as oncelik,
  t.son_tarih,
  t.is_done      as tamamlandi
from public.tasks t
join public.kullanici_mailleri m on m.user_id = t.user_id
left join public.kategoriler k   on k.id = t.kategori_id
order by m.email, k.ad nulls last, t.son_tarih nulls last;


-- 2) LEFT JOIN + GROUP BY: Her görevin yorum sayısı ve son yorum tarihi (yorumu olmayanlar da listelenir)
select
  t.title                 as gorev,
  count(y.id)             as yorum_sayisi,
  max(y.created_at)::date as son_yorum_tarihi
from public.tasks t
left join public.yorumlar y on y.gorev_id = t.id
group by t.id, t.title
order by yorum_sayisi desc, t.title;


-- 3) GROUP BY + HAVING: En az 3 görevi olan kategoriler ve tamamlanma oranları
select
  k.ad                                                   as kategori,
  count(t.id)                                            as gorev_sayisi,
  count(t.id) filter (where t.is_done)                   as tamamlanan,
  round(100.0 * count(t.id) filter (where t.is_done) / count(t.id), 1) as tamamlanma_yuzdesi
from public.kategoriler k
join public.tasks t on t.kategori_id = k.id
group by k.id, k.ad
having count(t.id) >= 3
order by gorev_sayisi desc;


-- 4) GROUP BY + HAVING: Bekleyen yüksek öncelikli görevi 2'den fazla olan kullanıcılar
select
  m.email,
  count(*) as bekleyen_yuksek_oncelikli
from public.tasks t
join public.kullanici_mailleri m on m.user_id = t.user_id
where t.priority = 'yuksek' and not t.is_done
group by m.email
having count(*) > 2
order by bekleyen_yuksek_oncelikli desc;


-- 5) CASE: Görevlerin son tarihe göre durumu ve Türkçe öncelik adı
select
  title as gorev,
  case priority
    when 'yuksek' then 'Yüksek'
    when 'orta'   then 'Orta'
    else 'Düşük'
  end as oncelik,
  son_tarih,
  case
    when is_done                       then 'Tamamlandı'
    when son_tarih is null             then 'Tarihsiz'
    when son_tarih <  current_date     then 'Gecikti (' || (current_date - son_tarih) || ' gün)'
    when son_tarih =  current_date     then 'Bugün'
    when son_tarih <= current_date + 7 then 'Bu hafta'
    else 'İleride'
  end as durum
from public.tasks
order by is_done, son_tarih nulls last;


-- 6) Alt sorgu: Kategori başına ortalama görev sayısından daha fazla görevi olan kategoriler
select k.ad as kategori, count(*) as gorev_sayisi
from public.tasks t
join public.kategoriler k on k.id = t.kategori_id
group by k.ad
having count(*) > (
  select avg(adet)
  from (select count(*) as adet from public.tasks where kategori_id is not null group by kategori_id) as kategori_basina
);

-- 7) CTE (WITH): Kategori istatistiklerini hesapla, sonra kategorileri sırala
with kategori_istatistik as (
  select
    k.id,
    k.ad,
    count(t.id)                                       as toplam,
    count(t.id) filter (where t.is_done)              as tamamlanan,
    count(t.id) filter (where not t.is_done and t.son_tarih < current_date) as geciken
  from public.kategoriler k
  left join public.tasks t on t.kategori_id = k.id
  group by k.id, k.ad
),
oranli as (
  select *,
         case when toplam = 0 then 0
              else round(100.0 * tamamlanan / toplam, 1) end as tamamlanma_yuzdesi
  from kategori_istatistik
)
select
  rank() over (order by tamamlanma_yuzdesi desc) as sira,
  ad as kategori, toplam, tamamlanan, geciken, tamamlanma_yuzdesi
from oranli
where toplam > 0
order by sira;


-- 8) CTE + View + CASE: Kullanıcı başına genel özet ve performans notu
with kullanici_ozet as (
  select
    r.user_id,
    sum(r.toplam)     as toplam,
    sum(r.tamamlanan) as tamamlanan,
    sum(r.geciken)    as geciken
  from public.v_kategori_raporu r
  group by r.user_id
)
select
  m.email,
  o.toplam,
  o.tamamlanan,
  o.geciken,
  round(100.0 * o.tamamlanan / nullif(o.toplam, 0), 1) as tamamlanma_yuzdesi,
  case
    when o.geciken = 0 and o.tamamlanan = o.toplam then 'Mükemmel'
    when o.geciken <= 2                           then 'İyi'
    when o.geciken <= 5                           then 'Dikkat'
    else 'Gecikmeler var'
  end as degerlendirme
from kullanici_ozet o
join public.kullanici_mailleri m on m.user_id = o.user_id
order by tamamlanma_yuzdesi desc nulls last;
