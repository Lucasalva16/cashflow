# Cashflow 360 — funcionalidades

- Login con email y contraseña mediante Supabase Auth.
- Cuentas en ARS, USD y BRL, con saldos derivados de saldo inicial más ledger.
- Ingresos, gastos, transferencias entre cuentas y transferencias entre monedas.
- Compras con tarjeta y generación de cuotas.
- Pago parcial o total de resúmenes, sin duplicar el gasto original.
- Deudas y cuentas por cobrar, con liquidaciones parciales o totales.
- Recurrencias con ocurrencias previstas que solo afectan saldos al confirmarse.
- Cotizaciones manuales con fecha y fuente.

Limitaciones conocidas: cotizaciones no automatizadas; días de cierre de tarjetas pendientes de configurar; reglas recurrentes especiales (por ejemplo cambios futuros de importes) requieren carga/configuración explícita; saldo de Deel pendiente de informar.
