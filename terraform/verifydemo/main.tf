# 検査の確認用（#60）。暗号化も公開の遮断もしない S3 バケットを、わざと書いている。
# apply はしない。マージしない。
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.73"
    }
  }
}

resource "aws_s3_bucket" "demo" {
  bucket = "tech-notes-verifydemo"
}
