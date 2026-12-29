# Cashflow 360 — actualización consolidada

Esta carpeta reemplaza los archivos de la versión anterior en el repositorio GitHub.

## Actualización

1. En GitHub, abrí `Lucasalva16/cashflow`.
2. Subí y reemplazá el contenido de esta carpeta en la raíz del repositorio. Conservá la estructura de carpetas.
3. No subas `.env` ni claves privadas. Las variables de Vercel existentes se mantienen.
4. En Supabase → SQL Editor, ejecutá una sola vez `supabase/production.sql`.
   - Este archivo supone que el esquema inicial `supabase/schema.sql` ya fue ejecutado en este proyecto.
   - No vuelvas a ejecutar `schema.sql` ni `schema-v2.sql` sobre la base existente.
   - Si aparece un error, detenete y compartí el mensaje; no repitas a ciegas.
5. En GitHub, guardá los cambios en `main`. Vercel iniciará el deployment automáticamente.
6. Cuando el deployment termine, probá login, cuentas, ingreso, gasto, transferencia y una compra de prueba con tarjeta.

## Configuración de Vercel

- Framework: Next.js
- Root Directory: `./`
- Build Command: default
- Output Directory: vacío
- Variables requeridas: `NEXT_PUBLIC_SUPABASE_URL` y `NEXT_PUBLIC_SUPABASE_ANON_KEY`.

No agregues `service_role` al frontend ni al repositorio.

## Pruebas locales

```bash
npm install
npm test
npm run build
```

El test de lógica financiera incluido pasa 6/6 casos en el entorno de preparación. El build completo debe confirmarse en Vercel porque en este entorno la instalación de dependencias agotó el tiempo disponible.

## Importante

La aplicación permite cotizaciones manuales; no automatiza la consulta del dólar MEP ni BRL/USD. Los días de cierre de tarjetas deben completarse antes de confiar en las fechas calculadas de las cuotas. El saldo de Deel debe cargarse cuando se conozca.
