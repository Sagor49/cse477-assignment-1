#!/usr/bin/env bash
# CSE477 Assignment-1 - Part 1 + 1b one-run deploy script
# Run INSIDE your Ubuntu lab VM (at least 4 GB RAM), in a terminal:
#   git clone https://github.com/Sagor49/cse477-assignment-1.git
#   cd cse477-assignment-1
#   bash deploy-part1.sh
# It will ask for: your GHCR login (username Sagor49 + a GitHub token with
# write:packages as the password), a database password and a MinIO password.
# Terminal outputs for your evidence are saved in ~/evidence-part1/
set -e
NS=cse477-2023000010055
REG=ghcr.io/sagor49
EV=$HOME/evidence-part1
mkdir -p "$EV"

echo "=== 1/7 Checking Docker and K3s ==="
command -v docker >/dev/null || { echo "Docker not found - install Docker first (see Classroom lab guide), then re-run."; exit 1; }
command -v kubectl >/dev/null || { echo "kubectl/K3s not found - install K3s first (see Classroom lab guide), then re-run."; exit 1; }
kubectl get nodes | tee "$EV/00-nodes.txt"

echo "=== 2/7 Building images ==="
docker build -t $REG/cse477-web:v1 ./web
docker build -t $REG/cse477-api:v1 ./api
docker images | grep cse477 | tee "$EV/01-image-sizes.txt"

echo "=== 3/7 Pushing images to GHCR (log in with your GitHub token) ==="
docker login ghcr.io -u sagor49
docker push $REG/cse477-web:v1
docker push $REG/cse477-api:v1

echo "=== 4/7 Namespace, ConfigMap, Secret ==="
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/01-configmap.yaml
read -s -p "Choose a database password: " DBPW; echo
read -s -p "Choose a MinIO password (min 8 characters): " MINIO_PW; echo
kubectl create secret generic app-secret -n $NS \
  --from-literal=DB_PASSWORD="$DBPW" \
  --from-literal=MINIO_ROOT_USER=minioadmin \
  --from-literal=MINIO_ROOT_PASSWORD="$MINIO_PW" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "=== 5/7 Deploying database, MinIO, API, web, Ingress ==="
kubectl apply -f k8s/03-db-statefulset.yaml
kubectl apply -f k8s/06-minio.yaml
kubectl apply -f k8s/04-api-deployment.yaml
kubectl apply -f k8s/05-web-deployment.yaml
kubectl apply -f k8s/07-ingress.yaml
echo "Waiting for Pods (up to 5 minutes)..."
kubectl wait --for=condition=ready pod --all -n $NS --timeout=300s || kubectl get pods -n $NS
kubectl get all,pvc,ingress -n $NS | tee "$EV/02-get-all.txt"
echo ">>> TAKE SCREENSHOT 1 now: the terminal above (kubectl get all,pvc,ingress)"
echo ">>> TAKE SCREENSHOT 2: open http://$(hostname -I | awk '{print $1}')/ in your laptop browser"
read -p "Press Enter after taking screenshots 1-2 and adding one notice WITH a file in the browser..."

echo "=== 6/7 Evidence tests ==="
echo "--- Persistence: deleting the database Pod ---"
kubectl delete pod db-0 -n $NS
kubectl wait --for=condition=ready pod/db-0 -n $NS --timeout=180s || true
kubectl get pods -n $NS | tee "$EV/03-persistence.txt"
echo ">>> TAKE SCREENSHOT 3: refresh the browser - your notice must still be there"

echo "--- Self-healing: deleting one API Pod ---"
APIPOD=$(kubectl get pods -n $NS -l app=api -o jsonpath='{.items[0].metadata.name}')
kubectl delete pod "$APIPOD" -n $NS
sleep 10
kubectl get pods -n $NS | tee "$EV/04-self-healing.txt"
echo ">>> TAKE SCREENSHOT 4: this terminal - a new API Pod must be there"

echo "--- Scaling: API to 3 replicas ---"
kubectl scale deployment api --replicas=3 -n $NS
sleep 10
kubectl get pods -n $NS | tee "$EV/05-scaling.txt"
echo ">>> TAKE SCREENSHOT 5: this terminal - three API Pods Running"

echo "--- MinIO bucket contents ---"
kubectl run mc --rm -it --image=pgsty/mc -n $NS --restart=Never -- \
  sh -c "mc alias set local http://minio:9000 minioadmin $MINIO_PW && mc ls local/uploads" \
  | tee "$EV/06-minio-ls.txt" || echo "mc check failed - run it again from the README"
echo ">>> TAKE SCREENSHOT 6: the mc ls output above"

echo "=== 7/7 Done ==="
kubectl get all,pvc,ingress -n $NS | tee "$EV/07-final-get-all.txt"
echo "Evidence text files are in $EV - your screenshots are the report evidence."
echo "Keep this VM until the viva is over."
