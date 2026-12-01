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

output "cluster_status" {
  depends_on = [terraform_data.wait_for_k3s_nodes]
  value      = "LISTO: ${length(local.workers) + 1}/${length(local.workers) + 1} nodos conectados y Ready (K3s ${var.k3s_version}). Ya puedes desplegar."
}

output "deploy_command" {
  depends_on = [terraform_data.wait_for_k3s_nodes]
  value      = "bash deploy-all.sh ${aws_db_instance.sqlserver.address} ${aws_instance.mongodb.private_ip}"
}