"""devtool_report.py TOOL DIR: the few lines of a devtool.sh run worth reading; the complete files stay in DIR."""
import collections, csv, pathlib, re, statistics, sys

def cts(t):
    r = re.findall(r"Test case '([^']+)'\.\.\r?\n(?:.*\n)*?  (Pass|Fail|NotSupported|\w*Warning|\w*Error|Crash|Timeout|Waived|Pending) \((.*)\)", t)
    ran = t.count("\nTest case '") + t.startswith("Test case '")
    if len(r) != ran: r.append(('?', 'NoResult', f'{ran} cases started, {len(r)} with a result: crash or hang, read app.txt'))
    out = [' '.join(f'{k} {v}' for k, v in sorted(collections.Counter(x[1] for x in r).items())) or 'NO CASE RAN']
    return out + [f'{s} {n}: {d}' for n, s, d in r if s not in ('Pass', 'NotSupported')]

def vuids(t):
    c = collections.Counter(re.findall(r'^Validation \w+: \[ ([\w-]+) \]', t, re.M))
    return [f'{n}x {k}' for k, n in c.most_common(20)] or ['no message']

def frames(rows):
    g = collections.defaultdict(list)
    for x in rows: g[x['Application']].append(x)
    out = []
    for k, v in g.items():
        b = [float(x['MsBetweenPresents']) for x in v if x['MsBetweenPresents'] != 'NA']
        shown = sum(x['MsBetweenDisplayChange'] != 'NA' for x in v)
        out.append(f"{k}: {len(v)} presents, {shown} shown, median {statistics.median(b) if b else 0:.2f} ms")
    return out or ['no program seen: OpenGL programs are invisible to PresentMon']

if __name__ == '__main__':
    tool, d = sys.argv[1], pathlib.Path(sys.argv[2]); raw = (d / 'app.txt').read_bytes() if (d / 'app.txt').exists() else b''
    t = raw.decode('utf-16' if raw[:2] == b'\xff\xfe' else 'utf-8', 'replace').replace('\r', '')
    if tool == 'cts': L = cts(t)
    elif tool == 'validate': L = vuids(t)
    elif tool == 'frames': L = frames(csv.DictReader((d / 'frames.csv').open(encoding='utf-8-sig')) if (d / 'frames.csv').exists() else [])
    elif tool == 'debug': L = t[t.rfind('Last event'):].split('\n')[:40] if 'Last event' in t else ['ended without a crash'] + t.split('\n')[-5:]
    elif tool == 'hang':
        y = ''.join(f.read_text(errors='replace') for f in d.rglob('cdl_dump.yaml')); c = re.split(r'\n\s+-  # Command:\n', y)
        L = [' '.join(re.findall(r'\n?\s+(?:name|state): (\w+)', x)[:2]) for x in c[1:]] + t.split('\n')[-3:] if y else ['no hang report'] + t.split('\n')[-5:]
    elif tool == 'pix': L = (d / 'events.csv').read_text('utf-8-sig').split('\n')[:40] if (d / 'events.csv').exists() else t.split('\n')[-8:]
    else: L = t.split('\n')[-5:]
    print('\n'.join(x[:240] for x in L if x.strip()))
    print('files:', ' '.join(sorted(f.name for f in d.iterdir() if f.name not in ('run.cmd', 'exit.txt'))))
