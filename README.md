# Punto — tarjetas de lealtad digitales

Web estática (GitHub Pages) + base de datos, login y archivos en **Supabase**.

Guía completa paso a paso: **[GUIA-PUBLICACION.md](GUIA-PUBLICACION.md)**.

Resumen: crear proyecto Supabase → ejecutar `supabase/migrations/*.sql` → activar correo/contraseña → subir a GitHub → definir 2 variables → activar Pages → crear primer admin (`supabase/seed.sql`).

Desarrollo local: `cp .env.example .env.local`, completar valores, `bun install` y `bun run dev`.
Comprobaciones: `bun run typecheck`, `bun run lint`, `bun run test`; seguridad de la base: `bun run test:db` (solo en base de pruebas).
