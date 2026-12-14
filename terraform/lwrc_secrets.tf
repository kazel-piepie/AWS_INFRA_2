# ---------------------------------------------------------------------------
# LwRC admin token secret: rorr/{env}/lwrc
#
# Key: adminToken — the NestJS container reads this via the task role at
# runtime (rorr-lol-lwrc-task-role has rorr/{env}/* GetSecretValue; no IAM
# change needed). Not injected via ECS secrets; re-read every 5 minutes to
# pick up rotations.
#
# Terraform sets an initial random 48-char alphanumeric token. To rotate,
# update the secret out-of-band (aws secretsmanager put-secret-value or the
# console). The lifecycle ignore_changes block keeps Terraform from
# overwriting the value on subsequent applies.
# ---------------------------------------------------------------------------

resource "random_password" "lwrc_admin_token" {
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "lwrc" {
  name        = "rorr/${var.env}/lwrc"
  description = "LwRC admin API token"

  tags = {
    Name      = "rorr/${var.env}/lwrc"
    Component = "lwrc"
  }
}

resource "aws_secretsmanager_secret_version" "lwrc" {
  secret_id     = aws_secretsmanager_secret.lwrc.id
  secret_string = jsonencode({ adminToken = random_password.lwrc_admin_token.result })

  lifecycle {
    ignore_changes = [secret_string]
  }
}
