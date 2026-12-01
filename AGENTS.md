# Notas de arquitectura

- Web estática (Vite + React + TanStack Router) publicada en GitHub Pages; datos, login y archivos en Supabase.
- Rutas con `basepath = import.meta.env.BASE_URL`; `404.html` devuelve los enlaces directos al inicio y `main.tsx` restaura la ruta.
- Empresas: correo y contraseña con Supabase Auth (PKCE; confirmación y recuperación por enlace a `/auth`). Clientes: sin cuenta, solo RPC.
- Toda la seguridad vive en `supabase/migrations/*.sql` (RLS + funciones RPC). El navegador nunca decide permisos.
- Clientes sin cuenta usan solo RPC: `join_business_info_v2`, `create_loyalty_card_v2`, `get_loyalty_card_v2`, `add_loyalty_point`.
- El UUID de la tarjeta es una llave de acceso: no se publica ni se indexa.
- Logos: URL HTTPS validada o subida privada a `business-logos/<id_empresa>/…`. Diseños: solo URL HTTPS.
- Cambios de esquema: nueva migración (nunca editar la ya aplicada) y correr `supabase/tests/seguridad.sql`.
- Mascotas de clientes generadas en el frontend a partir del ID de tarjeta (sin guardar datos extra).
