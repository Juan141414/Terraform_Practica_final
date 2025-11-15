locals {
  common_tags = {
    project     = local.Project
    environment = local.Environment
    owner       = local.Owner
    managed_by  = local.ManagedBy
  }
}

# S3 bucket
resource "aws_s3_bucket" "static_website" {
  bucket = "aws-jisanjuan"
  force_destroy = true #Destroys auyomaticaly any file in the bucket before destroing the bucket
  tags = local.common_tags
}

# Disable Public Access Block
resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket = aws_s3_bucket.static_website.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

# Bucket Policy for Public Read
resource "aws_s3_bucket_policy" "public_read_policy" {
  bucket = aws_s3_bucket.static_website.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicReadGetObject"
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.static_website.arn}/*"
      }
    ]
  })
}

# Static Website Configuration
resource "aws_s3_bucket_website_configuration" "static_site_config" {
  bucket = aws_s3_bucket.static_website.id

  index_document {
    suffix = "index.html"
  }

  error_document {
    key = "error.html"
  }
}

# Output Website Endpoint
output "s3_static_website_endpoint" {
  description = "S3 Static Website URL"
  value       = aws_s3_bucket_website_configuration.static_site_config.website_endpoint
}

# upload file resources in Terraform
resource "aws_s3_object" "index_html" {
  bucket       = aws_s3_bucket.static_website.id
  key          = "index.html"
  source       = "${path.module}/index.html"
  content_type = "text/html"

  tags = {
    Name        = "index.html"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

resource "aws_s3_object" "error_html" {
  bucket       = aws_s3_bucket.static_website.id
  key          = "error.html"
  source       = "${path.module}/error.html"
  content_type = "text/html"

  tags = {
    Name        = "error.html"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}
