# Cashflow 360

Aplicación web personal multi-moneda (ARS, USD y BRL), construida con Next.js 15, Supabase y Vercel.

## Estado de esta entrega

Esta versión agrega autenticación por enlace de correo (Supabase Auth) y persistencia real de movimientos en `public.transactions`. Los movimientos se leen y escriben usando la sesión del usuario; las políticas RLS existentes restringen los registros a `auth.uid() = user_id`.

El resto de los módulos (presupuesto, cuentas, tarjetas, cotizaciones y dashboard agregado) conserva partes de la interfaz inicial y todavía requiere integración CRUD con Supabase. No considerar los indicadores estáticos como cálculos financieros en tiempo real hasta completar esa etapa.

## Variables de entorno

Configurar en Vercel y localmente:

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY` (publishable/anon key pública)

Nunca usar ni exponer `service_role` en el navegador. No subir `.env.local` al repositorio.

## Supabase

Ejecutar `supabase/schema.sql` en el SQL Editor. El esquema crea `accounts`, `categories`, `transactions`, `recurring_items`, `cards`, `card_obligations` y `fx_quotes`, con RLS.

En Supabase Authentication → URL Configuration, agregar la URL de producción de Vercel a **Site URL** y **Redirect URLs**. Habilitar el proveedor Email. El acceso usa un enlace de un solo uso enviado por correo.

## Deploy

Vercel debe detectar Next.js automáticamente. Root Directory: `./`; Build Command y Output Directory sin override.

## Alcance de esta versión

- Login por enlace de correo.
- Cierre de sesión.
- Lectura de los últimos 100 movimientos del usuario.
- Alta persistente de movimientos en su moneda original.
- RLS para aislar datos por usuario.

Pendiente: CRUD de cuentas, categorías, presupuestos y tarjetas; cotizaciones MEP/BRL; carga inicial validada; dashboard con agregaciones reales; transferencias entre cuentas y tratamiento completo de pagos de tarjetas.
