"""
CSE477 Assignment-1 - API tier (Flask)
Notice Board app: list/add records, optional file upload to MinIO (S3).
Database stores only the object key, never the file itself.
Student must review and understand this code before submission (see README).
"""
import os
import uuid

import boto3
from botocore.exceptions import BotoCoreError, ClientError
from flask import Flask, jsonify, request, send_file
import io
import psycopg

app = Flask(__name__)

DB_HOST = os.environ.get("DB_HOST", "db")
DB_NAME = os.environ.get("DB_NAME", "noticeboard")
DB_USER = os.environ.get("DB_USER", "appuser")
DB_PASSWORD = os.environ.get("DB_PASSWORD", "")

S3_ENDPOINT = os.environ.get("S3_ENDPOINT", "http://minio:9000")
S3_ACCESS_KEY = os.environ.get("S3_ACCESS_KEY", "")
S3_SECRET_KEY = os.environ.get("S3_SECRET_KEY", "")
S3_BUCKET = os.environ.get("S3_BUCKET", "uploads")


def db_conn():
    return psycopg.connect(
        host=DB_HOST, dbname=DB_NAME, user=DB_USER, password=DB_PASSWORD
    )


def init_db():
    with db_conn() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS items (
                id SERIAL PRIMARY KEY,
                title TEXT NOT NULL,
                description TEXT DEFAULT '',
                file_key TEXT DEFAULT '',
                created_at TIMESTAMPTZ DEFAULT now()
            )
            """
        )


def s3_client():
    return boto3.client(
        "s3",
        endpoint_url=S3_ENDPOINT,
        aws_access_key_id=S3_ACCESS_KEY,
        aws_secret_access_key=S3_SECRET_KEY,
    )


def ensure_bucket():
    s3 = s3_client()
    try:
        s3.head_bucket(Bucket=S3_BUCKET)
    except (ClientError, BotoCoreError):
        s3.create_bucket(Bucket=S3_BUCKET)


@app.get("/api/health")
def health():
    return jsonify(status="ok"), 200


@app.get("/api/items")
def list_items():
    with db_conn() as conn:
        rows = conn.execute(
            "SELECT id, title, description, file_key, created_at "
            "FROM items ORDER BY id DESC"
        ).fetchall()
    return jsonify(
        [
            {
                "id": r[0],
                "title": r[1],
                "description": r[2],
                "file_key": r[3],
                "file_url": f"/api/files/{r[3]}" if r[3] else "",
                "created_at": r[4].isoformat() if r[4] else "",
            }
            for r in rows
        ]
    )


@app.post("/api/items")
def add_item():
    title = (request.form.get("title") or "").strip()
    if not title:
        return jsonify(error="title is required"), 400
    description = (request.form.get("description") or "").strip()

    file_key = ""
    upload = request.files.get("file")
    if upload and upload.filename:
        ext = os.path.splitext(upload.filename)[1]
        file_key = f"{uuid.uuid4().hex}{ext}"
        ensure_bucket()
        s3_client().upload_fileobj(upload, S3_BUCKET, file_key)

    with db_conn() as conn:
        conn.execute(
            "INSERT INTO items (title, description, file_key) VALUES (%s, %s, %s)",
            (title, description, file_key),
        )
    return jsonify(ok=True, file_key=file_key), 201


@app.get("/api/files/<path:key>")
def get_file(key):
    try:
        obj = s3_client().get_object(Bucket=S3_BUCKET, Key=key)
    except (ClientError, BotoCoreError):
        return jsonify(error="file not found"), 404
    return send_file(
        io.BytesIO(obj["Body"].read()),
        download_name=key,
        mimetype=obj.get("ContentType") or "application/octet-stream",
    )


if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=5000)
else:
    # When run under gunicorn, make sure the table exists on first import.
    try:
        init_db()
    except Exception:
        pass
