-- 01 · kullanici_mailleri tablosu: e-posta tablosu, kayıt tetikleyicisi, izin ve RLS
-- Görev Yöneticisi · Supabase SQL Editor'de sırayla 01 → 08 çalıştırılır.

-- 1) kullanici_mailleri: kayıtlı kullanıcıların e-posta adresleri
-- =========================================================
create table if not exists public.kullanici_mailleri (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  email       text not null unique,
  created_at  timestamptz not null default now()
);

-- Yeni kayıt olan kullanıcının e-postasını otomatik olarak tabloya yazar,
-- e-posta değişirse günceller.
create or replace function public.kullanici_mail_senkronla()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email is null then
    return new;
  end if;

  insert into public.kullanici_mailleri (user_id, email)
  values (new.id, new.email)
  on conflict (user_id) do update set email = excluded.email;

  return new;
end;
$$;

drop trigger if exists kullanici_mail_eklendi on auth.users;
create trigger kullanici_mail_eklendi
  after insert or update of email on auth.users
  for each row execute function public.kullanici_mail_senkronla();

-- Daha önce kayıt olmuş kullanıcıları tabloya aktar
insert into public.kullanici_mailleri (user_id, email, created_at)
select id, email, created_at
from auth.users
where email is not null
on conflict (user_id) do update set email = excluded.email;

revoke all on public.kullanici_mailleri from anon, authenticated;
grant select on public.kullanici_mailleri to authenticated;
revoke execute on function public.kullanici_mail_senkronla() from public, anon, authenticated;

alter table public.kullanici_mailleri enable row level security;

drop policy if exists "Kullanici kendi mailini okur" on public.kullanici_mailleri;
create policy "Kullanici kendi mailini okur"
  on public.kullanici_mailleri for select to authenticated
  using ((select auth.uid()) = user_id);

