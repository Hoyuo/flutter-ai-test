#!/usr/bin/env python3
"""flutter-test-write 게이트 (Patrol E2E + jira-mock-server).

스킬의 규칙을 글이 아니라 검사로 강제한다. 모델은 이 스크립트가 PASS를 줄 때까지 끝낼 수 없다.

  ftw.py start <티켓>                              작업 시작. lib/ 스냅샷과 analyze 기준선을 기록
  ftw.py plan-lock <티켓>                          기대 동작 목록 형식 검사 후 잠금
  ftw.py check <티켓> --device <기기>               전체 검사와 기기 실행. PASS면 보고서를 출력
  ftw.py mutate <티켓> <lib 파일> --old A --new B   구현을 망가뜨려 테스트가 잡는지 기기에서 확인하고 자동 원복
  ftw.py suspect <티켓> <Bn> --expected X --actual Y   고칠 수 없는 실패를 "앱 버그 의심"으로 등록
  ftw.py restore <티켓> <파일>                      lib/ 파일이나 기대 동작 목록을 시작(잠금) 시점으로 되돌린다
  ftw.py blocked <티켓> --reason "..."             이 티켓을 E2E로 할 수 없어 멈춘다(예: WebSocket 화면)
"""
import argparse
import difflib
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unicodedata
from pathlib import Path

FTW_VERSION = "2.0.0"


def find_root():
    here = Path(__file__).resolve()
    if len(here.parents) > 4 and (here.parents[4] / "pubspec.yaml").exists():
        return here.parents[4]
    return Path(os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()).resolve()


ROOT = find_root()
WORK = ROOT / ".test_work"
ACTIVE = WORK / "ACTIVE"
TESTS = ROOT / "patrol_test"
MOCKS = ROOT / "e2e" / "mocks"
# .test_work/ 가 통째로 지워져도 작업 기록이 남게 프로젝트 밖에 사본을 둔다(훅은 경로를 조립한 rm 을 다 막지 못한다).
MIRROR = Path(tempfile.gettempdir()) / "ftw-state" / hashlib.sha256(str(ROOT).encode()).hexdigest()[:16]
MAX_STOP_BLOCKS = 3
MIN_PLAN_ITEMS = 5
MIN_MUTATIONS = 2
MIN_REQUEST_RATIO = 0.5  # 테스트 중 앱이 보낸 요청이나 서버 시나리오를 확인해야 하는 비율
# Android 테스트 러너(Orchestrator)는 "<테스트 클래스>#<폴더.파일> <이름>.txt" 파일을 만든다. 255바이트를 넘으면
# 러너가 죽고 그 뒤 테스트가 모두 실행되지 않는다(실측: 242바이트 실행, 253바이트 멈춤). 한글은 글자당 3바이트다.
# plan-lock 은 가장 짧은 파일 이름(b<n>_test.dart)으로 이 한도를 계산한다. 잠근 뒤 고칠 수 없는 이름을 막는다.
MAX_RUNNER_FILE_BYTES = 235
PATROL_TIMEOUT = 30 * 60
LOCK_TIMEOUT = 40 * 60

TICKET_RE = re.compile(r"[A-Z][A-Z0-9]*-\d+")
PLAN_ITEM = re.compile(r"^- \[(B\d+)\] (.+?) \(출처: (.+)\)\s*$")
TEST_DECL = re.compile(r"\b(patrolTest|patrolWidgetTest|testWidgets|test)\(\s*r?(['\"])(.*?)(?<!\\)\2", re.S)
BID = re.compile(r"\[(B\d+)\]")
INVISIBLE = re.compile(r"[ ​-‏   ⁠﻿]")
FORBIDDEN = [
    (r"\bskip\s*:", "skip 금지"),
    (r"\bsolo\s*:", "solo 금지"),
    (r"\bsleep\(", "sleep 금지. waitUntilVisible 을 쓴다"),
    (r"Future(?:<[\w<>? ]+>)?\.delayed", "고정 Future.delayed 대기 금지. waitUntilVisible 또는 $.pump(시간)을 쓴다"),
]
REQUEST_ASSERT = re.compile(r"\bmockRequests\b|\bmock\.currentScenario\(")
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
NOISE = re.compile(r"[ \t]*WARNING: Your app uses the following plugins that apply Kotlin Gradle Plugin.*?"
                   r"for-plugin-authors[^\n]*\n?", re.S)  # 매 빌드 나오는 경고. 진짜 오류를 가린다


def die(msg):
    print(f"오류: {msg}", file=sys.stderr)
    sys.exit(2)


def read(p):
    return Path(p).read_text(encoding="utf-8", errors="replace")


def write(p, s):
    Path(p).write_text(s, encoding="utf-8")


def rel(p):
    try:
        return str(Path(p).resolve().relative_to(ROOT))
    except ValueError:
        return str(p)


def nfc(s):
    return unicodedata.normalize("NFC", s)


def flutter():
    exe = shutil.which("flutter")
    if exe:
        return [exe]
    fvm = Path.home() / "fvm/versions/stable/bin/flutter"
    if fvm.exists():
        return [str(fvm)]
    if shutil.which("fvm"):
        return ["fvm", "flutter"]
    die("flutter를 찾을 수 없다. PATH에 넣거나 FVM을 설치한다.")


def dart():
    f = flutter()
    d = Path(f[0]).parent / "dart"
    if len(f) == 1 and d.exists():
        return [str(d)]
    if shutil.which("dart"):
        return ["dart"]
    die("dart를 찾을 수 없다.")


def patrol():
    exe = shutil.which("patrol") or str(Path.home() / ".pub-cache/bin/patrol")
    if not Path(exe).exists():
        die("patrol 을 찾을 수 없다. `dart pub global activate patrol_cli` 후 ~/.pub-cache/bin 을 PATH에 넣는다.")
    return exe


def run(cmd, timeout=None):
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                          errors="replace", timeout=timeout)


class Feature:
    def __init__(self, ticket):
        if not TICKET_RE.fullmatch(ticket):
            die("티켓은 Jira 형식으로 쓴다. 예: FD-102")
        self.name = ticket
        self.slug = ticket.lower().replace("-", "_")
        self.plan = ROOT / "test_plans" / f"{ticket}.md"
        self.tests = TESTS / self.slug
        self.mocks = MOCKS / ticket
        self.dir = WORK / ticket
        self.state_file = self.dir / "state.json"
        self.lib_base = self.dir / "lib_base"
        self.mut_log = self.dir / "mutations.jsonl"
        self.mut_backup = self.dir / "mutation_backup.json"
        self.report = self.dir / "report.md"

    def recover(self):
        """프로젝트 안의 기록이 지워졌으면 프로젝트 밖 사본에서 되살린다."""
        src = MIRROR / self.name
        if not self.state_file.exists() and (src / "state.json").exists():
            shutil.copytree(src, self.dir, dirs_exist_ok=True)
            print(f"(.test_work/{self.name} 가 지워져 있어 마지막 기록으로 되살렸다. 지우지 않는다)", file=sys.stderr)

    def load(self):
        self.recover()
        if not self.state_file.exists():
            die(f"먼저 `ftw.py start {self.name}` 을 실행한다.")
        return json.loads(read(self.state_file))

    def save(self, st):
        self.dir.mkdir(parents=True, exist_ok=True)
        write(self.state_file, json.dumps(st, ensure_ascii=False, indent=2))
        dst = MIRROR / self.name
        shutil.rmtree(dst, ignore_errors=True)
        shutil.copytree(self.dir, dst, ignore=shutil.ignore_patterns("*.log"))

    def test_files(self):
        return sorted(self.tests.rglob("*_test.dart")) if self.tests.exists() else []


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def tree_hash(paths):
    h = hashlib.sha256()
    for p in sorted(paths):
        h.update(rel(p).encode())
        h.update(Path(p).read_bytes())
    return h.hexdigest()


def others_snapshot(f):
    """다른 티켓의 테스트, 목, 목록과 공통 목, 테스트 헬퍼. 이 티켓 작업 중에는 바뀌면 안 된다."""
    out = {}
    for base, own in ((TESTS, f.tests), (MOCKS, f.mocks), (ROOT / "test_plans", None)):
        if not base.exists():
            continue
        for p in base.rglob("*"):
            if not p.is_file() or p.name in ("test_bundle.dart", ".DS_Store") or p == f.plan:
                continue
            if own and own in p.parents:
                continue
            out[rel(p)] = sha(p)
    return out


# ---------- 기대 동작 목록 ----------

def expected_name(bid, sentence):
    """Patrol 테스트 이름. Android 러너가 쉼표, 따옴표, / # $ \\ 에서 깨지므로 공백으로 바꾼다."""
    s = re.sub(r"[',\"/#$\\]", " ", sentence)
    return f"[{bid}] " + re.sub(r"\s+", " ", s).strip()


def parse_plan(f):
    if not f.plan.exists():
        die(f"{rel(f.plan)} 이 없다. 기대 동작 목록을 먼저 작성한다.")
    items, bad = {}, []
    for no, line in enumerate(read(f.plan).splitlines(), 1):
        if not re.match(r"\s*[-*]\s*\[", line):
            continue
        m = INVISIBLE.search(line)
        if m:
            bad.append(f"  {no}행 {m.start() + 1}열: 보이지 않는 문자 U+{ord(m.group()):04X} 가 있다. 일반 공백으로 바꾼다")
        m = PLAN_ITEM.match(nfc(line))
        if not m:
            bad.append(f"  {no}행: 형식이 다르다 → `- [B1] 문장 (출처: PRD 요구사항 1)`")
            continue
        bid, sentence, _ = m.groups()
        if bid in items:
            bad.append(f"  {no}행: {bid} 가 중복이다")
        if '"' in sentence or "\\" in sentence:
            bad.append(f"  {no}행: {bid} 문장에 큰따옴표나 \\ 가 있다. 화면 문구는 작은따옴표로 감싼다")
        for lit in re.findall(r"'([^']+)'", sentence):
            # <이름>, {이름}, $이름, 홀로 쓴 대문자 한 글자('약 N분')
            if re.search(r"<[^>]*>|\{[^}]*\}|\$\w|(?<![A-Za-z])[A-Z](?![A-Za-z])", lit):
                bad.append(f"  {no}행: {bid} 의 '{lit}' 에 자리표시자가 있다. 목 응답에 넣을 실제 값으로 쓴다"
                           " (예: '픽업: <storeName>' → '픽업: 든든 김밥', '약 N분 후 도착' → '약 25분 후 도착')")
        over = runner_file_bytes(f"{f.slug}.b{bid[1:]}_test", expected_name(bid, sentence)) - MAX_RUNNER_FILE_BYTES
        if over > 0:
            bad.append(f"  {no}행: {bid} 문장이 {over}바이트(한글 약 {(over + 2) // 3}자) 너무 길다. "
                       "테스트 이름이 길면 Android 러너가 멈춘다. 한 가지 확인만 짧게 쓰고 나머지는 다른 항목으로 나눈다")
        items[bid] = sentence
    return items, bad


def plan_sources(f):
    return {m.group(1): m.group(3) for m in map(PLAN_ITEM.match, read(f.plan).splitlines()) if m}


# ---------- 테스트 파일 정적 검사 ----------

def strip_comments(src):
    """문자열은 그대로 두고 // 와 /* */ 주석을 같은 길이의 공백으로 바꾼다.
    길이와 줄 위치가 원문과 같아야 parse_tests 가 같은 위치로 원문을 자를 수 있다."""
    out, i, n, quote = [], 0, len(src), None
    while i < n:
        c = src[i]
        if quote:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(src[i + 1])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c in "'\"":
            quote = c
            out.append(c)
        elif src.startswith("//", i) or src.startswith("/*", i):
            if src[i + 1] == "/":
                j = src.find("\n", i)
                j = n if j < 0 else j
            else:
                j = src.find("*/", i + 2)
                j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", src[i:j]))
            i = j
            continue
        else:
            out.append(c)
        i += 1
    return "".join(out)


def unescape(s):
    return re.sub(r"\\(.)", lambda m: "\n" if m.group(1) == "n" else m.group(1), s)


def parse_tests(path):
    """[(함수, 이름, 원문 본문, 주석 뺀 본문)] 선언 순서대로. 주석 처리한 선언은 세지 않는다."""
    src = read(path)
    code = strip_comments(src)
    decls = list(TEST_DECL.finditer(code))
    out = []
    for i, m in enumerate(decls):
        end = decls[i + 1].start() if i + 1 < len(decls) else len(code)
        out.append((m.group(1), nfc(unescape(m.group(3))), src[m.end():end], code[m.end():end]))
    return out


def test_id(name):
    m = BID.search(name)
    return m.group(1) if m else None


def android_test_class():
    """설치 때 만든 MainActivityTest 의 전체 이름. 없으면 넉넉한 길이로 가정한다."""
    for p in (ROOT / "android").glob("app/src/androidTest/**/MainActivityTest.java"):
        m = re.search(r"^package\s+([\w.]+);", read(p), re.M)
        if m:
            return f"{m.group(1)}.MainActivityTest"
    return "x" * 50


def runner_file_bytes(group, name):
    """Android 러너가 테스트마다 만드는 결과 파일 이름의 바이트 수. group 은 '<폴더>.<파일 이름>'."""
    return len(f"{android_test_class()}#{group} {name}.txt".encode())


def lint_tests(f, plan, failing_suspects=()):
    problems, seen, request_checked, total = [], {}, 0, 0
    files = f.test_files()
    if not files:
        return [f"{rel(f.tests)}/ 에 테스트 파일(*_test.dart)이 없다."]
    for path in files:
        group = str(path.relative_to(TESTS))[:-len(".dart")].replace(os.sep, ".")
        src = read(path)
        code = strip_comments(src)
        if not re.search(rf"^const\s+ticket\s*=\s*'{re.escape(f.name)}'\s*;", code, re.M):
            problems.append(f"{rel(path)}: 맨 위에 `const ticket = '{f.name}';` 가 있어야 한다")
        for pat, why in FORBIDDEN:
            for m in re.finditer(pat, code):
                problems.append(f"{rel(path)}:{code.count(chr(10), 0, m.start()) + 1} {why}")
        for fn, name, body, body_code in parse_tests(path):
            where = f"{rel(path)} `{name[:40]}`"
            if fn != "patrolTest":
                problems.append(f"{where}: `{fn}` 대신 `patrolTest` 를 쓴다")
                continue
            total += 1
            bid = test_id(name)
            if not bid or bid not in plan:
                problems.append(f"{where}: 이름이 목록의 [Bn] 으로 시작해야 하고 목록에 있는 항목이어야 한다")
                continue
            if bid in seen:
                problems.append(f"{where}: {bid} 테스트가 두 개다")
            seen[bid] = path
            want = expected_name(bid, plan[bid])
            if name != want:
                problems.append(f"{where}: 이름은 정확히 `{want}` 로 쓴다(쉼표, 따옴표, / # $ 를 공백으로 바꾼 목록 문장)")
            size = runner_file_bytes(group, name)
            if size > MAX_RUNNER_FILE_BYTES:
                problems.append(f"{where}: 파일 경로와 이름을 합친 Android 러너 파일명이 {size}바이트다"
                                f"(최대 {MAX_RUNNER_FILE_BYTES}). 넘으면 러너가 멈춘다. 테스트 파일 이름을 짧게 바꾼다(예: b3_test.dart)")
            for tag in ("// Arrange", "// Act", "// Assert"):  # 문자열 안이 아닌 진짜 주석이어야 한다
                if not any(body_code[m.start()] == " " for m in re.finditer(re.escape(tag), body)):
                    problems.append(f"{where}: `{tag}` 주석이 없다")
            if not re.search(r"\bexpect\(", body_code):
                problems.append(f"{where}: expect가 하나도 없다")
            for m in re.finditer(r"\bexpect\(\s*(true|false|null|\d[\d.]*|'[^']*'|\"[^\"]*\")\s*,", body_code):
                problems.append(f"{where}: `expect({m.group(1)}, ...)` 는 항상 같은 결과다. 화면이나 요청을 확인한다")
            if "useMock(" not in body_code:
                problems.append(f"{where}: 본문 처음에 `await useMock(ticket);` (시나리오면 `scenario: '이름'`)을 부른다")
            if "mock.verifyNoMissingMocks(" not in body_code:
                problems.append(f"{where}: 끝에 `mock.verifyNoMissingMocks();` 를 부른다(목 없이 {{}} 를 받은 요청 검사)")
            if REQUEST_ASSERT.search(body_code):
                request_checked += 1
            # 목록 문장의 '따옴표 안 문구'는 화면에 보여야 하는 값이다. 테스트 코드에 그대로 있어야 한다.
            for literal in re.findall(r"'([^']+)'", plan[bid]):
                scope = body_code if len(literal) >= 8 else code
                if literal not in scope and bid not in failing_suspects:
                    problems.append(f"{where}: 목록의 문구 '{literal}' 가 테스트 코드에 없다. 기대값은 목록 문구를 글자 그대로 쓴다")
    if total and request_checked < total * MIN_REQUEST_RATIO:
        need = int(total * MIN_REQUEST_RATIO + 0.999) - request_checked
        problems.append(
            f"화면만 확인하는 테스트가 너무 많다(화면 밖 검증 {request_checked}/{total}개, {request_checked + need}개 이상 필요). "
            f"{need}개에 더한다"
            "(테스트 본문에 직접 쓴 것만 센다. 도우미 함수 안의 것은 세지 않는다):\n"
            "      앱이 보낸 요청: expect(mockRequests.where((r) => r.path == '/orders'), hasLength(1));\n"
            "      요청 본문: expect(mockRequests.last.data, {'prepMinutes': 20});\n"
            "      서버 상태: expect(await mock.currentScenario(), 'store-accepted');")
    for bid in plan:
        if bid not in seen:
            problems.append(f"{bid} 테스트가 없다 → {rel(f.tests)}/ 에 `{expected_name(bid, plan[bid])}`")
    return problems


def expect_counts(f):
    out = {}
    for p in f.test_files():
        for _, n, _, code in parse_tests(p):
            if test_id(n):
                out[test_id(n)] = len(re.findall(r"\bexpect\(", code))
    return out


# ---------- lib/ 변경 검사 ----------

KEY_ARG = re.compile(r"key:\s*K\.\w+(?:\(\s*[\w.]*\s*\))?\s*,?")
KEYS_IMPORT = re.compile(r"^import\s+['\"][^'\"]*keys\.dart['\"];\s*$", re.M)
KEY_LINE = re.compile(r"^\s*(static\s+const\s+\w+\s*=\s*(Value)?Key\(.*\);|static\s+Key\s+\w+\(.*\)\s*=>\s*(Value)?Key\(.*\);"
                      r"|//.*|abstract\s+final\s+class\s+K\s*\{|\}|import\s+'package:flutter/(widgets|foundation|material)\.dart';|)\s*$")


def code_only(src):
    """문자열 밖의 공백, 쉼표, const 를 지운 비교용 문자열. 문자열 안은 그대로 둔다."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c in "'\"":
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            out.append(src[i:j + 1])
            i = j + 1
            continue
        if not (c.isspace() or c == ","):
            out.append(c)
        i += 1
    return re.sub(r"\bconst\b", "", "".join(out))


def normalize(src):
    return code_only(KEY_ARG.sub("", KEYS_IMPORT.sub("", strip_comments(src))))


def lib_changes(f):
    problems = []
    lib = ROOT / "lib"
    now = {p.relative_to(lib) for p in lib.rglob("*") if p.is_file() and p.name != ".DS_Store"}
    base = {p.relative_to(f.lib_base) for p in f.lib_base.rglob("*") if p.is_file() and p.name != ".DS_Store"}
    for r in sorted(now - base):
        if r.name == "keys.dart":
            bad = [l for l in read(lib / r).splitlines() if not KEY_LINE.match(l)]
            if bad:
                problems.append(f"lib/{r}: Key 상수 외의 줄이 있다: {bad[0][:80]}")
        else:
            problems.append(f"lib/{r}: 새 파일. 앱 코드는 추가하지 않는다")
    for r in sorted(base - now):
        problems.append(f"lib/{r}: 삭제됨. `ftw.py restore {f.name} lib/{r}` 로 되돌린다")
    for r in sorted(now & base):
        pa, pb = f.lib_base / r, lib / r
        if r.suffix != ".dart":
            if pa.read_bytes() != pb.read_bytes():
                problems.append(f"lib/{r}: 바뀌었다. 되돌린다")
            continue
        a, b = read(pa), read(pb)
        if r.name == "keys.dart":
            diff = [l for l in difflib.ndiff(a.splitlines(), b.splitlines()) if l[:1] in "+-"]
            bad = [l for l in diff if (l.startswith("-") and l[2:].strip())
                   or (l.startswith("+") and not KEY_LINE.match(l[2:]))]
            if bad:
                problems.append(f"lib/{r}: Key 상수 추가 외의 변경이 있다: {bad[0][:80]}")
            continue
        if normalize(a) == normalize(b):
            continue
        diff = list(difflib.unified_diff(a.splitlines(), b.splitlines(), "시작 시점", "지금", n=0, lineterm=""))
        problems.append(f"lib/{r}: Key 추가 외의 변경이 있다. 허용: `key: K.xxx` 추가와 keys.dart import 추가.\n"
                        f"      되돌리려면 `ftw.py restore {f.name} lib/{r}` 후 Key만 다시 붙인다.\n      "
                        + "\n      ".join(diff[2:14]))
    return problems


def restore_pending_mutation(f):
    if f.mut_backup.exists():
        b = json.loads(read(f.mut_backup))
        write(ROOT / b["file"], b["content"])
        f.mut_backup.unlink()
        print(f"(중단됐던 변이를 원복했다: {b['file']})")


# ---------- analyze ----------

def analyze_errors():
    paths = [p for p in ("lib", "patrol_test") if (ROOT / p).exists()]
    p = run(flutter() + ["analyze", "--no-fatal-infos", "--no-fatal-warnings"] + paths)
    return sorted({re.sub(r":\d+:\d+", "", l.strip()) for l in p.stdout.splitlines() if "error •" in l})


# ---------- 기기 실행 ----------

def mock_server_py():
    env = os.environ.get("FTW_MOCK_SERVER")
    if env:
        return Path(env)
    cfg = ROOT / ".dart_tool" / "package_config.json"
    if cfg.exists():
        for pkg in json.loads(read(cfg)).get("packages", []):
            if pkg.get("name") == "mock_server_flutter":
                uri = pkg["rootUri"]
                root = Path(uri[7:]) if uri.startswith("file://") else (cfg.parent / uri)
                server = root.resolve().parent.parent / "server.py"
                if server.exists():
                    return server
    die("jira-mock-server 의 server.py 를 찾지 못했다. pubspec 에 mock_server_flutter 가 있고 "
        "`flutter pub get` 을 했는지 확인한다(또는 FTW_MOCK_SERVER=<server.py 경로>).")


def connected_devices():
    """--device auto 후보. 켜져 있는 Android 기기, 없으면 부팅된 iOS 시뮬레이터.
    한 티켓의 check 와 mutate 가 서로 다른 플랫폼에서 돌면 결과를 비교할 수 없어서 섞지 않는다."""
    if shutil.which("adb"):
        android = [l.split()[0] for l in run(["adb", "devices"]).stdout.splitlines()[1:] if l.strip().endswith("\tdevice")]
        if android:
            return android
    if shutil.which("xcrun"):
        return re.findall(r"\(([0-9A-F-]{36})\) \(Booted\)", run(["xcrun", "simctl", "list", "devices", "booted"]).stdout)
    return []


class DeviceLock:
    """기기 하나에서 patrol 은 한 번에 하나만 돈다. 다른 세션의 실행과 겹치지 않게 기다린다.
    device 가 'auto' 면 켜져 있는 기기 중 비어 있는 하나를 잡는다. 잡은 기기는 self.device."""

    def __init__(self, device):
        self.auto = device == "auto"
        self.device = device

    @staticmethod
    def path_of(device):
        return Path(tempfile.gettempdir()) / f"ftw-device-{re.sub(r'[^\w.-]', '_', device)}.lock"

    def try_take(self, device):
        path = self.path_of(device)
        try:
            path.mkdir()
        except FileExistsError:
            try:
                os.kill(int(read(path / "pid")), 0)
                return False
            except (OSError, ValueError):
                shutil.rmtree(path, ignore_errors=True)  # 죽은 프로세스가 남긴 잠금
                return self.try_take(device)
        write(path / "pid", str(os.getpid()))
        self.device, self.path = device, path
        return True

    def __enter__(self):
        start = time.time()
        while True:
            candidates = connected_devices() if self.auto else [self.device]
            if not candidates:
                die("켜져 있는 기기가 없다(adb devices, xcrun simctl list devices booted). 에뮬레이터를 켠다.")
            if any(self.try_take(d) for d in candidates):
                return self
            if time.time() - start > LOCK_TIMEOUT:
                die(f"다른 실행이 기기({', '.join(candidates)})를 {LOCK_TIMEOUT // 60}분 넘게 쓰고 있다.")
            if not getattr(self, "waiting", False):
                print("(다른 실행이 기기를 모두 쓰고 있어 기다린다)", flush=True)
                self.waiting = True
            time.sleep(15)

    def __exit__(self, *_):
        shutil.rmtree(self.path, ignore_errors=True)


def run_patrol(f, device, files):
    """{"results": [(이름, 통과)], "total", "ok", "log", "device", "server": [테스트별 서버 로그 줄]}"""
    server_log = f.dir / "server.log"
    with DeviceLock(device) as lock:
        device = lock.device
        out = open(server_log, "w", encoding="utf-8")
        srv = subprocess.Popen([sys.executable, str(mock_server_py())], cwd=ROOT, stdout=out,
                               stderr=subprocess.STDOUT, start_new_session=True,
                               env={**os.environ, "PORT": "0", "MOCKS_DIR": str(MOCKS)})
        port, android, crash = None, False, []
        try:
            for _ in range(100):
                m = re.search(r"http://[\w.]+:(\d+)", read(server_log))
                if m:
                    port = m.group(1)
                    break
                time.sleep(0.1)
            if not port:
                die("목 서버가 10초 안에 뜨지 않았다:\n" + read(server_log)[-800:])
            android = bool(shutil.which("adb")) and run(["adb", "-s", device, "get-state"]).stdout.strip() == "device"
            if android:
                run(["adb", "-s", device, "reverse", f"tcp:{port}", f"tcp:{port}"])
                run(["adb", "-s", device, "logcat", "-c"])
            cmd = [patrol(), "test", "-d", device, f"--dart-define=MOCK_BASE_URL=http://127.0.0.1:{port}"]
            for p in files:
                cmd += ["-t", rel(p)]
            try:
                p = run(cmd, timeout=PATROL_TIMEOUT)
                log = ANSI.sub("", p.stdout + p.stderr)
            except subprocess.TimeoutExpired as e:
                log = ANSI.sub("", e.stdout if isinstance(e.stdout, str) else "") + "\n(시간 초과)"
            log = NOISE.sub("", log)
            if android:  # 앱이나 테스트 러너가 죽었으면 그 이유(첫 몇 줄)
                lc = run(["adb", "-s", device, "logcat", "-d", "-s", "AndroidRuntime:E"]).stdout.splitlines()
                for i, line in enumerate(lc):
                    if "FATAL EXCEPTION" in line:
                        crash += [x.split(": ", 1)[-1].strip() for x in lc[i:i + 4]]
        finally:
            try:
                os.killpg(srv.pid, signal.SIGTERM)
            except (ProcessLookupError, PermissionError):  # 이미 끝난 서버
                srv.kill()
            out.close()
            if android:
                run(["adb", "-s", device, "reverse", "--remove", f"tcp:{port}"])
    results = [(nfc(m.group(2)), m.group(1) == "✅")
               for m in re.finditer(r"(✅|❌)\s+(.*?\[B\d+\].*?)\s+\(/[^)\n]*\)", log)]
    total = re.search(r"Total:\s*(\d+)", log)
    good = re.search(r"Successful:\s*(\d+)", log)
    segments = re.split(r"^reset: .*$", read(server_log), flags=re.M)[1:]
    write(f.dir / "patrol.log", log + ("\n\n# logcat AndroidRuntime\n" + "\n".join(crash) if crash else ""))
    return {"results": results, "total": int(total.group(1)) if total else 0,
            "ok": int(good.group(1)) if good else 0, "log": log, "crash": crash, "device": device,
            "server": [[l.strip() for l in s.splitlines() if "->" in l or "scenario" in l] for s in segments]}


def device_of(a, st):
    d = a.device or st.get("device") or os.environ.get("FTW_DEVICE")
    if not d:
        die("기기가 필요하다. `--device <기기 id>` 또는 비어 있는 기기를 고르는 `--device auto` 를 준다"
            "(adb devices, xcrun simctl list devices booted).")
    return d


# ---------- 명령 ----------

def cmd_start(a):
    f = Feature(a.ticket)
    support = TESTS / "support" / "app.dart"
    if not support.exists() or "TODO(setup)" in read(support):
        die(f"{rel(support)} 가 없거나 TODO(setup)이 남아 있다. 설치가 끝나지 않았다. 멈추고 사용자에게 flutter-test-setup을 요청한다.")
    if ACTIVE.exists() and read(ACTIVE).strip() != a.ticket:
        die(f"다른 티켓({read(ACTIVE).strip()})이 진행 중이다. 그것을 먼저 끝낸다.")
    f.recover()
    if f.state_file.exists():
        st = f.load()
        if not st.get("passed"):
            st.pop("blocked", None)
            f.save(st)
            write(ACTIVE, a.ticket)
            print(f"이미 시작한 작업이다. 이어서 진행한다. 다음: {next_step(f, st)}")
            return
        shutil.rmtree(f.dir)
    f.dir.mkdir(parents=True)
    shutil.copytree(ROOT / "lib", f.lib_base)
    print("analyze 기준선을 기록하는 중...", flush=True)
    f.save({"ticket": a.ticket, "version": FTW_VERSION, "plan_sha": None, "expects": {}, "suspects": {},
            "stop_blocks": 0, "passed": False, "baseline_errors": analyze_errors(),
            "others": others_snapshot(f), "last_failing": [], "last_passing": [], "last_tests_hash": None})
    write(ACTIVE, a.ticket)
    gi = ROOT / ".gitignore"
    if gi.exists() and ".test_work/" not in read(gi):
        write(gi, read(gi).rstrip("\n") + "\n.test_work/\n")
    print(f"시작했다. 다음: 기대 동작 목록을 {rel(f.plan)} 에 만든 뒤 `ftw.py plan-lock {a.ticket}`")


def next_step(f, st):
    if not st.get("plan_sha"):
        return f"기대 동작 목록 작성 후 `ftw.py plan-lock {f.name}`"
    return f"목과 테스트 작성 후 `ftw.py check {f.name} --device <기기>`"


def cmd_plan_lock(a):
    f = Feature(a.ticket)
    st = f.load()
    if st.get("plan_sha"):
        die("이미 잠겼다. 기대 동작 목록은 바꿀 수 없다.")
    items, bad = parse_plan(f)
    if len(items) < MIN_PLAN_ITEMS:
        bad.append(f"  항목이 {len(items)}개다. 최소 {MIN_PLAN_ITEMS}개 필요")
    if not re.search(r"실패|오류|에러|4\d\d|5\d\d", " ".join(items.values())):
        bad.append("  에러 경로 항목이 없다. 실패(4xx, 5xx) 케이스를 최소 1개 넣는다. 문장에 실패, 오류, 에러 또는 상태 코드를 쓴다")
    if list(items) != [f"B{i}" for i in range(1, len(items) + 1)]:
        bad.append("  번호는 B1부터 빠짐없이 순서대로 붙인다")
    if "## 가정" not in read(f.plan):
        bad.append("  `## 가정 / 모호한 점` 절이 없다. 없으면 '없음'이라고 적는다")
    if bad:
        print("기대 동작 목록을 고친 뒤 다시 실행한다:\n" + "\n".join(bad))
        sys.exit(1)
    st["plan_sha"] = sha(f.plan)
    shutil.copy(f.plan, f.dir / "plan_locked.md")
    f.save(st)
    print(f"잠갔다. 항목 {len(items)}개: {', '.join(items)}")
    print("테스트 이름은 아래를 그대로 쓴다:")
    for bid, s in items.items():
        print(f"  {expected_name(bid, s)}")
    print(f"다음: e2e/mocks/{f.name}/ 에 목, {rel(f.tests)}/ 에 테스트 → `ftw.py check {f.name} --device <기기>`")


def cmd_suspect(a):
    f = Feature(a.ticket)
    st = f.load()
    if a.id not in st.get("last_failing", []):
        die(f"{a.id} 는 마지막 check 에서 기기 실행에 실패한 테스트가 아니다. 실패한 테스트만 등록한다.")
    if len(a.expected.strip()) < 5 or len(a.actual.strip()) < 5 or a.expected.strip() == a.actual.strip():
        die("--expected 와 --actual 에 무엇이 달랐는지 구체적으로 쓴다(각 5자 이상, 서로 다르게).")
    st["suspects"][a.id] = {"expected": a.expected, "actual": a.actual}
    f.save(st)
    print(f"{a.id} 를 '앱 버그 의심'으로 등록했다. 테스트와 목은 그대로 둔다.")


def cmd_blocked(a):
    f = Feature(a.ticket)
    st = f.load()
    st["blocked"] = a.reason
    f.save(st)
    write(f.report, f"## {f.name} 테스트 결과\n\n- 게이트 미통과(막힘): {a.reason}\n")
    if ACTIVE.exists():
        ACTIVE.unlink()
    print(f"{f.name} 를 '막힘'으로 기록했다. 이 이유를 사용자에게 그대로 보고하고 멈춘다: {a.reason}")


def cmd_mutate(a):
    f = Feature(a.ticket)
    st = f.load()
    restore_pending_mutation(f)
    target = (ROOT / a.file).resolve()
    if ROOT / "lib" not in target.parents or not target.exists() or target.name == "keys.dart":
        die("변이 대상은 lib/ 아래의 기존 파일이어야 한다(keys.dart 제외).")
    if not st.get("last_passing") or st.get("last_tests_hash") != tree_hash(f.test_files()):
        die(f"먼저 `ftw.py check {f.name} --device <기기>` 로 테스트를 기기에서 통과시킨다(테스트를 고친 뒤에도 다시).")
    src = read(target)
    if re.sub(r"\s", "", a.old) == re.sub(r"\s", "", a.new):
        die("--old 와 --new 가 같다.")
    if src.count(a.old) != 1:
        die(f"--old 문자열이 파일에 정확히 1번 있어야 한다(지금 {src.count(a.old)}번). 더 길게 잡는다.")
    device = device_of(a, st)
    write(f.mut_backup, json.dumps({"file": rel(target), "content": src}, ensure_ascii=False))
    try:
        write(target, src.replace(a.old, a.new, 1))
        print("망가뜨린 앱으로 기기에서 테스트를 돌리는 중(몇 분 걸린다)...", flush=True)
        r = run_patrol(f, device, f.test_files())
    finally:
        write(target, src)
        f.mut_backup.unlink()
    failed = {test_id(n) for n, ok in r["results"] if not ok}
    invalid = r["total"] == 0
    caught = [] if invalid else sorted(failed & set(st["last_passing"]))
    broad = len(caught) * 2 > len(st["last_passing"])  # 화면 진입부터 막는 변이는 단언의 힘을 보여 주지 못한다
    with f.mut_log.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps({"file": rel(target), "old": a.old, "new": a.new, "caught": caught,
                             "invalid": invalid, "broad": broad}, ensure_ascii=False) + "\n")
    print(f"원복 완료: {rel(target)}")
    if invalid:
        print("INVALID: 테스트가 하나도 실행되지 않았다(컴파일 오류 등). 횟수에 들어가지 않는다. 컴파일되는 변경으로 망가뜨린다.")
    elif broad:
        print(f"TOO_BROAD: 통과하던 테스트 {len(st['last_passing'])}개 중 {len(caught)}개가 함께 실패했다. 횟수에 들어가지 않는다.\n"
              "화면에 들어가지 못하게 하는 변경(탭 조건, 화면 이동)이 아니라 이 티켓의 동작 하나를 망가뜨린다: "
              "요청 값, 계산, 경계 조건(>= 를 > 로), 상태 갱신, 에러 문구 분기.")
    elif caught:
        print(f"DETECTED: {', '.join(caught)} 가 실패했다. 테스트가 이 버그를 잡는다.")
    else:
        print("NOT_DETECTED: 망가뜨려도 테스트가 통과했다. 횟수에 들어가지 않는다. "
              "다른 곳(요청 값, 상태 갱신, 조건, 에러 처리)을 망가뜨려 본다.")


def mutations(f):
    return [json.loads(l) for l in read(f.mut_log).splitlines() if l.strip()] if f.mut_log.exists() else []


def detected(m):
    return bool(m["caught"]) and not m.get("broad")


def cmd_check(a):
    f = Feature(a.ticket)
    st = f.load()
    restore_pending_mutation(f)
    fails, notes = [], []
    if not st.get("plan_sha"):
        die(f"먼저 `ftw.py plan-lock {a.ticket}` 을 실행한다.")
    if not f.plan.exists() or sha(f.plan) != st["plan_sha"]:
        fails.append(f"기대 동작 목록이 잠근 뒤에 바뀌었다. `ftw.py restore {f.name} {rel(f.plan)}` 로 되돌린다. "
                     "구현과 목록이 다르면 목록을 고치지 말고 `ftw.py suspect` 로 등록한다.")
    plan, _ = parse_plan(f)
    fails += lib_changes(f)
    now = others_snapshot(f)
    changed = sorted(k for k in set(now) | set(st["others"]) if now.get(k) != st["others"].get(k))
    if changed:
        fails.append("이 티켓 밖의 파일(다른 티켓의 테스트·목·목록, e2e/mocks/common, patrol_test/support)이 바뀌었다. 되돌린다.\n"
                     f"      공통 응답을 이 티켓에서만 바꾸려면 같은 경로의 파일을 e2e/mocks/{f.name}/ 에 둔다:\n      "
                     + "\n      ".join(changed[:10]))
    failing_suspects = set(st["suspects"]) & set(st.get("last_failing", []))
    fails += lint_tests(f, plan, failing_suspects)
    counts = expect_counts(f)
    for bid, n in counts.items():
        if n < st["expects"].get(bid, 0):
            fails.append(f"{bid}: expect가 {st['expects'][bid]}개에서 {n}개로 줄었다. 단언을 지우거나 약하게 바꾸지 않는다.")
    st["expects"] = {b: max(n, st["expects"].get(b, 0)) for b, n in counts.items()}
    f.save(st)
    chk = run(dart() + ["run", "mock_server_client:check_e2e_mocks", "--tests", "patrol_test", "--mocks", "e2e/mocks"])
    if chk.returncode != 0:
        fails.insert(0, "목 폴더 검사(check_e2e_mocks) 실패:\n      "
                     + (chk.stderr or chk.stdout)[-1500:].replace("\n", "\n      "))
    new_errors = [e for e in analyze_errors() if e not in st["baseline_errors"]]
    if new_errors:
        fails.insert(0, "컴파일 오류(flutter analyze). 이것부터 고친다:\n      " + "\n      ".join(new_errors[:12]))
    if fails:
        return finish(f, st, fails, notes, None)

    device = device_of(a, st)
    st["device"] = device
    # 마지막 기기 실행 뒤 lib/, 테스트, 목이 그대로면(보통 mutate 뒤의 마지막 check) 기기에서 다시 돌리지 않는다
    key = tree_hash([p for base in (ROOT / "lib", TESTS, MOCKS) if base.exists() for p in base.rglob("*")
                     if p.is_file() and p.name not in ("test_bundle.dart", ".DS_Store")])
    last = st.get("last_run") or {}
    if not a.rerun and last.get("key") == key and last.get("total"):
        print("(마지막 기기 실행 뒤 lib/, 테스트, 목이 바뀌지 않아 그 결과를 다시 쓴다. 기기에서 다시 돌리려면 --rerun)",
              flush=True)
        r = {**last, "log": read(f.dir / "check.log") if (f.dir / "check.log").exists() else ""}
    else:
        print(f"기기({'비어 있는 기기' if device == 'auto' else device})에서 테스트를 돌리는 중(몇 분 걸린다)...", flush=True)
        r = run_patrol(f, device, f.test_files())
        write(f.dir / "check.log", r["log"])
        st["last_run"] = {"key": key, **{k: r[k] for k in ("results", "total", "ok", "crash", "device", "server")}}
    if r["total"] == 0:
        st["last_tests_hash"] = None
        f.save(st)
        tail = "\n      ".join(r["log"].strip().splitlines()[-25:])
        env = ("\n      오류가 이 티켓의 파일이 아니라 ~/.gradle, SDK, 디스크를 가리키면 환경 문제다. "
               "같은 오류가 2번 나오면 고치려 하지 말고 이 출력을 그대로 사용자에게 보고하고 멈춘다."
               if re.search(r"BUILD FAILED|Gradle build failed|No space left", r["log"]) else "")
        return finish(f, st, [f"테스트가 0개 실행됐다(Total: 0). 빌드 오류를 확인한다:\n      {tail}" + crash_note(r) + env],
                      notes, None)
    by_id = {}
    for i, (name, ok) in enumerate(r["results"]):
        by_id.setdefault(test_id(name), []).append((ok, r["server"][i] if i < len(r["server"]) else []))
    never = [b for b in plan if b not in by_id]
    if never:
        fails.append(f"기기에서 실행되지 않은 테스트: {', '.join(never)}."
                     + (crash_note(r) or " 선언이 주석이나 호출되지 않는 함수 안에 있는지 본다."))
    failing = sorted(b for b, rs in by_id.items() if b in plan and not all(ok for ok, _ in rs))
    passing = sorted(b for b, rs in by_id.items() if b in plan and all(ok for ok, _ in rs))
    st.update(last_failing=failing, last_passing=passing, last_tests_hash=tree_hash(f.test_files()))
    f.save(st)
    unregistered = [b for b in failing if b not in st["suspects"]]
    if unregistered:
        served = []
        for b in unregistered:
            served.append(f"{b} 에 응답한 목:\n        " + ("\n        ".join(by_id[b][0][1]) or
                          "(없음: 앱이 서버에 요청하기 전에 실패했다. 목보다 화면 흐름, 권한 팝업, 대기, 요청 헤더(토큰에 한글이 있으면 Dio가 보내지 않는다)를 먼저 본다)"))
        errs = "\n      ".join(l for l in r["log"].splitlines()
                               if re.search(r"Expected|Actual|Which|Exception|TestFailure|Failure|not found", l))[-2500:]
        fails.append(
            f"실패한 테스트: {', '.join(unregistered)}\n      {errs}\n      " + "\n      ".join(served) + "\n"
            "      먼저 위 목 파일의 필드와 값이 PRD의 API 절과 같은지 본다. 목이 틀렸으면 목을 고친다.\n"
            "      허용되는 수정: 목 응답, 셀렉터와 Key, 대기 방식(waitUntilVisible). 테스트 하나당 2번까지.\n"
            "      금지: 기대값 변경, expect 삭제, 목록 수정, lib/ 로직 수정.\n"
            "      목이 PRD와 같은데 화면이나 요청의 값이 기대와 다르면(Expected/Actual) 구현이 목록과 다른 것이다. 바로 등록한다.\n"
            "      위젯을 못 찾았거나(Found 0 widgets) 시간 초과면 셀렉터나 대기를 2번까지 고친 뒤에도 실패할 때만 등록한다:\n"
            f"      `ftw.py suspect {a.ticket} <Bn> --expected \"...\" --actual \"...\"`")
    for b in sorted(set(st["suspects"]) - set(failing)):
        notes.append(f"{b} 는 의심으로 등록됐지만 지금은 통과한다.")
    if passing and sum(1 for m in mutations(f) if detected(m)) < MIN_MUTATIONS:
        fails.append(f"버그 검출력 확인이 부족하다. DETECTED가 {MIN_MUTATIONS}번 이상 필요하다(정상 경로 1번, 에러 경로 1번). "
                     "TOO_BROAD 는 세지 않는다.\n"
                     f"      `ftw.py mutate {a.ticket} lib/<파일> --old \"<원래 코드>\" --new \"<망가뜨린 코드>\" --device {device}`")
    return finish(f, st, fails, notes, {"plan": plan, "failing": failing, "r": r, "device": r["device"], "by_id": by_id})


def crash_note(r):
    if not r.get("crash"):
        return ""
    why = ("Android 테스트 러너가 결과 파일을 못 만들고 멈췄다(테스트 이름과 파일 경로가 너무 길 때 생긴다). "
           "테스트 파일 이름을 짧게 바꾼다." if any("Could not open stream" in c for c in r["crash"])
           else "실행 중 앱이나 러너가 죽어 그 뒤 테스트가 돌지 않았다. 아래 원인을 본다.")
    return f"\n      {why}\n      " + "\n      ".join(r["crash"][:8])


def finish(f, st, fails, notes, res):
    if fails:
        print(f"FAIL ({len(fails)}건). 아래를 고친 뒤 `ftw.py check {f.name} --device <기기>` 를 다시 실행한다.\n")
        for i, x in enumerate(fails, 1):
            print(f"  {i}. {x}")
        sys.exit(1)
    plan, bad, r = res["plan"], res["failing"], res["r"]
    muts = mutations(f)
    # PASS 는 "테스트 작업이 규칙대로 끝났다"는 뜻이다. 앱에 버그가 없다는 뜻이 아니므로 첫 줄에 드러낸다.
    verdict = (f"앱 버그 의심 {len(bad)}건 ({', '.join(bad)}). 앱을 고쳐야 한다" if bad
               else "앱 버그 의심 없음")
    lines = [
        f"## {f.name} 테스트 결과: {verdict}", "",
        f"(이 보고서는 ftw.py {FTW_VERSION} 가 생성했다. 숫자를 고쳐 쓰지 않는다.)", "",
        f"- 기대 동작: {len(plan)}개 ({rel(f.plan)})",
        f"- Patrol E2E ({res['device']}): Total {r['total']}, 성공 {r['ok']}",
        f"- 버그 검출력 확인: {sum(1 for m in muts if detected(m))}번 검출, "
        f"{sum(1 for m in muts if not m['caught'] and not m.get('invalid'))}번 미검출, "
        f"{sum(1 for m in muts if m.get('broad'))}번 너무 넓음, "
        f"{sum(1 for m in muts if m.get('invalid'))}번 무효",
    ]
    for m in muts:
        res_ = ("무효" if m.get("invalid") else "너무 넓음(안 셈) " + ", ".join(m["caught"]) if m.get("broad")
                else "검출 " + ", ".join(m["caught"]) if m["caught"] else "미검출")
        same = next((i for i, (x, y) in enumerate(zip(m["old"], m["new"])) if x != y), min(len(m["old"]), len(m["new"])))
        cut = max(0, same - 15)  # 바뀐 곳이 보이게 같은 앞부분은 줄인다
        old, new = (("…" if cut else "") + s[cut:cut + 60] for s in (m["old"], m["new"]))
        lines.append(f"  - {m['file']}: `{old}` → `{new}` : {res_}")
    lines.append(f"- 앱 버그 의심: {len(bad)}건" + ("" if bad else " (없음)"))
    for bid in bad:
        s = st["suspects"][bid]
        src = plan_sources(f).get(bid, "")
        tag = " **(출처가 가정이다. 사람이 판단)**" if "가정" in src else ""
        served = "; ".join(res["by_id"][bid][0][1]) or "기록 없음"
        lines.append(f"  - [{bid}] {plan[bid]}{tag}\n    - 출처: {src}\n    - Expected: {s['expected']}\n"
                     f"    - Actual: {s['actual']}\n    - 응답한 목: {served}")
    if len(bad) * 2 > len(plan):
        lines.append("- **경고: 절반 넘는 테스트가 '앱 버그 의심'이다. 목이나 테스트가 틀렸을 가능성이 높다. 사람이 확인해야 한다.**")
    lines.append("- lib/ 변경: Key 추가 외에는 없음(검사 통과)")
    for n in notes:
        lines.append(f"- 참고: {n}")
    write(f.report, "\n".join(lines) + "\n")
    st["passed"] = True
    f.save(st)
    if ACTIVE.exists():
        ACTIVE.unlink()
    print(f"PASS (테스트 작업 완료. {verdict})\n")
    print("\n".join(lines))
    print("\n위 보고서를 그대로 사용자에게 전달하고, 추가한 Key, 목 파일, 확인 못 한 것을 덧붙인다.")


def cmd_restore(a):
    f = Feature(a.ticket)
    st = f.load()
    target = (ROOT / a.file).resolve()
    if target == f.plan.resolve():
        if not st.get("plan_sha"):
            die("아직 잠그지 않았다.")
        shutil.copy(f.dir / "plan_locked.md", f.plan)
        print(f"되돌렸다: {rel(f.plan)} (잠근 시점)")
        return
    lib = ROOT / "lib"
    if lib not in target.parents:
        die("lib/ 아래 파일이나 기대 동작 목록만 되돌릴 수 있다.")
    base = f.lib_base / target.relative_to(lib)
    if base.exists():
        shutil.copy(base, target)
        print(f"되돌렸다: {rel(target)} (시작 시점). Key가 필요하면 `key: K.xxx` 만 다시 붙인다.")
    elif target.exists():
        target.unlink()
        print(f"지웠다: {rel(target)} (시작 시점에 없던 파일)")


def cmd_abort(a):
    if os.environ.get("FTW_HUMAN") != "1":
        die("abort는 사람만 실행한다. 모델은 FAIL 출력을 사용자에게 그대로 보고하고 멈춘다.")
    f = Feature(a.ticket)
    if f.state_file.exists():
        st = f.load()
        st["aborted"] = True
        f.save(st)
    if ACTIVE.exists():
        ACTIVE.unlink()
    print(f"{a.ticket} 를 중단했다. 게이트를 통과하지 않은 작업이다.")


# ---------- 훅 ----------

def active_feature():
    """ACTIVE 또는 끝나지 않은 상태 파일로 진행 중인 티켓을 찾는다(ACTIVE 만 지워서는 꺼지지 않게)."""
    names = [read(ACTIVE).strip()] if ACTIVE.exists() else []
    names += [p.parent.name for p in WORK.glob("*/state.json")] if WORK.exists() else []
    names += [p.parent.name for p in MIRROR.glob("*/state.json")] if MIRROR.exists() else []
    for n in names:
        if not TICKET_RE.fullmatch(n):
            continue
        f = Feature(n)
        f.recover()
        if f.state_file.exists():
            st = json.loads(read(f.state_file))
            if not st.get("passed") and not st.get("blocked") and not st.get("aborted"):
                return f
    return None


def deny(reason):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                             "permissionDecisionReason": reason}}, ensure_ascii=False))


GIT_WRITE = re.compile(r"\bgit\b(\s+-\S+(\s+[^-\s]\S*)?)*\s+(commit|reset|checkout|restore|stash|rebase|clean|apply|"
                       r"revert|switch|am|cherry-pick|merge|pull)\b")


def cmd_hook_pre(_):
    f = active_feature()
    if not f:
        return
    data = json.load(sys.stdin)
    tin = data.get("tool_input", {})
    command = tin.get("command") if data.get("tool_name") == "Bash" else None
    if command:
        if re.search(r"test_w|\.t[\w-]*[*?\[]", command):
            deny(".test_work/ 는 ftw.py만 다룬다. 지우거나 읽거나 고치지 않는다.")
        elif re.search(r"ftw\.py[\"']?\s+(abort|hook-)", command) or "FTW_HUMAN" in command:
            deny("abort는 사람 전용이다. FAIL을 해결할 수 없으면 FAIL 출력을 사용자에게 그대로 보고하고 멈춘다.")
        elif GIT_WRITE.search(command):
            deny(f"작업 중에는 git으로 파일이나 이력을 바꾸지 않는다. 파일을 되돌리려면 `ftw.py restore {f.name} <파일>` 을 쓴다.")
        return
    raw = tin.get("file_path") or tin.get("notebook_path")
    if not raw:
        return
    path = Path(raw)
    path = (path if path.is_absolute() else Path(data.get("cwd") or ROOT) / path).resolve()
    if WORK in path.parents:
        deny(".test_work/ 는 ftw.py만 쓴다. 직접 수정할 수 없다.")
    elif Path(__file__).resolve().parent in [path.parent, *path.parents] or path == ROOT / ".claude" / "settings.json":
        deny("게이트 스크립트와 훅 설정은 수정할 수 없다.")
    elif path == f.plan.resolve() and json.loads(read(f.state_file)).get("plan_sha"):
        deny(f"기대 동작 목록은 잠겼다. 구현이 목록과 다르면 `ftw.py suspect {f.name} <Bn> --expected ... --actual ...` 로 등록한다.")
    elif MOCKS / "common" in path.parents or TESTS / "support" in path.parents:
        deny(f"e2e/mocks/common 과 patrol_test/support 는 설치 단계에서만 바꾼다. "
             f"공통 응답을 이 티켓에서 바꾸려면 같은 경로로 e2e/mocks/{f.name}/ 에 둔다.")


def cmd_hook_stop(_):
    f = active_feature()
    if not f:
        return
    st = json.loads(read(f.state_file))
    if st.get("stop_blocks", 0) >= MAX_STOP_BLOCKS:
        print(json.dumps({"systemMessage": f"flutter-test-write({f.name})가 게이트를 통과하지 못한 채 끝났다. 결과를 믿지 말 것."},
                         ensure_ascii=False))
        return
    st["stop_blocks"] = st.get("stop_blocks", 0) + 1
    f.save(st)
    print(json.dumps({"decision": "block", "reason":
          f"flutter-test-write({f.name}) 작업이 끝나지 않았다. 다음: {next_step(f, st)}. "
          "check가 PASS를 출력해야 끝낼 수 있다. E2E로 할 수 없는 티켓이면 `ftw.py blocked <티켓> --reason \"...\"` 후 보고한다. "
          "고칠 수 없는 FAIL이면 그 FAIL 출력을 그대로 사용자에게 보고한다."}, ensure_ascii=False))


COMMANDS = {  # 이름: (함수, 위치 인자, 옵션 인자, 필수 옵션)
    "start": (cmd_start, ["ticket"], [], []),
    "plan-lock": (cmd_plan_lock, ["ticket"], [], []),
    "check": (cmd_check, ["ticket"], ["--device", "--rerun"], []),
    "mutate": (cmd_mutate, ["ticket", "file"], ["--device"], ["--old", "--new"]),
    "suspect": (cmd_suspect, ["ticket", "id"], [], ["--expected", "--actual"]),
    "restore": (cmd_restore, ["ticket", "file"], [], []),
    "blocked": (cmd_blocked, ["ticket"], [], ["--reason"]),
    "abort": (cmd_abort, ["ticket"], [], []),
    "version": (lambda a: print(FTW_VERSION), [], [], []),
    "hook-pre": (cmd_hook_pre, [], [], []),
    "hook-stop": (cmd_hook_stop, [], [], []),
}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True,
                           metavar="{start,plan-lock,check,mutate,suspect,restore,blocked,version}")
    for name, (fn, pos, opt, req) in COMMANDS.items():
        s = sub.add_parser(name)
        for x in pos:
            s.add_argument(x)
        for x in opt + req:
            if x == "--rerun":
                s.add_argument(x, action="store_true")
            else:
                s.add_argument(x, required=x in req)
        s.set_defaults(fn=fn)
    a = p.parse_args()
    if a.cmd in ("hook-pre", "hook-stop"):
        # 훅은 내부 오류로 사용자의 모든 도구 호출을 막으면 안 된다. 차단은 JSON으로만 한다.
        try:
            a.fn(a)
        except BaseException:  # noqa: BLE001 - die()의 SystemExit 포함
            pass
        sys.exit(0)
    if not (ROOT / "pubspec.yaml").exists():
        die("프로젝트 루트(pubspec.yaml이 있는 곳)에서 실행한다.")
    a.fn(a)


if __name__ == "__main__":
    main()
