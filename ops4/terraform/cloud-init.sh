#!/bin/bash
# cloud-init.sh — Ops 4 k3s bootstrap
# Runs once on first boot. Installs k3s, configures ECR credential provider,
# copies manifests, and applies the Kubernetes workload.
# Template variables injected by Terraform templatefile().

set -euo pipefail
exec > >(tee /var/log/cloud-init-ops4.log) 2>&1

AWS_REGION="${aws_region}"
ACCOUNT_ID="${account_id}"
ECR_REPO="${ecr_repo}"
IMAGE_TAG="${image_tag}"
S3_BUCKET="${s3_bucket}"
MOTD="${motd}"
ECR_REGISTRY="$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"

# ── 1. System prep ────────────────────────────────────────────────────────────
dnf update -y --allowerasing
dnf install -y tar gzip awscli nmap-ncat

# ── 2. World restore from S3 (if backup exists) ───────────────────────────────
mkdir -p /opt/minecraft/data
LATEST=$(aws s3 ls "s3://$S3_BUCKET/backups/" --region "$AWS_REGION" 2>/dev/null \
  | sort | tail -1 | awk '{print $4}')

if [[ -n "$LATEST" && ! -d /opt/minecraft/data/world ]]; then
  echo "Restoring world from s3://$S3_BUCKET/backups/$LATEST"
  aws s3 cp "s3://$S3_BUCKET/backups/$LATEST" /tmp/world-restore.tar.gz \
    --region "$AWS_REGION"
  tar -xzf /tmp/world-restore.tar.gz -C /opt/minecraft/
  rm -f /tmp/world-restore.tar.gz
  echo "World restore complete."
else
  echo "No backup found or world already exists — skipping restore."
fi

chown -R 1000:1000 /opt/minecraft/data

# ── 3. Install k3s (single-node, no traefik, ServiceLB enabled) ──────────────
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server \
  --disable traefik \
  --write-kubeconfig-mode 644" sh -

# Wait for k3s to be ready
timeout 120 bash -c 'until kubectl get nodes 2>/dev/null | grep -q Ready; do sleep 3; done'
echo "k3s node is Ready."

# ── 4. ECR credential provider for k3s/containerd ────────────────────────────
# Uses the IAM instance profile (no hardcoded credentials).
# The credential provider runs at image pull time to get a short-lived ECR token.

mkdir -p /usr/local/lib/k3s/credential-providers

# Download the ECR credential provider binary
ECR_CRED_PROVIDER_VERSION="v1.28.3"
curl -sfL "https://artifacts.k8s.io/binaries/cloud-provider-aws/$ECR_CRED_PROVIDER_VERSION/linux/amd64/ecr-credential-provider" \
  -o /usr/local/lib/k3s/credential-providers/ecr-credential-provider
chmod +x /usr/local/lib/k3s/credential-providers/ecr-credential-provider

# Write the credential provider config
mkdir -p /etc/rancher/k3s
cat > /etc/rancher/k3s/credential-provider-config.yaml << 'CREDEOF'
apiVersion: kubelet.config.k8s.io/v1
kind: CredentialProviderConfig
providers:
  - name: ecr-credential-provider
    matchImages:
      - "*.dkr.ecr.*.amazonaws.com"
    defaultCacheDuration: "12h"
    apiVersion: credentialprovider.kubelet.k8s.io/v1
CREDEOF

# Patch k3s kubelet args to use credential provider
mkdir -p /etc/rancher/k3s
cat > /etc/rancher/k3s/config.yaml << CONFIGEOF
kubelet-arg:
  - "image-credential-provider-config=/etc/rancher/k3s/credential-provider-config.yaml"
  - "image-credential-provider-bin-dir=/usr/local/lib/k3s/credential-providers"
CONFIGEOF

# Restart k3s to pick up credential provider config
systemctl restart k3s
timeout 120 bash -c 'until kubectl get nodes 2>/dev/null | grep -q Ready; do sleep 3; done'
echo "k3s restarted with ECR credential provider."

# ── 5. Write Kubernetes manifests ─────────────────────────────────────────────
mkdir -p /opt/k8s

cat > /opt/k8s/configmap.yaml << CMEOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: minecraft-config
  namespace: default
data:
  EULA: "TRUE"
  VERSION: "1.21.4"
  MEMORY: "1500M"
  TYPE: "PAPER"
  MOTD: "$MOTD"
  ONLINE_MODE: "FALSE"
  OVERRIDE_SERVER_PROPERTIES: "TRUE"
  MAX_PLAYERS: "10"
CMEOF

cat > /opt/k8s/pvc.yaml << PVCEOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: minecraft-world-pvc
  namespace: default
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: local-path
  resources:
    requests:
      storage: 5Gi
PVCEOF

cat > /opt/k8s/deployment.yaml << DEPEOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: minecraft
  namespace: default
spec:
  replicas: 1
  selector:
    matchLabels:
      app: minecraft
  strategy:
    type: Recreate
  template:
    metadata:
      labels:
        app: minecraft
    spec:
      containers:
        - name: minecraft
          image: $ECR_REGISTRY/$ECR_REPO:$IMAGE_TAG
          ports:
            - containerPort: 25565
              protocol: TCP
          envFrom:
            - configMapRef:
                name: minecraft-config
          resources:
            requests:
              memory: "1Gi"
              cpu: "500m"
            limits:
              memory: "2Gi"
              cpu: "1500m"
          startupProbe:
            tcpSocket:
              port: 25565
            initialDelaySeconds: 30
            periodSeconds: 10
            failureThreshold: 30
          livenessProbe:
            tcpSocket:
              port: 25565
            initialDelaySeconds: 0
            periodSeconds: 30
            failureThreshold: 3
            timeoutSeconds: 5
          readinessProbe:
            tcpSocket:
              port: 25565
            initialDelaySeconds: 0
            periodSeconds: 10
            failureThreshold: 3
            timeoutSeconds: 5
          volumeMounts:
            - name: world-data
              mountPath: /data
      volumes:
        - name: world-data
          persistentVolumeClaim:
            claimName: minecraft-world-pvc
DEPEOF

cat > /opt/k8s/service.yaml << SVCEOF
apiVersion: v1
kind: Service
metadata:
  name: minecraft
  namespace: default
spec:
  type: LoadBalancer
  selector:
    app: minecraft
  ports:
    - protocol: TCP
      port: 25565
      targetPort: 25565
SVCEOF

cat > /opt/k8s/backup-cronjob.yaml << CJEOF
apiVersion: batch/v1
kind: CronJob
metadata:
  name: minecraft-backup
  namespace: default
spec:
  schedule: "0 * * * *"
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: OnFailure
          containers:
            - name: backup
              image: amazon/aws-cli:latest
              env:
                - name: S3_BUCKET
                  value: "$S3_BUCKET"
                - name: AWS_REGION
                  value: "$AWS_REGION"
              command:
                - /bin/sh
                - -c
                - |
                  TIMESTAMP=\$(date +%Y%m%d-%H%M%S)
                  tar -czf /tmp/world-\$TIMESTAMP.tar.gz -C /data world
                  aws s3 cp /tmp/world-\$TIMESTAMP.tar.gz \
                    s3://\$S3_BUCKET/backups/world-\$TIMESTAMP.tar.gz \
                    --region \$AWS_REGION
                  echo "Backup complete: world-\$TIMESTAMP.tar.gz"
              volumeMounts:
                - name: world-data
                  mountPath: /data
                  readOnly: true
          volumes:
            - name: world-data
              persistentVolumeClaim:
                claimName: minecraft-world-pvc
CJEOF

# ── 6. Apply manifests ────────────────────────────────────────────────────────
kubectl apply -f /opt/k8s/pvc.yaml
kubectl apply -f /opt/k8s/configmap.yaml
kubectl apply -f /opt/k8s/deployment.yaml
kubectl apply -f /opt/k8s/service.yaml
kubectl apply -f /opt/k8s/backup-cronjob.yaml

echo "All manifests applied. Minecraft pod starting..."
echo "Bootstrap complete. Check: kubectl get pods"