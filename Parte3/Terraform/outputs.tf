output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnets" {
  value = [for s in aws_subnet.public : s.id]
}
/*
output "private_subnets" {
  value = [for s in aws_subnet.private : s.id]
}

output "nat_gateways" {
  value = [for n in aws_nat_gateway.nat : n.id]
}*/

output "web_public_ip" {
  value = aws_instance.web.public_ip
}

output "db_public_ip" {
  value = aws_instance.db.private_ip
}