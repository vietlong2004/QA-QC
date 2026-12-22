-- Thiết lập dữ liệu cho app QC Công trường. Chạy một lần trong SQL Editor.
create table if not exists public.qc_profiles(
  id uuid primary key references auth.users on delete cascade,
  phone text, ho_ten text, role text not null default 'cho_duyet'
    check (role in ('cho_duyet','qc','chihuy','khoa')),
  tao_luc timestamptz not null default now());

create or replace function public.qc_role() returns text language sql stable security definer set search_path=public
as $$ select role from qc_profiles where id=auth.uid() $$;

create or replace function public.qc_new_user() returns trigger language plpgsql security definer set search_path=public
as $$ begin
  if new.email like '%@qccongtruong.app' then
    -- người đăng ký đầu tiên là chỉ huy trưởng, người sau phải chờ cấp quyền
    insert into qc_profiles(id,phone,ho_ten,role) values(new.id,split_part(new.email,'@',1),new.raw_user_meta_data->>'ho_ten',
      case when exists(select 1 from qc_profiles where role='chihuy') then 'cho_duyet' else 'chihuy' end);
  end if;
  return new;
end $$;
drop trigger if exists qc_on_new_user on auth.users;
create trigger qc_on_new_user after insert on auth.users for each row execute function public.qc_new_user();

create table if not exists public.qc_items(
  kind text not null, id text not null, data jsonb not null default '{}',
  deleted boolean not null default false,
  updated_at timestamptz not null default now(), updated_by uuid,
  primary key(kind,id));
create or replace function public.qc_touch() returns trigger language plpgsql
as $$ begin new.updated_at=now(); new.updated_by=auth.uid(); return new; end $$;
drop trigger if exists qc_touch on public.qc_items;
create trigger qc_touch before insert or update on public.qc_items for each row execute function public.qc_touch();

create table if not exists public.qc_photos(id text primary key, data text not null);

alter table public.qc_profiles enable row level security;
alter table public.qc_items enable row level security;
alter table public.qc_photos enable row level security;
drop policy if exists qc_p_xem on public.qc_profiles;
create policy qc_p_xem on public.qc_profiles for select to authenticated using (id=auth.uid() or qc_role()='chihuy');
drop policy if exists qc_p_sua on public.qc_profiles;
create policy qc_p_sua on public.qc_profiles for update to authenticated using (qc_role()='chihuy') with check (qc_role()='chihuy');
drop policy if exists qc_i_all on public.qc_items;
create policy qc_i_all on public.qc_items for all to authenticated using (qc_role() in ('qc','chihuy')) with check (qc_role() in ('qc','chihuy'));
drop policy if exists qc_ph_all on public.qc_photos;
create policy qc_ph_all on public.qc_photos for all to authenticated using (qc_role() in ('qc','chihuy')) with check (qc_role() in ('qc','chihuy'));

grant select, update on public.qc_profiles to authenticated;
grant select, insert, update on public.qc_items, public.qc_photos to authenticated;

-- Đổi tên, cấp lại mật khẩu
alter table public.qc_profiles add column if not exists phai_doi boolean not null default false;

create or replace function public.qc_doi_ten(p_id uuid,p_ten text) returns void language plpgsql security definer set search_path=public
as $$ begin
  if auth.uid() is null or (p_id<>auth.uid() and qc_role() is distinct from 'chihuy') then raise exception 'Không có quyền đổi tên'; end if;
  if coalesce(trim(p_ten),'')='' then raise exception 'Chưa nhập tên'; end if;
  update qc_profiles set ho_ten=trim(p_ten) where id=p_id;
end $$;

create or replace function public.qc_cap_lai_mk(p_id uuid) returns text language plpgsql security definer set search_path=public,extensions
as $$ begin
  if qc_role() is distinct from 'chihuy' then raise exception 'Chỉ chỉ huy trưởng được cấp lại mật khẩu'; end if;
  if p_id=auth.uid() or not exists(select 1 from qc_profiles where id=p_id) then raise exception 'Không cấp lại được tài khoản này'; end if;
  update auth.users set encrypted_password=crypt('LHP@2026',gen_salt('bf')), updated_at=now() where id=p_id;
  update qc_profiles set phai_doi=true where id=p_id;
  return 'LHP@2026';
end $$;

create or replace function public.qc_da_doi_mk() returns void language sql security definer set search_path=public
as $$ update qc_profiles set phai_doi=false where id=auth.uid() $$;

revoke execute on function public.qc_doi_ten(uuid,text), public.qc_cap_lai_mk(uuid), public.qc_da_doi_mk() from public, anon;
grant execute on function public.qc_doi_ten(uuid,text), public.qc_cap_lai_mk(uuid), public.qc_da_doi_mk() to authenticated;

-- Nếu đã đăng ký trước khi chạy tệp này: bổ sung hồ sơ, người sớm nhất làm chỉ huy trưởng
insert into public.qc_profiles(id,phone,ho_ten,tao_luc)
  select id,split_part(email,'@',1),raw_user_meta_data->>'ho_ten',created_at from auth.users
  where email like '%@qccongtruong.app' on conflict (id) do nothing;
update public.qc_profiles set role='chihuy'
  where id=(select id from public.qc_profiles order by tao_luc limit 1)
  and not exists(select 1 from public.qc_profiles where role='chihuy');
