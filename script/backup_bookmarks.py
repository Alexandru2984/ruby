#!/usr/bin/env python3
"""Root-only, online SQLite snapshots, encrypted off-host copy and restore proof."""
import configparser
import datetime as dt
import fcntl
import hashlib
import json
import os
from pathlib import Path
import pwd
import re
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile

SOURCE = Path('/home/micu/ruby_on_rails')
STORAGE = Path('/var/lib/bookmarks/storage')
DESTINATION = Path('/var/backups/bookmarks/scheduled')
STATE = Path('/var/lib/bookmarks-backup')
RUNTIME = Path('/run/bookmarks-backup')
CONFIG = Path('/home/micu/.config/rclone/rclone.conf')
REMOTE = 'gdrive-vps-crypt:bookmarks/ruby.micutu.com'
DATABASES = tuple(f'production{suffix}.sqlite3' for suffix in ('', '_cache', '_queue', '_cable'))
RECOVERY_FILES = {
    'recovery/master.key': Path('/etc/bookmarks/master.key'),
    'recovery/bookmarks.env': Path('/etc/bookmarks/bookmarks.env'),
    'recovery/credentials.yml.enc': SOURCE / 'config/credentials.yml.enc',
    'recovery/bookmarks.service': Path('/etc/systemd/system/bookmarks.service'),
    'recovery/nginx-site.conf': Path('/etc/nginx/sites-available/ruby.micutu.com'),
    'recovery/nginx-privacy.conf': Path('/etc/nginx/conf.d/ruby-bookmarks-privacy.conf'),
}
ALLOWED = {'manifest.json', 'source.bundle', *RECOVERY_FILES, *(f'data/{name}' for name in DATABASES)}
ARCHIVE_NAME = re.compile(r'bookmarks-\d{8}T\d{6}Z-[0-9a-f]{12}\.tar\.gz\Z')
MAX_RESTORE_BYTES = 4 * 1024**3


def digest(path):
    value = hashlib.sha256()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(1024**2), b''):
            value.update(chunk)
    return value.hexdigest()


def check_database(path):
    with sqlite3.connect(f'file:{path}?mode=ro', uri=True, timeout=30) as db:
        if db.execute('PRAGMA integrity_check').fetchall() != [('ok',)]:
            raise RuntimeError('SQLite integrity check failed')
        if db.execute('PRAGMA foreign_key_check').fetchone():
            raise RuntimeError('SQLite foreign key check failed')


def snapshot(source, target):
    with sqlite3.connect(f'file:{source}?mode=ro', uri=True, timeout=30) as origin:
        with sqlite3.connect(target) as destination:
            origin.backup(destination, pages=256, sleep=0.05)
    os.chmod(target, 0o600)
    check_database(target)


def validate_crypt():
    account = pwd.getpwnam('micu')
    metadata = CONFIG.lstat()
    if CONFIG.is_symlink() or metadata.st_uid != account.pw_uid or metadata.st_mode & 0o077:
        raise RuntimeError('rclone configuration must be owned by micu and private')
    config = configparser.RawConfigParser()
    config.read(CONFIG)
    crypt = config['gdrive-vps-crypt']
    if (crypt.get('type') != 'crypt' or crypt.get('remote') != 'gdrive:VPS-Backups-Encrypted'
            or crypt.get('filename_encryption', 'standard') != 'standard'
            or crypt.get('directory_name_encryption', 'true').lower() == 'false'
            or crypt.get('no_data_encryption', 'false').lower() == 'true'
            or not crypt.get('password') or config['gdrive'].get('type') != 'drive'):
        raise RuntimeError('Refusing a destination without the expected Google Drive encryption')
    return account


def rclone(*arguments, stdin=None, stdout=None):
    command = ['/usr/sbin/runuser', '-u', 'micu', '--', '/usr/bin/rclone',
               '--config', str(CONFIG), '--cache-dir', str(RUNTIME / 'cache'),
               '--retries', '3', '--low-level-retries', '3', '--contimeout', '15s',
               '--timeout', '90s', '--log-level', 'ERROR', *arguments]
    # No inherited RCLONE_* overrides may disable encryption or redirect data.
    result = subprocess.run(command, stdin=stdin, stdout=stdout or subprocess.PIPE,
                            stderr=subprocess.PIPE, timeout=900,
                            env={'PATH': '/usr/sbin:/usr/bin:/bin', 'HOME': '/home/micu', 'LANG': 'C.UTF-8'})
    if result.returncode:
        # Provider errors can contain user metadata; keep logs to an exit status.
        raise RuntimeError(f'Encrypted backup transfer failed ({result.returncode})')
    return result.stdout


def restore_archive(archive, target):
    """Never extract arbitrary tar paths, links, devices or unbounded members."""
    seen = set()
    total = 0
    with tarfile.open(archive, 'r:gz') as bundle:
        for member in bundle:
            if member.name not in ALLOWED or member.name in seen or not member.isfile():
                raise RuntimeError('Unexpected backup archive member')
            total += member.size
            if total > MAX_RESTORE_BYTES or member.size < 0:
                raise RuntimeError('Backup exceeds restore size limit')
            seen.add(member.name)
            path = target / member.name
            path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            with bundle.extractfile(member) as origin, open(path, 'xb') as output:
                shutil.copyfileobj(origin, output)
            os.chmod(path, 0o600)
    if seen != ALLOWED:
        raise RuntimeError('Backup is missing required recovery files')
    manifest = json.loads((target / 'manifest.json').read_text())
    if manifest.get('format') != 1 or set(manifest.get('sha256', {})) != ALLOWED - {'manifest.json'}:
        raise RuntimeError('Invalid backup manifest')
    for name, expected in manifest['sha256'].items():
        if digest(target / name) != expected:
            raise RuntimeError('Restored file checksum mismatch')
    for name in DATABASES:
        check_database(target / 'data' / name)
    subprocess.run(['/usr/bin/git', 'bundle', 'list-heads', str(target / 'source.bundle')],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
    return manifest


def write_status(value):
    temporary = STATE / 'status.tmp'
    temporary.write_text(json.dumps(value, indent=2) + '\n')
    os.chmod(temporary, 0o600)
    temporary.replace(STATE / 'status.json')


def run():
    if os.geteuid() != 0:
        raise RuntimeError('Run through the root-owned bookmarks-backup service')
    os.umask(0o077)
    for directory in (DESTINATION, STATE, RUNTIME):
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    with open(STATE / 'backup.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        previous = json.loads((STATE / 'status.json').read_text()) if (STATE / 'status.json').exists() else {}
        try:
            perform_backup()
        except Exception as error:
            write_status({'ok': False, 'failed_at': dt.datetime.now(dt.timezone.utc).isoformat(),
                          'error_type': type(error).__name__, 'last_verified_at': previous.get('verified_at') or previous.get('last_verified_at')})
            raise


def perform_backup():
    account = validate_crypt()
    # Only this cache directory is accessible to the unprivileged OAuth process.
    RUNTIME.chmod(0o711)
    cache = RUNTIME / 'cache'
    cache.mkdir(exist_ok=True, mode=0o700)
    os.chown(cache, account.pw_uid, account.pw_gid)
    git = ['/usr/bin/git', '-c', f'safe.directory={SOURCE}', '-c', 'pack.threads=1', '-C', str(SOURCE)]
    dirty = subprocess.check_output([*git, 'status', '--porcelain', '--untracked-files=no'], timeout=30)
    if dirty.strip():
        raise RuntimeError('Commit application changes before creating a source backup')
    revision = subprocess.check_output([*git, 'rev-parse', 'HEAD'], text=True, timeout=30).strip()
    now = dt.datetime.now(dt.timezone.utc)
    filename = f"bookmarks-{now.strftime('%Y%m%dT%H%M%SZ')}-{revision[:12]}.tar.gz"
    archive = DESTINATION / filename
    if archive.exists():
        raise RuntimeError('A backup with this timestamp already exists')
    with tempfile.TemporaryDirectory(prefix='.stage-', dir=DESTINATION) as temporary:
        stage = Path(temporary)
        (stage / 'data').mkdir(mode=0o700)
        for name in DATABASES:
            snapshot(STORAGE / name, stage / 'data' / name)
        for name, origin in RECOVERY_FILES.items():
            target = stage / name
            target.parent.mkdir(exist_ok=True, mode=0o700)
            if not origin.is_file():
                raise RuntimeError('A required recovery file is missing')
            shutil.copyfile(origin, target)
            target.chmod(0o600)
        subprocess.run([*git, 'bundle', 'create', str(stage / 'source.bundle'), '--all'],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
        manifest = {'format': 1, 'created_at': now.isoformat(), 'source_commit': revision,
                    'sha256': {name: digest(stage / name) for name in sorted(ALLOWED - {'manifest.json'})}}
        (stage / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
        pending = stage / 'upload.tar.gz'
        with tarfile.open(pending, 'w:gz') as bundle:
            for name in sorted(ALLOWED):
                bundle.add(stage / name, arcname=name, recursive=False)
        with pending.open('rb') as payload:
            rclone('rcat', f'{REMOTE}/{filename}', stdin=payload)
        downloaded = stage / 'download.tar.gz'
        with downloaded.open('xb') as output:
            rclone('cat', f'{REMOTE}/{filename}', stdout=output)
        checksum = digest(pending)
        if digest(downloaded) != checksum:
            raise RuntimeError('Downloaded backup differs from uploaded archive')
        restored = stage / 'restored'
        restored.mkdir(mode=0o700)
        restore_archive(downloaded, restored)
        pending.replace(archive)
    write_status({'ok': True, 'verified_at': dt.datetime.now(dt.timezone.utc).isoformat(),
                  'source_commit': revision, 'archive': filename, 'sha256': checksum,
                  'bytes': archive.stat().st_size, 'remote': REMOTE, 'databases_checked': len(DATABASES)})
    # Retain the latest 30 task-owned objects. Never prune sibling projects.
    names = json.loads(rclone('lsjson', REMOTE, '--files-only', '--max-depth', '1'))
    owned = sorted(entry['Name'] for entry in names if ARCHIVE_NAME.fullmatch(entry['Name']))
    for name in owned[:-30]:
        rclone('deletefile', f'{REMOTE}/{name}')
    local = sorted(path for path in DESTINATION.iterdir() if path.is_file() and ARCHIVE_NAME.fullmatch(path.name))
    for path in local[:-30]:
        path.unlink()
    print(f'Encrypted Google Drive backup downloaded and restored successfully: 4 databases, source {revision[:12]}, {archive.stat().st_size} bytes.')


if __name__ == '__main__':
    try:
        run()
    except Exception as error:
        print(f'Bookmark backup failed: {type(error).__name__}. Inspect service configuration and status.json.', file=sys.stderr)
        sys.exit(1)
