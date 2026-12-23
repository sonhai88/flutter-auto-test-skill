#!/usr/bin/env python3
"""API SPEC vs REALITY probe (v2.2.0) — chạy TRƯỚC khi ghép API vào app.

Check 14 (api-contract-audit) soi log của app SAU khi đã code. Script này đi
trước một bước: đọc OpenAPI/Swagger JSON, gọi thật mọi endpoint GET của một
nhóm (tag) bằng token thật, rồi so từng field với schema. Mọi lệch mà nếu để
tới lúc chạy app mới thấy sẽ tốn một vòng debug.

Graduate từ phiên ghép chat lsite-mobile (2026-09-29) — bắt được trước khi code:
  - endpoint trả 500 cho mọi input (`conversation-detail`)
  - `content` khai string nhưng trả object với vài `type`
  - `type` ngoài danh sách tài liệu (16, 18), nội dung rỗng
  - datetime 2 định dạng: `…Z` (UTC) ở endpoint này, naive JST ở endpoint kia
  - cùng tên key, chỗ này có giá trị, chỗ lồng nhau lại null
    (`messages[].created_at` vs `messages[].reply_message.created_at`)

KHÔNG bao giờ gọi POST/PUT/PATCH/DELETE — thao tác ghi test qua app + ledger
(xem test-ledger.sh).

Usage:
  api-spec-probe.py --spec <url|file> --base <url> --tag "App - Chat 1_1" \
      [--token T | --token-env VAR] [--param room_id=12 --param message_id=34 ...] \
      [--basic user:pass] [--out report.md] [--sample 20]

Giá trị tham số bắt buộc lấy theo thứ tự: --param > `example` trong spec.
Thiếu cả hai → endpoint bị SKIP (ghi rõ thiếu gì). Exit 1 nếu có 5xx.
"""
import argparse
import json
import os
import re
import sys
import subprocess
import time
import urllib.parse

ISO_Z = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$")
ISO_OFFSET = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?[+-]\d{2}:?\d{2}$")
NAIVE = re.compile(r"^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}(\.\d+)?$")
HTML_ENTITY = re.compile(r"&(#\d+|[a-zA-Z]+);")
HTML_TAG = re.compile(r"</?[a-zA-Z][^>]*>")


def curl(url, headers=(), basic=None):
    """Gọi qua `curl` chứ không `urllib`: Python bản python.org trên macOS
    không có sẵn bộ chứng chỉ (CERTIFICATE_VERIFY_FAILED), curl thì có."""
    cmd = ["curl", "-s", "-g", "--max-time", "30", "-w", "\n%{http_code}", url]
    for header in headers:
        cmd += ["-H", header]
    if basic:
        cmd += ["-u", basic]
    out = subprocess.run(cmd, capture_output=True).stdout
    raw, _, code = out.rpartition(b"\n")
    return int(code or 0), raw


def load_spec(src, basic):
    if os.path.exists(src):
        with open(src) as f:
            return json.load(f)
    status, raw = curl(src, basic=basic)
    if status != 200:
        sys.exit(f"Không tải được spec ({status}): {src}")
    return json.loads(raw)


def resolver(spec):
    comps = spec.get("components", {}).get("schemas", {}) or spec.get("definitions", {})

    def resolve(node, depth=0):
        if depth > 12 or not isinstance(node, (dict, list)):
            return node
        if isinstance(node, list):
            return [resolve(x, depth + 1) for x in node]
        if "$ref" in node:
            return resolve(comps.get(node["$ref"].split("/")[-1], {}), depth + 1)
        return {k: resolve(v, depth + 1) for k, v in node.items()}

    return resolve


def kind(value):
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "boolean"
    if isinstance(value, int):
        return "integer"
    if isinstance(value, float):
        return "number"
    if isinstance(value, str):
        return "string"
    if isinstance(value, list):
        return "array"
    return "object"


def type_ok(declared, actual):
    if declared is None or actual == "null":
        return True
    if declared == "number" and actual in ("integer", "number"):
        return True
    return declared == actual


class Probe:
    def __init__(self, sample):
        self.sample = sample
        self.findings = []            # (severity, path, message)
        self.key_nullness = {}        # key -> {path: set(kinds)}
        self.datetime_formats = {}    # format -> set(paths)
        self.undoc = {}               # parent path -> set(keys)

    def add(self, severity, path, message):
        # Gộp chỉ số mảng: lỗi ở messages[0..19] là cùng một lỗi.
        entry = (severity, re.sub(r"\[\d+\]", "[]", path), message)
        if entry not in self.findings:
            self.findings.append(entry)

    def observe_leaf(self, path, key, value):
        # Chuẩn hoá chỉ số mảng để các phần tử cùng vị trí gộp về một path.
        norm = re.sub(r"\[\d+\]", "[]", path)
        self.key_nullness.setdefault(key, {}).setdefault(norm, set()).add(kind(value))
        if isinstance(value, str):
            fmt = ("iso-utc(Z)" if ISO_Z.match(value) else
                   "iso-offset" if ISO_OFFSET.match(value) else
                   "naive(no-tz)" if NAIVE.match(value) else None)
            if fmt:
                self.datetime_formats.setdefault(fmt, set()).add(norm)
            if HTML_ENTITY.search(value) or HTML_TAG.search(value):
                self.add("WARN", norm, f"chuỗi chứa HTML/entity thô: {value[:60]!r}")

    def walk(self, schema, value, path):
        schema = schema or {}
        declared = schema.get("type")
        actual = kind(value)

        if actual == "null":
            if schema and schema.get("nullable") is False:
                self.add("DRIFT", path, "null nhưng spec khai non-nullable")
            return
        if not type_ok(declared, actual):
            self.add("DRIFT", path, f"spec khai `{declared}`, thật trả `{actual}`")
        documented = documented_values(schema)
        if documented and isinstance(value, int) and not isinstance(value, bool) \
                and value not in documented:
            self.add("DRIFT", path, f"giá trị {value} ngoài danh sách mô tả {sorted(documented)}")
        enum = schema.get("enum")
        if enum and not isinstance(value, (dict, list)) and value not in enum:
            self.add("DRIFT", path, f"giá trị {value!r} ngoài enum {enum}")

        if isinstance(value, dict):
            props = schema.get("properties") or {}
            if props:
                for key in props:
                    if key not in value:
                        self.add("MISSING", f"{path}.{key}", "spec khai nhưng response không có")
                for key in value:
                    if key not in props:
                        self.undoc.setdefault(re.sub(r"\[\d+\]", "[]", path), set()).add(key)
            for key, child in value.items():
                child_path = f"{path}.{key}"
                if isinstance(child, (dict, list)):
                    self.walk(props.get(key), child, child_path)
                else:
                    self.observe_leaf(child_path, key, child)
                    self.walk(props.get(key), child, child_path)
        elif isinstance(value, list):
            items = schema.get("items") or {}
            for i, item in enumerate(value[: self.sample]):
                self.walk(items, item, f"{path}[{i}]")

    def finalize(self):
        for parent, keys in self.undoc.items():
            self.add("UNDOC", parent, "response có, spec không khai: " + ", ".join(sorted(keys)))
        self.cross_checks()
        self.findings.sort(key=lambda f: SEVERITY_ORDER.index(f[0]))

    def cross_checks(self):
        # Cùng tên key: path này luôn có giá trị, path khác lại null → nhánh lồng
        # nhau bị máy chủ bỏ trống (vd reply_message.created_at).
        for key, paths in self.key_nullness.items():
            filled = [p for p, kinds in paths.items() if kinds - {"null"}]
            empty = [p for p, kinds in paths.items() if kinds == {"null"}]
            if filled and empty:
                self.add("NULL-NEST", ", ".join(sorted(empty)[:3]),
                         f"`{key}` null ở đây nhưng có giá trị ở {sorted(filled)[0]}")
        if len(self.datetime_formats) > 1:
            detail = "; ".join(f"{fmt}: {sorted(p)[0]}" for fmt, p in self.datetime_formats.items())
            self.add("TIME", "*", f"trộn định dạng thời gian — {detail}")


SEVERITY_ORDER = ["NULL-NEST", "DRIFT", "TIME", "MISSING", "WARN", "UNDOC"]


def documented_values(schema):
    """`1 = text, 2 = ảnh, …` trong description → {1, 2, …}. Tài liệu hay liệt
    kê mã theo cách này thay vì `enum`, nên giá trị lạ (type 16, 18) lọt."""
    text = schema.get("description") or ""
    values = {int(v) for v in re.findall(r"(?<![\w.])(\d+)\s*=", text)}
    return values if len(values) >= 3 else None


def response_schema(op):
    for code in ("200", "201"):
        content = op.get("responses", {}).get(code, {}).get("content", {})
        for body in content.values():
            return body.get("schema")
        if "schema" in op.get("responses", {}).get(code, {}):
            return op["responses"][code]["schema"]
    return None


def build_query(op, params):
    query, missing = [], []
    for p in op.get("parameters", []):
        if p.get("in") != "query":
            continue
        name = p["name"]
        schema = p.get("schema", {})
        value = params.get(name, params.get(name.rstrip("[]")))
        if value is None and p.get("required"):
            value = p.get("example", schema.get("example"))
        if value is None:
            if p.get("required"):
                missing.append(name)
            continue
        if isinstance(value, list):
            query.extend((name, str(v)) for v in value)
        else:
            query.append((name, str(value).lower() if isinstance(value, bool) else str(value)))
    return query, missing


def call(base, path, query, token):
    url = base.rstrip("/") + path + ("?" + urllib.parse.urlencode(query) if query else "")
    headers = ["Accept: application/json"]
    if token:
        headers.append(f"Authorization: Bearer {token}")
    started = time.time()
    status, raw = curl(url, headers)
    elapsed = int((time.time() - started) * 1000)
    try:
        body = json.loads(raw)
    except ValueError:
        body = raw[:200].decode(errors="replace")
    return url, status, elapsed, body


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--spec", required=True)
    ap.add_argument("--base", required=True)
    ap.add_argument("--tag", required=True, help="tên tag OpenAPI (khớp chuỗi con)")
    ap.add_argument("--token")
    ap.add_argument("--token-env")
    ap.add_argument("--basic", help="user:pass nếu trang spec cần HTTP Basic")
    ap.add_argument("--param", action="append", default=[], help="name=value (lặp được; a,b → mảng)")
    ap.add_argument("--sample", type=int, default=20, help="số phần tử mảng soi mỗi lượt")
    ap.add_argument("--out")
    args = ap.parse_args()

    token = args.token or (os.environ.get(args.token_env) if args.token_env else None)
    params = {}
    for item in args.param:
        name, _, value = item.partition("=")
        params[name] = value.split(",") if name.endswith("[]") else value

    spec = load_spec(args.spec, args.basic)
    resolve = resolver(spec)
    lines = [f"# API spec probe — `{args.tag}`", "",
             f"base: `{args.base}` · {time.strftime('%Y-%m-%d %H:%M')}", ""]
    all_formats = {}
    summary = {"ok": 0, "drift": 0, "5xx": 0, "skip": 0, "4xx": 0}

    for path, methods in spec.get("paths", {}).items():
        op = methods.get("get")
        if not op or not any(args.tag in t for t in op.get("tags", [])):
            continue
        op = resolve(op)
        query, missing = build_query(op, params)
        title = f"## GET {path}"
        if missing:
            summary["skip"] += 1
            lines += [title, f"SKIP — thiếu giá trị cho: {', '.join(missing)} (truyền `--param`)", ""]
            continue

        url, status, elapsed, body = call(args.base, path, query, token)
        lines.append(f"{title}  → **{status}** ({elapsed}ms)")
        if status == 0:
            summary["4xx"] += 1
            lines += ["- 🟠 không kết nối được (timeout / mạng)", ""]
            continue
        if status >= 500:
            summary["5xx"] += 1
            if isinstance(body, dict):
                where = f"{body.get('file', '').split('/')[-1]}:{body.get('line', '')}"
                lines.append(f"- 🔴 5xx: `{body.get('message')}` {body.get('exception', '')} {where}")
            lines.append("")
            continue
        if status >= 400:
            summary["4xx"] += 1
            lines += [f"- 🟠 {status}: `{json.dumps(body, ensure_ascii=False)[:200]}`", ""]
            continue

        probe = Probe(args.sample)
        schema = response_schema(op) or {}
        probe.walk(schema, body, "$")
        probe.finalize()
        for fmt, paths in probe.datetime_formats.items():
            all_formats.setdefault(fmt, set()).update(f"{path} {p}" for p in paths)
        # Vỏ `{status, message, data}` hay gặp: `data` có dữ liệu mà spec rỗng →
        # UNDOC ở cả cây, vẫn đáng đọc.
        if probe.findings:
            summary["drift"] += 1
            for severity, where, message in probe.findings[:40]:
                lines.append(f"- `{severity}` `{where}` — {message}")
            if len(probe.findings) > 40:
                lines.append(f"- … +{len(probe.findings) - 40} dòng nữa")
        else:
            summary["ok"] += 1
            lines.append("- ✅ khớp spec")
        lines.append("")

    head = (f"**Tổng:** ✅ {summary['ok']} khớp · ⚠️ {summary['drift']} lệch · "
            f"🔴 {summary['5xx']} lỗi 5xx · 🟠 {summary['4xx']} 4xx · ⏭ {summary['skip']} bỏ qua")
    if len(all_formats) > 1:
        head += "\n\n**⏰ Định dạng thời gian lệch giữa các endpoint** — app phải đọc múi giờ riêng từng chỗ:\n" + \
            "\n".join(f"- `{fmt}`: {', '.join(sorted(p)[:3])}" for fmt, p in all_formats.items())
    lines.insert(4, head)
    lines.insert(5, "")
    report = "\n".join(lines)
    if args.out:
        with open(args.out, "w") as f:
            f.write(report)
        print(f"→ {args.out}", file=sys.stderr)
    print(report)
    sys.exit(1 if summary["5xx"] else 0)


if __name__ == "__main__":
    main()
