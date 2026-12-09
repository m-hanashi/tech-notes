# 常設層と起動層の state を置くバケット。
# 名前は世界で1つだけなので、消すと他人に取られるおそれがある。消さない前提で使う。
# アクセスログは取らない（#60）。使うのは利用者と CI だけで、操作の記録が要るときは CloudTrail で追う（仕様書 2.8 の発展）。
# ログを置くバケットを足すと、守る対象と除外が増えるため
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "tfstate" {
  bucket = "tech-notes-tfstate"

  lifecycle {
    prevent_destroy = true
  }
}

# 上書きや削除をしても、前の版の state から戻せるようにする
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# 古い版と削除の印が、たまり続けないようにする（ADR 0005）。
# apply のたびに state の古い版が、plan のたびにロック（.tflock）の削除の印と古い版が増えるため
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    # 90日を過ぎ、かつ新しい10版より古い版を消す。作業の間が空いても、直近の10版は残る
    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 10
    }

    # 古い版がすべて消えて、削除の印だけが残ったものを片付ける
    expiration {
      expired_object_delete_marker = true
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # バージョニングが有効になってから付ける
  depends_on = [aws_s3_bucket_versioning.tfstate]
}

# 保存するデータを暗号化する（S3 の標準の暗号化）。
# 自分で管理する KMS の鍵は使わない（#60）。標準の暗号化で、仕様書 2.8 の「暗号化されている」を満たす。
# 使うのは利用者と CI だけで、アクセスは IAM で絞る。鍵ごとの権限や使用の記録は、今は要らないため
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 外部に公開する設定を、4つすべて遮断する
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ACL を使わず、バケットの持ち主がすべてのオブジェクトを持つ
resource "aws_s3_bucket_ownership_controls" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# HTTPS 以外の通信を拒否する
data "aws_iam_policy_document" "tfstate" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate.json

  # 公開の遮断を先に効かせてから、ポリシーを付ける
  depends_on = [aws_s3_bucket_public_access_block.tfstate]
}
