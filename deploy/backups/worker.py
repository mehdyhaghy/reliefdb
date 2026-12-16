"""Scheduled backups; no Docker socket or access to the database volume."""
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import tarfile
import time

UTC = dt.timezone.utc
PATTERN = re.compile(r"^(database|app)-(\d{8}T\d{6}Z)\.(dump|tar\.gz)$")


def entries(directory, kind):
    found = []
    for path in directory.iterdir():
        match = PATTERN.fullmatch(path.name)
        if path.is_symlink() or not path.is_file() or not match or match[1] != kind:
            continue
        if match[3] != ("dump" if kind == "database" else "tar.gz"):
            continue
        try:
            stamp = dt.datetime.strptime(match[2], "%Y%m%dT%H%M%SZ").replace(tzinfo=UTC)
        except ValueError:
            continue
        if path.stat().st_size:
            found.append((stamp, path))
    return sorted(found, reverse=True)


def prune(directory, kind, now):
    # Only completed recognized backups, of this type: keep 30 days, and always the newest five.
    for stamp, path in entries(directory, kind)[5:]:
        if stamp < now - dt.timedelta(days=30):
            path.unlink()


def latest_due(kind, now):
    hour = 2 if kind == "database" else 3
    due = now.replace(hour=hour, minute=0, second=0, microsecond=0)
    if kind == "app":
        due -= dt.timedelta(days=(due.weekday() + 1) % 7)  # Sunday
        if due > now:
            due -= dt.timedelta(days=7)
    elif due > now:
        due -= dt.timedelta(days=1)
    return due


def archive_filter(member):
    parts = Path(member.name).parts[1:]
    excluded = {".git", "node_modules", ".bundle", ".ruby-lsp", "__pycache__", "backups", "backup", "secrets", "log", "tmp", "test_results", "test_screenshots"}
    if any(part in excluded for part in parts):
        return None
    if "bundle" in parts and "vendor" in parts:
        return None
    name = Path(member.name).name
    if name.startswith(".env") or name.endswith((".key", ".pem")):
        return None
    if member.issym() or member.islnk() or not (member.isfile() or member.isdir()):
        return None
    return member


def pg_env():
    env = os.environ.copy()
    env.update(PGHOST=env.get("POSTGRES_HOST", "db"), PGPORT=env.get("POSTGRES_PORT", "5432"), PGUSER=env["POSTGRES_USER"], PGPASSWORD=env["POSTGRES_PASSWORD"], PGDATABASE=env["POSTGRES_DB"])
    return env


def create_backup(kind, directory, source, storage, now):
    suffix = "dump" if kind == "database" else "tar.gz"
    target = directory / f"{kind}-{now:%Y%m%dT%H%M%SZ}.{suffix}"
    partial = directory / (target.name + ".partial")
    try:
        if kind == "database":
            env = pg_env()
            with partial.open("wb") as output:
                subprocess.run(["pg_dump", "--format=custom", "--no-owner", "--no-acl"], env=env, stdout=output, stderr=subprocess.PIPE, check=True, timeout=3600)
            subprocess.run(["pg_restore", "--list", str(partial)], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, check=True, timeout=120)
        else:
            with tarfile.open(partial, "w:gz") as archive:
                for child in sorted(source.iterdir()):
                    if child.name != "storage":
                        archive.add(child, arcname="app/" + child.name, filter=archive_filter)
                if storage.is_dir():
                    archive.add(storage, arcname="app/storage", filter=archive_filter)
        if partial.stat().st_size == 0:
            raise RuntimeError("Empty backup")
        partial.chmod(0o644)
        partial.replace(target)
        prune(directory, kind, now)
        return target
    finally:
        partial.unlink(missing_ok=True)


# On-demand backups: admins queue rows in backup_requests from the web app; the worker
# claims them here. Values are bound as psql variables (:'name'), never concatenated.
CLAIM_SQL = """UPDATE backup_requests SET status = 'running', started_at = now()
WHERE id = (SELECT id FROM backup_requests WHERE status = 'queued'
            ORDER BY requested_at, id LIMIT 1 FOR UPDATE SKIP LOCKED)
RETURNING id || '|' || kind;
"""
FINISH_SQL = """UPDATE backup_requests SET status = :'status', finished_at = now(),
  filename = NULLIF(:'filename', ''), error = NULLIF(:'error', '')
WHERE id = :'request_id'::bigint;
"""
MAX_REQUESTS_PER_TICK = 4


def run_sql(sql, **variables):
    args = ["psql", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1"]
    for name, value in variables.items():
        args += ["-v", f"{name}={value}"]
    result = subprocess.run(args, input=sql, env=pg_env(), capture_output=True, text=True, check=True, timeout=60)
    return result.stdout.strip()


def claim_request():
    try:
        output = run_sql(CLAIM_SQL)
    except (subprocess.SubprocessError, OSError, KeyError):
        # Database unavailable or the table not migrated yet; scheduled backups continue.
        return None
    line = output.splitlines()[0] if output else ""
    if "|" not in line:
        return None
    request_id, kind = line.split("|", 1)
    return int(request_id), kind


def finish_request(request_id, status, filename="", error=""):
    try:
        run_sql(FINISH_SQL, status=status, filename=filename, error=error[:500], request_id=request_id)
    except (subprocess.SubprocessError, OSError, KeyError) as failure:
        print(f"Could not record result of backup request {request_id} ({type(failure).__name__})", flush=True)


def process_requests(directory, source, storage, status, clock=lambda: dt.datetime.now(UTC)):
    for _ in range(MAX_REQUESTS_PER_TICK):
        claimed = claim_request()
        if not claimed:
            return
        request_id, kind = claimed
        if kind not in ("database", "app"):
            finish_request(request_id, "failed", error="UnknownKind")
            continue
        now = clock()
        try:
            result = create_backup(kind, directory, source, storage, now)
            status[kind] = {"last_attempt": now.isoformat(), "ok": True, "filename": result.name}
            finish_request(request_id, "done", filename=result.name)
            print(f"Completed requested {result.name}", flush=True)
        except Exception as error:
            status[kind] = {"last_attempt": now.isoformat(), "ok": False, "error": type(error).__name__}
            finish_request(request_id, "failed", error=type(error).__name__)
            print(f"Requested {kind} backup failed ({type(error).__name__})", flush=True)


def tick(directory, source, storage, now):
    status_path = directory / "status.json"
    try:
        status = json.loads(status_path.read_text())
    except (OSError, ValueError):
        status = {}
    status["heartbeat"] = now.isoformat()
    for kind in ("database", "app"):
        previous = entries(directory, kind)
        if not previous or previous[0][0] < latest_due(kind, now):
            try:
                result = create_backup(kind, directory, source, storage, now)
                status[kind] = {"last_attempt": now.isoformat(), "ok": True, "filename": result.name}
                print(f"Completed {result.name}", flush=True)
            except Exception as error:
                # Do not log environment variables, credentials, or database content.
                status[kind] = {"last_attempt": now.isoformat(), "ok": False, "error": type(error).__name__}
                print(f"{kind} backup failed ({type(error).__name__})", flush=True)
    process_requests(directory, source, storage, status)
    temp = directory / "status.json.partial"
    temp.write_text(json.dumps(status))
    temp.replace(status_path)


def main():
    directory = Path(os.environ.get("BACKUP_DIRECTORY", "/backups"))
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / ".worker.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        while True:
            tick(directory, Path("/source"), Path("/app-storage"), dt.datetime.now(UTC))
            time.sleep(60)


if __name__ == "__main__":
    main()
