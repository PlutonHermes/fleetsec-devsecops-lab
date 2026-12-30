data "aws_iam_policy_document" "kms_base" {
  #checkov:skip=CKV_AWS_109:AWS KMS key policies require resource "*" to reference the CMK itself
  #checkov:skip=CKV_AWS_111:AWS KMS key policies scope permissions to the CMK via resource "*"
  #checkov:skip=CKV_AWS_356:AWS KMS key policies mandate resource "*" per AWS IAM specification
  statement {
    sid    = "EnableRootAccountPermissions"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
    actions   = ["kms:*"]
    resources = ["*"]
  }
}

resource "aws_kms_key" "rds" {
  description             = "${var.project} CMK for RDS"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_base.json
}

resource "aws_kms_key" "s3" {
  description             = "${var.project} CMK for S3"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_base.json
}

resource "aws_kms_key" "ecs" {
  description             = "${var.project} CMK for ECS"
  deletion_window_in_days = 30
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.kms_base.json
}
