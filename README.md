# CSE477 Assignment-1 - Notice Board (Three-tier app on Kubernetes)

A small notice board: users see a list of notices read from PostgreSQL and
can add a notice from a form, with an optional file attachment stored in
MinIO object storage. The database stores only the MinIO object key.

Tiers:
- web/  - nginx serving a static HTML/JS page
- api/  - Python Flask REST API (GET /api/health, GET/POST /api/items, GET /api/files/<key>)
- data  - PostgreSQL (official image, StatefulSet + PVC)
- MinIO - S3-compatible object storage (StatefulSet + PVC)

Code sources: written for this assignment with Flask, boto3 and nginx
documentation as reference. No third-party application code was copied.

## Identity used in this repo

- Student: Md Sagor Ali, ID 2023000010055
- Namespace / OpenStack project: cse477-2023000010055
- Registry: ghcr.io/sagor49 (GitHub Container Registry)

## 1. Build and push the images (on your lab VM)

```bash
docker build -t ghcr.io/sagor49/cse477-web:v1 ./web
docker build -t ghcr.io/sagor49/cse477-api:v1 ./api
docker login
docker push ghcr.io/sagor49/cse477-web:v1
docker push ghcr.io/sagor49/cse477-api:v1
```

## 2. Install K3s (see the Classroom K3s setup guide) and deploy

```bash
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/01-configmap.yaml

# Create the REAL secret (never commit real passwords):
kubectl create secret generic app-secret -n cse477-2023000010055 \
  --from-literal=DB_PASSWORD='choose-a-db-password' \
  --from-literal=MINIO_ROOT_USER='minioadmin' \
  --from-literal=MINIO_ROOT_PASSWORD='choose-a-minio-password'

kubectl apply -f k8s/03-db-statefulset.yaml
kubectl apply -f k8s/06-minio.yaml
kubectl apply -f k8s/04-api-deployment.yaml
kubectl apply -f k8s/05-web-deployment.yaml
kubectl apply -f k8s/07-ingress.yaml
```

## 3. Check and use it

```bash
kubectl get all,pvc,ingress -n cse477-2023000010055
# Open http://<VM-IP>/ in your laptop browser
```

## 4. Evidence tests (for your report - take your own screenshots)

```bash
# Persistence: add a notice in the browser, then:
kubectl delete pod db-0 -n cse477-2023000010055
# wait for db-0 to be Running again, refresh the page - notice is still there

# Self-healing:
kubectl delete pod <one-api-pod> -n cse477-2023000010055
kubectl get pods -n cse477-2023000010055 -w   # a replacement pod appears

# Scaling:
kubectl scale deployment api --replicas=3 -n cse477-2023000010055
kubectl get pods -n cse477-2023000010055

# MinIO bucket contents (client image pgsty/mc):
kubectl run mc --rm -it --image=pgsty/mc -n cse477-2023000010055 -- \
  sh -c "mc alias set local http://minio:9000 <user> <password> && mc ls local/uploads"
```
