###########################################
# VPC
###########################################
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.cluster_name}-vpc"
  }
}

###########################################
# INTERNET GATEWAY
###########################################
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.cluster_name}-igw"
  }
}

###########################################
# PUBLIC SUBNETS
###########################################
resource "aws_subnet" "public" {
  for_each = toset(var.public_subnets)

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value
  map_public_ip_on_launch = true
  availability_zone       = element(
    data.aws_availability_zones.available.names,
    index(var.public_subnets, each.value)
  )

  tags = {
    Name = "${var.cluster_name}-public-${replace(each.value, "/", "-")}"
    Type = "public"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "${var.cluster_name}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

###########################################
# NAT GATEWAY (FIX FOR NODE JOIN)
###########################################

# Elastic IP for NAT
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${var.cluster_name}-nat-eip"
  }
}

# NAT Gateway in first public subnet
resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = values(aws_subnet.public)[0].id

  tags = {
    Name = "${var.cluster_name}-nat-gateway"
  }
}

###########################################
# PRIVATE SUBNETS
###########################################
resource "aws_subnet" "private" {
  for_each = toset(var.private_subnets)

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value
  availability_zone = element(
    data.aws_availability_zones.available.names,
    index(var.private_subnets, each.value)
  )

  tags = {
    Name = "${var.cluster_name}-private-${replace(each.value, "/", "-")}"
    Type = "private"
  }
}

###########################################
# PRIVATE ROUTE TABLE (uses NAT)
###########################################
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "${var.cluster_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

###########################################
# ECR
###########################################
resource "aws_ecr_repository" "app" {
  name = "${var.cluster_name}-app"
}

###########################################
# MODULES
###########################################
module "iam" {
  source       = "./modules/iam"
  cluster_name = var.cluster_name
}

module "eks" {
  source = "./modules/eks"

  cluster_name        = var.cluster_name
  cluster_version     = var.cluster_version
  private_subnets     = [for s in aws_subnet.private : s.id]

  cluster_role_arn    = module.iam.cluster_role_arn
  cluster_role_depends_on = [module.iam.cluster_role_arn]
  node_role_arn       = module.iam.node_role_arn

  node_desired        = 2
  node_min            = 1
  node_max            = 3
  instance_type       = "t3.medium"
}
