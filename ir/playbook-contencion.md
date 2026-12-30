# Playbook de Contención y Preservación Forense — Incidente FleetSec (T+02:00)

## Paso 1: Revocar credenciales programáticas (Access Keys) de `svc-monitoring`
* **Ejecución:**
```bash
aws iam list-access-keys --user-name svc-monitoring
aws iam update-access-key --user-name svc-monitoring --access-key-id <ACCESS_KEY_ID> --status Inactive

```
* **Rollback:**
```bash
aws iam update-access-key --user-name svc-monitoring --access-key-id <ACCESS_KEY_ID> --status Active

```

## Paso 2: Desactivar acceso por consola del usuario IAM `svc-monitoring`
* **Ejecución:**
```bash
aws iam delete-login-profile --user-name svc-monitoring
aws iam detach-user-policy --user-name svc-monitoring --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

```
* **Rollback:**
```bash
aws iam create-login-profile --user-name svc-monitoring --password '<TEMP_STRONG_PASS>' --password-reset-required

```

## Paso 3: Revocar sesiones temporales activas (STS)
* **Ejecución (aplicar política inline de denegación por fecha):**
```bash
aws iam put-user-policy --user-name svc-monitoring --policy-name RevokeOldSessions --policy-document '{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Deny",
    "Action": "*",
    "Resource": "*",
    "Condition": {"DateLessThan": {"aws:TokenIssueTime": "2026-12-28T02:05:00Z"}}
  }]
}'

```
* **Rollback:**
```bash
aws iam delete-user-policy --user-name svc-monitoring --policy-name RevokeOldSessions

```

## Paso 4: Aislar instancia EC2 `i-0abc1234def56789` a Security Group de cuarentena
* **Ejecución:**
```bash
# Crear SG sin reglas de ingreso ni egreso
SG_QUARANTINE=\$(aws ec2 create-security-group --group-name sg-ir-quarantine --description "IR Isolation" --vpc-id <VPC_ID> --query 'GroupId' --output text)
aws ec2 revoke-security-group-egress --group-id \$SG_QUARANTINE --protocol all --cidr 0.0.0.0/0
# Aplicar cuarentena
aws ec2 modify-instance-attribute --instance-id i-0abc1234def56789 --groups \$SG_QUARANTINE

```
* **Rollback:**
```bash
aws ec2 modify-instance-attribute --instance-id i-0abc1234def56789 --groups <ORIGINAL_SG_ID>

```

## Paso 5: Preservar evidencia (Snapshots EBS + Logs a bucket Write-Once / Object Lock)
* **Ejecución:**
```bash
# 1. Identificar volúmenes y crear snapshots forenses
VOL_IDS=\$(aws ec2 describe-instances --instance-ids i-0abc1234def56789 --query 'Reservations[].Instances[].BlockDeviceMappings[].Ebs.VolumeId' --output text)
for VOL in \$VOL_IDS; do
  aws ec2 create-snapshot --volume-id \$VOL --description "Forensic snapshot IR-FleetSec \$VOL" --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Case,Value=IR-FleetSec}]'
done

# 2. Copiar logs de CloudTrail a bucket con Object Lock (COMPLIANCE)
aws s3 sync s3://fleetsec-cloudtrail-logs/ s3://fleetsec-forensic-vault-worm/cloudtrail/ --storage-class STANDARD_IA

```
* **Rollback:** Los snapshots forenses y objetos en modo `COMPLIANCE` no se eliminan durante la investigación; tras el cierre legal, eliminar snapshots con `aws ec2 delete-snapshot --snapshot-id <SNAP_ID>`.

## Paso 6: Detener tarea ECS maliciosa (`docker.io/attacker/exfil:latest`)
* **Ejecución:**
```bash
aws ecs list-tasks --cluster fleetsec-prod --desired-status RUNNING
aws ecs stop-task --cluster fleetsec-prod --task <MALICIOUS_TASK_ARN> --reason "IR Containment: unauthorized exfil image"

```
