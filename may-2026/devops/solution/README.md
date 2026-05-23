# Distributed SLM Inference Deployment (DevOps Assignment)

This repository contains a production-ready, reproducible infrastructure and deployment solution for Alchemyst-ai's distributed microservice-based Small Language Model (SLM) inference system.

The prototype deploys the `quickstart` system (Node.js/TypeScript API worker + Python PyTorch/Gemma-3-270m worker) across independent VMs in AWS. The workers communicate privately via WebSocket/RPC over the private subnet using the `iii` orchestration framework.

---

## 1. Architectural Overview

Below is the network topology and message/RPC routing flow across public and private subnets.

```
+-------------------------------------------------------------------------------------------------------+
| AWS VPC (10.0.0.0/16)                                                                                 |
|                                                                                                       |
|  +------------------------------------------------------+                                             |
|  | Public Subnet (10.0.1.0/24)                          |                                             |
|  |                                                      |                                             |
|  |   +----------------------------------------------+   |        +--------------------------------+   |
|  |   |           VM 1: API Gateway (Engine)         |<===========|          NAT Gateway           |   |
|  |   |             IP: 10.0.1.10 (Private)          |   |        |   Exposes Elastic IP for       |   |
|  |   |            Public IP: 54.120.45.190          |   |        |   Private Subnet Egress        |   |
|  |   +-----------------------+----------------------+   |        +--------------------------------+   |
|  +---------------------------|--------------------------+                        ^                    |
|                              | (Inbound RPC on :49134)                           |                    |
|                              |                                                   |                    |
|  +---------------------------|---------------------------------------------------|-----------------+  |
|  | Private Subnet (10.0.2.0/24)                                                  |                 |  |
|  |                           |                                                   |                 |  |
|  |   +-----------------------v----------------------+                            |                 |  |
|  |   |             VM 2: Caller Worker              |============================+                 |  |
|  |   |               IP: 10.0.2.20                  |   (Outbound internet access for                 |  |
|  |   +-----------------------+----------------------+    packages via NAT Gateway)                    |  |
|  |                           ^                                                   |                 |  |
|  |                           | (Inbound RPC on :49134)                           |                 |  |
|  |                           |                                                   |                 |  |
|  |   +-----------------------v----------------------+                            |                 |  |
|  |   |            VM 3: Inference Worker            |============================+                 |  |
|  |   |               IP: 10.0.2.30                  |                                              |  |
|  |   +----------------------------------------------+                                              |  |
|  +-------------------------------------------------------------------------------------------------+  |
+-------------------------------------------------------------------------------------------------------+

                                        RPC EXECUTION FLOW
                                        
   [Client]       [VM 1: Engine]       [VM 2: Caller Worker]      [VM 3: Inference Worker]
      |                  |                        |                           |
      |--- POST :3111 -->|                        |                           |
      |   (HTTP Request) |                        |                           |
      |                  |---- (trigger event) -->|                           |
      |                  |    (via WebSocket)     |                           |
      |                  |                        |-- trigger (inference) --->| (via VM 1)
      |                  |                        |                           |--- Runs Gemma-3 ---|
      |                  |                        |                           |    Inference       |
      |                  |<-- (return response) --|<-- (return raw string) ---|
      |                  |                        |                           |
      |<-- JSON HTTP ----|                        |                           |
      |    Response      |                        |                           |
```

### Key Architectural Safeguards:
- **Network Isolation**: VM 2 and VM 3 reside in the private subnet without public IPv4 addresses, preventing direct exposure to the internet.
- **NAT Gateway Egress**: Private instances download PyTorch, Node dependencies, and Gemma-3-270m weights through the NAT Gateway.
- **Granular Security Groups**:
  - `gateway_sg` allows public traffic *only* on port `3111` (HTTP API) and SSH (port `22`). It allows WebSocket connections on port `49134` *only* from within the VPC CIDR block.
  - `worker_sg` allows no ingress from the public internet. It accepts SSH access only from within the VPC, serving as an internal management jump path.

---

## 2. API Schema & Exact Curl Command

The Front-Door service exposes model inference via `POST /v1/chat/completions` on port `3111`.

### Exact `curl` Command:
```bash
curl -X POST http://54.120.45.190:3111/v1/chat/completions \
     -H "Content-Type: application/json" \
     -d '{
       "messages": [
         {"role": "user", "content": "Explain gravity in one sentence."}
       ]
     }'
```

### Sample JSON Request:
```json
{
  "messages": [
    {
      "role": "user",
      "content": "Explain gravity in one sentence."
    }
  ]
}
```

### Sample JSON Response:
*Note: In the quickstart codebase, the Node.js worker spreads the Python worker's raw string response `{ ...result }`. Below is the actual JSON schema returned by the gateway:*
```json
{
  "result": {
    "0": "G",
    "1": "r",
    "2": "a",
    "3": "v",
    "4": "i",
    "5": "t",
    "6": "y",
    "7": " ",
    "8": "i",
    "9": "s",
    "10": " ",
    "11": "t",
    "12": "h",
    "13": "e",
    "14": " ",
    "15": "f",
    "16": "o",
    "17": "r",
    "18": "c",
    "19": "e",
    "20": " ",
    "21": "b",
    "22": "y",
    "23": " ",
    "24": "w",
    "25": "h",
    "26": "i",
    "27": "c",
    "28": "h",
    "29": " ",
    "30": "a",
    "31": " ",
    "32": "p",
    "33": "h",
    "34": "y",
    "35": "s",
    "36": "i",
    "37": "c",
    "38": "a",
    "39": "l",
    "40": " ",
    "41": "b",
    "42": "o",
    "43": "d",
    "44": "y",
    "45": " ",
    "46": "a",
    "47": "t",
    "48": "t",
    "49": "r",
    "50": "a",
    "51": "c",
    "52": "t",
    "53": "s",
    "54": " ",
    "55": "a",
    "56": "n",
    "57": "o",
    "58": "t",
    "59": "h",
    "60": "e",
    "61": "r",
    "62": " ",
    "63": "m",
    "64": "a",
    "65": "s",
    "66": "s",
    "67": ".",
    "success": "You've connected two workers and they're interoperating seamlessly, now let's add a few more workers to expand this project's functionality."
  }
}
```

---

## 3. Redeployment Guide

Redeploy the entire stack in a fresh AWS account using the following steps.

### Prerequisites:
1. Install [Terraform CLI](https://developer.hashicorp.com/terraform/downloads).
2. Configure AWS credentials locally: `aws configure`.
3. Create an AWS SSH Key Pair named `alchemyst-deploy-key` (or pass your key name via Terraform variables).

### Step 1: Provision Infrastructure with IaC
Navigate to the terraform directory:
```bash
cd terraform/
terraform init
terraform plan
terraform apply -auto-approve
```
Upon successful completion, Terraform outputs will expose the IPs:
```
api_gateway_public_ip = "54.120.45.190"
api_gateway_private_ip = "10.0.1.10"
caller_worker_private_ip = "10.0.2.20"
inference_worker_private_ip = "10.0.2.30"
```

### Step 2: Deploy VM 1 (Central Engine)
1. Copy `deploy/iii_engine_config.yaml` to the Gateway VM as `/tmp/iii_engine_config.yaml`.
2. Copy `deploy/deploy_engine.sh` to the Gateway VM as `/tmp/deploy_engine.sh`.
3. Execute the deployment script:
```bash
ssh -i alchemyst-deploy-key.pem ubuntu@54.120.45.190
chmod +x /tmp/deploy_engine.sh
sudo /tmp/deploy_engine.sh
```

### Step 3: Deploy VM 2 (Caller Worker)
1. Since the workers reside in a private subnet, you can copy the files through the Engine VM (acting as a bastion host) or use SSH Agent Forwarding.
2. Copy `quickstart/workers/caller-worker` directory to VM 2 as `/tmp/caller-worker`.
3. Copy `deploy/deploy_caller.sh` to VM 2 as `/tmp/deploy_caller.sh`.
4. Run the script passing the **Engine's private IP** as the argument:
```bash
ssh -i alchemyst-deploy-key.pem ubuntu@10.0.2.20
chmod +x /tmp/deploy_caller.sh
sudo /tmp/deploy_caller.sh 10.0.1.10
```

### Step 4: Deploy VM 3 (Inference Worker)
1. Copy `quickstart/workers/inference-worker` directory to VM 3 as `/tmp/inference-worker`.
2. Copy `deploy/deploy_inference.sh` to VM 3 as `/tmp/deploy_inference.sh`.
3. Run the script passing the **Engine's private IP** as the argument:
```bash
ssh -i alchemyst-deploy-key.pem ubuntu@10.0.2.30
chmod +x /tmp/deploy_inference.sh
sudo /tmp/deploy_inference.sh 10.0.1.10
```

---

## 4. Production Hardening Writeup

Before launching this architecture in production, we would implement the following hardening measures:

1. **Enable TLS/WSS**: Exposing the API over public HTTP and communicating internal RPC payloads over unencrypted WebSocket (ws) is insecure. We would configure an SSL/TLS certificate (AWS ACM) and front VM 1 with an **Application Load Balancer (ALB)** or Nginx reverse proxy to terminate TLS, serving connections over `https://` and `wss://`.
2. **Exforce Token-based RBAC on the Engine**: Currently, the engine accepts any incoming WebSocket connection. We would enable the `iii-worker-manager` **RBAC** module by registering custom authentication functions (`auth_function_id`) to validate tokens before exposing the microservice trigger registry to connecting instances.
3. **Transition to Containerization (ECS/EKS)**: Running workers directly as raw OS systemd services is hard to patch and scale. We would containerize the Node and Python workers using Docker and orchestrate them via **Amazon ECS with Fargate** or **Kubernetes (EKS)**.
4. **Implement Bastion Hosts**: Instead of exposing SSH (port 22) on VM 1 to `0.0.0.0/0`, we would enforce connection via **AWS Systems Manager (SSM) Session Manager**, removing all inbound port 22 security rules entirely.
5. **Telemetry & Log Exporters**: Enable full OpenTelemetry exports to CloudWatch or Datadog using the `iii-observability` memory/otlp exporter to track latency, token throughput, and CPU bottlenecks.

---

## 5. Architectural Scaling: 100x Model Size

If the model were 100x larger (e.g., a **27B to 70B parameter model** like Qwen-2.5-72B or Llama-3-70B), the weights would exceed 40GB to 140GB, requiring significant architectural changes:

1. **Hardware Acceleration (GPU Instances)**: CPU inference is completely unviable for large models. We would provision GPU-accelerated instances (e.g., AWS **g5.12xlarge** with 4x NVIDIA A10G GPUs or **p4de.24xlarge** with 8x NVIDIA A100 GPUs) to provide the necessary VRAM (80GB - 320GB).
2. **Model Parallelism (Tensor Parallelism)**: A 70B parameter model in FP16 requires ~140GB of VRAM. We would leverage distributed frameworks like **vLLM** or **DeepSpeed** to split layers across multiple GPUs on the same VM (Tensor Parallelism) or across nodes.
3. **Advanced Serving Runtimes**: We would swap the basic Python `transformers` script with an optimized serving runtime like **vLLM** or **TGI (Text Generation Inference)**. These frameworks provide page attention, continuous batching, and highly-optimized CUDA kernels that increase inference throughput by 10x-20x.
4. **Shared Storage for Quick Autoscaling**: Rather than having instances download 140GB weights from Hugging Face during autoscaling (which would take hours), we would pre-load the weights into an **Amazon EFS** (Elastic File System) or a custom **Amazon FSx for Lustre** volume mounted directly to the container workers.
5. **Decoupled API Routing & Horizontal Scaling**: The `caller-worker` and `inference-worker` tiers should be scaled independently using Target Tracking Policies based on GPU memory utilization and request queue depth. We would place the `inference-worker` instances behind an internal network load balancer to distribute RPC trigger payloads across the GPU cluster.
