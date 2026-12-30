# Reporte de IOCs y Threat Intelligence — Incidente FleetSec

## 1. Inventario de Indicadores de Compromiso (IOCs)
* **IP Atacante:** `185.220.101.22` (Puerto destino exfiltración: `443/TCP`, origen interno: `10.0.2.45:39201`).
* **Identidad IAM Comprometida / Abusada:** `svc-monitoring` (usuario de servicio con perfil de consola creado y política `AdministratorAccess` adjuntada).
* **Imagen Docker Maliciosa:** `docker.io/attacker/exfil:latest` (desplegada vía `ecs:RegisterTaskDefinition`).
* **Instancia EC2 Comprometida:** `i-0abc1234def56789` (alerta GuardDuty `Trojan:EC2/DNSDataExfiltration`).
* **Recurso S3 Objetivo:** Bucket `fleetpay-prod-drivers` y clave KMS `prod-data-key`.
* **Patrones de Comportamiento:**
  * **Horario:** Ejecución en ventana no laboral (`T+00:00` a `T+02:00` UTC).
  * **Velocidad / Volumen:** 387 llamadas `s3:GetObject` en 8 minutos (~48.3 req/min), descargando **45.7 GB** y exfiltrando **~49 GB** salientes en 38 minutos hacia nodo de salida Tor.

## 2. Enriquecimiento de Red (IP `185.220.101.22`)
* **ASN:** `AS213151` (Asociado a infraestructura de anonimización / Tor Exit Node).
* **Geolocalización:** Europa (nodo de salida Tor, sin relación operativa con flota en Colombia/Perú/USA).
* **Reputación (VirusTotal / AbuseIPDB / OTX / MISP):** Categorizada como nodo de salida Tor de alto riesgo, reportada reiteradamente en feeds de abuso y escaneo/exfiltración automatizada; sin puertos de servicio legítimos de negocio expuestos en Shodan.

## 3. Carga de Threat Intel Set en GuardDuty (AWS CLI)
```bash
# 1. Subir archivo TXT al bucket de seguridad
aws s3 cp ir/iocs/threat-intel-set.txt s3://fleetsec-security-intel-prod/guardduty/threat-intel-set.txt

# 2. Registrar y activar el Threat Intel Set en GuardDuty
aws guardduty create-threat-intel-set \
  --detector-id <DETECTOR_ID> \
  --name "FleetSec-IR-Incident-IOCs" \
  --format TXT \
  --location "s3://fleetsec-security-intel-prod/guardduty/threat-intel-set.txt" \
  --activate

```
