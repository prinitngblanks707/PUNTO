# Publicar Punto: GitHub Pages + Supabase

Solo necesitas cuentas gratuitas de **GitHub** y **Supabase**. El acceso es con **correo y contraseña** (sin Google ni Apple); los clientes no necesitan cuenta.

> GitHub Pages gratis prohíbe alojar un negocio en línea o SaaS comercial. Si vendes Punto a empresas, aloja la web en otro servicio (el código funciona igual en Netlify, Cloudflare Pages, etc.).

## 1. Crear el proyecto en Supabase
1. https://supabase.com → **New project**. Guarda la contraseña de la base.
2. **SQL Editor → New query**: pega TODO `supabase/migrations/20261128000000_punto_schema.sql` → **Run**. Debe terminar sin errores.
3. **Project Settings → API**: copia la **Project URL** y la clave **publishable** (o *anon*). **Nunca** uses ni publiques la `service_role`/`secret`.

## 2. Configurar el acceso (Authentication)
1. **Authentication → Providers → Email**: déjalo activado.
   - **Confirm email (recomendado: activado)**: cada empresa confirma su correo. El correo integrado de Supabase tiene un límite muy bajo de envíos por hora; para uso real configura tu propio SMTP en **Authentication → SMTP Settings** (p. ej. Resend, Brevo). Para pruebas rápidas puedes desactivarlo.
   - Subir **Minimum password length** a 8 o más (**Authentication → Sign In / Providers → Password**).
2. Deja desactivados los accesos anónimos y cualquier otro proveedor que no uses.
3. **Authentication → URL Configuration**:
   - *Site URL*: `https://TU_USUARIO.github.io/punto/`
   - *Redirect URLs*: `https://TU_USUARIO.github.io/punto/**` y, para desarrollo, `http://localhost:5173/**`
   (Estas URLs las usan los enlaces de confirmación y de "olvidé mi contraseña".)

## 3. Subir el código a GitHub
1. Crea un repositorio **público** llamado `punto` (sin README).
2. Sube el **contenido** de la carpeta (no el zip), incluida la carpeta oculta `.github`. Con Git:
   ```
   git init -b main && git add . && git commit -m "Punto" 
   git remote add origin https://github.com/TU_USUARIO/punto.git && git push -u origin main
   ```
3. **Settings → Secrets and variables → Actions → Variables → New repository variable**:
   - `VITE_SUPABASE_URL` = Project URL
   - `VITE_SUPABASE_PUBLISHABLE_KEY` = clave publishable
   4. **Settings → Pages → Source: GitHub Actions**. Luego **Actions → Publicar Punto → Run workflow**.
5. Sitio: `https://TU_USUARIO.github.io/punto/`. Si usas otro nombre de repositorio, ajusta las URLs del paso 2.4.

## 4. Crear el primer administrador
1. Abre el sitio, pulsa **Ingresar → Crear una cuenta nueva** con tu correo (confirma el correo si lo pediste).
2. En Supabase **SQL Editor**, edita tu correo en `supabase/seed.sql` y ejecútalo. Recarga: aparece **Administración**.
3. En **Administración → Contacto, costos e información legal** completa los datos del operador (los avisos legales muestran "pendiente" hasta entonces).

## 5. Flujo de uso
Una empresa crea su cuenta → configura su tarjeta (queda **pendiente**) → tú la **apruebas** en Administración → sus QR funcionan. QR 1 abre un formulario para que el cliente cree su tarjeta (nombre y correo o teléfono, sin cuenta); QR 2 suma un punto (máx. 1 cada 24 h por tarjeta).

## Seguridad: qué revisar
- La clave publishable es pública por diseño; lo que protege los datos son las políticas RLS de la migración.
- Probar las reglas (en una base de **pruebas**, nunca producción): `DATABASE_URL=... bun run test:db` — 70 comprobaciones de ataques simulados.
- Supabase → **Advisors → Security** debe mostrar sin alertas críticas.
- `app_settings` es público: no guardes secretos allí.
- Los enlaces de tarjeta (`/tarjeta/ID`) son llaves de acceso: no los publiques.
- El QR de "sumar punto" es visible en el local: quien lo fotografíe podría sumar a distancia 1 punto diario. Si ocurre abuso, cambia el `scan_code` de la empresa desde SQL (admin) y reimprime el QR.
- GitHub Pages no permite cabeceras HTTP; la política CSP va en `index.html`. No se puede evitar que la web sea incrustada en un iframe (clickjacking).

## Problemas comunes
- **Pantalla en blanco / "Faltan VITE_SUPABASE…"**: faltan las variables del paso 3.3; vuelve a ejecutar el workflow.
- **El enlace del correo no inicia sesión**: revisa las URLs del paso 2 (con `/**` final) y que el repositorio se llame igual que en la URL.
- **No llega el correo de confirmación**: límite del correo integrado de Supabase; configura SMTP propio.
- **Empresa sin QR activos**: debe estar *aprobada* en Administración.
- **Enlace directo muestra 404 un instante**: limitación de Pages; el respaldo `404.html` recupera la pantalla.
