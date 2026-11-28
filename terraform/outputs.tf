output "master_public_ip" {
  value = aws_instance.k3s_master.public_ip
}

output "mongodb_private_ip" {
  value = aws_instance.mongodb.private_ip
}

output "rds_endpoint" {
  value = aws_db_instance.sqlserver.address
}



output "frontend_url" {
  value = "http://${aws_instance.k3s_master.public_ip}:30080"
}