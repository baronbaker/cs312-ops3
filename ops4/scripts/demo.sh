#!/bin/bash
# Ops 4 Demo Script — Baron (bakerbar) — CS312
# Runs all four video checkpoints. Narrate over this recording.
#
# Usage (run on the k3s EC2 node after SSHing in):
#   chmod +x demo.sh
#   ./demo.sh checkpoint1
#   ./demo.sh checkpoint2
#   ./demo.sh checkpoint3
#   ./demo.sh checkpoint4
#
# NOTE: For checkpoint1, run the nmap from your LOCAL machine (WSL),
#       not from the EC2 node. The script handles everything else on the node.

set -uo pipefail

GREEN='\033[1;32m'
YELLOW='\033[1;33m'
CYAN='\033[1;36m'
RED='\033[1;31m'
RESET='\033[0m'

banner() {
  echo
  echo -e "${CYAN}============================================================${RESET}"
  echo -e "${CYAN}  CHECKPOINT $1: $2${RESET}"
  echo -e "${CYAN}============================================================${RESET}"
  sleep 2
}

step() {
  echo
  echo -e "${YELLOW}--> $1${RESET}"
  sleep 1
}

run() {
  echo -e "${GREEN}\$ $*${RESET}"
  sleep 1
  eval "$@"
  sleep 2
}

# ── CHECKPOINT 1: Node and pod status + nmap ──────────────────────────────────
checkpoint1() {
  banner "1" "Node/pod status and port verification"

  step "k3s node status"
  run "kubectl get nodes -o wide"

  step "Minecraft pod status"
  run "kubectl get pods -o wide"

  step "Service status (LoadBalancer should show EXTERNAL-IP)"
  run "kubectl get svc minecraft"

  step "PVC status (Bound = world data is mounted)"
  run "kubectl get pvc"

  echo
  echo -e "${YELLOW}============================================================${RESET}"
  echo -e "${YELLOW}  Run this from your LOCAL MACHINE (WSL) for nmap:${RESET}"
  echo -e "${YELLOW}  nmap -sV -Pn -p T:25565 <EC2_PUBLIC_IP>${RESET}"
  echo -e "${YELLOW}  You should see: 25565/tcp open  minecraft${RESET}"
  echo -e "${YELLOW}  with your MOTD: Baron bakerbar - CS312 Ops4 K3s${RESET}"
  echo -e "${YELLOW}============================================================${RESET}"
}

# ── CHECKPOINT 2: Pod delete + persistence proof ──────────────────────────────
checkpoint2() {
  banner "2" "Pod deletion and persistence verification"

  POD=$(kubectl get pod -l app=minecraft -o jsonpath='{.items[0].metadata.name}')

  step "Create a marker file inside the pod before deletion"
  run "kubectl exec $POD -- touch /data/world/CHECKPOINT2_MARKER"
  run "kubectl exec $POD -- ls -la /data/world/CHECKPOINT2_MARKER"

  step "Delete the pod (Deployment controller will recreate it)"
  run "kubectl delete pod $POD"

  step "Watch replacement pod come up"
  run "kubectl get pods -w &"
  WATCH_PID=$!
  sleep 20
  kill $WATCH_PID 2>/dev/null || true

  step "Wait for new pod to be Running"
  kubectl wait --for=condition=ready pod -l app=minecraft --timeout=120s

  NEW_POD=$(kubectl get pod -l app=minecraft -o jsonpath='{.items[0].metadata.name}')
  echo -e "${GREEN}New pod: $NEW_POD${RESET}"

  step "Verify marker survived pod replacement (same PVC)"
  run "kubectl exec $NEW_POD -- ls -la /data/world/CHECKPOINT2_MARKER"

  step "Check PVC binding — world directory contents"
  run "kubectl exec $NEW_POD -- ls /data/world/ | head -10"

  echo -e "${GREEN}>>> Persistence confirmed: world data survived pod deletion.${RESET}"
}

# ── CHECKPOINT 3: Rollout new version + rollback ──────────────────────────────
checkpoint3() {
  banner "3" "Rollout new image version and rollback"

  ECR="386459964106.dkr.ecr.us-east-1.amazonaws.com/minecraft-server"

  step "Show current image"
  run "kubectl get deployment minecraft -o jsonpath='{.spec.template.spec.containers[0].image}'"
  echo

  step "Rollout new image tag (mc-1.21.1-v1.0)"
  run "kubectl set image deployment/minecraft minecraft=$ECR:mc-1.21.1-v1.0"

  step "Watch rollout status"
  run "kubectl rollout status deployment/minecraft"

  step "Confirm new image is running"
  run "kubectl get pods -o wide"
  NEW_POD=$(kubectl get pod -l app=minecraft -o jsonpath='{.items[0].metadata.name}')
  run "kubectl exec $NEW_POD -- env | grep -E 'VERSION|MOTD' | head -5"

  step "Show rollout history"
  run "kubectl rollout history deployment/minecraft"

  step "Rolling back to previous version"
  run "kubectl rollout undo deployment/minecraft"

  step "Watch rollback status"
  run "kubectl rollout status deployment/minecraft"

  step "Confirm original image restored"
  run "kubectl get deployment minecraft -o jsonpath='{.spec.template.spec.containers[0].image}'"
  echo

  echo -e "${GREEN}>>> Rollout and rollback complete. Server is running.${RESET}"
  echo -e "${YELLOW}Verify joinable: connect to <EC2_PUBLIC_IP>:25565 in Minecraft client${RESET}"
}

# ── CHECKPOINT 4: Node reboot failure drill ───────────────────────────────────
checkpoint4() {
  banner "4" "Failure drill: node reboot"

  step "Record current pod name and world data before reboot"
  run "kubectl get pods -o wide"
  run "kubectl get nodes"

  echo
  echo -e "${RED}>>> INITIATING NODE REBOOT. SSH will disconnect. <<<${RESET}"
  echo -e "${YELLOW}Wait ~60-90 seconds, then re-SSH and run: ./demo.sh checkpoint4_verify${RESET}"
  sleep 3
  sudo reboot
}

checkpoint4_verify() {
  banner "4-VERIFY" "Post-reboot recovery confirmation"

  step "k3s node back and Ready"
  run "kubectl get nodes"

  step "Minecraft pod automatically recovered"
  run "kubectl get pods -o wide"

  step "Check pod events — should show automatic restart"
  run "kubectl describe pod -l app=minecraft | grep -A5 'Events:'"

  step "Service still bound on 25565"
  run "kubectl get svc minecraft"

  step "World data intact on PVC"
  POD=$(kubectl get pod -l app=minecraft -o jsonpath='{.items[0].metadata.name}')
  run "kubectl exec $POD -- ls /data/world/ | head -10"

  echo
  echo -e "${GREEN}>>> Node reboot drill complete.${RESET}"
  echo -e "${YELLOW}Run nmap from your LOCAL machine to confirm server is joinable:${RESET}"
  echo -e "${YELLOW}nmap -sV -Pn -p T:25565 <EC2_PUBLIC_IP>${RESET}"
}

# ── Entry point ───────────────────────────────────────────────────────────────
case "${1:-}" in
  checkpoint1)        checkpoint1 ;;
  checkpoint2)        checkpoint2 ;;
  checkpoint3)        checkpoint3 ;;
  checkpoint4)        checkpoint4 ;;
  checkpoint4_verify) checkpoint4_verify ;;
  *)
    echo "Usage: $0 {checkpoint1|checkpoint2|checkpoint3|checkpoint4|checkpoint4_verify}"
    echo ""
    echo "  checkpoint1         -- Node/pod status + nmap instructions"
    echo "  checkpoint2         -- Pod deletion persistence proof"
    echo "  checkpoint3         -- Rollout new image + rollback"
    echo "  checkpoint4         -- Reboot node (will disconnect SSH)"
    echo "  checkpoint4_verify  -- Post-reboot recovery confirmation"
    exit 1
    ;;
esac
