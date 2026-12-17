# AWS ECR and Kubernetes Lab

A small static website packaged with Docker, pushed to a private Amazon ECR repository in Frankfurt, and deployed to a local Kubernetes cluster with kind. Terraform manages the ECR repository. There is no EKS cluster in this project.

```mermaid
flowchart LR
    TF[Terraform] -->|creates| ECR[Private Amazon ECR]
    SRC[HTML and nginx Dockerfile] -->|build| D[Docker image]
    D -->|push| ECR
    ECR -->|authenticated pull| D
    D -->|kind load| K[kind cluster]
    K -->|port-forward| B[Browser on localhost]
```

## What this lab demonstrates

- **Infrastructure as code:** Terraform creates one ECR repository in `eu-central-1` with immutable tags and AES-256 encryption.
- **Image delivery:** Docker builds the website, pushes it to ECR, and pulls it back using AWS authentication. The `v1` tag cannot be overwritten while it exists.
- **Local Kubernetes:** kind loads that image into its node. Kubernetes rolls out a Deployment and forwards a local port for a browser check. The cluster does not authenticate to ECR directly.

**Verified on Windows:** the ECR push and pull returned the same digest, the Deployment rolled out successfully, and the browser displayed “Hello from my AWS Kubernetes lab!”. The ECR repository was removed after the test. The browser check was manual; this repo does not claim CI or a production deployment.

## Prerequisites

- Windows PowerShell, Terraform (>= 1.5, < 2.0), AWS CLI v2, Docker Desktop running Linux containers, kind, and kubectl.
- An authenticated AWS CLI identity allowed to create and delete the lab repository and push, pull, list, and delete images. Do not put credentials in the project folder.
- An existing kind cluster named `demo`, or create one with `kind create cluster --name demo`. The commands below target `kind-demo` explicitly.

Run commands from the project root. If a command errors, stop and resolve it before moving on. ECR storage and applicable data transfer can incur AWS charges; remove the repository when finished.

## 1. Create the private repository

```powershell
terraform init
terraform validate
terraform plan -out=ecr.tfplan
```

Review the plan. On a fresh setup, it should add only `aws_ecr_repository.lab`, with no changes or deletions. The next command applies that saved plan without a second prompt, so run it only after review:

```powershell
terraform apply ecr.tfplan
$repo = terraform output -raw repository_url
$registry = ($repo -split '/')[0]
$image = "${repo}:v1"
```

The repository URL includes your AWS account ID. Keep real URLs, state, and saved plans out of Git and public screenshots.

## 2. Build and push the image

```powershell
docker version
docker build -t kubernetes-ecr-lab:v1 .\web-demo
```

`docker version` should show both Client and Server. On Windows PowerShell 5.1, the native pipeline can cause an ECR login to fail with `400 Bad Request`. Run the pipe inside Command Prompt instead so the token is not printed:

```powershell
cmd.exe /d /c "aws ecr get-login-password --region eu-central-1 | docker login --username AWS --password-stdin $registry"
```

After `Login Succeeded`:

```powershell
docker tag kubernetes-ecr-lab:v1 $image
docker push $image
docker pull $image
```

Compare the push and pull digests. For another build, use a new tag (for example `v2`) rather than overwriting `v1`.

## 3. Run and verify locally

```powershell
kubectl --context kind-demo get nodes
kind load docker-image $image --name demo
kubectl --context kind-demo create deployment ecr-demo-web --image=$image
kubectl --context kind-demo rollout status deployment/ecr-demo-web --timeout=90s
kubectl --context kind-demo port-forward deployment/ecr-demo-web 8081:80
```

Open [localhost:8081](http://127.0.0.1:8081/) and look for the greeting. Press Ctrl+C to stop the forwarding. To remove only this Deployment, run `kubectl --context kind-demo delete deployment ecr-demo-web`. This does not delete the cluster.

## 4. Clean up AWS

Delete the `v1` image and list any remaining entries:

```powershell
aws ecr batch-delete-image --region eu-central-1 --repository-name kubernetes-ecr-lab --image-ids imageTag=v1 --output json
aws ecr describe-images --region eu-central-1 --repository-name kubernetes-ecr-lab --query 'imageDetails[].{Tags:imageTags,Digest:imageDigest}' --output json
```

If entries remain, verify they belong to the lab and delete each reviewed entry by digest using the same `batch-delete-image` command with `--image-ids imageDigest=sha256:<reviewed-digest>`. Replace the placeholder with the actual digest. Run the listing again and check that it returns `[]`. The repository intentionally refuses deletion while it contains images.

Run `terraform destroy` and confirm only if the plan shows just the lab repository being destroyed. Keep your local Terraform state until cleanup is verified.

## Files

- `main.tf` — AWS provider, private ECR repository, and repository URL output.
- `web-demo/` — nginx Dockerfile and the static HTML page.
- `.gitignore` — excludes local state, saved plans, credential files, and temporary provider artifacts. The initial local provider lock was generated with a Windows-only mirror and is intentionally not published. A normal `terraform init` generates a local lock file from the official registry.

## References

- [AWS: Private registry authentication](https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html)
- [AWS: Amazon ECR pricing](https://aws.amazon.com/ecr/pricing/)
- [kind: Loading an image into your cluster](https://kind.sigs.k8s.io/docs/user/quick-start/#loading-an-image-into-your-cluster)
