-- 05 · View'lar: v_gorev_detay ve v_kategori_raporu (rapor ekranı bunlardan beslenir)
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.

-- 5) View'lar (security_invoker: View, sorgulayan kullanıcının RLS kurallarıyla çalışır)
-- =========================================================

-- Görev listesi: kategori adı/rengi, yorum sayısı ve hesaplanan durum ile
create or replace view public.v_gorev_detay
with (security_invoker = true) as
select
  t.id,
  t.user_id,
  t.title,
  t.priority,
  t.is_done,
  t.son_tarih,
  t.created_at,
  t.kategori_id,
  k.ad   as kategori_adi,
  k.renk as kategori_renk,
  (select count(*) from public.yorumlar y where y.gorev_id = t.id)::int as yorum_sayisi,
  case
    when t.is_done                       then 'tamamlandi'
    when t.son_tarih is null             then 'tarihsiz'
    when t.son_tarih <  current_date     then 'gecikti'
    when t.son_tarih =  current_date     then 'bugun'
    when t.son_tarih <= current_date + 7 then 'bu_hafta'
    else 'ileride'
  end as durum
from public.tasks t
left join public.kategoriler k on k.id = t.kategori_id;

-- Rapor: kategori başına görev istatistikleri (kategorisi olmayanlar "Kategorisiz")
create or replace view public.v_kategori_raporu
with (security_invoker = true) as
select
  t.user_id,
  t.kategori_id,
  coalesce(k.ad, 'Kategorisiz')   as kategori_adi,
  coalesce(k.renk, '#A9B2BB')     as kategori_renk,
  count(*)::int                                                       as toplam,
  count(*) filter (where t.is_done)::int                              as tamamlanan,
  count(*) filter (where not t.is_done)::int                          as aktif,
  count(*) filter (where not t.is_done and t.son_tarih < current_date)::int as geciken,
  count(*) filter (where not t.is_done and t.priority = 'yuksek')::int      as acil,
  round(100.0 * count(*) filter (where t.is_done) / count(*))::int          as tamamlanma_yuzdesi
from public.tasks t
left join public.kategoriler k on k.id = t.kategori_id
group by t.user_id, t.kategori_id, k.ad, k.renk;

revoke all on public.v_gorev_detay, public.v_kategori_raporu from anon;
grant select on public.v_gorev_detay, public.v_kategori_raporu to authenticated;
