# Resumen Ejecutivo para Dirección General (CEO) — Incidente de Seguridad

**Fecha:** 28 de diciembre de 2026 | **Estado:** Contenido en ejecución (T+02:00)

## ¿Qué ocurrió?
A las 00:00 UTC se detectó un acceso no autorizado a nuestra plataforma en la nube mediante una credencial interna que había sido comprometida externamente. El atacante utilizó una cuenta de servicio técnica para obtener permisos elevados y extraer información almacenada en nuestros servidores de producción durante aproximadamente dos horas, antes de que nuestro equipo activara el protocolo de aislamiento. Nuestros controles estructurales impidieron que el atacante borrara las bitácoras de auditoría.

## ¿Qué datos estuvieron expuestos?
Se registró la extracción de **45.7 GB** de información del repositorio `fleetpay-prod-drivers`, asociado a operaciones de flota y registros de conductores (datos personales sujetos a protección bajo la **Ley 1581 de 2012**).

## Impacto Regulatorio (Ley 1581 de 2012 — Colombia)
Al tratarse de un incidente de seguridad que compromete datos personales de titulares (conductores/clientes), la normativa colombiana exige:
1. **Reportar el incidente ante la Superintendencia de Industria y Comercio (SIC)** a través del Registro Nacional de Bases de Datos (RNBD) dentro de los **15 días hábiles** siguientes al momento en que se detecta el incidente.
2. Documentar internamente la trazabilidad del evento, las medidas de contención adoptadas y evaluar, junto con el área Jurídica y el Oficial de Protección de Datos, la comunicación preventiva a los titulares afectados.

## 3 Acciones Inmediatas Ejecutadas
1. **Bloqueo total de accesos comprometidos:** Se revocaron las llaves y sesiones activas de la cuenta afectada y se aisló de la red el servidor involucrado.
2. **Preservación de evidencia digital:** Se aseguraron copias forenses íntegras e inmutables para respaldar la investigación técnica y el reporte regulatorio ante la SIC.
3. **Cierre de canales de salida:** Se detuvieron los procesos no autorizados en producción y se bloquearon las direcciones externas utilizadas en la extracción de datos.

---

## Plan de Remediación Post-Incidente

| Prioridad | Acción de Remediación | Esfuerzo Estimado | Área Responsable |
|---|---|---|---|
| **P1 (Inmediato: 24-48h)** | Rotación total de credenciales IAM/RDS/API, MFA obligatorio en 100% de cuentas y bloqueo de tráfico saliente no autorizado (Egress Firewall). | 2 días | Ciberseguridad / Cloud Ops |
| **P1 (Inmediato: <15 días hábiles)** | Radicación oficial del incidente ante la SIC (RNBD) y cierre del informe forense completo. | 5 días | Legal / DPO / Ciberseguridad |
| **P2 (Corto plazo: 2 semanas)** | Eliminación de usuarios IAM estáticos (migración a SSO/OIDC), restricción de buckets S3 por VPC Endpoint y reglas Sigma en SIEM. | 2 semanas | Arquitectura Cloud / SecOps |
| **P3 (Mediano plazo: 1 mes)** | Automatización SOAR (aislamiento automático ante alertas GuardDuty HIGH/CRITICAL) y simulacro Tabletop con gerencia. | 4 semanas | Ciberseguridad / Ingeniería |

