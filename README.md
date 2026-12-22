# Cashflow 360

Aplicación web personal multi-moneda (ARS, USD y BRL), preparada para Next.js, Vercel y Supabase.

## Estado de esta entrega

Esta es la **primera base funcional de interfaz (MVP visual)**. Incluye navegación, paneles de resumen, presupuesto, cuentas, tarjetas y alta local de movimientos. Los movimientos creados desde la interfaz de vista previa viven temporalmente en memoria del navegador. La persistencia multi-dispositivo, autenticación, cotizaciones automáticas y carga inicial definitiva se habilitan en la siguiente integración con Supabase.

## Requisitos

- Node.js 20.9 o superior
- Proyecto Supabase
- Cuenta Vercel

## Ejecutar localmente

```bash
npm install
cp .env.example .env.local
npm run dev
```

Completar `.env.local` con la URL del proyecto y la publishable key de Supabase. No incluir nunca una `service_role` key en el frontend ni subir `.env.local` a Git.

## Preparar Supabase

1. Abrir el proyecto Supabase `Cashflow`.
2. Ir a SQL Editor.
3. Ejecutar `supabase/schema.sql`.
4. Configurar Authentication (email/password o magic link).

El esquema incluye cuentas, categorías, movimientos, reglas recurrentes, tarjetas, obligaciones de tarjeta y cotizaciones FX históricas, con Row Level Security por usuario.

## Despliegue en Vercel

1. Subir este proyecto a un repositorio privado de GitHub.
2. Importar el repositorio desde Vercel.
3. Configurar `NEXT_PUBLIC_SUPABASE_URL` y `NEXT_PUBLIC_SUPABASE_ANON_KEY` como variables de entorno.
4. Deploy.

## Reglas contables acordadas

- Registrar cada movimiento en su moneda original.
- Las transferencias entre cuentas propias no son ingresos ni gastos consolidados.
- Los pagos de tarjeta son salidas de caja; no duplicar consumos ya registrados como gastos.
- Guardar cotizaciones por fecha y fuente; no recalcular el histórico con el FX actual.
- Patrimonio financiero inicial: 22/12/2026.
- ARS/USD: referencia dólar MEP. BRL/USD: cotización automática por definir. Ambas con override manual.

## Datos financieros iniciales a incorporar

### Saldos al 22/12/2026
- Santander Argentina ARS: 1.076.361,21
- Santander Argentina USD: 180,40
- Efectivo Argentina USD: 1.600
- Banco Brasil BRL: 26.160
- XP inversiones BRL: 5.000
- Estados Unidos USD: 0

### Ingresos recurrentes
- Fligoo: USD 3.000/mes (neto recibido en Deel, sujeto a posibles cargos de retiro aún no definidos).
- Consultoría Trazar: ARS 1.200.000/mes.
- Alquiler recibido: ARS 350.000/mes.

### Gastos recurrentes Argentina
- Alquiler: ARS 632.326/mes, ajuste ICL cada cuatro meses; próximo abril 2027.
- Expensas: ARS 280.000 hasta marzo 2027; ARS 230.000 desde abril.
- Cochera: ARS 170.000/mes.
- Servicios: ARS 35.000/mes.
- Internet: ARS 20.000/mes.
- Cuota auto: ARS 400.000/mes.
- Seguro auto: ARS 125.000/mes.
- Combustible: ARS 160.000/mes.
- Patente: pendiente de liquidación.
- Obra social/prepaga: ARS 250.000/mes.
- Monotributo: ARS 130.000/mes.
- Contador Argentina: ARS 100.000/mes.
- Supermercado total: ARS 400.000/mes.
- Celular: ARS 19.000/mes.
- Gimnasio: ARS 45.000/mes.
- Meli+: ARS 23.000/mes.
- Patín: ARS 35.000/mes desde febrero.
- Salidas: ARS 100.000/mes (dos salidas de ARS 50.000).

### Compromisos Brasil
- Contador empresa: BRL 450 en enero y febrero; cierre previsto en febrero.
- Domicilio fiscal: BRL 49/mes hasta cierre (Nubank).
- Itaú LATAM Pass, vencimiento día 9: enero 6.887,41; febrero 915,88; marzo 617,97; abril 317,37; mayo 317,37; junio 317,37; julio 157.
- Santander Brasil, vencimiento día 16: enero cargo 44,38; Amazon Prime BRL 13,90/mes (posible migración a Argentina desde marzo); Google One BRL 14,99/mes; ChatGPT PIX BRL 41,39/mes.
- Nubank vencimiento día 12.
- Visa Argentina vencimiento día 8: ARS 35.000 en enero y febrero.
- AMEX Argentina vencimiento día 11: obra social y cuota del auto (ya incluidas en gastos recurrentes; no duplicar).
- Tarjetas brasileñas adicionales: pendientes de relevar.

### Extraordinarios
- Patentamiento: ARS 4.000.000 en enero 2027, cargado en tarjeta en un pago. Registrar obligación y pago sin duplicar el gasto.
- NeuroSaber: BRL 11.500 en diciembre 2026.
- Proyecto puntual: BRL 1.500 en enero 2027.

## Pendientes funcionales

- Integrar autenticación y CRUD persistente con Supabase.
- Crear asistente de carga inicial de cuentas, movimientos y recurrencias.
- Conectar proveedor FX MEP y BRL/USD, guardar cotizaciones históricas y habilitar overrides.
- Implementar proyección mensual y tratamiento de ajustes de alquiler ICL.
- Incorporar extractos y cuotas futuras de tarjetas aún no relevadas.
- Revisar y corregir fechas/valores de resúmenes antes de cerrar la carga inicial.
