#!/usr/bin/env python3
"""Keeps the VPS in step with GitHub. Runs every minute from /etc/cron.d/rentals-update.

New code on main: its tests run first, then the server is rebuilt. If it is not healthy, the
version before comes back. A new GitHub release with an APK named ...-<version>-b<build>.apk is
put on the download page. Nothing on GitHub can reach the VPS; the VPS only reads from GitHub.
"""
import fcntl, hashlib, json, os, re, shutil, subprocess, sys, tarfile, time, urllib.request

REPO = 'Mrkittunaik/hyderabadi-rentals'
ROOT = '/opt/rentals'
LIVE, NEXT, STATE = f'{ROOT}/live', f'{ROOT}/next', f'{ROOT}/state.json'
IMAGE = 'rentals-rentals'


def log(text):
    print(time.strftime('%Y-%m-%d %H:%M:%S'), text, flush=True)


def get(url, limit=200_000_000):
    q = urllib.request.Request(url, headers={'User-Agent': 'rentals-update'})
    with urllib.request.urlopen(q, timeout=60) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise RuntimeError('download is too big')
    return data


def run(*cmd, **kw):
    r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600, **kw)
    return r.returncode, r.stdout.decode(errors='replace')


def out(*cmd):
    code, text = run(*cmd)
    return text.strip() if code == 0 else ''


def tree(folder):
    """One hash for everything in a folder."""
    h = hashlib.sha256()
    for base, dirs, files in os.walk(folder):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(base, f)
            h.update(os.path.relpath(p, folder).encode() + b'\0')
            with open(p, 'rb') as x:
                h.update(hashlib.sha256(x.read()).digest())
    return h.hexdigest()


def start(folder, build=True):
    cmd = ['docker', 'compose', '-p', 'rentals', '-f', f'{folder}/docker-compose.yml', 'up', '-d']
    code, text = run(*cmd, *(['--build'] if build else ['--no-build', '--force-recreate']))
    if code:
        return text[-800:]
    for _ in range(45):
        s = out('docker', 'inspect', 'rentals', '--format', '{{.State.Health.Status}} {{.RestartCount}}')
        if s == 'healthy 0':
            return ''
        if s.startswith('unhealthy') or not s.endswith(' 0'):
            break
        time.sleep(2)
    return 'not healthy: ' + run('docker', 'logs', '--tail', '15', 'rentals')[1][-800:]


def code(state):
    refs = get(f'https://github.com/{REPO}/info/refs?service=git-upload-pack', 5_000_000).decode(errors='replace')
    m = re.search(r'([0-9a-f]{40}) refs/heads/main\b', refs)
    if not m or m[1] == state.get('seen'):
        return
    sha = m[1]
    shutil.rmtree(NEXT, ignore_errors=True)
    os.makedirs(NEXT)
    pack = f'{ROOT}/next.tar.gz'
    with open(pack, 'wb') as f:
        f.write(get(f'https://codeload.github.com/{REPO}/tar.gz/{sha}'))
    with tarfile.open(pack) as t:
        for x in t:
            path = x.name.split('/', 1)[-1]
            if x.isfile() and path.startswith('server/') and '..' not in path.split('/'):
                to = os.path.join(NEXT, path[len('server/'):])
                os.makedirs(os.path.dirname(to), exist_ok=True)
                with open(to, 'wb') as f:
                    shutil.copyfileobj(t.extractfile(x), f)
    os.remove(pack)
    state['seen'] = sha
    new = tree(NEXT)
    if new == state.get('tree'):
        return log(f'{sha[:7]}: no server change')
    log(f'{sha[:7]}: testing')
    bad, text = run('docker', 'run', '--rm', '--network', 'none', '-e', 'NODE_NO_WARNINGS=1', '-v', f'{NEXT}:/app:ro', '-w', '/app', 'node:24-alpine', 'node', '--test', 'test/api.test.mjs')
    if bad:
        state['failed'] = sha
        return log(f'{sha[:7]}: tests failed, kept the running version\n{text[-1500:]}')
    # The running version keeps a name of its own, or Docker would drop it.
    kept = run('docker', 'tag', f'{IMAGE}:latest', f'{IMAGE}:previous')[0] == 0
    error = start(NEXT)
    if error:
        state['failed'] = sha
        log(f'{sha[:7]}: did not start, going back\n{error}')
        if kept and os.path.isdir(LIVE):
            run('docker', 'tag', f'{IMAGE}:previous', f'{IMAGE}:latest')
            error = start(LIVE, build=False)
            log(f'PREVIOUS VERSION DID NOT START\n{error}' if error else 'previous version is back')
        return
    shutil.rmtree(LIVE, ignore_errors=True)
    os.rename(NEXT, LIVE)
    state.update(live=sha, tree=new, failed=None)
    log(f'{sha[:7]}: live')


def app(state):
    r = json.loads(get(f'https://api.github.com/repos/{REPO}/releases/latest', 2_000_000))
    for a in r['assets']:
        m = re.fullmatch(r'[\w-]+-(\d+\.\d+\.\d+)-b(\d+)\.apk', a['name'])
        if not m or int(m[2]) <= state.get('apk', 0):
            continue
        data = get(a['browser_download_url'])
        if a.get('digest') and a['digest'] != 'sha256:' + hashlib.sha256(data).hexdigest():
            raise RuntimeError('the APK did not download correctly')
        run('docker', 'exec', '-i', 'rentals', 'sh', '-c', 'cat > /data/apk/new.part', input=data)
        notes = (r.get('body') or '').strip().split('\n\n')[0][:900]
        bad, text = run('docker', 'exec', 'rentals', 'node', 'server.mjs', 'release', '/data/apk/new.part', m[1], m[2], notes)
        run('docker', 'exec', 'rentals', 'rm', '-f', '/data/apk/new.part')
        if bad and 'build number above' not in text:
            raise RuntimeError(text[-600:])
        state['apk'] = int(m[2])
        log(f'app {m[1]} (build {m[2]}): ' + ('already there' if bad else 'on the download page'))


def main():
    lock = open(f'{ROOT}/update.lock', 'w')
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return
    try:
        state = json.load(open(STATE))
    except FileNotFoundError:
        state = {}
    before = json.dumps(state)
    jobs = [code] + ([app] if time.localtime().tm_min % 3 == 0 or '--app' in sys.argv else [])
    for job in jobs:
        try:
            job(state)
        except Exception as e:  # the next minute tries again
            log(f'{job.__name__}: {type(e).__name__}: {e}')
    if json.dumps(state) != before:
        with open(STATE + '.new', 'w') as f:
            json.dump(state, f)
        os.replace(STATE + '.new', STATE)


main()
