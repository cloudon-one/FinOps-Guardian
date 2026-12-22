# Provides an SES email identity resource
resource "aws_ses_email_identity" "email_identity" {
  provider = aws.ses
  email    = var.email_identity
}
