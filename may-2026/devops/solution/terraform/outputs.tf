output "api_gateway_public_ip" {
  value       = aws_instance.engine.public_ip
  description = "The public IP address of the Front-Door API Gateway Engine VM"
}

output "api_gateway_private_ip" {
  value       = aws_instance.engine.private_ip
  description = "The internal private IP of the Engine VM (used by workers to connect)"
}

output "caller_worker_private_ip" {
  value       = aws_instance.caller.private_ip
  description = "The internal private IP of the Caller Worker VM"
}

output "inference_worker_private_ip" {
  value       = aws_instance.inference.private_ip
  description = "The internal private IP of the Inference Worker VM"
}

output "api_gateway_inference_url" {
  value       = "http://${aws_instance.engine.public_ip}:3111/v1/chat/completions"
  description = "The exact public endpoint URL to trigger model inference"
}
