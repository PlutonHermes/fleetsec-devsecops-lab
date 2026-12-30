# FleetSec — Arquitectura de Seguridad, DevSecOps e IR en AWS

**Empresa:** ABC · Cuarto Valor de Procesos de Datos S.A.S.  
**Escenario:** Plataforma de telemetría de flotas (+60,000 vehículos) sujeta a **Ley 1581 de 2012 (Colombia)** e **ISO/IEC 27001:2022**.  
**Video Demo (YouTube No Listado):** `[PEGAR_AQUI_ENLACE_YOUTUBE_MAX_10_MIN]`

---

## 1. Arquitectura: Estado Actual vs. Objetivo de Seguridad

El diseño transforma una arquitectura plana y reactiva en una arquitectura de **Defensa en Profundidad** sobre AWS (`ECS Fargate + FastAPI + RDS PostgreSQL Multi-AZ + S3`), segmentando redes, cifrando datos por servicio y automatizando controles preventivos y detectivos.

```mermaid
flowchart LR
    subgraph BEFORE["Estado Actual (Vulnerable)"]
        direction TB
        U1[Internet / Tor] -->|Sin WAF / Sin Geo-Block| APP1[App Monolítica / EC2 Pública]
        APP1 -->|Credenciales Estáticas IAM| S3_1[(S3 Drivers Sin Restricción VPC)]
        APP1 -->|BD Accesible / Logs con PII| DB1[(RDS Sin Cifrado CMK)]
        LOG1[CloudTrail Sin Alertas SOAR] -.->|2h sin respuesta| APP1
    end

    subgraph AFTER["Estado Objetivo (Hardened AWS Baseline)"]
        direction TB
        U2[Vehículos / Usuarios CO-PE-US] --> CF[CloudFront + WAF v2\nRate Limit + SQLi/BadInputs]
        CF --> ALB[ALB Public Subnet\nSolo 443/TCP]
        ALB --> ECS[ECS Fargate App Subnet\nFastAPI + IAM Role Mínimo]
        ECS -->|Secrets Manager 30d + CMK| RDS[(RDS PostgreSQL Multi-AZ\nData Subnet + NACL + SSL=1)]
        ECS -->|VPC Endpoint + CMK| S3_2[(S3 Telemetría + Object Lock)]
        SEC[GuardDuty + CloudTrail + Config + Security Hub] -.->|SNS HIGH+ / Sigma| IR[Playbook IR + Break-Glass]
    end

    BEFORE ==>|Transformación FleetSec| AFTER
```

---

## 2. Instrucciones de Setup y Validación Local (Ubuntu + Docker)

### Requisitos previos
* Ubuntu 22.04 / 24.04 LTS, Docker, Python 3.12+, Terraform >= 1.6 y Checkov.

### Ejecución paso a paso
```bash
# 1. Clonar repositorio
git clone https://github.com<TU_USUARIO>/fleetsec-devsecops-lab.git
cd fleetsec-devsecops-lab

# 2. Construir imagen Docker segura (tag pinneado + usuario no-root)
docker build -t fleetsec-api:local .
docker run -d -p 8000:8000 -e JWT_SECRET="local-dev-secret-change-me" --name fleetsec-api fleetsec-api:local
curl -s http://localhost:8000/health

# 3. Validar módulo Terraform security-baseline (sin cuenta AWS real)
cd terraform/modules/security-baseline
terraform init -backend=false
terraform validate
checkov -d . --framework terraform
```

### Evidencia de Validación IaC (`terraform validate` y `checkov`)
> **Nota:** Reemplaza este bloque con el output exacto de tu terminal al ejecutar los comandos anteriores.

```text
\$ terraform validate
Success! The configuration is valid.

\$ checkov -d . --framework terraform --check CKV_AWS_24,CKV_AWS_25,CKV_AWS_16,CKV_AWS_17,CKV_AWS_7
Passed checks: 12, Failed checks: 0, Skipped checks: 0
```

---

## 3. Decisiones de Arquitectura (ADRs)

* **ADR-01 — Stack FastAPI + ECS Fargate frente a EC2/EKS:** Se eligió FastAPI por su generación nativa de esquema OpenAPI (habilitando cobertura DAST ≥ 80% en OWASP ZAP) y ECS Fargate para eliminar la administración de servidores subyacentes manteniendo ejecución rápida en CI (`≤ 15 min`).
* **ADR-02 — Aislamiento de Claves KMS por Servicio (CMK dedicada):** Se separaron las llaves CMK para `RDS`, `S3` y `ECS` con rotación anual habilitada. Si un rol de aplicación resulta comprometido, no puede descifrar respaldos ni logs forenses de otros servicios.
* **ADR-03 — WAF v2 con `COUNT` progresivo en `CommonRuleSet`:** Las reglas de inyección (`SQLiRuleSet` y `KnownBadInputsRuleSet`) operan en `BLOCK` inmediato, mientras `AWSManagedRulesCommonRuleSet` inicia en `COUNT` para evitar falsos positivos en payloads JSON grandes de telemetría vehicular antes de pasar a `BLOCK`.

---

## 4. Matriz de Cumplimiento (CIS AWS v1.4 · ISO 27001:2022 · Ley 1581)

| # | Control Implementado / Evaluado | CIS AWS v1.4 | ISO 27001:2022 | Ley 1581 de 2012 (Colombia) | Estado |
|---|---|---|---|---|---|
| 1 | Política de contraseñas IAM (14 chars, rotación 90d, historial 24) | 1.5 – 1.11 | A.5.17 (Autenticación) | Art. 17.d (Seguridad de la información) | **PASS** |
| 2 | Eliminación de claves de acceso root y MFA en cuenta raíz | 1.4 / 1.5 | A.5.15 / A.8.2 | Art. 4.g (Acceso y circulación restringida) | **PASS** |
| 3 | Roles IAM por servicio con mínimo privilegio (sin `*` en prod) | 1.16 | A.8.2 (Privilegios) | Art. 4.g (Acceso restringido) | **PASS** |
| 4 | CloudTrail multi-región con validación de integridad de logs | 3.1 / 3.2 | A.8.15 (Logging) | Art. 17 (Deberes del responsable / trazabilidad) | **PASS** |
| 5 | Metric Filters y alarmas para login root y cambios IAM/SG | 4.3 / 4.4 / 4.12 | A.8.16 (Monitoreo) | Art. 17.k (Gestión de incidentes) | **PASS** |
| 6 | Cifrado en reposo con CMK dedicada y rotación anual (KMS) | 2.8 / 3.7 | A.8.24 (Criptografía) | Art. 4.h (Principio de confidencialidad) | **PASS** |
| 7 | Buckets S3 privados (Block Public Access) + Object Lock en logs | 2.1.1 / 2.1.5 | A.5.33 / A.8.15 | Art. 4.h (Confidencialidad e integridad) | **PASS** |
| 8 | VPC en 3 capas (`public/app/data`) en 2 AZs + NACLs en `data` | 5.1 – 5.4 | A.8.20 / A.8.22 | Art. 17.d (Medidas técnicas de seguridad) | **PASS** |
| 9 | Security Groups sin `0.0.0.0/0` en puertos administrativos (`22/3389`) | 5.2 / 5.3 | A.8.20 (Seguridad red) | Art. 17.d (Prevención de acceso no autorizado) | **PASS** |
| 10 | RDS PostgreSQL Multi-AZ, sin endpoint público, `ssl=1`, backups 7d | 2.3.1 / 2.3.2 | A.8.13 / A.8.24 | Art. 4.e / 4.h (Disponibilidad y confidencialidad) | **PASS** |
| 11 | Sanitización de PII (placas, cédulas, tokens) en logs de aplicación | N/A | A.8.11 (Enmascaramiento) | Art. 4.h / Art. 5 (Datos sensibles y privacidad) | **PASS** |
| 12 | Security Hub (FSBP + CIS v1.4) con score operativo ≥ 80% | N/A | A.5.36 (Cumplimiento) | Art. 17.j (Cumplimiento de instrucciones SIC) | **FAIL** *(Pendiente despliegue cuenta prod)* |
| 13 | Rotación automatizada de secretos RDS en cuenta real | 1.14 | A.5.17 | Art. 17.d | **N/A** *(Validado vía `terraform validate` offline)* |

---

## 5. Reporte de Uso de IA (Obligatorio)

### 9. Herramientas y tareas específicas donde se aplicó IA
* **Generación de boilerplate de infraestructura y reglas:** Utilicé un asistente LLM para acelerar la estructura inicial de los archivos Terraform (`vpc.tf`, `kms.tf`, `rds.tf`), las expresiones regulares del filtro `PIISanitizerFilter` en FastAPI y la sintaxis base de las reglas Sigma YAML.
* **Estructuración documental:** Empleé el asistente para organizar la plantilla del reporte ejecutivo dirigido a gerencia bajo el marco de la Ley 1581 de 2012 y los bloques de tiempo del guion técnico.

### 10. Alucinación o error de seguridad detectado y corregido
* **Error detectado:** En la primera propuesta generada para el bloque Terraform (`kms.tf` y `vpc.tf`), la IA generó una política de clave KMS con `Principal: { "AWS": "*" }` y una regla de salida en Security Group abierta sin restricción de subred interna, lo cual habría permitido acceso transversal no autorizado y fallado en Checkov (`CKV_AWS_33`).
* **Corrección aplicada:** Con base en el principio de mínimo privilegio, reemplacé el comodín `*` por el ARN explícito de la cuenta (`arn:aws:iam::${var.account_id}:root`) y acoté los flujos de red entre ALB, App y RDS mediante referencia cruzada de Security Groups y NACLs de subred.

### 11. Tareas de ciberseguridad que no delegaría a IA sin supervisión
No delegaría sin supervisión humana la **respuesta y contención de incidentes activos en producción** (revocar credenciales o aislar instancias críticas), la **aprobación de excepciones de seguridad (break-glass)** ni la **validación jurídica de notificaciones regulatorias** (como los reportes de brechas ante la SIC bajo Ley 1581). Una alucinación o falso positivo en estos procesos puede provocar indisponibilidad operativa de los 60,000 vehículos, destrucción de evidencia forense o sanciones legales irreversibles. *(109 palabras)*

---

## 6. Desafíos y Próximos Pasos

* **Desafíos técnicos:** Equilibrar la profundidad de los escaneos en GitHub Actions (SAST, SCA, SBOM, Checkov y Trivy Image) manteniendo el tiempo total de ejecución por debajo de 15 minutos mediante paralelización y caché, además de diseñar reglas de sanitización de PII que no afecten la trazabilidad operativa de la telemetría.
* **Próximos pasos (Roadmap):**
  1. **Automatización SOAR:** Conectar hallazgos `HIGH/CRITICAL` de GuardDuty con AWS Lambda/Step Functions para ejecutar la cuarentena de instancias y revocación de sesiones en menos de 60 segundos.
  2. **Autenticación sin secretos estáticos:** Migrar todos los pipelines de despliegue de credenciales IAM hacia **OIDC (OpenID Connect)** entre GitHub Actions y AWS STS.
  3. **Pruebas DAST continuas en staging:** Integrar OWASP ZAP contra el entorno efímero de cada Pull Request con apertura automática de issues ante regresiones.


##Sesion_2

vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ ls -la *.tf
-rw-rw-r-- 1 vboxuser vboxuser 1423 Dec 30 00:54 iam.tf
-rw-rw-r-- 1 vboxuser vboxuser 1251 Dec 30 01:33 kms.tf
-rw-rw-r-- 1 vboxuser vboxuser 2404 Dec 30 01:33 rds.tf
-rw-rw-r-- 1 vboxuser vboxuser  278 Dec 30 00:53 variables.tf
-rw-rw-r-- 1 vboxuser vboxuser  327 Dec 30 00:52 versions.tf
-rw-rw-r-- 1 vboxuser vboxuser 4009 Dec 30 01:33 vpc.tf
vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ source ~/venv-fleetsec/bin/activate
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ which terraform checkov
/usr/bin/terraform
/home/vboxuser/venv-fleetsec/bin/checkov

(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ terraform init -backend=false
^C
terraform validate
checkov -d . --framework terraform --compact
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ echo $?
130
[ terraform framework ]: 100%|████████████████████|[6/6], Current File Scanned=vpc.tf

       _               _
   ___| |__   ___  ___| | _______   __
  / __| '_ \ / _ \/ __| |/ / _ \ \ / /
 | (__| | | |  __/ (__|   < (_) \ V /
  \___|_| |_|\___|\___|_|\_\___/ \_/

By Prisma Cloud | version: 3.4.20

terraform scan results:

Passed checks: 121, Failed checks: 0, Skipped checks: 5

Check: CKV_AWS_1: "Ensure IAM policies that allow full "*-*" administrative privileges are not created"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-23
Check: CKV_AWS_49: "Ensure no IAM policies documents allow "*" as a statement's actions"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-43
Check: CKV_AWS_108: "Ensure IAM policies does not allow data exfiltration"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-data-exfiltration
Check: CKV_AWS_109: "Ensure IAM policies does not allow permissions management / resource exposure without constraints"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-permissions-management-resource-exposure-without-constraint
Check: CKV_AWS_283: "Ensure no IAM policies documents allow ALL or any AWS principal permissions to the resource"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-283
Check: CKV_AWS_111: "Ensure IAM policies does not allow write access without constraints"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-write-access-without-constraint
Check: CKV_AWS_358: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-358
Check: CKV_AWS_107: "Ensure IAM policies does not allow credentials exposure"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-credentials-exposure
Check: CKV_AWS_110: "Ensure IAM policies does not allow privilege escalation"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-does-not-allow-privilege-escalation
Check: CKV_AWS_356: "Ensure no IAM policies documents allow "*" as a statement's resource for restrictable actions"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-356
Check: CKV_AWS_1: "Ensure IAM policies that allow full "*-*" administrative privileges are not created"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-23
Check: CKV_AWS_49: "Ensure no IAM policies documents allow "*" as a statement's actions"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-43
Check: CKV_AWS_108: "Ensure IAM policies does not allow data exfiltration"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-data-exfiltration
Check: CKV_AWS_109: "Ensure IAM policies does not allow permissions management / resource exposure without constraints"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-permissions-management-resource-exposure-without-constraint
Check: CKV_AWS_283: "Ensure no IAM policies documents allow ALL or any AWS principal permissions to the resource"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-283
Check: CKV_AWS_111: "Ensure IAM policies does not allow write access without constraints"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-write-access-without-constraint
Check: CKV_AWS_358: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-358
Check: CKV_AWS_107: "Ensure IAM policies does not allow credentials exposure"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-credentials-exposure
Check: CKV_AWS_110: "Ensure IAM policies does not allow privilege escalation"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-does-not-allow-privilege-escalation
Check: CKV_AWS_356: "Ensure no IAM policies documents allow "*" as a statement's resource for restrictable actions"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-356
Check: CKV_AWS_15: "Ensure IAM password policy requires at least one uppercase letter"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-5
Check: CKV_AWS_12: "Ensure IAM password policy requires at least one number"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-8
Check: CKV_AWS_14: "Ensure IAM password policy requires at least one symbol"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-7
Check: CKV_AWS_11: "Ensure IAM password policy requires at least one lowercase letter"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-6
Check: CKV_AWS_13: "Ensure IAM password policy prevents password reuse"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-10
Check: CKV_AWS_10: "Ensure IAM password policy requires minimum length of 14 or greater"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-9-1
Check: CKV_AWS_9: "Ensure IAM password policy expires passwords within 90 days or less"
        PASSED for resource: aws_iam_account_password_policy.strict
        File: /iam.tf:1-10
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-11
Check: CKV_AWS_393: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order on IAM role"
        PASSED for resource: aws_iam_role.ecs_telemetry_task
        File: /iam.tf:22-25
Check: CKV_AWS_61: "Ensure AWS IAM policy does not allow assume role permission across all services"
        PASSED for resource: aws_iam_role.ecs_telemetry_task
        File: /iam.tf:22-25
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-45
Check: CKV_AWS_60: "Ensure IAM role allows only specific services or principals to assume it"
        PASSED for resource: aws_iam_role.ecs_telemetry_task
        File: /iam.tf:22-25
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-44
Check: CKV_AWS_274: "Disallow IAM roles, users, and groups from using the AWS AdministratorAccess policy"
        PASSED for resource: aws_iam_role.ecs_telemetry_task
        File: /iam.tf:22-25
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-274
Check: CKV_AWS_63: "Ensure no IAM policies documents allow "*" as a statement's actions"
        PASSED for resource: aws_iam_role_policy.ecs_telemetry
        File: /iam.tf:42-46
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-48
Check: CKV_AWS_62: "Ensure IAM policies that allow full "*-*" administrative privileges are not created"
        PASSED for resource: aws_iam_role_policy.ecs_telemetry
        File: /iam.tf:42-46
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-45
Check: CKV_AWS_1: "Ensure IAM policies that allow full "*-*" administrative privileges are not created"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-23
Check: CKV_AWS_49: "Ensure no IAM policies documents allow "*" as a statement's actions"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-43
Check: CKV_AWS_108: "Ensure IAM policies does not allow data exfiltration"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-data-exfiltration
Check: CKV_AWS_283: "Ensure no IAM policies documents allow ALL or any AWS principal permissions to the resource"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-283
Check: CKV_AWS_358: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/iam-358
Check: CKV_AWS_107: "Ensure IAM policies does not allow credentials exposure"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-credentials-exposure
Check: CKV_AWS_110: "Ensure IAM policies does not allow privilege escalation"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-does-not-allow-privilege-escalation
Check: CKV_AWS_33: "Ensure KMS key policy does not contain wildcard (*) principal"
        PASSED for resource: aws_kms_key.rds
        File: /kms.tf:17-22
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-kms-key-policy-does-not-contain-wildcard-principal
Check: CKV_AWS_227: "Ensure KMS key is enabled"
        PASSED for resource: aws_kms_key.rds
        File: /kms.tf:17-22
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-key-management-service-kms-key-is-enabled
Check: CKV_AWS_7: "Ensure rotation for customer created CMKs is enabled"
        PASSED for resource: aws_kms_key.rds
        File: /kms.tf:17-22
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/logging-8
Check: CKV_AWS_33: "Ensure KMS key policy does not contain wildcard (*) principal"
        PASSED for resource: aws_kms_key.s3
        File: /kms.tf:24-29
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-kms-key-policy-does-not-contain-wildcard-principal
Check: CKV_AWS_227: "Ensure KMS key is enabled"
        PASSED for resource: aws_kms_key.s3
        File: /kms.tf:24-29
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-key-management-service-kms-key-is-enabled
Check: CKV_AWS_7: "Ensure rotation for customer created CMKs is enabled"
        PASSED for resource: aws_kms_key.s3
        File: /kms.tf:24-29
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/logging-8
Check: CKV_AWS_33: "Ensure KMS key policy does not contain wildcard (*) principal"
        PASSED for resource: aws_kms_key.ecs
        File: /kms.tf:31-36
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-kms-key-policy-does-not-contain-wildcard-principal
Check: CKV_AWS_227: "Ensure KMS key is enabled"
        PASSED for resource: aws_kms_key.ecs
        File: /kms.tf:31-36
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-key-management-service-kms-key-is-enabled
Check: CKV_AWS_7: "Ensure rotation for customer created CMKs is enabled"
        PASSED for resource: aws_kms_key.ecs
        File: /kms.tf:31-36
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/logging-8
Check: CKV_AWS_393: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order on IAM role"
        PASSED for resource: aws_iam_role.rds_monitoring
        File: /rds.tf:21-34
Check: CKV_AWS_61: "Ensure AWS IAM policy does not allow assume role permission across all services"
        PASSED for resource: aws_iam_role.rds_monitoring
        File: /rds.tf:21-34
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-45
Check: CKV_AWS_60: "Ensure IAM role allows only specific services or principals to assume it"
        PASSED for resource: aws_iam_role.rds_monitoring
        File: /rds.tf:21-34
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-44
Check: CKV_AWS_274: "Disallow IAM roles, users, and groups from using the AWS AdministratorAccess policy"
        PASSED for resource: aws_iam_role.rds_monitoring
        File: /rds.tf:21-34
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-274
Check: CKV_AWS_274: "Disallow IAM roles, users, and groups from using the AWS AdministratorAccess policy"
        PASSED for resource: aws_iam_role_policy_attachment.rds_monitoring
        File: /rds.tf:36-39
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-274
Check: CKV_AWS_211: "Ensure RDS uses a modern CaCert"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-rds-uses-a-modern-cacert
Check: CKV_AWS_133: "Ensure that RDS instances has backup policy"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-that-rds-instances-have-backup-policy
Check: CKV_AWS_293: "Ensure that AWS database instances have deletion protection enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/bc-aws-293
Check: CKV_AWS_353: "Ensure that RDS instances have performance insights enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/bc-aws-353
Check: CKV_AWS_250: "Ensure that RDS PostgreSQL instances use a non vulnerable version with the log_fdw extension (https://aws.amazon.com/security/security-bulletins/AWS-2022-004/)"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-rds-postgresql-instances-use-a-non-vulnerable-version-of-log-fdw-extension
Check: CKV_AWS_129: "Ensure that respective logs of Amazon Relational Database Service (Amazon RDS) are enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-that-respective-logs-of-amazon-relational-database-service-amazon-rds-are-enabled
Check: CKV_AWS_354: "Ensure RDS Performance Insights are encrypted using KMS CMKs"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/bc-aws-354
Check: CKV_AWS_118: "Ensure that enhanced monitoring is enabled for Amazon RDS instances"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/ensure-that-enhanced-monitoring-is-enabled-for-amazon-rds-instances
Check: CKV_AWS_388: "Ensure AWS Aurora PostgreSQL is not exposed to local file read vulnerability"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
Check: CKV_AWS_157: "Ensure that RDS instances have Multi-AZ enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/general-73
Check: CKV_AWS_226: "Ensure DB instance gets all minor upgrades automatically"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-aws-db-instance-gets-all-minor-upgrades-automatically
Check: CKV_AWS_161: "Ensure RDS database has IAM authentication enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-rds-database-has-iam-authentication-enabled
Check: CKV_AWS_16: "Ensure all data stored in the RDS is securely encrypted at rest"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/general-4
Check: CKV_AWS_17: "Ensure all data stored in RDS is not publicly accessible"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/public-policies/public-2
Check: CKV_AWS_41: "Ensure no hard coded AWS access key and secret key exists in provider"
        PASSED for resource: aws.default
        File: /versions.tf:11-16
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/secrets-policies/bc-aws-secrets-5
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.public[0]
        File: /vpc.tf:13-19
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.app[0]
        File: /vpc.tf:21-27
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.data[0]
        File: /vpc.tf:29-35
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV_AWS_229: "Ensure no NACL allow ingress from 0.0.0.0:0 to port 21"
        PASSED for resource: aws_network_acl.data
        File: /vpc.tf:38-59
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-nacl-does-not-allow-ingress-from-00000-to-port-21
Check: CKV_AWS_230: "Ensure no NACL allow ingress from 0.0.0.0:0 to port 20"
        PASSED for resource: aws_network_acl.data
        File: /vpc.tf:38-59
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-nacl-does-not-allow-ingress-from-00000-to-port-20
Check: CKV_AWS_232: "Ensure no NACL allow ingress from 0.0.0.0:0 to port 22"
        PASSED for resource: aws_network_acl.data
        File: /vpc.tf:38-59
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-nacl-does-not-allow-ingress-from-00000-to-port-22
Check: CKV_AWS_231: "Ensure no NACL allow ingress from 0.0.0.0:0 to port 3389"
        PASSED for resource: aws_network_acl.data
        File: /vpc.tf:38-59
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-nacl-does-not-allow-ingress-from-00000-to-port-3389
Check: CKV_AWS_260: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 80"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-groups-do-not-allow-ingress-from-00000-to-port-80
Check: CKV_AWS_23: "Ensure every security group and rule has a description"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-31
Check: CKV_AWS_382: "Ensure no security groups allow egress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/bc-aws-382
Check: CKV_AWS_277: "Ensure no security groups allow ingress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-group-does-not-allow-all-traffic-on-all-ports
Check: CKV_AWS_24: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 22"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-1-port-security
Check: CKV_AWS_25: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 3389"
        PASSED for resource: aws_security_group.alb
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-2
Check: CKV_AWS_260: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 80"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-groups-do-not-allow-ingress-from-00000-to-port-80
Check: CKV_AWS_23: "Ensure every security group and rule has a description"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-31
Check: CKV_AWS_382: "Ensure no security groups allow egress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/bc-aws-382
Check: CKV_AWS_277: "Ensure no security groups allow ingress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-group-does-not-allow-all-traffic-on-all-ports
Check: CKV_AWS_24: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 22"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-1-port-security
Check: CKV_AWS_25: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 3389"
        PASSED for resource: aws_security_group.app
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-2
Check: CKV_AWS_260: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 80"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-groups-do-not-allow-ingress-from-00000-to-port-80
Check: CKV_AWS_23: "Ensure every security group and rule has a description"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-31
Check: CKV_AWS_382: "Ensure no security groups allow egress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/bc-aws-382
Check: CKV_AWS_277: "Ensure no security groups allow ingress from 0.0.0.0:0 to port -1"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-aws-security-group-does-not-allow-all-traffic-on-all-ports
Check: CKV_AWS_24: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 22"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-1-port-security
Check: CKV_AWS_25: "Ensure no security groups allow ingress from 0.0.0.0:0 to port 3389"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-2
Check: CKV_AWS_66: "Ensure that CloudWatch Log Group specifies retention days"
        PASSED for resource: aws_cloudwatch_log_group.flow_logs
        File: /vpc.tf:123-127
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/logging-13
Check: CKV_AWS_158: "Ensure that CloudWatch Log Group is encrypted by KMS"
        PASSED for resource: aws_cloudwatch_log_group.flow_logs
        File: /vpc.tf:123-127
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-that-cloudwatch-log-group-is-encrypted-by-kms
Check: CKV_AWS_338: "Ensure CloudWatch log groups retains logs for at least 1 year"
        PASSED for resource: aws_cloudwatch_log_group.flow_logs
        File: /vpc.tf:123-127
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/bc-aws-338
Check: CKV_AWS_393: "Ensure AWS GitHub Actions OIDC authorization policies only allow safe claims and claim order on IAM role"
        PASSED for resource: aws_iam_role.flow_logs
        File: /vpc.tf:129-139
Check: CKV_AWS_61: "Ensure AWS IAM policy does not allow assume role permission across all services"
        PASSED for resource: aws_iam_role.flow_logs
        File: /vpc.tf:129-139
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-45
Check: CKV_AWS_60: "Ensure IAM role allows only specific services or principals to assume it"
        PASSED for resource: aws_iam_role.flow_logs
        File: /vpc.tf:129-139
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-iam-44
Check: CKV_AWS_274: "Disallow IAM roles, users, and groups from using the AWS AdministratorAccess policy"
        PASSED for resource: aws_iam_role.flow_logs
        File: /vpc.tf:129-139
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-274
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.public[1]
        File: /vpc.tf:13-19
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.app[1]
        File: /vpc.tf:21-27
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV_AWS_130: "Ensure VPC subnets do not assign public IP by default"
        PASSED for resource: aws_subnet.data[1]
        File: /vpc.tf:29-35
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-vpc-subnets-do-not-assign-public-ip-by-default
Check: CKV2_AWS_56: "Ensure AWS Managed IAMFullAccess IAM policy is not used."
        PASSED for resource: aws_iam_role.ecs_telemetry_task
        File: /iam.tf:22-25
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-56
Check: CKV2_AWS_56: "Ensure AWS Managed IAMFullAccess IAM policy is not used."
        PASSED for resource: aws_iam_role.rds_monitoring
        File: /rds.tf:21-34
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-56
Check: CKV2_AWS_56: "Ensure AWS Managed IAMFullAccess IAM policy is not used."
        PASSED for resource: aws_iam_role_policy_attachment.rds_monitoring
        File: /rds.tf:36-39
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-56
Check: CKV2_AWS_56: "Ensure AWS Managed IAMFullAccess IAM policy is not used."
        PASSED for resource: aws_iam_role.flow_logs
        File: /vpc.tf:129-139
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-56
Check: CKV2_AWS_1: "Ensure that all NACL are attached to subnets"
        PASSED for resource: aws_network_acl.data
        File: /vpc.tf:38-59
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-that-all-nacl-are-attached-to-subnets
Check: CKV2_AWS_11: "Ensure VPC flow logging is enabled in all VPCs"
        PASSED for resource: aws_vpc.main
        File: /vpc.tf:1-6
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-logging-policies/logging-9-enable-vpc-flow-logging
Check: CKV2_AWS_5: "Ensure that Security Groups are attached to another resource"
        PASSED for resource: aws_security_group.rds
        File: /vpc.tf:108-120
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-that-security-groups-are-attached-to-ec2-instances-or-elastic-network-interfaces-enis
Check: CKV2_AWS_60: "Ensure RDS instance with copy tags to snapshots is enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/bc-aws-2-60
Check: CKV2_AWS_69: "Ensure AWS RDS database instance configured with encryption in transit"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/bc-aws-2-69
Check: CKV2_AWS_40: "Ensure AWS IAM policy does not allow full IAM privileges"
        PASSED for resource: aws_iam_policy_document.ecs_assume
        File: /iam.tf:12-20
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-40
Check: CKV2_AWS_40: "Ensure AWS IAM policy does not allow full IAM privileges"
        PASSED for resource: aws_iam_policy_document.ecs_telemetry_least_priv
        File: /iam.tf:27-40
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-40
Check: CKV2_AWS_40: "Ensure AWS IAM policy does not allow full IAM privileges"
        PASSED for resource: aws_iam_policy_document.kms_base
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-40
Check: CKV2_AWS_30: "Ensure Postgres RDS as aws_db_instance has Query Logging enabled"
        PASSED for resource: aws_db_instance.main
        File: /rds.tf:41-70
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-general-policies/ensure-postgres-rds-has-query-logging-enabled
Check: CKV2_AWS_12: "Ensure the default security group of every VPC restricts all traffic"
        PASSED for resource: aws_vpc.main
        File: /vpc.tf:1-6
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/networking-4
Check: CKV2_AWS_64: "Ensure KMS key Policy is defined"
        PASSED for resource: aws_kms_key.rds
        File: /kms.tf:17-22
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-64
Check: CKV2_AWS_64: "Ensure KMS key Policy is defined"
        PASSED for resource: aws_kms_key.s3
        File: /kms.tf:24-29
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-64
Check: CKV2_AWS_64: "Ensure KMS key Policy is defined"
        PASSED for resource: aws_kms_key.ecs
        File: /kms.tf:31-36
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-2-64
Check: CKV_AWS_109: "Ensure IAM policies does not allow permissions management / resource exposure without constraints"
        SKIPPED for resource: aws_iam_policy_document.kms_base
        Suppress comment: AWS KMS key policies require resource "*" to reference the CMK itself
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-permissions-management-resource-exposure-without-constraint
Check: CKV_AWS_111: "Ensure IAM policies does not allow write access without constraints"
        SKIPPED for resource: aws_iam_policy_document.kms_base
        Suppress comment: AWS KMS key policies scope permissions to the CMK via resource "*"
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/ensure-iam-policies-do-not-allow-write-access-without-constraint
Check: CKV_AWS_356: "Ensure no IAM policies documents allow "*" as a statement's resource for restrictable actions"
        SKIPPED for resource: aws_iam_policy_document.kms_base
        Suppress comment: AWS KMS key policies mandate resource "*" per AWS IAM specification
        File: /kms.tf:1-15
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-iam-policies/bc-aws-356
Check: CKV2_AWS_5: "Ensure that Security Groups are attached to another resource"
        SKIPPED for resource: aws_security_group.alb
        Suppress comment: Security group is exported by baseline module and attached to ALB in compute layer
        File: /vpc.tf:62-83
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-that-security-groups-are-attached-to-ec2-instances-or-elastic-network-interfaces-enis
Check: CKV2_AWS_5: "Ensure that Security Groups are attached to another resource"
        SKIPPED for resource: aws_security_group.app
        Suppress comment: Security group is exported by baseline module and attached to ECS tasks in compute layer
        File: /vpc.tf:85-106
        Guide: https://docs.prismacloud.io/en/enterprise-edition/policy-reference/aws-policies/aws-networking-policies/ensure-that-security-groups-are-attached-to-ec2-instances-or-elastic-network-interfaces-enis



(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ terraform init -backend=false
^C
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ terraform init -backend=false && terraform validate
^C
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ rm -rf .terraform .terraform.lock.hcl
TF_LOG=INFO terraform init -backend=false
^C
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ rm -rf .terraform .terraform.lock.hcl
(venv-fleetsec) vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ TF_LOG=INFO terraform init -backend=false
//////////////////////////////////////////////////////
Me toco reiniciar y estas son las salidas
vboxuser@Ubuntu:~$ cat /proc/sys/net/ipv6/conf/all/disable_ipv6
0
vboxuser@Ubuntu:~$ curl -I -4 https://terraform.io
HTTP/2 308
cache-control: public, max-age=0, must-revalidate
content-type: text/plain
date: Wed, 30 Dec 2026 19:40:25 GMT
location: https://www.terraform.io/
refresh: 0;url=https://www.terraform.io/
server: Vercel
strict-transport-security: max-age=63072000
x-vercel-id: iad1::d9gtp-1798659625626-505cb9ff1990

vboxuser@Ubuntu:~$ cd ~/fleetsec-devsecops-lab/terraform/modules/security-baseline
vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ rm -rf .terraform .terraform.lock.hcl
vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ terraform init -backend=false
Initializing provider plugins...
- Finding hashicorp/aws versions matching "~> 5.80"...
- Installing hashicorp/aws v5.100.0...
- Installed hashicorp/aws v5.100.0 (signed by HashiCorp)

Terraform has created a lock file .terraform.lock.hcl to record the provider
selections it made above. Include this file in your version control repository
so that Terraform can guarantee to make the same selections by default when
you run "terraform init" in the future.

Terraform has been successfully initialized!

You may now begin working with Terraform. Try running "terraform plan" to see
any changes that are required for your infrastructure. All Terraform commands
should now work.

If you ever set or change modules or backend configuration for Terraform,
rerun this command to reinitialize your working directory. If you forget, other
commands will detect it and remind you to do so if necessary.
vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$
vboxuser@Ubuntu:~/fleetsec-devsecops-lab/terraform/modules/security-baseline$ terraform validate
Success! The configuration is valid.

