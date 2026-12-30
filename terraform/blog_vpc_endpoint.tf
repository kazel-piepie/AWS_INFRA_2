# ---------------------------------------------------------------------------
# S3 VPC Gateway Endpoint: routes ECS → S3 traffic through the AWS internal
# network, bypassing the NAT Gateway. Free; no extra charge.
# ---------------------------------------------------------------------------

data "aws_vpc_endpoint_service" "s3" {
  service      = "s3"
  service_type = "Gateway"
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = data.aws_vpc_endpoint_service.s3.service_name
  vpc_endpoint_type = "Gateway"

  route_table_ids = [aws_route_table.private.id]

  tags = {
    Name      = "${local.name_prefix}-s3-endpoint"
    Component = "vpc"
  }
}
