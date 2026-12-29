# Cashflow 360 — actualización completa

## Qué contiene
- Aplicación Next.js y configuración del proyecto.
- Cliente Supabase.
- SQL consolidado en `supabase/production.sql`.
- Pruebas de lógica financiera.
- Corrección de `saveRecurring`: solicita el ID de la regla insertada (`select('id').single()`), valida que exista y genera las 12 ocurrencias en bloque. Esto corrige tanto el error TypeScript `Property 'id' does not exist on type 'never'` como el problema funcional de que Supabase no devuelve filas de un `insert()` sin `select()`.

## Actualizar GitHub
1. Descomprimir el ZIP.
2. Subir TODO el contenido de esta carpeta a la raíz del repositorio `cashflow`, reemplazando los archivos existentes.
3. No subir `.env` ni claves privadas.
4. Hacer commit en `main`. Vercel iniciará el deploy.

## Supabase
`supabase/production.sql` es la migración consolidada para la base inicial. Si ya ejecutaste correctamente el SQL consolidado de la entrega anterior, NO hace falta ejecutarlo otra vez para esta corrección: el cambio de esta entrega es de código. Si todavía no lo ejecutaste, hacé un backup y ejecutalo una sola vez desde SQL Editor.

## Validación local
- `npm test`: 6/6 pruebas aprobadas.
- Sintaxis TSX/TS: sin diagnósticos de sintaxis.
- El build de Next.js debe terminar de verificarse en Vercel; no se declara exitoso hasta que Vercel lo confirme.

## Variables de entorno en Vercel
- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY`
Usar la publishable/anon key. Nunca colocar `service_role` en el frontend.
