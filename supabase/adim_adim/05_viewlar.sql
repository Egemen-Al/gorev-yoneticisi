-- 05 · View'lar: v_gorev_detay ve v_kategori_raporu (rapor ekranı bunlardan beslenir)
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.
-- Her satırın sağındaki "--" ile başlayan yazı açıklamadır; veritabanı onu okumaz.
-- View = kaydedilmiş SELECT sorgusu. Tablo gibi sorgulanır, kendi verisi yoktur.

create or replace view public.v_gorev_detay                                 -- 1. View: görev listesi (varsa güncelle)
with (security_invoker = true) as                                           -- View'ı sorgulayan kişinin yetkisiyle çalışır → RLS'e uyar, herkes kendi görevlerini görür
select                                                                       -- Şu sütunları getir:
  t.id,                                                                      -- görev numarası
  t.user_id,                                                                 -- görevin sahibi
  t.title,                                                                   -- başlık
  t.priority,                                                                -- öncelik
  t.is_done,                                                                 -- tamamlandı mı
  t.son_tarih,                                                               -- son tarih
  t.created_at,                                                              -- oluşturulma zamanı
  t.kategori_id,                                                             -- kategori numarası
  k.ad   as kategori_adi,                                                    -- kategorinin adı (kategoriler tablosundan)
  k.renk as kategori_renk,                                                   -- kategorinin rengi
  (select count(*) from public.yorumlar y where y.gorev_id = t.id)::int as yorum_sayisi, -- Alt sorgu: bu göreve yazılmış yorum sayısı
  case                                                                       -- CASE: durum sütununu hesapla (ilk doğru olan seçilir)
    when t.is_done                       then 'tamamlandi'                   -- bitmişse → tamamlandı
    when t.son_tarih is null             then 'tarihsiz'                     -- son tarih yoksa → tarihsiz
    when t.son_tarih <  current_date     then 'gecikti'                      -- son tarih bugünden önceyse → gecikti
    when t.son_tarih =  current_date     then 'bugun'                        -- son tarih bugünse → bugün
    when t.son_tarih <= current_date + 7 then 'bu_hafta'                     -- 7 gün içindeyse → bu hafta
    else 'ileride'                                                           -- hiçbiri değilse → ileride
  end as durum                                                               -- sonucu "durum" adıyla göster
from public.tasks t                                                          -- Ana tablo: tasks (kısa adı t)
left join public.kategoriler k on k.id = t.kategori_id;                     -- Kategorileri bağla; LEFT JOIN → kategorisi olmayan görev de listede kalır

create or replace view public.v_kategori_raporu                             -- 2. View: kategori başına rapor
with (security_invoker = true) as                                           -- Bu da sorgulayanın RLS kurallarıyla çalışır
select                                                                       -- Şu sütunları getir:
  t.user_id,                                                                 -- kullanıcı
  t.kategori_id,                                                             -- kategori numarası
  coalesce(k.ad, 'Kategorisiz')   as kategori_adi,                          -- kategori adı; boşsa (kategorisiz görev) "Kategorisiz" yaz
  coalesce(k.renk, '#A9B2BB')     as kategori_renk,                         -- renk; boşsa gri
  count(*)::int                                                       as toplam,     -- gruptaki toplam görev
  count(*) filter (where t.is_done)::int                              as tamamlanan, -- yalnızca bitmiş olanları say
  count(*) filter (where not t.is_done)::int                          as aktif,      -- bitmemiş olanları say
  count(*) filter (where not t.is_done and t.son_tarih < current_date)::int as geciken, -- bitmemiş ve tarihi geçmiş olanlar
  count(*) filter (where not t.is_done and t.priority = 'yuksek')::int      as acil,    -- bitmemiş ve yüksek öncelikli olanlar
  round(100.0 * count(*) filter (where t.is_done) / count(*))::int          as tamamlanma_yuzdesi -- tamamlanan / toplam × 100, yuvarlanmış
from public.tasks t                                                          -- Ana tablo: tasks
left join public.kategoriler k on k.id = t.kategori_id                      -- Kategorileri bağla (kategorisizler de kalsın)
group by t.user_id, t.kategori_id, k.ad, k.renk;                            -- GROUP BY: her kullanıcı + kategori ikilisi bir satır olur

revoke all on public.v_gorev_detay, public.v_kategori_raporu from anon;    -- Ziyaretçi View'ları okuyamaz
grant select on public.v_gorev_detay, public.v_kategori_raporu to authenticated; -- Giriş yapmış kullanıcı okuyabilir (yalnızca kendi verisi, RLS sayesinde)
