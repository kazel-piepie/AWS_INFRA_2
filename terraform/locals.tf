locals {
  name_prefix = "ai-rorr-${var.env}"

  # S3 bucket names use newprod for the prod environment to avoid name collision
  # with existing RORR prod account (301338930608) buckets in the global namespace.
  s3_name_prefix = var.env == "prod" ? "ai-rorr-newprod" : "ai-rorr-${var.env}"

  # prod uses three AZs so the VPC has capacity for future MSK/EC2 growth;
  # develop/staging keep two AZs to avoid MSK cluster recreation.
  azs = var.env == "prod" ? [
    "${var.region}a", "${var.region}b", "${var.region}c"
    ] : [
    "${var.region}a", "${var.region}b"
  ]

  # Public subnets: one per AZ. Private subnets: one per AZ.
  public_subnet_cidrs = var.env == "prod" ? [
    cidrsubnet(var.vpc_cidr, 8, 0),
    cidrsubnet(var.vpc_cidr, 8, 1),
    cidrsubnet(var.vpc_cidr, 8, 2),
    ] : [
    cidrsubnet(var.vpc_cidr, 8, 0),
    cidrsubnet(var.vpc_cidr, 8, 1),
  ]

  private_subnet_cidrs = var.env == "prod" ? [
    cidrsubnet(var.vpc_cidr, 8, 10),
    cidrsubnet(var.vpc_cidr, 8, 11),
    cidrsubnet(var.vpc_cidr, 8, 12),
    ] : [
    cidrsubnet(var.vpc_cidr, 8, 10),
    cidrsubnet(var.vpc_cidr, 8, 11),
  ]

  # Per-environment EC2 instance types (x86 processors; t3a/m6a are AMD x86).
  # ollama in develop uses g6.xlarge (NVIDIA L4 GPU) for GPU-accelerated model
  # serving; staging/prod remain t3a.large pending serving-load characterization.
  ec2_instance_types = {
    develop = {
      kafka_ui = "t3a.small"
      main_db  = "t3a.medium"
      neo4j    = "t3a.medium"
      socket   = "t3a.small"
      ollama   = "g6.xlarge"
    }
    staging = {
      kafka_ui = "t3a.small"
      main_db  = "t3a.large"
      neo4j    = "t3a.large"
      socket   = "t3a.medium"
      ollama   = "t3a.large"
    }
    prod = {
      kafka_ui = "t3a.small"
      main_db  = "t3a.medium"
      neo4j    = "t3a.medium"
      socket   = "t3a.small"
      ollama   = "g6.xlarge"
    }
  }

  # Neo4j dedicated data volume size (GiB) per environment. The graph database
  # lives on this separate EBS volume so it survives neo4j instance replacement.
  neo4j_data_volume_size = {
    develop = 500
    staging = 500
    prod    = 500
  }

  # Main DB root volume size (GiB) per environment.
  main_db_volume_size = {
    develop = 50
    staging = 100
    prod    = 500
  }

  # Main DB dedicated data volume size (GiB) per environment. PostgreSQL data
  # lives on this separate EBS volume so the database survives main_db instance
  # replacement (user_data_replace_on_change recreates the instance).
  main_db_data_volume_size = {
    develop = 1024
    staging = 100
    prod    = 1024
  }

  # ElastiCache Redis node type per environment.
  redis_node_type = {
    develop = "cache.t3.micro"
    staging = "cache.t3.small"
    prod    = "cache.t3.small"
  }

  # Single-node clusters here; prod scales out via a replication group (handled
  # separately when prod is provisioned). aws_elasticache_cluster with the redis
  # engine requires num_cache_nodes = 1.
  redis_num_nodes = {
    develop = 1
    staging = 1
    prod    = 1
  }

  # MSK broker count. prod client_subnets is pinned to private[0,1] (2 AZs) in
  # msk.tf, so broker count must be a multiple of 2: start at 2, scale to 4.
  msk_broker_nodes = {
    develop = 2
    staging = 2
    prod    = 2
  }

  msk_broker_instance_type = {
    develop = "kafka.t3.small"
    staging = "kafka.t3.small"
    prod    = "kafka.t3.small"
  }

  specs = local.ec2_instance_types[var.env]

  # AMI is pinned to prevent unintended instance replacement when Amazon releases
  # a new AL2023 build. Update this value deliberately when upgrading the OS.
  # Current: al2023-ami-2023.12.20260803.3-kernel-6.1-x86_64
  # Shared by socket_1, socket_2, kafka_ui, ollama, and the app instances so a
  # single deliberate edit re-pins them all together.
  al2023_ami_id_current = "ami-07a5b367e8dc8bd92"

  # GPU model-serving host (ollama). Deep Learning Base OSS Nvidia Driver GPU AMI
  # (Amazon Linux 2023) - NVIDIA driver preinstalled, supports G6.
  ollama_gpu_ami_id = "ami-07626c4fc6797c8e0"

  # Application EC2 components — datacenter_collector, lol_data_collector,
  # datacenter_live_events, lol_live_events, and lol_ai have been removed;
  # those workloads now run as ECS Fargate services in lol_backend_ecs.tf.
  app_components = {}

  frontend_ecs_app_domain  = var.env == "prod" ? "www1.rorr.club" : "ai-tmp-dev-app.rorr.club"
  frontend_ecs_app_aliases = var.env == "prod" ? ["www1.rorr.club", "ai-newprod-app.rorr.club", "rorr.club", "www.rorr.club", "ai-prod-app.rorr.club"] : ["ai-tmp-dev-app.rorr.club", "ai-dev-app.rorr.club"]

  admin_web_domain = var.env == "prod" ? "admin.rorr.club" : "ai-tmp-dev-admin.rorr.club"

  # rorr-dc-historical uses "dev" where AWS_INFRA_2 uses "develop".
  historical_env = {
    develop = "dev"
    staging = "staging"
    prod    = "prod"
  }
}
