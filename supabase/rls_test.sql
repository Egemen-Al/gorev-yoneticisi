-- RLS (Row Level Security) kontrolü – 4 tablo + 2 View
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run
-- İki kullanıcıyı (A ve B) taklit ederek politikaları dener.
-- B kullanıcısı ya da B'nin kategori/görev/yorumu yoksa test için geçici olarak oluşturulur ve sonunda silinir.
-- Test için yapılan tüm değişiklikler geri alınır; veritabanında hiçbir şey değişmez.
-- Sonuç tablosunda her satırın "durum" sütunu GEÇTİ olmalıdır.

-- Yardımcı fonksiyon: verilen rol/kullanıcı olarak bir sorgu çalıştırır, sonucu metin olarak döndürür,
-- yaptığı değişikliği de geri alır.
create or replace function pg_temp.dene(rol text, uid uuid, sorgu text)
returns text
language plpgsql
as $f$
declare
  n bigint;
  sonuc text;
begin
  perform set_config('request.jwt.claims',
    case when uid is null then '' else json_build_object('sub', uid, 'role', rol)::text end, true);
  execute format('set local role %I', rol);
  begin
    if sorgu ~* '^\s*select' then
      execute sorgu into n;
      sonuc := n::text;
    else
      execute sorgu;
      get diagnostics n = row_count;
      sonuc := n || ' satır';
    end if;
    raise exception using errcode = 'P0001', message = 'geri al';
  exception
    when sqlstate 'P0001' then null;
    when insufficient_privilege then sonuc := 'engellendi';
    when foreign_key_violation then sonuc := 'engellendi';
    when others then sonuc := 'beklenmeyen hata: ' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return sonuc;
end;
$f$;

drop table if exists rls_sonuclari;
create temp table rls_sonuclari (
  sira      int,
  test      text,
  beklenen  text,
  sonuc     text,
  durum     text
);

do $$
declare
  a uuid;  b uuid;
  a_gorev bigint;  b_gorev bigint;  b_kategori bigint;
  a_gorev_sayisi text;  a_kategori_sayisi text;  a_yorum_sayisi text;  a_rapor_sayisi text;
  gecici_b boolean := false;
  gecici_kategori boolean := false;  gecici_gorev boolean := false;  gecici_yorum boolean := false;
  i int := 0;
  t record;
begin
  -- A: en çok görevi olan kullanıcı, B: diğerlerinden biri (yoksa geçici oluşturulur)
  select m.user_id into a
  from public.kullanici_mailleri m left join public.tasks x on x.user_id = m.user_id
  group by m.user_id order by count(x.id) desc, m.user_id limit 1;

  if a is null then
    raise exception 'Test için en az bir kayıtlı kullanıcı gerekir.';
  end if;

  select user_id into b from public.kullanici_mailleri where user_id <> a order by created_at limit 1;
  if b is null then
    insert into auth.users (id, email, aud, role)
    values (gen_random_uuid(), 'rls-test-b@ornek.com', 'authenticated', 'authenticated')
    returning id into b;
    gecici_b := true;
  end if;

  -- B'nin kategori, görev ve yorumu (yoksa geçici)
  select id into b_kategori from public.kategoriler where user_id = b limit 1;
  if b_kategori is null then
    insert into public.kategoriler (user_id, ad) values (b, 'RLS test kategorisi') returning id into b_kategori;
    gecici_kategori := true;
  end if;

  select id into b_gorev from public.tasks where user_id = b limit 1;
  if b_gorev is null then
    insert into public.tasks (user_id, title) values (b, 'RLS test görevi') returning id into b_gorev;
    gecici_gorev := true;
  end if;

  if not exists (select 1 from public.yorumlar where user_id = b) then
    insert into public.yorumlar (gorev_id, user_id, icerik) values (b_gorev, b, 'RLS test yorumu');
    gecici_yorum := true;
  end if;

  select id into a_gorev from public.tasks where user_id = a limit 1;
  if a_gorev is null then
    raise exception 'A kullanıcısının en az bir görevi olmalı (önce ornek_veri.sql çalıştır).';
  end if;

  a_gorev_sayisi    := (select count(*) from public.tasks where user_id = a)::text;
  a_kategori_sayisi := (select count(*) from public.kategoriler where user_id = a)::text;
  a_yorum_sayisi    := (select count(*) from public.yorumlar where user_id = a)::text;
  a_rapor_sayisi    := (select count(*) from public.v_kategori_raporu where user_id = a)::text;

  for t in
    select * from (values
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
    ) as v(test, kim, sorgu, beklenen)
  loop
    i := i + 1;
    insert into rls_sonuclari (sira, test, beklenen, sonuc)
    values (i, t.test, t.beklenen,
            pg_temp.dene(case when t.kim = 'anon' then 'anon' else 'authenticated' end,
                         case when t.kim = 'A' then a end,
                         t.sorgu));
  end loop;

  update rls_sonuclari
  set durum = case when sonuc = beklenen
                     or (beklenen = 'engellendi' and sonuc in ('engellendi', '0'))
                   then 'GEÇTİ' else 'KALDI' end;

  -- Geçici test verilerini sil
  if gecici_yorum    then delete from public.yorumlar    where user_id = b and icerik = 'RLS test yorumu'; end if;
  if gecici_gorev    then delete from public.tasks       where id = b_gorev; end if;
  if gecici_kategori then delete from public.kategoriler where id = b_kategori; end if;
  if gecici_b        then delete from auth.users         where id = b; end if;
end;
$$;

select sira, test, beklenen, sonuc, durum
from rls_sonuclari
order by sira;
