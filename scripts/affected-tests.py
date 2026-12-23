#!/usr/bin/env python3
"""Diff → đúng những file test chạm tới nó (đi theo import, kể cả gián tiếp).

Vì sao: full suite có khi treo cả chục phút vì một test cũ, nên hay bị bỏ hẳn; còn
đoán thư mục thì sót test ở feature khác dùng chung widget vừa sửa.

  affected-tests.py --repo /path/app                    # working tree so với HEAD
  affected-tests.py --repo /path/app --range HEAD~1..HEAD
  affected-tests.py --repo /path/app --run              # chạy luôn, hết giờ thì dọn

Không theo được: route gọi bằng chuỗi, DI theo tên, asset. File đổi mà KHÔNG test nào
chạm tới được in riêng: đó là chỗ chưa có gì canh.
"""
import argparse, os, re, signal, subprocess, sys
from collections import defaultdict

ap = argparse.ArgumentParser()
ap.add_argument("--repo", default=".")
ap.add_argument("--range")
ap.add_argument("--run", action="store_true")
ap.add_argument("--timeout", type=int, default=300, help="giây cho cả lượt chạy")
args = ap.parse_args()
root = os.path.realpath(args.repo)
os.chdir(root)


def git(*cmd):
    return subprocess.run(["git", *cmd], capture_output=True, text=True, check=True).stdout.splitlines()


if args.range:
    changed = set(git("diff", "--name-only", args.range))
else:
    changed = set(git("diff", "--name-only", "HEAD")) | set(git("ls-files", "-o", "--exclude-standard"))
changed = {f for f in changed if f.endswith(".dart") and f.startswith(("lib/", "test/"))}
if not changed:
    print("✅ không có file Dart nào đổi trong lib/ hoặc test/")
    sys.exit(0)

package = re.search(r"^name:\s*(\S+)", open("pubspec.yaml").read(), re.M).group(1)
directive = re.compile(r"""^\s*(?:import|export|part)\s+(?!of\b)[^;]*;""", re.M)
quoted = re.compile(r"""['"]([^'"]+\.dart)['"]""")
importers = defaultdict(set)
for base in ("lib", "test"):
    for folder, _, names in os.walk(base):
        for name in names:
            if not name.endswith(".dart"):
                continue
            path = os.path.join(folder, name)
            for line in directive.findall(open(path, encoding="utf-8").read()):
                for uri in quoted.findall(line):      # nhiều uri = import có điều kiện
                    if uri.startswith(f"package:{package}/"):
                        importers["lib/" + uri.split("/", 1)[1]].add(path)
                    elif ":" not in uri:
                        importers[os.path.normpath(os.path.join(folder, uri))].add(path)

tests, uncovered = set(), []
for start in sorted(changed):
    seen, queue = {start}, [start]
    while queue:
        for up in importers[queue.pop()] - seen:
            seen.add(up)
            queue.append(up)
    hit = {f for f in seen if f.endswith("_test.dart") and os.path.exists(f)}
    tests |= hit
    if not hit and start.startswith("lib/") and os.path.exists(start):
        uncovered.append(start)

total = sum(n.endswith("_test.dart") for _, _, ns in os.walk("test") for n in ns)
print(f"🎯 {len(changed)} file đổi → {len(tests)}/{total} file test")
for f in sorted(tests):
    print("  ", f)
if uncovered:
    print("⚠️  không test nào chạm tới:")
    for f in uncovered:
        print("  ", f)
if not args.run or not tests:
    sys.exit(0)

# Nhóm tiến trình riêng: hết giờ thì giết cả flutter_tester con, không để zombie ăn CPU.
p = subprocess.Popen(["flutter", "test", "--timeout", "60s", *sorted(tests)], start_new_session=True)
try:
    sys.exit(p.wait(timeout=args.timeout))
except subprocess.TimeoutExpired:
    os.killpg(p.pid, signal.SIGKILL)
    print(f"⏱ quá {args.timeout}s → đã dừng. Tên test in cuối cùng ở trên là test bị treo.")
    sys.exit(124)
except KeyboardInterrupt:
    os.killpg(p.pid, signal.SIGKILL)
    raise
