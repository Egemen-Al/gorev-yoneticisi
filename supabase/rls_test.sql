-- RLS (Row Level Security) kontrolü
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run
-- İki kullanıcıyı (A ve B) taklit ederek politikaları dener.
-- Tek kullanıcı varsa B için geçici bir test kullanıcısı oluşturulur ve sonunda silinir.
-- Test için yapılan tüm değişiklikler geri alınır; veritabanında hiçbir şey değişmez.
-- Sonuç tablosunda her satırın "durum" sütunu GEÇTİ olmalıdır.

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
  kullanici_a uuid;
  kullanici_b uuid;
  b_gorev_id  bigint;
  a_gercek    int;
  sayi        int;
  sayi2       int;
  hata        text;
  gecici_gorev boolean := false;
  gecici_kullanici boolean := false;
begin
  -- En çok göreve sahip iki kullanıcıyı seç (yoksa herhangi iki kullanıcı)
  select m.user_id into kullanici_a
  from public.kullanici_mailleri m
  left join public.tasks t on t.user_id = m.user_id
  group by m.user_id order by count(t.id) desc, m.user_id limit 1;

  select m.user_id into kullanici_b
  from public.kullanici_mailleri m
  left join public.tasks t on t.user_id = m.user_id
  where m.user_id <> kullanici_a
  group by m.user_id order by count(t.id) desc, m.user_id limit 1;

  if kullanici_a is null then
    raise exception 'Test için en az bir kayıtlı kullanıcı gerekir.';
  end if;

  -- İkinci kullanıcı yoksa test için geçici bir B kullanıcısı oluştur (sonunda silinir)
  if kullanici_b is null then
    insert into auth.users (id, email, aud, role)
    values (gen_random_uuid(), 'rls-test-b@ornek.com', 'authenticated', 'authenticated')
    returning id into kullanici_b;
    gecici_kullanici := true;
  end if;

  select count(*) into a_gercek from public.tasks where user_id = kullanici_a;

  -- B'nin bir görevi yoksa test için geçici bir görev oluştur (sonunda geri alınır)
  select id into b_gorev_id from public.tasks where user_id = kullanici_b limit 1;
  if b_gorev_id is null then
    insert into public.tasks (user_id, title) values (kullanici_b, 'RLS test görevi')
    returning id into b_gorev_id;
    gecici_gorev := true;
  end if;

  -- ---------- Giriş yapmamış ziyaretçi (anon) ----------
  begin
    execute 'set local role anon';
    select count(*) into sayi from public.tasks;
    hata := sayi || ' görev görüldü';
  exception when insufficient_privilege then
    sayi := 0; hata := 'erişim reddedildi';
  end;
  execute 'reset role';
  insert into rls_sonuclari values (1, 'Giriş yapmamış ziyaretçi görevleri göremez',
    '0 görev / erişim yok', hata, case when sayi = 0 then 'GEÇTİ' else 'KALDI' end);

  begin
    execute 'set local role anon';
    select count(*) into sayi from public.kullanici_mailleri;
    hata := sayi || ' mail görüldü';
  exception when insufficient_privilege then
    sayi := 0; hata := 'erişim reddedildi';
  end;
  execute 'reset role';
  insert into rls_sonuclari values (2, 'Giriş yapmamış ziyaretçi mailleri göremez',
    '0 mail / erişim yok', hata, case when sayi = 0 then 'GEÇTİ' else 'KALDI' end);

  -- ---------- A kullanıcısı olarak giriş ----------
  perform set_config('request.jwt.claims',
    json_build_object('sub', kullanici_a, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  select count(*), count(*) filter (where user_id <> kullanici_a)
    into sayi, sayi2 from public.tasks;
  execute 'reset role';
  insert into rls_sonuclari values (3, 'A yalnızca kendi görevlerini görür',
    a_gercek || ' görev, başkasına ait 0',
    sayi || ' görev, başkasına ait ' || sayi2,
    case when sayi = a_gercek and sayi2 = 0 then 'GEÇTİ' else 'KALDI' end);

  execute 'set local role authenticated';
  select count(*), count(*) filter (where user_id <> kullanici_a)
    into sayi, sayi2 from public.kullanici_mailleri;
  execute 'reset role';
  insert into rls_sonuclari values (4, 'A yalnızca kendi mail kaydını görür',
    '1 kayıt, başkasına ait 0',
    sayi || ' kayıt, başkasına ait ' || sayi2,
    case when sayi = 1 and sayi2 = 0 then 'GEÇTİ' else 'KALDI' end);

  -- A, B'nin görevini güncelleyemez
  execute 'set local role authenticated';
  begin
    update public.tasks set title = 'RLS ihlali' where id = b_gorev_id;
    get diagnostics sayi = row_count;
    raise exception using errcode = 'P0001', message = 'geri al';
  exception when sqlstate 'P0001' then null;
  end;
  execute 'reset role';
  insert into rls_sonuclari values (5, 'A, B''nin görevini güncelleyemez',
    '0 satır', sayi || ' satır', case when sayi = 0 then 'GEÇTİ' else 'KALDI' end);

  -- A, B'nin görevini silemez
  execute 'set local role authenticated';
  begin
    delete from public.tasks where id = b_gorev_id;
    get diagnostics sayi = row_count;
    raise exception using errcode = 'P0001', message = 'geri al';
  exception when sqlstate 'P0001' then null;
  end;
  execute 'reset role';
  insert into rls_sonuclari values (6, 'A, B''nin görevini silemez',
    '0 satır', sayi || ' satır', case when sayi = 0 then 'GEÇTİ' else 'KALDI' end);

  -- A, B adına görev ekleyemez
  hata := 'eklendi';
  execute 'set local role authenticated';
  begin
    insert into public.tasks (user_id, title) values (kullanici_b, 'RLS ihlali');
    raise exception using errcode = 'P0001', message = 'geri al';
  exception
    when sqlstate 'P0001' then null;
    when insufficient_privilege then hata := 'engellendi';
    when others then hata := 'beklenmeyen hata: ' || sqlerrm;
  end;
  execute 'reset role';
  insert into rls_sonuclari values (7, 'A, B adına görev ekleyemez',
    'engellendi', hata, case when hata = 'engellendi' then 'GEÇTİ' else 'KALDI' end);

  -- A kendi görevini ekleyebilir (geri alınır)
  hata := 'engellendi';
  execute 'set local role authenticated';
  begin
    insert into public.tasks (title) values ('RLS test görevi');
    hata := 'eklendi';
    raise exception using errcode = 'P0001', message = 'geri al';
  exception
    when sqlstate 'P0001' then null;
    when insufficient_privilege then hata := 'engellendi';
    when others then hata := 'beklenmeyen hata: ' || sqlerrm;
  end;
  execute 'reset role';
  insert into rls_sonuclari values (8, 'A kendine görev ekleyebilir',
    'eklendi', hata, case when hata = 'eklendi' then 'GEÇTİ' else 'KALDI' end);

  -- A, mail tablosuna kayıt ekleyemez / mailini değiştiremez
  hata := 'eklendi';
  execute 'set local role authenticated';
  begin
    insert into public.kullanici_mailleri (user_id, email) values (gen_random_uuid(), 'sahte@ornek.com');
    raise exception using errcode = 'P0001', message = 'geri al';
  exception
    when sqlstate 'P0001' then null;
    when insufficient_privilege then hata := 'engellendi';
    when others then hata := 'beklenmeyen hata: ' || sqlerrm;
  end;
  execute 'reset role';
  insert into rls_sonuclari values (9, 'A, mail tablosuna kayıt ekleyemez',
    'engellendi', hata, case when hata = 'engellendi' then 'GEÇTİ' else 'KALDI' end);

  sayi := 0; hata := 'değiştirildi';
  execute 'set local role authenticated';
  begin
    update public.kullanici_mailleri set email = 'sahte@ornek.com' where user_id = kullanici_a;
    get diagnostics sayi = row_count;
    raise exception using errcode = 'P0001', message = 'geri al';
  exception
    when sqlstate 'P0001' then null;
    when insufficient_privilege then hata := 'engellendi';
    when others then hata := 'beklenmeyen hata: ' || sqlerrm;
  end;
  execute 'reset role';
  if sayi = 0 and hata <> 'engellendi' then hata := '0 satır'; end if;
  insert into rls_sonuclari values (10, 'A, mail kaydını değiştiremez',
    'engellendi', hata, case when hata in ('engellendi', '0 satır') then 'GEÇTİ' else 'KALDI' end);

  perform set_config('request.jwt.claims', '', true);

  -- B için geçici görev oluşturulduysa sil
  if gecici_gorev then
    delete from public.tasks where id = b_gorev_id;
  end if;
  if gecici_kullanici then
    delete from auth.users where id = kullanici_b;
  end if;
end;
$$;

select sira, test, beklenen, sonuc, durum
from rls_sonuclari
order by sira;
