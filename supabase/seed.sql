-- Primer administrador (ejecútalo UNA vez, DESPUÉS de haber iniciado sesión en la web con ese correo).
-- Cambia el correo por el tuyo exacto. El rol admin nunca se concede desde la web.
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users where email = 'TU_CORREO@gmail.com'
on conflict (user_id, role) do nothing;
