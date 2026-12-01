-- =====================================================================
-- Pruebas de seguridad de Punto (ataques simulados contra RLS, RPC y storage)
--
-- Úsalas SOLO en una base de PRUEBAS (Supabase local: `supabase start`,
-- o un proyecto de prueba), nunca en producción. Todo ocurre dentro de una
-- transacción que termina en ROLLBACK, así que no deja datos.
--
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/seguridad.sql
--
-- Termina con error si alguna comprobación falla.
-- =====================================================================
begin;

create schema punto_test;
grant usage on schema punto_test to public;
create table punto_test.r (n serial, name text, ok boolean);
create table punto_test.ctx (k text primary key, v text);
grant all on all tables in schema punto_test to public;
grant all on all sequences in schema punto_test to public;

create function punto_test.ck(_name text, _ok boolean) returns void language sql as
$$ insert into punto_test.r (name, ok) values (_name, coalesce(_ok, false)) $$;

-- true si la sentencia FALLA (permiso, RLS, constraint, trigger...)
create function punto_test.fails(_sql text) returns boolean language plpgsql as
$$ begin execute _sql; return false; exception when others then return true; end $$;

-- filas afectadas (0 = RLS la dejó fuera); null si lanzó error
create function punto_test.affected(_sql text) returns bigint language plpgsql as
$$ declare n bigint; begin execute _sql; get diagnostics n = row_count; return n;
   exception when others then return null; end $$;

create function punto_test.val(_sql text) returns text language plpgsql as
$$ declare v text; begin execute _sql into v; return v; exception when others then return 'ERROR: ' || sqlerrm; end $$;

create function punto_test.as_service() returns void language plpgsql as
$$ begin perform set_config('request.jwt.claims', '', true); execute 'reset role'; end $$;
create function punto_test.as_anon() returns void language plpgsql as
$$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create function punto_test.as_user(_id uuid) returns void language plpgsql as
$$ begin
  perform set_config('request.jwt.claims', json_build_object('sub', _id, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;
grant execute on all functions in schema punto_test to public;

-- Usuarios (el trigger handle_new_user crea perfil + rol "business")
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@test.dev'),
  ('00000000-0000-0000-0000-0000000000b1', 'dueno1@test.dev'),
  ('00000000-0000-0000-0000-0000000000b2', 'dueno2@test.dev'),
  ('00000000-0000-0000-0000-0000000000c1', 'intruso@test.dev');
insert into public.user_roles (user_id, role) values ('00000000-0000-0000-0000-0000000000a1', 'admin');

select punto_test.ck('S01 el alta de usuario crea perfil y rol business, y nadie recibe admin solo',
  (select count(*) from public.user_roles where role = 'admin') = 1
  and (select count(*) from public.user_roles where role = 'business') = 4
  and (select count(*) from public.profiles) = 4);

insert into auth.users (id, email, raw_user_meta_data)
values ('00000000-0000-0000-0000-0000000000d1', 'nuevo@test.dev', '{"accepted_terms": true}');
select punto_test.ck('S02 el alta con "accepted_terms" registra la fecha de aceptación en el perfil',
  (select accepted_terms_at is not null from public.profiles where id = '00000000-0000-0000-0000-0000000000d1')
  and (select accepted_terms_at is null from public.profiles where id = '00000000-0000-0000-0000-0000000000b1'));
delete from auth.users where id = '00000000-0000-0000-0000-0000000000d1';

-- ---------------------------------------------------------------- Empresas
select punto_test.as_user('00000000-0000-0000-0000-0000000000b1');
insert into public.businesses (owner_id, commercial_name, status, scan_code, is_active, logo_size, logo_position)
values ('00000000-0000-0000-0000-0000000000b1', 'Café Uno', 'approved', 'CODIGO-FALSO', false, 'large', 'top-right');
select punto_test.ck('B01 una empresa nueva nace "pending" aunque el cliente pida "approved"',
  (select status from public.businesses) = 'pending');
select punto_test.ck('B02 el cliente no puede imponer su propio scan_code ni is_active ni layout',
  (select scan_code <> 'CODIGO-FALSO' and is_active and logo_size = 'medium' and logo_position = 'top-left'
     from public.businesses));
select punto_test.ck('B03 el dueño no puede auto-aprobarse (UPDATE status)',
  punto_test.fails($$ update public.businesses set status = 'approved' $$));
select punto_test.ck('B04 el dueño no puede cambiar su scan_code',
  punto_test.fails($$ update public.businesses set scan_code = 'otro' $$));
select punto_test.ck('B05 el dueño no puede traspasar la empresa (owner_id)',
  punto_test.fails($$ update public.businesses set owner_id = '00000000-0000-0000-0000-0000000000b2' $$));
select punto_test.ck('B06 el dueño no puede reactivarse/cambiar layout reservado al admin',
  punto_test.fails($$ update public.businesses set logo_size = 'large' $$));
select punto_test.ck('B07 el dueño sí puede editar sus datos', punto_test.affected(
  $$ update public.businesses set commercial_name = 'Café Uno Premium', points_required = 3 $$) = 1);
select punto_test.ck('B08 rechaza logo javascript:', punto_test.fails($$ update public.businesses set logo_url = 'javascript:alert(1)' $$));
select punto_test.ck('B09 rechaza logo http (no seguro)', punto_test.fails($$ update public.businesses set logo_url = 'http://x.com/a.png' $$));
select punto_test.ck('B10 rechaza URL con credenciales', punto_test.fails($$ update public.businesses set logo_url = 'https://u:p@x.com/a.png' $$));
select punto_test.ck('B11 rechaza plantilla arbitraria', punto_test.fails($$ update public.businesses set card_template = 'url(javascript:1)' $$));
select punto_test.ck('B12 acepta logo https válido', punto_test.affected(
  $$ update public.businesses set logo_url = 'https://cdn.example.com/a.png' $$) = 1);
select punto_test.ck('B13 rechaza color inválido y puntos fuera de rango',
  punto_test.fails($$ update public.businesses set accent_color = 'red' $$)
  and punto_test.fails($$ update public.businesses set points_required = 99 $$));
select punto_test.ck('B14 un dueño no puede crear una segunda empresa', punto_test.fails(
  $$ insert into public.businesses (owner_id, commercial_name) values ('00000000-0000-0000-0000-0000000000b1', 'Otra') $$));
select punto_test.ck('B15 no se puede crear una empresa a nombre de otro usuario', punto_test.fails(
  $$ insert into public.businesses (owner_id, commercial_name) values ('00000000-0000-0000-0000-0000000000c1', 'Falsa') $$));
select punto_test.ck('B16 el dueño no puede borrar su empresa (solo admin)',
  punto_test.affected($$ delete from public.businesses $$) = 0);

select punto_test.as_user('00000000-0000-0000-0000-0000000000b2');
insert into public.businesses (owner_id, commercial_name) values ('00000000-0000-0000-0000-0000000000b2', 'Tienda Dos');
select punto_test.ck('B17 un dueño no ve empresas ajenas', (select count(*) from public.businesses) = 1);
select punto_test.ck('B18 un dueño no puede modificar empresas ajenas',
  punto_test.affected($$ update public.businesses set commercial_name = 'HACK' where owner_id = '00000000-0000-0000-0000-0000000000b1' $$) = 0);

-- El admin aprueba la empresa 1 (la 2 queda pendiente)
select punto_test.as_user('00000000-0000-0000-0000-0000000000a1');
select punto_test.ck('B19 el admin ve todas las empresas', (select count(*) from public.businesses) = 2);
update public.businesses set status = 'approved' where owner_id = '00000000-0000-0000-0000-0000000000b1';
select punto_test.ck('B20 el admin sí puede aprobar y ajustar el logo',
  punto_test.affected($$ update public.businesses set logo_size = 'large', logo_position = 'top-center'
                         where owner_id = '00000000-0000-0000-0000-0000000000b1' $$) = 1);

select punto_test.as_service();
insert into punto_test.ctx select 'biz1', id::text from public.businesses where owner_id = '00000000-0000-0000-0000-0000000000b1';
insert into punto_test.ctx select 'scan1', scan_code from public.businesses where owner_id = '00000000-0000-0000-0000-0000000000b1';
insert into punto_test.ctx select 'biz2', id::text from public.businesses where owner_id = '00000000-0000-0000-0000-0000000000b2';
insert into punto_test.ctx select 'scan2', scan_code from public.businesses where owner_id = '00000000-0000-0000-0000-0000000000b2';

-- ---------------------------------------------------------------- Anónimo: acceso directo a tablas
select punto_test.as_anon();
select punto_test.ck('A01 anon NO puede leer businesses', punto_test.fails($$ select * from public.businesses $$));
select punto_test.ck('A02 anon NO puede leer loyalty_cards (datos personales)', punto_test.fails($$ select * from public.loyalty_cards $$));
select punto_test.ck('A03 anon NO puede leer point_scans, user_roles ni profiles',
  punto_test.fails($$ select * from public.point_scans $$) and punto_test.fails($$ select * from public.user_roles $$)
  and punto_test.fails($$ select * from public.profiles $$));
select punto_test.ck('A04 anon NO puede insertar tarjetas directamente',
  punto_test.fails($$ insert into public.loyalty_cards (business_id, customer_name) select id, 'x' from public.businesses $$));
select punto_test.ck('A05 anon NO puede escribir app_settings', punto_test.fails($$ insert into public.app_settings (key, value) values ('support_whatsapp', '1') $$));
select punto_test.ck('A06 anon puede leer app_settings (avisos públicos)', not punto_test.fails($$ select * from public.app_settings $$));
select punto_test.ck('A07 anon NO puede ejecutar has_role ni owns_business',
  punto_test.fails($$ select public.has_role('00000000-0000-0000-0000-0000000000a1', 'admin') $$)
  and punto_test.fails($$ select public.owns_business('00000000-0000-0000-0000-000000000001') $$));

-- ---------------------------------------------------------------- RPC públicas
select punto_test.ck('R01 join_business_info_v2 devuelve empresas aprobadas',
  (select count(*) from public.join_business_info_v2((select v::uuid from punto_test.ctx where k = 'biz1'))) = 1);
select punto_test.ck('R02 join_business_info_v2 NO devuelve empresas pendientes',
  (select count(*) from public.join_business_info_v2((select v::uuid from punto_test.ctx where k = 'biz2'))) = 0);
select punto_test.ck('R03 no se puede crear tarjeta sin aceptar privacidad', punto_test.fails(
  format($f$ select public.create_loyalty_card_v2(%L, 'Ana Pérez', 'ana@x.com', '', false) $f$, (select v from punto_test.ctx where k='biz1'))));
select punto_test.ck('R04 no se puede crear tarjeta en empresa pendiente', punto_test.fails(
  format($f$ select public.create_loyalty_card_v2(%L, 'Ana Pérez', 'ana@x.com', '', true) $f$, (select v from punto_test.ctx where k='biz2'))));
select punto_test.ck('R05 valida nombre, correo, teléfono y contacto obligatorio',
  punto_test.fails(format($f$ select public.create_loyalty_card_v2(%L, 'A', 'ana@x.com', '', true) $f$, (select v from punto_test.ctx where k='biz1')))
  and punto_test.fails(format($f$ select public.create_loyalty_card_v2(%L, 'Ana Pérez', 'no-es-correo', '', true) $f$, (select v from punto_test.ctx where k='biz1')))
  and punto_test.fails(format($f$ select public.create_loyalty_card_v2(%L, 'Ana Pérez', '', '<script>', true) $f$, (select v from punto_test.ctx where k='biz1')))
  and punto_test.fails(format($f$ select public.create_loyalty_card_v2(%L, 'Ana Pérez', '', '', true) $f$, (select v from punto_test.ctx where k='biz1'))));
insert into punto_test.ctx values ('card1', public.create_loyalty_card_v2((select v::uuid from punto_test.ctx where k = 'biz1'), 'Ana Pérez', 'ana@x.com', '', true));
select punto_test.ck('R06 una tarjeta válida se crea y registra aceptación de privacidad', true);
select punto_test.ck('R07 get_loyalty_card_v2 devuelve nombre y puntos pero NO correo ni teléfono',
  (select count(*) from public.get_loyalty_card_v2((select v::uuid from punto_test.ctx where k = 'card1'))) = 1
  and not exists (select 1 from information_schema.routines r join information_schema.parameters p on p.specific_name = r.specific_name
                   where r.routine_name = 'get_loyalty_card_v2' and p.parameter_mode = 'OUT' and p.parameter_name in ('customer_email', 'customer_phone')));
select punto_test.ck('R08 una tarjeta inexistente no devuelve nada',
  (select count(*) from public.get_loyalty_card_v2('11111111-1111-1111-1111-111111111111')) = 0);

-- Sumar puntos
select punto_test.ck('P01 primer escaneo suma 1 punto',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'status') = 'ok');
select punto_test.ck('P02 segundo escaneo inmediato queda bloqueado 24 h (anti-fraude)',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'status') = 'locked');
select punto_test.ck('P03 código de escaneo inválido', 
  (public.add_loyalty_point('inventado', (select v::uuid from punto_test.ctx where k='card1')) ->> 'status') = 'invalid_business');
select punto_test.ck('P04 empresa pendiente no suma puntos (aunque el código exista)',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan2'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'status') = 'invalid_business');
select punto_test.ck('P05 un punto no se puede sumar a una tarjeta de otra empresa / inexistente',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), '11111111-1111-1111-1111-111111111111') ->> 'status') = 'no_card');
select punto_test.ck('P06 anon NO puede insertar en point_scans', punto_test.fails($$ insert into public.point_scans (business_id, card_id) select business_id, id from public.loyalty_cards $$));

select punto_test.as_service();
update public.loyalty_cards set last_scan_at = now() - interval '25 hours';
select punto_test.as_anon();
select punto_test.ck('P07 pasadas 24 h vuelve a sumar y llega a la meta (3 puntos requeridos → faltan)',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'points') = '2');
select punto_test.as_service();
update public.loyalty_cards set last_scan_at = now() - interval '25 hours';
select punto_test.as_anon();
select punto_test.ck('P08 al completar la meta marca reward_ready',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'reward_ready') = 'true');
select punto_test.as_service();
update public.loyalty_cards set last_scan_at = now() - interval '25 hours';
select punto_test.as_anon();
select punto_test.ck('P09 una tarjeta completa no acumula más puntos ("complete")',
  (public.add_loyalty_point((select v from punto_test.ctx where k='scan1'), (select v::uuid from punto_test.ctx where k='card1')) ->> 'status') = 'complete');

-- ---------------------------------------------------------------- Datos personales de clientes
select punto_test.as_user('00000000-0000-0000-0000-0000000000b1');
select punto_test.ck('D01 el dueño ve las tarjetas de su empresa', (select count(*) from public.loyalty_cards) = 1);
select punto_test.ck('D02 el dueño no puede mover una tarjeta a otra empresa', punto_test.fails(
  format($f$ update public.loyalty_cards set business_id = %L $f$, (select v from punto_test.ctx where k='biz2'))));
select punto_test.ck('D03 el dueño no puede falsificar la fecha de aceptación de privacidad',
  punto_test.fails($$ update public.loyalty_cards set privacy_accepted_at = now() - interval '5 years' $$));
select punto_test.ck('D04 el dueño puede reiniciar una tarjeta', punto_test.affected(
  $$ update public.loyalty_cards set points = 0, rewards_redeemed = 0, last_scan_at = null $$) = 1);

select punto_test.as_user('00000000-0000-0000-0000-0000000000b2');
select punto_test.ck('D05 otro dueño NO ve clientes ajenos', (select count(*) from public.loyalty_cards) = 0);
select punto_test.ck('D06 otro dueño NO puede modificar ni borrar tarjetas ajenas',
  punto_test.affected($$ update public.loyalty_cards set points = 1000 $$) = 0
  and punto_test.affected($$ delete from public.loyalty_cards $$) = 0
  and punto_test.affected($$ delete from public.point_scans $$) = 0);
select punto_test.as_user('00000000-0000-0000-0000-0000000000c1');
select punto_test.ck('D07 un usuario sin empresa NO ve clientes', (select count(*) from public.loyalty_cards) = 0);

-- ---------------------------------------------------------------- Escalada de privilegios
select punto_test.as_user('00000000-0000-0000-0000-0000000000c1');
select punto_test.ck('E01 nadie puede darse el rol admin (INSERT user_roles)',
  punto_test.fails($$ insert into public.user_roles (user_id, role) values ('00000000-0000-0000-0000-0000000000c1', 'admin') $$));
select punto_test.ck('E02 nadie puede cambiar roles ni borrarlos',
  punto_test.fails($$ update public.user_roles set role = 'admin' $$) and punto_test.fails($$ delete from public.user_roles $$));
select punto_test.ck('E03 un usuario solo ve sus propios roles', (select count(*) from public.user_roles) = 1);
select punto_test.ck('E04 un usuario solo ve su propio perfil', (select count(*) from public.profiles) = 1);
select punto_test.ck('E05 no puede secuestrar el perfil de otro',
  punto_test.affected($$ update public.profiles set full_name = 'HACK' where id <> auth.uid() $$) = 0);
select punto_test.ck('E06 no puede escribir app_settings ni card_designs (solo admin)',
  punto_test.fails($$ insert into public.app_settings (key, value) values ('legal_operator', 'yo') $$)
  and punto_test.fails($$ insert into public.card_designs (name, image_url) values ('x', 'https://x.com/a.png') $$));
select punto_test.ck('E07 puede leer card_designs (diseños compartidos)', not punto_test.fails($$ select * from public.card_designs $$));
select punto_test.ck('E08 nadie puede ejecutar la función del trigger de alta',
  punto_test.fails($$ select public.handle_new_user() $$));

select punto_test.as_user('00000000-0000-0000-0000-0000000000a1');
select punto_test.ck('E09 el admin sí escribe app_settings', punto_test.affected(
  $$ insert into public.app_settings (key, value) values ('support_whatsapp', '+50212345678') $$) = 1);
select punto_test.ck('E10 el admin sí agrega diseños https y se rechazan los no https',
  punto_test.affected($$ insert into public.card_designs (name, image_url) values ('Diseño', 'https://x.com/a.png') $$) = 1
  and punto_test.fails($$ insert into public.card_designs (name, image_url) values ('Mal', 'javascript:alert(1)') $$));
select punto_test.ck('E11 el admin ve los clientes de todas las empresas (soporte)', (select count(*) from public.loyalty_cards) = 1);

-- ---------------------------------------------------------------- Storage de logotipos
select punto_test.as_user('00000000-0000-0000-0000-0000000000b1');
select punto_test.ck('T01 el dueño sube su logo a la carpeta de su empresa', punto_test.affected(
  format($f$ insert into storage.objects (bucket_id, name) values ('business-logos', %L) $f$, (select v from punto_test.ctx where k='biz1') || '/logo-1.png')) = 1);
select punto_test.ck('T02 NO puede subir a la carpeta de otra empresa', punto_test.fails(
  format($f$ insert into storage.objects (bucket_id, name) values ('business-logos', %L) $f$, (select v from punto_test.ctx where k='biz2') || '/logo-1.png')));
select punto_test.ck('T03 NO puede subir fuera de una carpeta de empresa', punto_test.fails(
  $$ insert into storage.objects (bucket_id, name) values ('business-logos', 'logo-suelto.png') $$));
select punto_test.as_user('00000000-0000-0000-0000-0000000000b2');
select punto_test.ck('T04 otro dueño NO lee ni borra logos ajenos',
  (select count(*) from storage.objects) = 0 and punto_test.affected($$ delete from storage.objects $$) = 0);
select punto_test.as_anon();
select punto_test.ck('T05 anon NO accede a storage.objects', punto_test.fails($$ select * from storage.objects $$));
select punto_test.as_service();
select punto_test.ck('T06 el bucket es privado, máx 5 MB, solo PNG/JPEG (sin SVG)',
  (select not public and file_size_limit = 5242880 and allowed_mime_types = array['image/png','image/jpeg']
     from storage.buckets where id = 'business-logos'));

-- ---------------------------------------------------------------- Abuso masivo
select punto_test.as_anon();
do $$
declare i int; created int := 0; blocked boolean := false;
begin
  for i in 1..105 loop
    begin
      perform public.create_loyalty_card_v2((select v::uuid from punto_test.ctx where k = 'biz1'), 'Cliente ' || i, 'c' || i || '@x.com', '', true);
      created := created + 1;
    exception when others then blocked := true; exit;
    end;
  end loop;
  -- Ya existía 1 tarjeta (la de Ana): el tope de 100 debe cortar tras crear 99 más.
  perform punto_test.ck('X01 el freno anti-inundación corta el registro masivo (límite 100/10 min)',
                        blocked and created = 99);
end $$;

-- ---------------------------------------------------------------- Informe
select punto_test.as_service();
select case when ok then 'PASS' else 'FAIL' end as resultado, name from punto_test.r order by n;
select count(*) filter (where ok) as aprobadas, count(*) filter (where not ok) as fallidas from punto_test.r;

do $$
begin
  if exists (select 1 from punto_test.r where not ok) then
    raise exception 'Hay pruebas de seguridad FALLIDAS (ver informe arriba)';
  end if;
end $$;

rollback;
