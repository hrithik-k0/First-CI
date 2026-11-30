data "aws_availability_zones" "available" {
  state = "available"
}

# The role you already created for GitHub Actions
data "aws_iam_role" "github_actions" {
  name = "github-actions-ecr-role"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${var.cluster_name}-vpc"
  cidr = "10.0.0.0/16"

  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]
  public_subnets  = ["10.0.101.0/24", "10.0.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true
  enable_dns_hostnames = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}

  module "eks" {
    source          = "terraform-aws-modules/eks/aws"
    version         = "~> 20.0"

    cluster_name    = var.cluster_name

    vpc_id          = module.vpc.vpc_id
    subnet_ids      = module.vpc.private_subnets

    # GitHub's runners are on the internet, so the API endpoint must be public
  cluster_endpoint_public_access = true

  # Gives YOUR IAM user admin access so kubectl works from your laptop
  enable_cluster_creator_admin_permissions = true

  # Replaces the two "aws eks create-access-entry" commands from before
  access_entries = {
    github_actions = {
      principal_arn = data.aws_iam_role.github_actions.arn
      policy_associations = {
        edit = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  eks_managed_node_groups = {
    default = {
      instance_types = ["t3.small"]
      min_size       = 2
      max_size       = 2
      desired_size   = 2
    }
  }
}