# Mapeo MITRE ATT&CK v14 y Análisis de Causa Raíz (RCA)

## Mapeo MITRE ATT&CK v14

| ID | Técnica | Manifestación en el Incidente | Control de Mitigación |
|---|---|---|---|
| **T1078.004** | Valid Accounts: Cloud Accounts | Login en consola desde Tor (`185.220.101.22`) usando credenciales comprometidas (`T+00:00`). | MFA obligatorio en consola, bloqueo de nodos Tor/Geo en IAM/WAF, rotación automática de secretos. |
| **T1098** | Account Manipulation | Creación de login profile y adjunción de `AdministratorAccess` a `svc-monitoring` (`T+00:15` - `T+00:22`). | Eliminar permisos `iam:CreateLoginProfile` y `iam:AttachUserPolicy` a usuarios no administrativos; SCPs restrictivas. |
| **T1530** | Data from Cloud Storage | Descarga masiva de 387 objetos (45.7 GB) desde `fleetpay-prod-drivers` (`T+00:35`) y descifrado con KMS (`T+00:58`). | Bucket policies con condición `aws:SourceVpce`, S3 Object Lambda/rate alerts y KMS key policies acotadas por rol. |
| **T1041** | Exfiltration Over C2 Channel | Transferencia saliente de ~49 GB hacia `185.220.101.22:443` desde `10.0.2.45` (`T+01:10`). | Egress filtering estricto (NAT/Firewall con allowlist de dominios) y VPC Flow Logs con detección de anomalías. |
| **T1562.008** | Impair Defenses: Disable Cloud Logs | Intento de ejecutar `cloudtrail:DeleteTrail` (`T+01:45`), bloqueado por SCP. | Mantener SCPs preventivas en AWS Organizations + alertas críticas inmediatas ante intentos denegados. |
| **T1048.003** | Exfiltration Over Alternative Protocol | Canal secundario de exfiltración DNS detectado por GuardDuty en `i-0abc1234def56789` (`T+01:50`). | Resolver DNS interno (Route 53 Resolver DNS Firewall) bloqueando dominios no autorizados y túneles DNS. |

## Análisis de Causa Raíz (RCA)
* **Vector Inicial (Hipótesis justificada):** Exposición de credenciales IAM (reportadas 48 horas antes por threat intelligence, probablemente filtradas en un repositorio o entorno de desarrollo sin rotación) sin MFA habilitado, permitiendo acceso inicial desde la red Tor (`185.220.101.22`).
* **Attack Path Completo:** Acceso inicial (`T+00:00`) → Persistencia y escalación de privilegios sobre `svc-monitoring` (`T+00:15`–`T+00:22`) → Enumeración, descarga masiva de S3 `fleetpay-prod-drivers` y descifrado vía KMS (`T+00:35`–`T+00:58`) → Exfiltración por HTTPS (`T+01:10`) → Despliegue de contenedor `attacker/exfil:latest` en ECS (`T+01:40`) → Intento fallido de borrar CloudTrail (`T+01:45`) → Exfiltración residual por DNS (`T+01:50`).
* **Por qué fallaron los controles existentes:**
  1. **Preventivos:** Ausencia de MFA y de políticas de mínimo privilegio permitieron escalar `svc-monitoring` a `AdministratorAccess`; falta de restricción de egreso permitió enviar 49 GB a una IP externa.
  2. **Detectivos:** Aunque GuardDuty y CloudTrail registraron los eventos desde `T+00:00`, no existía respuesta automatizada (SOAR) ni correlación en tiempo real, otorgando una ventana de 2 horas al atacante. El único control preventivo efectivo fue la **SCP** que bloqueó `DeleteTrail`.

