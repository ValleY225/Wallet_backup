# Campus Wallet — Endterm pre-defense summary

**Student:** Yerassyl Kaiypov (`S23070740`)  
**Course:** CSS4004 Distributed and Cloud Computing  
**Assessment:** File backup and recovery (40 points)  
**RUN_ID:** `CWFB-STUDENT07-RUN01`  
**Code commit:** `bb845d0` (tagged `endterm-pre-defense`)  
**Scope:** A1–A5 only (single YugabyteDB node, one worker, MinIO on this machine)

## 1. Architecture

The endterm system runs as four local Docker Compose containers:

| Service | Role |
|---|---|
| `minio` | S3-compatible object store (`:9000` API, `:9001` console) |
| `yb1` | YugabyteDB YSQL — `files` catalogue and `backup_jobs` queue |
| `api` | FastAPI upload, catalogue, download, and restore service (`:8000`) |
| `backup-worker-1` | Claims jobs, copies objects to `backups/`, verifies SHA-256 |

Workflow: `Client → FastAPI → MinIO originals/ + catalogue row → backup-worker-1 → MinIO backups/ → restore to restored/`.

S3 keys include `RUN_ID` and `file_id` so runs cannot overwrite each other:
`originals|backups|restored / {RUN_ID} / {file_id} / {original_name}`

Secrets live only in `.env` (gitignored). Compose injects `S3_ENDPOINT_URL=http://minio:9000` into containers; the host AWS CLI uses `http://localhost:9000`.

## 2. Upload → catalogue → backup workflow

1. `POST /files` requires `X-Admin-Token`. Missing tokens return `401`; empty files return `422`; files over 5 MiB return `413`.
2. Bytes are written with `put_bytes`, which returns `hashlib.sha256(data).hexdigest()`.
3. A `files` row is stored (owner, original name, size, SHA-256, `original_key`, status `UPLOADED`) alongside a `PENDING` `backup_jobs` row.
4. If the database insert fails, the API deletes the MinIO object so storage does not diverge silently.
5. `backup-worker-1` claims a `PENDING` job (or expired `RUNNING` lease), sets `RUNNING` and `lease_until`, downloads the original, verifies its SHA-256 against the catalogue, copies it to `backups/…`, downloads the backup, and verifies SHA-256 again before marking the job `VERIFIED` and file `BACKED_UP`.

## 3. Loss simulation and restore

`scripts/simulate_loss.py` deletes **only** the original key (`originals/CWFB-STUDENT07-RUN01/e32954a6-1529-4198-97e2-72c2bbf59356/sample.txt`), leaving the backup intact. `POST /files/{id}/restore` requires `backup_jobs.status = 'VERIFIED'`, copies the backup to `restored/…`, verifies the restored SHA-256 against the catalogue, and updates status to `RESTORED`. `GET /files/{id}/download/restored` returns the restored bytes for comparison.

## 4. Test results (live run, 2026-12-07T04:08:25+05:00)

| Check | Command / Action | Observed Result |
|---|---|---|
| Health | `GET /health` | `200 OK`, `status=ok`, `run_id=CWFB-STUDENT07-RUN01` |
| Upload | `POST /files?owner_name=student-a` | `201`, `file_id=e32954a6-1529-4198-97e2-72c2bbf59356`, `sha256=60a4849e90041ad2e2316c1ede8b727eda15a3d8d651dbe59838e624f1442f2c` |
| Backup & S3 | `GET /files/{id}` + `aws s3 cp` | `BACKED_UP` / `VERIFIED`; `sample.txt` and `backup-copy.txt` hashes identical |
| Loss | `simulate_loss.py` + `aws s3api head-object` | Original deleted; `head-object` returned `404 Not Found` |
| Restore | `POST /files/{id}/restore` + `sha256sum` + `cmp` | `status=RESTORED`; both hashes `60a4849e90041ad2e2316c1ede8b727eda15a3d8d651dbe59838e624f1442f2c`; `RESTORE TEST PASSED` |
| Integration | `pytest -q tests/test_integration.py::test_upload_backup_loss_and_restore` | `1 passed, 2 warnings in 2.43s` (raw output in `evidence/pytest-endterm.txt`) |

## 5. Known limitations

- All containers share one host; this demonstrates process recovery, not protection against full machine loss.
- YugabyteDB and MinIO are separate systems with no distributed two-phase commit; if DB commit fails on upload, the API compensates by deleting the uploaded S3 object.
- SHA-256 verifies integrity, not confidentiality; objects are protected by MinIO credentials, not application-level encryption.
- Docker volumes are not backups; application-level recovery uses the verified `backups/` prefix.
- Wallet transfers, three-node Raft, and a second worker belong to the final project checkpoint.

## 6. Contributions and AI disclosure

Implementation follows the lab Part C reference, adapted with statement-by-statement `schema.sql` execution in `app/db.py` for `psycopg` 3, `AWS_DEFAULT_REGION` in `docker-compose.yml` for `boto3`, and `setpriv` permissions on YugabyteDB volumes. AI assistance was used to assemble boilerplate, structure commands, and review evidence.
