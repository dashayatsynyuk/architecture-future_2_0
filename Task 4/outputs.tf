output "bastion_public_ip" {
  description = "Публичный IP-адрес Bastion-хоста для подключения по SSH"
  value       = yandex_compute_instance.bastion.network_interface[0].nat_ip_address
}

output "dremio_private_ip" {
  description = "Внутренний IP-адрес узла Dremio"
  value       = yandex_compute_instance.dremio_node.network_interface[0].ip_address
}

output "airflow_nessie_private_ip" {
  description = "Внутренний IP-адрес узла Airflow и Project Nessie"
  value       = yandex_compute_instance.airflow_nessie_node.network_interface[0].ip_address
}

output "kafka_private_ip" {
  description = "Внутренний IP-адрес брокера Apache Kafka"
  value       = yandex_compute_instance.kafka_node.network_interface[0].ip_address
}

output "s3_lakehouse_bucket_name" {
  description = "Имя созданного S3-бакета для Data Lakehouse"
  value       = yandex_storage_bucket.lakehouse_bucket.bucket
}