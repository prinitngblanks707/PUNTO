-- =====================================================================
-- Punto · esquema completo para Supabase (tablas, seguridad RLS, RPC, storage)
--
-- Reconstruido a partir de src/integrations/supabase/types.ts y del código
-- del cliente. Ejecútalo UNA vez en un proyecto Supabase NUEVO
-- (SQL Editor → New query → pegar → Run) o con `supabase db push`.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Tipos y tablas
-- ---------------------------------------------------------------------
create type public.app_role as enum ('admin', 'business');

create table public.profiles (
  id                uuid primary key references auth.users (id) on delete cascade,
  email             text,
  full_name         text,
  phone             text,
  accepted_terms_at timestamptz,
  created_at        timestamptz not null default now(),
  constraint profiles_lengths check (
    char_length(coalesce(email, '')) <= 255
    and char_length(coalesce(full_name, '')) <= 100
    and char_length(coalesce(phone, '')) <= 30
  )
);

create table public.user_roles (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  role       public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

create table public.app_settings (
  key        text primary key,
  value      text,
  updated_at timestamptz not null default now(),
  constraint app_settings_key_format check (key ~ '^[a-z0-9_]{1,64}$'),
  constraint app_settings_value_len check (char_length(coalesce(value, '')) <= 5000)
);

create table public.businesses (
  id                 uuid primary key default gen_random_uuid(),
  owner_id           uuid not null unique references auth.users (id) on delete cascade,
  commercial_name    text not null,
  legal_name         text,
  email              text,
  phone              text,
  address            text,
  website            text,
  logo_url           text,
  logo_position      text not null default 'top-left',
  logo_size          text not null default 'medium',
  card_template      text not null default 'aurora',
  points_style       text not null default 'circles',
  points_required    integer not null default 10,
  accent_color       text not null default '#00B4D8',
  reward_description text,
  socials            jsonb not null default '{}'::jsonb,
  scan_code          text not null unique default replace(gen_random_uuid()::text, '-', ''),
  status             text not null default 'pending',
  is_active          boolean not null default true,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  constraint businesses_name_len     check (char_length(btrim(commercial_name)) between 1 and 100),
  constraint businesses_text_lengths check (
    char_length(coalesce(legal_name, ''))         <= 150
    and char_length(coalesce(phone, ''))          <= 30
    and char_length(coalesce(address, ''))        <= 300
    and char_length(coalesce(website, ''))        <= 255
    and char_length(coalesce(reward_description, '')) <= 500
  ),
  constraint businesses_email_format check (
    email is null or email = '' or (char_length(email) <= 255 and email ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$')
  ),
  constraint businesses_accent_format check (accent_color ~ '^#[0-9a-fA-F]{6}$'),
  -- Solo plantillas internas o imágenes HTTPS sin credenciales incrustadas.
  constraint businesses_template_valid check (
    card_template in ('aurora', 'midnight', 'frost', 'pulse')
    or (card_template ~ '^https://[^\s/@]+(/[^\s]*)?$' and char_length(card_template) <= 2048)
  ),
  constraint businesses_logo_valid check (
    logo_url is null or logo_url = ''
    or (logo_url ~ '^https://[^\s/@]+(/[^\s]*)?$' and char_length(logo_url) <= 2048)
  ),
  constraint businesses_logo_position check (logo_position in ('top-left', 'top-center', 'top-right')),
  constraint businesses_logo_size     check (logo_size in ('small', 'medium', 'large')),
  constraint businesses_points_style  check (points_style in ('circles', 'numeric')),
  constraint businesses_points_range  check (points_required between 1 and 20),
  constraint businesses_status_valid  check (status in ('pending', 'approved', 'suspended')),
  constraint businesses_socials_obj   check (jsonb_typeof(socials) = 'object')
);

create table public.card_designs (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  image_url    text not null,
  storage_path text not null default '',
  created_at   timestamptz not null default now(),
  constraint card_designs_name_len  check (char_length(btrim(name)) between 1 and 100),
  constraint card_designs_url_https check (
    image_url ~ '^https://[^\s/@]+(/[^\s]*)?$' and char_length(image_url) <= 2048
  )
);

create table public.loyalty_cards (
  id                  uuid primary key default gen_random_uuid(),
  business_id         uuid not null references public.businesses (id) on delete cascade,
  customer_name       text not null,
  customer_email      text,
  customer_phone      text,
  points              integer not null default 0,
  rewards_redeemed    integer not null default 0,
  last_scan_at        timestamptz,
  privacy_accepted_at timestamptz,
  privacy_version     text,
  created_at          timestamptz not null default now(),
  constraint loyalty_cards_name_len check (char_length(btrim(customer_name)) between 2 and 100),
  constraint loyalty_cards_email    check (
    customer_email is null
    or (char_length(customer_email) <= 255 and customer_email ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$')
  ),
  constraint loyalty_cards_phone    check (
    customer_phone is null or (char_length(customer_phone) <= 30 and customer_phone ~ '^[0-9+()\-\s.]{6,30}$')
  ),
  constraint loyalty_cards_counters check (points between 0 and 1000 and rewards_redeemed >= 0)
);

create table public.point_scans (
  id          uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses (id) on delete cascade,
  card_id     uuid not null references public.loyalty_cards (id) on delete cascade,
  scanned_at  timestamptz not null default now()
);

create index loyalty_cards_business_created_idx on public.loyalty_cards (business_id, created_at desc);
create index point_scans_card_idx               on public.point_scans (card_id);
create index point_scans_business_idx           on public.point_scans (business_id);

-- ---------------------------------------------------------------------
-- 2. Funciones auxiliares (SECURITY DEFINER con search_path fijo)
-- ---------------------------------------------------------------------
create or replace function public.has_role(_user_id uuid, _role public.app_role)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.user_roles where user_id = _user_id and role = _role)
$$;

create or replace function public.owns_business(_business_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.businesses b where b.id = _business_id and b.owner_id = auth.uid()
  )
$$;

-- Al registrarse un usuario (correo y contraseña): crea su perfil y el rol "business".
-- El rol "admin" NUNCA se concede automáticamente (ver README, paso del primer admin).
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, email, full_name, phone, accepted_terms_at)
  values (
    new.id,
    left(new.email, 255),
    nullif(left(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''), 100), ''),
    nullif(left(coalesce(new.phone, ''), 30), ''),
    case when new.raw_user_meta_data ->> 'accepted_terms' = 'true' then now() end
  )
  on conflict (id) do nothing;

  insert into public.user_roles (user_id, role) values (new.id, 'business')
  on conflict (user_id, role) do nothing;

  return new;
end
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- 3. Triggers de protección (SECURITY INVOKER: current_user = rol real del cliente)
--    Las peticiones de la web llegan como "anon" o "authenticated".
--    El SQL Editor / service_role / migraciones no se restringen.
-- ---------------------------------------------------------------------
create or replace function public.businesses_guard()
returns trigger
language plpgsql
as $$
declare
  _restricted boolean := current_user in ('anon', 'authenticated');
  _is_admin   boolean := false;
begin
  new.updated_at := now();
  if not _restricted then
    return new;
  end if;

  _is_admin := coalesce(public.has_role(auth.uid(), 'admin'), false);
  if _is_admin then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- Una empresa nueva siempre nace pendiente de aprobación y con código propio.
    new.status        := 'pending';
    new.is_active     := true;
    new.logo_position := 'top-left';
    new.logo_size     := 'medium';
    new.scan_code     := replace(gen_random_uuid()::text, '-', '');
  else
    if new.owner_id      is distinct from old.owner_id
       or new.status        is distinct from old.status
       or new.is_active     is distinct from old.is_active
       or new.scan_code     is distinct from old.scan_code
       or new.logo_position is distinct from old.logo_position
       or new.logo_size     is distinct from old.logo_size
       or new.created_at    is distinct from old.created_at
    then
      raise exception 'Solo un administrador puede modificar ese dato.' using errcode = '42501';
    end if;
  end if;
  return new;
end
$$;

create trigger businesses_guard_trg
  before insert or update on public.businesses
  for each row execute function public.businesses_guard();

create or replace function public.loyalty_cards_guard()
returns trigger
language plpgsql
as $$
begin
  if current_user in ('anon', 'authenticated') then
    if new.id                  is distinct from old.id
       or new.business_id         is distinct from old.business_id
       or new.created_at          is distinct from old.created_at
       or new.privacy_accepted_at is distinct from old.privacy_accepted_at
       or new.privacy_version     is distinct from old.privacy_version
    then
      raise exception 'Ese dato de la tarjeta no se puede modificar.' using errcode = '42501';
    end if;
  end if;
  return new;
end
$$;

create trigger loyalty_cards_guard_trg
  before update on public.loyalty_cards
  for each row execute function public.loyalty_cards_guard();

create or replace function public.app_settings_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end
$$;

create trigger app_settings_touch_trg
  before insert or update on public.app_settings
  for each row execute function public.app_settings_touch();

-- ---------------------------------------------------------------------
-- 4. Row Level Security
-- ---------------------------------------------------------------------
alter table public.profiles      enable row level security;
alter table public.user_roles    enable row level security;
alter table public.app_settings  enable row level security;
alter table public.businesses    enable row level security;
alter table public.card_designs  enable row level security;
alter table public.loyalty_cards enable row level security;
alter table public.point_scans   enable row level security;

-- profiles
create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.has_role(auth.uid(), 'admin'));
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- user_roles: solo lectura. Nadie se asigna roles desde la web.
create policy user_roles_select on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.has_role(auth.uid(), 'admin'));

-- app_settings: lectura pública (son avisos públicos; NO guardes secretos aquí), escritura solo admin
create policy app_settings_select on public.app_settings for select to anon, authenticated
  using (true);
create policy app_settings_insert on public.app_settings for insert to authenticated
  with check (public.has_role(auth.uid(), 'admin'));
create policy app_settings_update on public.app_settings for update to authenticated
  using (public.has_role(auth.uid(), 'admin')) with check (public.has_role(auth.uid(), 'admin'));
create policy app_settings_delete on public.app_settings for delete to authenticated
  using (public.has_role(auth.uid(), 'admin'));

-- businesses
create policy businesses_select on public.businesses for select to authenticated
  using (owner_id = auth.uid() or public.has_role(auth.uid(), 'admin'));
create policy businesses_insert on public.businesses for insert to authenticated
  with check (owner_id = auth.uid());
create policy businesses_update on public.businesses for update to authenticated
  using (owner_id = auth.uid() or public.has_role(auth.uid(), 'admin'))
  with check (owner_id = auth.uid() or public.has_role(auth.uid(), 'admin'));
create policy businesses_delete on public.businesses for delete to authenticated
  using (public.has_role(auth.uid(), 'admin'));

-- card_designs
create policy card_designs_select on public.card_designs for select to authenticated
  using (true);
create policy card_designs_insert on public.card_designs for insert to authenticated
  with check (public.has_role(auth.uid(), 'admin'));
create policy card_designs_delete on public.card_designs for delete to authenticated
  using (public.has_role(auth.uid(), 'admin'));

-- loyalty_cards: datos personales de clientes → solo el negocio dueño y administradores.
-- Los clientes acceden únicamente mediante las funciones RPC de abajo.
create policy loyalty_cards_select on public.loyalty_cards for select to authenticated
  using (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'));
create policy loyalty_cards_update on public.loyalty_cards for update to authenticated
  using (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'))
  with check (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'));
create policy loyalty_cards_delete on public.loyalty_cards for delete to authenticated
  using (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'));

-- point_scans: se insertan solo desde add_loyalty_point()
create policy point_scans_select on public.point_scans for select to authenticated
  using (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'));
create policy point_scans_delete on public.point_scans for delete to authenticated
  using (public.owns_business(business_id) or public.has_role(auth.uid(), 'admin'));

-- ---------------------------------------------------------------------
-- 5. Privilegios mínimos (defensa en profundidad además de RLS)
-- ---------------------------------------------------------------------
revoke all on public.profiles, public.user_roles, public.app_settings, public.businesses,
              public.card_designs, public.loyalty_cards, public.point_scans
  from anon, authenticated;

grant select                          on public.app_settings  to anon;
grant select, insert, update, delete  on public.app_settings  to authenticated;
grant select, insert, update, delete  on public.businesses    to authenticated;
grant select, insert, delete          on public.card_designs  to authenticated;
grant select, update, delete          on public.loyalty_cards to authenticated;
grant select, delete                  on public.point_scans   to authenticated;
grant select, update                  on public.profiles      to authenticated;
grant select                          on public.user_roles    to authenticated;

-- ---------------------------------------------------------------------
-- 6. Funciones públicas (RPC) para clientes sin cuenta
--    El UUID de la tarjeta funciona como llave de acceso (capability).
-- ---------------------------------------------------------------------
create or replace function public.join_business_info_v2(_business_id uuid)
returns table (
  accent_color text, address text, card_template text, commercial_name text, email text,
  id uuid, logo_position text, logo_size text, logo_url text, phone text,
  points_required integer, points_style text, reward_description text, website text
)
language sql stable security definer set search_path = public
as $$
  select b.accent_color, b.address, b.card_template, b.commercial_name, b.email,
         b.id, b.logo_position, b.logo_size, b.logo_url, b.phone,
         b.points_required, b.points_style, b.reward_description, b.website
  from public.businesses b
  where b.id = _business_id and b.status = 'approved' and b.is_active
$$;

create or replace function public.get_loyalty_card_v2(_card_id uuid)
returns table (
  accent_color text, business_id uuid, card_template text, commercial_name text,
  customer_name text, id uuid, last_scan_at timestamptz, logo_position text, logo_size text,
  logo_url text, points integer, points_required integer, points_style text,
  reward_description text, rewards_redeemed integer
)
language sql stable security definer set search_path = public
as $$
  select b.accent_color, b.id, b.card_template, b.commercial_name,
         c.customer_name, c.id, c.last_scan_at, b.logo_position, b.logo_size,
         b.logo_url, c.points, b.points_required, b.points_style,
         b.reward_description, c.rewards_redeemed
  from public.loyalty_cards c
  join public.businesses b on b.id = c.business_id
  where c.id = _card_id and b.status = 'approved' and b.is_active
$$;

create or replace function public.create_loyalty_card_v2(
  _business_id uuid, _name text, _email text, _phone text, _accepted boolean
)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  _b     public.businesses;
  _n     text := btrim(coalesce(_name, ''));
  _e     text := nullif(btrim(coalesce(_email, '')), '');
  _p     text := nullif(btrim(coalesce(_phone, '')), '');
  _id    uuid;
begin
  if _accepted is not true then
    raise exception 'Debes aceptar las condiciones y la privacidad.' using errcode = '22023';
  end if;
  if char_length(_n) not between 2 and 100 then
    raise exception 'Escribe tu nombre (2 a 100 caracteres).' using errcode = '22023';
  end if;
  if _e is null and _p is null then
    raise exception 'Agrega tu correo o teléfono.' using errcode = '22023';
  end if;
  if _e is not null and (char_length(_e) > 255 or _e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') then
    raise exception 'El correo no es válido.' using errcode = '22023';
  end if;
  if _p is not null and (char_length(_p) > 30 or _p !~ '^[0-9+()\-\s.]{6,30}$') then
    raise exception 'El teléfono no es válido.' using errcode = '22023';
  end if;

  select * into _b from public.businesses
   where id = _business_id and status = 'approved' and is_active;
  if not found then
    raise exception 'Esta empresa no está disponible.' using errcode = 'P0002';
  end if;

  -- Freno anti-inundación: máximo 100 tarjetas nuevas por empresa cada 10 minutos.
  if (select count(*) from public.loyalty_cards
       where business_id = _b.id and created_at > now() - interval '10 minutes') >= 100 then
    raise exception 'Demasiados registros en poco tiempo. Intenta en unos minutos.' using errcode = '54000';
  end if;

  insert into public.loyalty_cards
    (business_id, customer_name, customer_email, customer_phone, privacy_accepted_at, privacy_version)
  values (_b.id, _n, _e, _p, now(), '2026-11-03')
  returning id into _id;

  return _id;
end
$$;

-- Suma 1 punto (máximo 1 cada 24 h). Devuelve JSON con el estado:
--   ok | locked | complete | no_card | invalid_business
create or replace function public.add_loyalty_point(_scan_code text, _card_id uuid)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  _b public.businesses;
  _c public.loyalty_cards;
begin
  select * into _b from public.businesses
   where scan_code = _scan_code and status = 'approved' and is_active;
  if not found then
    return jsonb_build_object('status', 'invalid_business');
  end if;

  -- FOR UPDATE evita que dos escaneos simultáneos sumen dos puntos.
  select * into _c from public.loyalty_cards
   where id = _card_id and business_id = _b.id
   for update;
  if not found then
    return jsonb_build_object('status', 'no_card', 'business_id', _b.id);
  end if;

  if _c.points >= _b.points_required then
    return jsonb_build_object('status', 'complete', 'points', _c.points,
      'required', _b.points_required, 'reward_ready', true, 'business_id', _b.id);
  end if;

  if _c.last_scan_at is not null and _c.last_scan_at + interval '24 hours' > now() then
    return jsonb_build_object('status', 'locked', 'next_at', _c.last_scan_at + interval '24 hours',
      'business_id', _b.id);
  end if;

  update public.loyalty_cards
     set points = points + 1, last_scan_at = now()
   where id = _c.id
   returning * into _c;

  insert into public.point_scans (business_id, card_id) values (_b.id, _c.id);

  return jsonb_build_object('status', 'ok', 'points', _c.points, 'required', _b.points_required,
    'reward_ready', _c.points >= _b.points_required, 'business_id', _b.id);
end
$$;

-- Permisos de ejecución: se retira el acceso por defecto (PUBLIC) y se concede solo lo necesario.
revoke execute on function public.has_role(uuid, public.app_role)                 from public, anon;
revoke execute on function public.owns_business(uuid)                             from public, anon;
revoke execute on function public.handle_new_user()                               from public, anon, authenticated;
revoke execute on function public.join_business_info_v2(uuid)                     from public;
revoke execute on function public.get_loyalty_card_v2(uuid)                       from public;
revoke execute on function public.create_loyalty_card_v2(uuid, text, text, text, boolean) from public;
revoke execute on function public.add_loyalty_point(text, uuid)                   from public;

grant execute on function public.has_role(uuid, public.app_role) to authenticated;
grant execute on function public.owns_business(uuid)             to authenticated;
grant execute on function public.join_business_info_v2(uuid)     to anon, authenticated;
grant execute on function public.get_loyalty_card_v2(uuid)       to anon, authenticated;
grant execute on function public.create_loyalty_card_v2(uuid, text, text, text, boolean) to anon, authenticated;
grant execute on function public.add_loyalty_point(text, uuid)   to anon, authenticated;

-- ---------------------------------------------------------------------
-- 7. Storage: logotipos (bucket privado, carpeta = id de la empresa)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('business-logos', 'business-logos', false, 5242880, array['image/png', 'image/jpeg'])
on conflict (id) do update
  set public = false,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/png', 'image/jpeg'];

create policy logos_select on storage.objects for select to authenticated
  using (bucket_id = 'business-logos' and (
    exists (select 1 from public.businesses b
             where b.id::text = (storage.foldername(name))[1] and b.owner_id = auth.uid())
    or public.has_role(auth.uid(), 'admin')));
create policy logos_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'business-logos' and
    exists (select 1 from public.businesses b
             where b.id::text = (storage.foldername(name))[1] and b.owner_id = auth.uid()));
create policy logos_update on storage.objects for update to authenticated
  using (bucket_id = 'business-logos' and
    exists (select 1 from public.businesses b
             where b.id::text = (storage.foldername(name))[1] and b.owner_id = auth.uid()))
  with check (bucket_id = 'business-logos' and
    exists (select 1 from public.businesses b
             where b.id::text = (storage.foldername(name))[1] and b.owner_id = auth.uid()));
create policy logos_delete on storage.objects for delete to authenticated
  using (bucket_id = 'business-logos' and (
    exists (select 1 from public.businesses b
             where b.id::text = (storage.foldername(name))[1] and b.owner_id = auth.uid())
    or public.has_role(auth.uid(), 'admin')));
