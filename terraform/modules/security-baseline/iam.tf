resource "aws_iam_account_password_policy" "strict" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_numbers                = true
  require_uppercase_characters   = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 90
  password_reuse_prevention      = 24
}

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["https://amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ecs_telemetry_task" {
  name               = "${var.project}-ecs-telemetry-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

data "aws_iam_policy_document" "ecs_telemetry_least_priv" {
  statement {
    sid       = "ReadOnlyTelemetrySecret"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = ["arn:aws:secretsmanager:${var.aws_region}:${var.account_id}:secret:${var.project}/rds/*"]
  }
  statement {
    sid       = "DecryptWithServiceCMK"
    effect    = "Allow"
    actions   = ["kms:Decrypt"]
    resources = [aws_kms_key.ecs.arn]
  }
}

resource "aws_iam_role_policy" "ecs_telemetry" {
  name   = "${var.project}-ecs-least-privilege"
  role   = aws_iam_role.ecs_telemetry_task.id
  policy = data.aws_iam_policy_document.ecs_telemetry_least_priv.json
}
