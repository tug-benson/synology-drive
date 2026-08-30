#!/usr/bin/env python3
"""
Synology Drive status helper for Omarchy bar widget.

Reads local Synology Drive sqlite databases and process info, emits JSON.
No network access, no daemon socket parsing for v1.
"""
import json
import os
import sqlite3
import time
from pathlib import Path


HOME = Path.home()
DATA_DIR = HOME / ".SynologyDrive" / "data"
DB_DIR = DATA_DIR / "db"
LOG_DIR = HOME / ".SynologyDrive" / "log"
PID_FILES = [
    HOME / ".SynologyDrive" / "daemon.pid",
    HOME / ".SynologyDrive" / "ui.pid",
    HOME / ".SynologyDrive" / "cloud-connect.pid",
]


def safe_query(db_path, sql, params=()):
    if not db_path.exists():
        return None, f"db not found: {db_path}"
    try:
        con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=2)
        con.row_factory = sqlite3.Row
        cur = con.cursor()
        cur.execute(sql, params)
        rows = cur.fetchall()
        con.close()
        return rows, None
    except Exception as e:
        return None, str(e)


def read_connection():
    db = DB_DIR / "sys.sqlite"
    rows, err = safe_query(db, "SELECT * FROM connection_table LIMIT 5")
    if err or not rows:
        return None, err or "no connection"
    # return first row as dict
    row = dict(rows[0])
    return row, None


def read_sessions():
    db = DB_DIR / "sys.sqlite"
    rows, err = safe_query(db, "SELECT id, conn_id, share_name, remote_path, sync_folder, status, error, is_daemon_enable, is_encryption, sync_direction, session_type, custom_session_name FROM session_table ORDER BY id")
    if err:
        return [], err
    if rows is None:
        return [], "no sessions table"
    result = []
    for r in rows:
        d = dict(r)
        # session_type: 1 = sync, 2 = backup (observed); fallback to sync
        st = int(d.get("session_type", 0) or 0)
        result.append({
            "id": d.get("id", 0),
            "connId": d.get("conn_id", 0),
            "shareName": str(d.get("share_name", "")),
            "remotePath": str(d.get("remote_path", "")),
            "syncFolder": str(d.get("sync_folder", "")),
            "status": int(d.get("status", 0) or 0),
            "error": int(d.get("error", 0) or 0),
            "isDaemonEnable": int(d.get("is_daemon_enable", 0) or 0),
            "isEncryption": int(d.get("is_encryption", 0) or 0),
            "syncDirection": int(d.get("sync_direction", 0) or 0),
            "sessionType": st,
            "sessionKind": "backup" if st == 2 else "sync",
            "customSessionName": str(d.get("custom_session_name", "") or ""),
        })
    return result, None


def read_system_table():
    db = DB_DIR / "sys.sqlite"
    rows, err = safe_query(db, "SELECT key, value FROM system_table")
    if err or not rows:
        return {}
    return {str(r["key"]): str(r["value"]) for r in rows}


def read_fstat():
    db = DB_DIR / "file-status.sqlite"
    rows, err = safe_query(db, "SELECT syncStatus, COUNT(*) as cnt FROM fstatinfo GROUP BY syncStatus")
    counts = {}
    if rows is not None and not err:
        for r in rows:
            counts[int(r["syncStatus"])] = int(r["cnt"])
    # unsynced = syncStatus != 0 (0 = synced, 2 = unsynced/error per observed)
    unsynced_count = sum(v for k, v in counts.items() if k != 0)
    # also total
    total_rows, _ = safe_query(db, "SELECT COUNT(*) as c FROM fstatinfo")
    total = 0
    if total_rows and len(total_rows) > 0:
        total = int(total_rows[0]["c"] or 0)
    # get sample unsynced paths (limit 25)
    unsynced_files = []
    if unsynced_count > 0:
        sample, _ = safe_query(db, "SELECT path, syncStatus, fileType FROM fstatinfo WHERE syncStatus != 0 ORDER BY path LIMIT 25")
        if sample:
            for r in sample:
                unsynced_files.append({
                    "path": str(r["path"]),
                    "syncStatus": int(r["syncStatus"]),
                    "fileType": int(r["fileType"]),
                })
    return {
        "counts": counts,
        "unsyncedCount": unsynced_count,
        "total": total,
        "unsyncedFiles": unsynced_files,
    }


def read_history(limit=25):
    db = DB_DIR / "history.sqlite"
    rows, err = safe_query(db, "SELECT session_id, action, update_time, is_dir, name, path, sync_folder, is_not_synced, not_synced_reason FROM history_table ORDER BY update_time DESC LIMIT ?", (limit,))
    if err or not rows:
        return [], err
    result = []
    for r in rows:
        result.append({
            "sessionId": int(r["session_id"] or 0),
            "action": int(r["action"] or 0),
            "updateTime": int(r["update_time"] or 0),
            "isDir": int(r["is_dir"] or 0),
            "name": str(r["name"] or ""),
            "path": str(r["path"] or ""),
            "syncFolder": str(r["sync_folder"] or ""),
            "isNotSynced": int(r["is_not_synced"] or 0),
            "notSyncedReason": int(r["not_synced_reason"] or 0),
        })
    return result, None


def pid_running(pid_file):
    if not pid_file.exists():
        return False, 0
    try:
        text = pid_file.read_text().strip()
        # pid file format may be "pid=\"1234\"" or just number
        if "pid" in text:
            # parse pid= \"1234\" or pid=1234
            import re
            m = re.search(r"(\d+)", text)
            if m:
                pid = int(m.group(1))
            else:
                return False, 0
        else:
            pid = int(text.split()[0])
        # check /proc
        return (Path(f"/proc/{pid}").exists(), pid)
    except Exception:
        return False, 0


def daemon_status():
    daemon_pid_file = HOME / ".SynologyDrive" / "daemon.pid"
    running, pid = pid_running(daemon_pid_file)
    ui_pid_file = HOME / ".SynologyDrive" / "ui.pid"
    ui_running, ui_pid = pid_running(ui_pid_file)
    # also check via pgrep if pid file stale
    if not running:
        # fallback check ps
        import subprocess
        try:
            out = subprocess.run(["pgrep", "-f", "cloud-drive-daemon"], capture_output=True, text=True, timeout=2)
            if out.stdout.strip():
                running = True
                try:
                    pid = int(out.stdout.strip().split()[0])
                except:
                    pass
        except:
            pass
    return running, pid, ui_running, ui_pid


def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("limit", nargs="?", default=25, type=int)
    args = parser.parse_args()
    limit = max(1, min(100, args.limit))

    # installed check: launcher exists + data dir
    installed = (Path("/opt/Synology/SynologyDrive/bin/launcher").exists() or (HOME / ".SynologyDrive" / "SynologyDrive.app").exists())
    data_exists = (DB_DIR / "sys.sqlite").exists()

    daemon_running, daemon_pid, ui_running, ui_pid = daemon_status()

    conn, conn_err = read_connection()
    sessions, sess_err = read_sessions()
    fstat = read_fstat()
    history, hist_err = read_history(limit)
    system_tbl = read_system_table()

    # connection status interpretation
    # status 0 = ok, linked 1 = linked
    # error codes unknown
    linked = False
    conn_status = -1
    conn_error = 0
    server_name = ""
    server_ip = ""
    username = ""
    host_name = ""
    if conn:
        server_name = str(conn.get("server_name", ""))
        server_ip = str(conn.get("server_ip", ""))
        username = str(conn.get("username", ""))
        host_name = str(conn.get("host_name", ""))
        conn_status = int(conn.get("status", -1) or 0)
        conn_error = int(conn.get("error", 0) or 0)
        linked = int(conn.get("linked", 0) or 0) == 1

    # Determine overall sync state
    # syncing if daemon.log recent activity < 60s shows PullEvent/ PushEvent?
    # For v1, syncing = daemon_running and unsyncedCount >0 and recent history update within 5min
    syncing = False
    if daemon_running and history:
        now = int(time.time())
        # if most recent history update within 120s, consider syncing
        if history[0]["updateTime"] and (now - history[0]["updateTime"] < 120):
            # if unsyncedCount small but history active, still show syncing
            syncing = True
        # alternative: check daemon.log mtime recent?
        try:
            daemon_log = LOG_DIR / "daemon.log"
            if daemon_log.exists():
                mtime = daemon_log.stat().st_mtime
                if now - mtime < 5:
                    syncing = True
        except:
            pass

    # Build payload
    payload = {
        "ok": True,
        "installed": bool(installed),
        "dataExists": bool(data_exists),
        "daemonRunning": bool(daemon_running),
        "daemonPid": daemon_pid,
        "uiRunning": bool(ui_running),
        "uiPid": ui_pid,
        "linked": bool(linked),
        "connectionStatus": conn_status,
        "connectionError": conn_error,
        "connectionErrorText": conn_err or "",
        "serverName": server_name,
        "serverIp": server_ip,
        "username": username,
        "hostName": host_name,
        "systemTable": system_tbl,
        "sessions": sessions,
        "sessionsError": sess_err or "",
        "fstat": fstat,
        "history": history,
        "historyError": hist_err or "",
        "syncing": bool(syncing),
        "timestamp": int(time.time()),
    }

    # human status text
    if not installed:
        payload["statusText"] = "Not installed"
    elif not data_exists:
        payload["statusText"] = "Not configured"
    elif not daemon_running:
        payload["statusText"] = "Daemon stopped"
    elif not linked:
        payload["statusText"] = "Not linked"
    elif conn_status != 0:
        payload["statusText"] = f"Connection error {conn_error}"
    elif syncing:
        payload["statusText"] = "Syncing"
    elif fstat["unsyncedCount"] > 0:
        payload["statusText"] = f"{fstat['unsyncedCount']} unsynced"
    else:
        payload["statusText"] = "Up to date"

    print(json.dumps(payload))


if __name__ == "__main__":
    main()
