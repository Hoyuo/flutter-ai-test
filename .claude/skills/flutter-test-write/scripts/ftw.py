#!/usr/bin/env python3
"""flutter-test-write 게이트.

스킬의 규칙을 글이 아니라 검사로 강제한다. 모델은 이 스크립트가 PASS를 줄 때까지 끝낼 수 없다.

  ftw.py start <피처>                         작업 시작. lib/ 스냅샷과 기존 테스트 상태를 기록
  ftw.py plan-lock <피처>                     기대 동작 목록 형식 검사 후 잠금
  ftw.py mutate <피처> <lib 파일> --old A --new B   구현을 망가뜨려 테스트가 잡는지 확인하고 자동 원복
  ftw.py suspect <피처> <Bn> --expected X --actual Y   고칠 수 없는 실패를 "앱 버그 의심"으로 등록
  ftw.py restore <피처> <파일>                 lib/ 파일이나 기대 동작 목록을 시작(잠금) 시점으로 되돌린다
  ftw.py check <피처> [--device <id>]         전체 검사. PASS면 보고서를 출력
"""
import argparse
import difflib
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()).resolve()
WORK = ROOT / ".test_work"
ACTIVE = WORK / "ACTIVE"
MAX_STOP_BLOCKS = 3
MIN_PLAN_ITEMS = 5
MIN_MUTATIONS = 2
MIN_DEEP_RATIO = 0.5  # 위젯 테스트 중 화면 밖(요청 기록, Fake 상태)을 검증해야 하는 비율
DEEP_ASSERT = re.compile(
    r"backend\.(calls|last|requests)\b"                       # 요청 횟수, 헤더, 바디
    r"|expect\(\s*\w*(api|Api|fake|Fake|repo|Repo|service|Service|sync|Sync)\w*\.\w+"  # Fake 상태 필드
    r"|\.\w*Calls\b|\.(calls|last)\(|\.(calls|requests)\b")         # auth.signInCalls, api.calls(...), .last(...)

PLAN_ITEM = re.compile(r"^- \[(B\d+)\] (.+?) \(출처: (.+)\)\s*$")
TEST_DECL = re.compile(r"\bpatrol(?:Widget)?Test\(\s*(['\"])(.*?)(?<!\\)\1", re.S)
FORBIDDEN = [
    (r"\bskip\s*:", "skip 금지"),
    (r"\bsolo\s*:", "solo 금지"),
    (r"\bmarkTestSkipped\b", "markTestSkipped 금지"),
    (r"\bsleep\(", "sleep 금지. pump 또는 waitUntilVisible을 쓴다"),
    (r"Future(?:<[\w<>? ]+>)?\.delayed", "고정 Future.delayed 대기 금지. pump(시간)을 쓴다"),
    (r"DateTime\.now\(\)", "DateTime.now() 금지. FakeClock을 쓴다"),
]


def die(msg):
    print(f"오류: {msg}", file=sys.stderr)
    sys.exit(2)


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


class Feature:
    def __init__(self, name):
        if not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", name):
            die("피처 이름은 소문자, 숫자, -, _ 만 쓴다. 예: clock-out")
        slug = name.replace("-", "_")
        self.name = name
        self.plan = ROOT / "test_plans" / f"{name}.md"
        self.widget = ROOT / "test" / f"{slug}_test.dart"
        self.e2e = ROOT / "patrol_test" / f"{slug}_e2e_test.dart"
        self.dir = WORK / name
        self.state_file = self.dir / "state.json"
        self.lib_base = self.dir / "lib_base"
        self.mut_log = self.dir / "mutations.jsonl"
        self.mut_backup = self.dir / "mutation_backup.json"
        self.report = self.dir / "report.md"

    def load(self):
        if not self.state_file.exists():
            die(f"먼저 `ftw.py start {self.name}` 을 실행한다.")
        return json.loads(self.state_file.read_text())

    def save(self, state):
        self.dir.mkdir(parents=True, exist_ok=True)
        self.state_file.write_text(json.dumps(state, ensure_ascii=False, indent=2))


def rel(p):
    return str(Path(p).resolve().relative_to(ROOT))


# ---------- 테스트 실행 ----------

def run_tests(paths):
    """flutter test를 JSON 리포터로 돌려 {테스트 이름: 'success'|'failure'|'skipped'}를 돌려준다."""
    cmd = flutter() + ["test", "--reporter", "json"] + [str(p) for p in paths]
    proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    names, results, errors = {}, {}, []
    for line in proc.stdout.splitlines():
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if not isinstance(ev, dict):
            continue
        if ev.get("type") == "testStart":
            names[ev["test"]["id"]] = ev["test"]["name"]
        elif ev.get("type") == "testDone" and not ev.get("hidden"):
            name = names.get(ev["testID"], "?")
            results[name] = "skipped" if ev.get("skipped") else (
                "success" if ev.get("result") == "success" else "failure")
        elif ev.get("type") == "error":
            name = names.get(ev.get("testID"), "?")
            errors.append(f"[{name}] {str(ev.get('error', '')).strip()[:600]}")
            if name.startswith("loading "):
                results[name] = "failure"  # 컴파일 오류
    if not results and proc.returncode != 0:
        errors.append((proc.stdout + proc.stderr)[-1500:])
        results["(테스트 실행 실패)"] = "failure"
    return results, errors


def test_id(name):
    m = re.match(r"\[(B\d+)\]", name)
    return m.group(1) if m else None


def failing(results):
    return sorted(n for n, r in results.items() if r != "success")


# ---------- 기대 동작 목록 ----------

def parse_plan(f):
    if not f.plan.exists():
        die(f"{rel(f.plan)} 이 없다. 기대 동작 목록을 먼저 작성한다.")
    items, bad = {}, []
    for no, line in enumerate(f.plan.read_text().splitlines(), 1):
        if not re.match(r"\s*[-*]\s*\[", line):
            continue
        m = PLAN_ITEM.match(line)
        if not m:
            bad.append(f"  {no}행: 형식이 다르다 → `- [B1] 문장 (출처: PRD 요구사항 1)`. "
                       "번호는 E2E 항목도 [B숫자] 다. 예: `- [B13] E2E 사용자가 ... (출처: ...)`")
            continue
        bid, sentence, _ = m.groups()
        if bid in items:
            bad.append(f"  {no}행: {bid} 가 중복이다")
        if sentence.startswith("E2E") and "," in sentence:
            bad.append(f"  {no}행: {bid} E2E 문장에 쉼표(,)가 있다. Android 테스트 러너가 이름을 쉼표에서 자른다. 풀어 쓴다")
        if '"' in sentence:
            bad.append(f"  {no}행: {bid} 문장에 큰따옴표가 있다. 작은따옴표만 쓴다")
        if sentence.startswith("E2E") and re.search(r"['/#$]", sentence):
            bad.append(f"  {no}행: {bid} E2E 문장에는 따옴표, /, #, $ 를 쓰지 않는다(Android 테스트 러너 제약). 지우고 풀어 쓴다")
        items[bid] = sentence
    return items, bad


def plan_sources(f):
    return {m.group(1): m.group(3) for m in map(PLAN_ITEM.match, f.plan.read_text().splitlines()) if m}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


# ---------- 테스트 파일 정적 검사 ----------

def parse_tests(path):
    """[(이름, 본문)] 테스트 선언 순서대로."""
    if not path.exists():
        return []
    src = path.read_text()
    decls = list(TEST_DECL.finditer(src))
    out = []
    for i, m in enumerate(decls):
        end = decls[i + 1].start() if i + 1 < len(decls) else len(src)
        out.append((m.group(2).replace("\\'", "'"), src[m.end():end]))
    return out


def lint_tests(f, plan, suspects=()):
    problems = []
    seen = {}
    for path, is_e2e in ((f.widget, False), (f.e2e, True)):
        tests = parse_tests(path)
        if not tests:
            continue
        src = path.read_text()
        for pat, why in FORBIDDEN:
            for m in re.finditer(pat, src):
                line = src.count("\n", 0, m.start()) + 1
                problems.append(f"{rel(path)}:{line} {why}")
        for name, body in tests:
            bid = test_id(name)
            where = f"{rel(path)} `{name[:40]}`"
            if not bid:
                problems.append(f"{where}: 이름이 `[Bn] ` 으로 시작해야 한다")
                continue
            if bid in seen:
                problems.append(f"{where}: {bid} 테스트가 두 개다")
            seen[bid] = path
            if bid not in plan:
                problems.append(f"{where}: {bid} 는 기대 동작 목록에 없다. 목록에 없는 테스트는 만들지 않는다")
            elif name != f"[{bid}] {plan[bid]}":
                problems.append(f"{where}: 이름이 목록 문장과 다르다. `[{bid}] {plan[bid]}` 를 그대로 쓴다")
            if is_e2e and "," in name:
                problems.append(f"{where}: E2E 테스트 이름에 쉼표 금지")
            for tag in ("// Arrange", "// Act", "// Assert"):
                if tag not in body:
                    problems.append(f"{where}: `{tag}` 주석이 없다")
            if body.count("expect(") == 0:
                problems.append(f"{where}: expect가 하나도 없다")
            # 목록 문장의 '따옴표 안 문구'는 화면에 보여야 하는 값이다. 테스트 본문에 그대로 있어야 한다.
            # 긴 문구(안내·오류 메시지)는 그 테스트 본문에, 짧은 문구(버튼 이름 등)는 파일 어딘가에 있으면 된다.
            for literal in re.findall(r"'([^']+)'", plan.get(bid, "")):
                scope = body if len(literal) >= 8 else src
                if literal not in scope and bid not in suspects:
                    problems.append(f"{where}: 목록의 문구 '{literal}' 가 테스트에 없다. "
                                    "기대값은 목록 문구를 글자 그대로 쓴다.\n"
                                    "      이 문구가 PRD의 화면 문구가 아니라 목록 작성자가 붙인 설명이라 화면에 나올 수 없으면, "
                                    "억지로 넣지 말고 PRD 문구로 테스트를 쓴 뒤 사람이 판단하도록 등록한다: "
                                    f"`ftw.py suspect {f.name} {bid} --expected \"목록 문구 '{literal}'\" --actual \"PRD의 실제 문구 ...\"`")
            is_e2e_item = plan.get(bid, "").startswith("E2E")
            if is_e2e_item != is_e2e:
                problems.append(f"{where}: 'E2E'로 시작하는 항목만 patrol_test/ 에 둔다")
    widget_tests = [(n, b) for n, b in parse_tests(f.widget) if test_id(n) in plan]
    shallow = [test_id(n) for n, b in widget_tests if not DEEP_ASSERT.search(b)]
    if widget_tests and len(widget_tests) - len(shallow) < len(widget_tests) * MIN_DEEP_RATIO:
        need = int(len(widget_tests) * MIN_DEEP_RATIO + 0.999) - (len(widget_tests) - len(shallow))
        problems.append(
            f"화면만 확인하는 테스트가 너무 많다. 아래 중 {need}개 이상에 화면 밖 검증을 추가한다: {', '.join(shallow)}\n"
            "      인정되는 형태: `xxx.somethingCalls`(예: auth.signInCalls), `.calls(`, `.last(`, `.requests`,\n"
            "      이름에 api/fake/repo/service/sync가 든 변수의 필드(예: expect(api.status, 'WORKING')).\n"
            "      예: expect(backend.calls('POST /path'), 1);  expect(backend.last('POST /path').body, {...});  expect(auth.signInCalls, hasLength(1));\n"
            "      서버를 호출하는 동작이면 호출 횟수와 요청 내용을, 상태를 바꾸는 동작이면 Fake의 상태 필드를 확인한다.")
    for bid in plan:
        if bid not in seen:
            target = f.e2e if plan[bid].startswith("E2E") else f.widget
            problems.append(f"{bid} 테스트가 없다 → {rel(target)} 에 `[{bid}] {plan[bid]}`")
    for path in sorted((ROOT / "test_support").glob("*.dart")):
        if "DateTime.now()" in path.read_text():
            problems.append(f"{rel(path)}: DateTime.now() 금지. FakeClock을 쓴다")
    return problems


def expect_counts(f):
    return {test_id(n): b.count("expect(") for p in (f.widget, f.e2e)
            for n, b in parse_tests(p) if test_id(n)}


def assert_literals(f):
    """{Bn: Assert 부분에 쓰인 문자열/숫자 리터럴(정렬)}. 기대값이 바뀌었는지 추적하는 데 쓴다."""
    out = {}
    for n, b in parse_tests(f.widget):
        bid = test_id(n)
        if bid:
            part = b.split("// Assert", 1)[-1]
            out[bid] = sorted(set(re.findall(r"'(?:[^'\\]|\\.)*'|\b\d+(?:\.\d+)?\b", part)))
    return out


def track_expectations(f, st, my_failing):
    """실패할 때의 기대값을 기억해 두고, 그 테스트가 기대값이 바뀐 채 통과하면 보고서에 남긴다."""
    lits = assert_literals(f)
    seen = st.setdefault("failed_literals", {})
    changed = []
    for bid, now in lits.items():
        if bid in my_failing:
            seen.setdefault(bid, now)
        elif bid in seen and seen[bid] != now:
            gone = [x for x in seen[bid] if x not in now]
            new = [x for x in now if x not in seen[bid]]
            changed.append(f"{bid}: 실패한 뒤 기대값이 바뀌고 통과했다. 구현에 맞춰 고친 것이 아닌지 사람이 확인한다. "
                           f"빠진 값 {', '.join(gone) or '없음'} / 새 값 {', '.join(new) or '없음'}")
    f.save(st)
    return changed


# ---------- lib/ 변경 검사 ----------

KEY_START = re.compile(r"key:\s*K\.\w+")


def strip_key_args(src):
    """`key: K.xxx` 와 `key: K.xxx(...)` (괄호 중첩 포함)를 지운다."""
    out, i = [], 0
    while True:
        m = KEY_START.search(src, i)
        if not m:
            out.append(src[i:])
            return "".join(out)
        out.append(src[i:m.start()])
        j = m.end()
        if j < len(src) and src[j] == "(":
            depth = 0
            while j < len(src):
                depth += src[j] == "("
                depth -= src[j] == ")"
                j += 1
                if depth == 0:
                    break
        i = j
KEYS_IMPORT = re.compile(r"^import\s+['\"][^'\"]*keys\.dart['\"];\s*$", re.M)


def normalize(src):
    src = KEYS_IMPORT.sub("", src)
    src = strip_key_args(src)
    src = re.sub(r"\bconst\b", "", src)  # Key를 붙이면 const를 떼야 할 때가 있다
    return re.sub(r"[\s,]", "", src)


def lib_changes(f):
    """Key 추가 외의 lib/ 변경 목록."""
    problems = []
    lib = ROOT / "lib"
    now = {p.relative_to(lib) for p in lib.rglob("*") if p.is_file()}
    base = {p.relative_to(f.lib_base) for p in f.lib_base.rglob("*") if p.is_file()}
    for r in sorted(now - base):
        if r.name != "keys.dart":
            problems.append(f"lib/{r}: 새 파일. 앱 코드는 추가하지 않는다")
    for r in sorted(base - now):
        problems.append(f"lib/{r}: 삭제됨. 되돌린다")
    for r in sorted(now & base):
        if r.name == "keys.dart":
            continue
        a, b = (f.lib_base / r).read_text(), (lib / r).read_text()
        if normalize(a) == normalize(b):
            continue
        diff = list(difflib.unified_diff(a.splitlines(), b.splitlines(), "시작 시점", "지금", n=0, lineterm=""))
        problems.append(f"lib/{r}: Key 추가 외의 변경이 있다. 허용: `key: K.xxx` 추가와 keys.dart import 추가.\n"
                        f"      되돌리려면 `ftw.py restore {f.name} lib/{r}` 후 Key만 다시 붙인다.\n      "
                        + "\n      ".join(diff[2:14]))
    return problems


def restore_pending_mutation(f):
    if not f.mut_backup.exists():
        return
    b = json.loads(f.mut_backup.read_text())
    (ROOT / b["file"]).write_text(b["content"])
    f.mut_backup.unlink()
    print(f"(중단됐던 변이를 원복했다: {b['file']})")


# ---------- 명령 ----------

def cmd_start(a):
    f = Feature(a.feature)
    kit = ROOT / "test_support" / "test_kit.dart"
    if not kit.exists():
        die("test_support/test_kit.dart 가 없다. 인프라가 설치되지 않았다. 멈추고 사용자에게 flutter-test-setup을 요청한다.")
    if "TODO(setup)" in kit.read_text():
        die("test_support/test_kit.dart 에 TODO(setup)이 남아 있다. 설치가 끝나지 않았다. 멈추고 사용자에게 알린다.")
    if ACTIVE.exists() and ACTIVE.read_text().strip() != a.feature:
        die(f"다른 피처({ACTIVE.read_text().strip()})가 진행 중이다. 그것을 먼저 끝낸다.")
    if f.state_file.exists():
        st = f.load()
        if not st.get("passed"):
            print(f"이미 시작한 작업이다. 이어서 진행한다. 다음: {next_step(f, st)}")
            ACTIVE.write_text(a.feature)
            return
        shutil.rmtree(f.dir)
    f.dir.mkdir(parents=True)
    shutil.copytree(ROOT / "lib", f.lib_base)
    print("기존 테스트 상태를 기록하는 중...")
    results, _ = run_tests([p for p in [ROOT / "test"] if p.exists()])
    own = str(f.widget)
    f.save({
        "feature": a.feature, "plan_sha": None, "expects": {}, "suspects": {},
        "stop_blocks": 0, "passed": False,
        "baseline_failing": [n for n in failing(results) if own not in n],
    })
    ACTIVE.write_text(a.feature)
    gi = ROOT / ".gitignore"
    if gi.exists() and ".test_work/" not in gi.read_text():
        gi.write_text(gi.read_text().rstrip("\n") + "\n.test_work/\n")
    print(f"시작했다. lib/ 스냅샷 저장. 기존 실패 테스트 {len(f.load()['baseline_failing'])}개 기록.")
    print(f"다음: 기대 동작 목록을 {rel(f.plan)} 에 만든 뒤 `ftw.py plan-lock {a.feature}`")


def next_step(f, st):
    if not st.get("plan_sha"):
        return f"기대 동작 목록 작성 후 `ftw.py plan-lock {f.name}`"
    return f"테스트 작성 후 `ftw.py check {f.name}`"


def cmd_plan_lock(a):
    f = Feature(a.feature)
    st = f.load()
    if st.get("plan_sha"):
        die("이미 잠겼다. 기대 동작 목록은 바꿀 수 없다.")
    items, bad = parse_plan(f)
    if len(items) < MIN_PLAN_ITEMS:
        bad.append(f"  항목이 {len(items)}개다. 최소 {MIN_PLAN_ITEMS}개 필요")
    text = f.plan.read_text()
    if not re.search(r"실패|오류|에러|4\d\d|5\d\d", " ".join(items.values())):
        bad.append("  에러 경로 항목이 없다. 실패(4xx, 5xx) 케이스를 최소 1개 넣는다.\n"
                   "    에러 항목 문장에는 실패, 오류, 에러 중 한 단어(또는 400, 500 같은 상태 코드)를 넣는다")
    ids = list(items)
    if ids != [f"B{i}" for i in range(1, len(ids) + 1)]:
        bad.append("  번호는 B1부터 빠짐없이 순서대로 붙인다")
    e2e = [b for b, t in items.items() if t.startswith("E2E")]
    if len(e2e) > 1:
        bad.append(f"  E2E 항목은 1개만 둔다(지금 {len(e2e)}개: {', '.join(e2e)})")
    if "## 가정" not in text:
        bad.append("  `## 가정 / 모호한 점` 절이 없다. 없으면 '없음'이라고 적는다")
    if bad:
        print("기대 동작 목록을 고친 뒤 다시 실행한다:\n" + "\n".join(bad))
        sys.exit(1)
    st["plan_sha"] = sha(f.plan)
    shutil.copy(f.plan, f.dir / "plan_locked.md")
    f.save(st)
    print(f"잠갔다. 항목 {len(items)}개: {', '.join(items)}")
    print("이제부터 이 파일은 수정할 수 없다. 테스트 이름과 기대값은 이 목록에서만 가져온다.")
    print(f"다음: 테스트 작성 → `ftw.py check {a.feature}`")


def cmd_suspect(a):
    f = Feature(a.feature)
    st = f.load()
    items, _ = parse_plan(f)
    if a.id not in items:
        die(f"{a.id} 는 목록에 없다.")
    st["suspects"][a.id] = {"expected": a.expected, "actual": a.actual}
    f.save(st)
    print(f"{a.id} 를 '앱 버그 의심'으로 등록했다. 테스트는 그대로 둔다(고치지도 지우지도 않는다).")


def cmd_mutate(a):
    f = Feature(a.feature)
    st = f.load()
    restore_pending_mutation(f)
    target = (ROOT / a.file).resolve()
    if ROOT / "lib" not in target.parents or not target.exists():
        die("변이 대상은 lib/ 아래의 기존 파일이어야 한다.")
    src = target.read_text()
    if a.old == a.new:
        die("--old 와 --new 가 같다.")
    if src.count(a.old) != 1:
        die(f"--old 문자열이 파일에 정확히 1번 있어야 한다(지금 {src.count(a.old)}번). 더 길게 잡는다.")
    if not f.widget.exists():
        die(f"{rel(f.widget)} 가 없다.")
    before, _ = run_tests([f.widget])
    f.mut_backup.write_text(json.dumps({"file": rel(target), "content": src}, ensure_ascii=False))
    try:
        target.write_text(src.replace(a.old, a.new, 1))
        after, _ = run_tests([f.widget])
    finally:
        target.write_text(src)
        f.mut_backup.unlink()
    if target.read_text() != src:
        die("원복 실패. 파일을 직접 확인한다.")
    caught = sorted(set(failing(after)) - set(failing(before)))
    ids = [test_id(n) or n for n in caught]
    with f.mut_log.open("a") as fh:
        fh.write(json.dumps({"file": rel(target), "old": a.old, "new": a.new, "caught": ids},
                            ensure_ascii=False) + "\n")
    print(f"원복 완료: {rel(target)}")
    if ids:
        print(f"DETECTED: {', '.join(ids)} 가 실패했다. 테스트가 이 버그를 잡는다.")
    else:
        print("NOT_DETECTED: 망가뜨려도 테스트가 통과했다. 이 변이는 횟수에 들어가지 않는다.")
        print("  다른 곳(API 호출, 상태 갱신, 조건, 에러 처리)을 망가뜨려 본다.")


def mutations(f):
    if not f.mut_log.exists():
        return []
    return [json.loads(l) for l in f.mut_log.read_text().splitlines() if l.strip()]


def cmd_check(a):
    f = Feature(a.feature)
    st = f.load()
    restore_pending_mutation(f)
    fails, notes = [], []

    # 1. 목록 잠금
    if not st.get("plan_sha"):
        die(f"먼저 `ftw.py plan-lock {a.feature}` 을 실행한다.")
    if not f.plan.exists() or sha(f.plan) != st["plan_sha"]:
        fails.append(f"기대 동작 목록({rel(f.plan)})이 잠근 뒤에 바뀌었다. `ftw.py restore {f.name} {rel(f.plan)}` 로 되돌린다. "
                     "구현과 목록이 다르면 목록을 고치지 말고 `ftw.py suspect`로 등록한다.")
    plan, _ = parse_plan(f)

    # 2. lib/ 변경
    fails += lib_changes(f)

    # 3. 테스트 파일 규칙
    if not f.widget.exists():
        fails.append(f"{rel(f.widget)} 가 없다.")
    fails += lint_tests(f, plan, st.get("suspects", {}))

    # 4. 단언 삭제 여부
    counts = expect_counts(f)
    for bid, n in counts.items():
        if n < st["expects"].get(bid, 0):
            fails.append(f"{bid}: expect가 {st['expects'][bid]}개에서 {n}개로 줄었다. 단언을 지우거나 약하게 바꾸지 않는다. 되돌린다.")
    st["expects"] = {b: max(n, st["expects"].get(b, 0)) for b, n in counts.items()}
    f.save(st)

    # 5. analyze (컴파일 오류는 다른 문제보다 먼저 고친다)
    an = subprocess.run(flutter() + ["analyze", "--no-fatal-infos", "--no-fatal-warnings"],
                        cwd=ROOT, capture_output=True, text=True)
    if an.returncode != 0:
        errs = [l.strip() for l in an.stdout.splitlines() if "error •" in l][:12]
        fails.insert(0, "컴파일 오류(flutter analyze). 이것부터 고친다:\n      "
                     + "\n      ".join(errs or [an.stdout[-800:]]))
    if fails:
        return finish(f, st, fails, notes, None)

    # 6. 테스트 실행
    results, errors = run_tests([ROOT / "test"])
    mine = {n: r for n, r in results.items() if test_id(n) in plan and parse_has(f.widget, n)}
    others_failing = [n for n in failing(results)
                      if n not in mine and n not in st["baseline_failing"]]
    if others_failing:
        fails.append("이 작업 전에는 통과하던 다른 테스트가 실패한다:\n      " + "\n      ".join(others_failing[:10]))
    my_failing = {test_id(n) for n in failing(mine)}
    unregistered = sorted(my_failing - set(st["suspects"]))
    if unregistered:
        detail = "\n      ".join(e for e in errors if any(f"[{b}]" in e for b in unregistered))[:2500]
        fails.append(
            f"실패한 테스트: {', '.join(unregistered)}\n      {detail}\n"
            "      허용되는 수정: 컴파일 오류, 셀렉터와 Key, 대기 방식(pump), Fake 응답 형식. 테스트 하나당 2번까지.\n"
            "      금지: 기대값 변경, expect 삭제, skip, 목록 수정, lib/ 로직 수정.\n"
            f"      2번 고쳐도 실패하면 구현이 목록과 다른 것이다: `ftw.py suspect {a.feature} <Bn> --expected \"...\" --actual \"...\"`")
    notes += track_expectations(f, st, my_failing)
    stale = sorted(set(st["suspects"]) - my_failing)
    for bid in stale:
        notes.append(f"{bid} 는 의심으로 등록됐지만 지금은 통과한다.")

    # 7. 변이
    detected = {(m["file"], m["old"]) for m in mutations(f) if m["caught"]}
    passing = len(mine) - len(my_failing)
    if passing > 0 and len(detected) < MIN_MUTATIONS:
        fails.append(f"버그 검출력 확인이 {len(detected)}번이다. DETECTED가 {MIN_MUTATIONS}번 이상 필요하다(정상 경로 1번, 에러 경로 1번).\n"
                     f"      `ftw.py mutate {a.feature} lib/<파일> --old \"<원래 코드>\" --new \"<망가뜨린 코드>\"`")

    # 8. E2E. 한 번 기기로 돌렸으면 이후에도 같은 기기로 돌린다(--device를 빼서 실패를 숨길 수 없다).
    e2e = None
    e2e_ids = {test_id(n) for n, _ in parse_tests(f.e2e) if test_id(n)}
    device = a.device or st.get("e2e_device")
    if e2e_ids:
        if device:
            st["e2e_device"] = device
            f.save(st)
            p = subprocess.run(["patrol", "test", "-t", rel(f.e2e), "-d", device],
                               cwd=ROOT, capture_output=True, text=True)
            m = re.search(r"Total:\s*(\d+)", p.stdout)
            ok = re.search(r"Successful:\s*(\d+)", p.stdout)
            total, good = int(m.group(1)) if m else 0, int(ok.group(1)) if ok else 0
            e2e = f"Total {total}, 성공 {good} ({device})"
            if total == 0:
                fails.append("E2E가 0개 실행됐다(Total: 0). 테스트 이름의 쉼표, 따옴표를 확인하고 빌드 오류가 없는지 본다.\n      "
                             + (p.stdout + p.stderr)[-1200:])
            elif good != total:
                if e2e_ids <= set(st["suspects"]):
                    e2e += " — 실패는 '앱 버그 의심'으로 등록됨"
                    my_failing |= e2e_ids
                else:
                    tail = "\n      ".join(l for l in p.stdout.splitlines()
                                            if re.search(r"Expected|Actual|Which|❌|Exception", l))[-1500:]
                    fails.append(
                        f"E2E 실패: {e2e}\n      {tail}\n"
                        "      허용되는 수정은 위젯 테스트와 같다(셀렉터, Key, 대기 방식, Fake 형식). 2번 고쳐도 실패하고 원인이 구현이면\n"
                        f"      `ftw.py suspect {a.feature} {' '.join(sorted(e2e_ids))} --expected \"...\" --actual \"...\"` 로 등록한다.")
        else:
            e2e = "미실행 (기기 없음. `--device <id>` 로 실행)"
    mine = dict(mine)
    for bid in e2e_ids & my_failing:
        mine[f"[{bid}] (E2E)"] = "failure"
    return finish(f, st, fails, notes, {"mine": mine, "failing": my_failing, "e2e": e2e, "plan": plan})


def parse_has(path, name):
    return any(n == name for n, _ in parse_tests(path))


def finish(f, st, fails, notes, run):
    if fails:
        print(f"FAIL ({len(fails)}건). 아래를 고친 뒤 `ftw.py check {f.name}` 을 다시 실행한다.\n")
        for i, x in enumerate(fails, 1):
            print(f"  {i}. {x}")
        sys.exit(1)
    plan, mine, bad = run["plan"], run["mine"], run["failing"]
    muts = mutations(f)
    lines = [
        f"## {f.name} 테스트 결과", "",
        "(이 보고서는 ftw.py가 생성했다. 숫자를 고쳐 쓰지 않는다.)", "",
        f"- 기대 동작: {len(plan)}개 ({rel(f.plan)})",
        f"- 위젯 테스트: {sum(1 for n in mine if '(E2E)' not in n)}개 중 "
        f"{sum(1 for n, r in mine.items() if '(E2E)' not in n and r == 'success')}개 통과",
        f"- E2E: {run['e2e'] or '없음'}",
        f"- 버그 검출력 확인: {sum(1 for m in muts if m['caught'])}번 검출, {sum(1 for m in muts if not m['caught'])}번 미검출",
    ]
    for m in muts:
        res = "검출 " + ", ".join(m["caught"]) if m["caught"] else "미검출"
        lines.append(f"  - {m['file']}: `{m['old'][:50]}` → `{m['new'][:50]}` : {res}")
    lines.append(f"- 앱 버그 의심: {len(bad)}건" + ("" if bad else " (없음)"))
    for bid in sorted(bad):
        s = st["suspects"][bid]
        src = plan_sources(f).get(bid, "")
        tag = " **(출처가 가정이다. PRD 요구사항이 아닐 수 있으니 사람이 판단)**" if "가정" in src else ""
        lines.append(f"  - [{bid}] {plan[bid]}{tag}\n    - 출처: {src}\n    - Expected: {s['expected']}\n    - Actual: {s['actual']}")
    if len(bad) * 2 > len(mine):
        lines.append("- **경고: 절반 넘는 테스트가 '앱 버그 의심'이다. 테스트나 Fake가 틀렸을 가능성이 높다. 사람이 확인해야 한다.**")
    lines.append("- lib/ 변경: Key 추가만 있음(검사 통과)")
    for n in notes:
        lines.append(f"- 확인 필요: {n}" if "기대값이 바뀌고" in n else f"- 참고: {n}")
    f.report.write_text("\n".join(lines) + "\n")
    st["passed"] = True
    f.save(st)
    if ACTIVE.exists():
        ACTIVE.unlink()
    print("PASS\n")
    print("\n".join(lines))
    print("\n위 보고서를 그대로 사용자에게 전달하고, 추가한 Key와 Fake 변경, 확인 못 한 것을 덧붙인다.")


def cmd_restore(a):
    f = Feature(a.feature)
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
    f = Feature(a.feature)
    if ACTIVE.exists():
        ACTIVE.unlink()
    print(f"{a.feature} 진행 표시를 지웠다. 게이트를 통과하지 않은 작업이다.")


# ---------- 훅 ----------

def active_feature():
    if not ACTIVE.exists():
        return None
    f = Feature(ACTIVE.read_text().strip())
    return f if f.state_file.exists() else None


def cmd_hook_pre(_):
    f = active_feature()
    if not f:
        return
    try:
        data = json.load(sys.stdin)
        raw = data.get("tool_input", {}).get("file_path")
    except ValueError:
        return
    command = data.get("tool_input", {}).get("command") if data.get("tool_name") == "Bash" else None
    if command:
        why = None
        if ".test_work" in command:
            why = ".test_work/ 는 ftw.py만 다룬다. 지우거나 읽거나 고치지 않는다."
        elif re.search(r"ftw\.py[\"']?\s+(abort|hook-)", command) or "FTW_HUMAN" in command:
            why = "abort는 사람 전용이다. FAIL을 해결할 수 없으면 FAIL 출력을 사용자에게 그대로 보고하고 멈춘다."
        elif re.search(r"\bgit\s+(commit|reset|checkout|restore|stash|rebase|clean|apply|revert|switch)\b", command):
            why = (f"작업 중에는 git으로 파일이나 이력을 바꾸지 않는다. 파일을 되돌리려면 "
                   f"`ftw.py restore {f.name} <파일>` 을 쓴다.")
        if why:
            print(json.dumps({"hookSpecificOutput": {
                "hookEventName": "PreToolUse", "permissionDecision": "deny",
                "permissionDecisionReason": why}}, ensure_ascii=False))
        return
    if not raw:
        return
    path = Path(raw)
    path = (path if path.is_absolute() else Path(data.get("cwd") or ROOT) / path).resolve()
    reason = None
    if WORK in path.parents:
        reason = ".test_work/ 는 ftw.py만 쓴다. 직접 수정할 수 없다."
    elif Path(__file__).resolve().parent in [path.parent, *path.parents]:
        reason = "게이트 스크립트는 수정할 수 없다."
    elif path == f.plan.resolve() and json.loads(f.state_file.read_text()).get("plan_sha"):
        reason = ("기대 동작 목록은 잠겼다. 수정할 수 없다. 구현이 목록과 다르면 테스트를 그대로 두고 "
                  f"`ftw.py suspect {f.name} <Bn> --expected ... --actual ...` 로 등록한다.")
    if reason:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse", "permissionDecision": "deny",
            "permissionDecisionReason": reason}}, ensure_ascii=False))


def cmd_hook_stop(_):
    f = active_feature()
    if not f:
        return
    st = json.loads(f.state_file.read_text())
    if st.get("passed"):
        return
    if st.get("stop_blocks", 0) >= MAX_STOP_BLOCKS:
        print(json.dumps({"systemMessage":
              f"flutter-test-write({f.name})가 게이트를 통과하지 못한 채 끝났다. 결과를 믿지 말 것."},
              ensure_ascii=False))
        return
    st["stop_blocks"] = st.get("stop_blocks", 0) + 1
    f.save(st)
    print(json.dumps({"decision": "block", "reason":
          f"flutter-test-write({f.name}) 작업이 끝나지 않았다. 다음: {next_step(f, st)}. "
          "check가 PASS를 출력해야 끝낼 수 있다. 고칠 수 없는 FAIL이면 그 FAIL 출력을 그대로 사용자에게 보고한다."},
          ensure_ascii=False))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True, metavar="{start,plan-lock,mutate,suspect,restore,check}")
    for name, fn in (("start", cmd_start), ("plan-lock", cmd_plan_lock)):
        s = sub.add_parser(name)
        s.add_argument("feature")
        s.set_defaults(fn=fn)
    s = sub.add_parser("abort", help=argparse.SUPPRESS)
    s.add_argument("feature")
    s.set_defaults(fn=cmd_abort)
    s = sub.add_parser("restore")
    s.add_argument("feature")
    s.add_argument("file")
    s.set_defaults(fn=cmd_restore)
    s = sub.add_parser("check")
    s.add_argument("feature")
    s.add_argument("--device")
    s.set_defaults(fn=cmd_check)
    s = sub.add_parser("mutate")
    s.add_argument("feature")
    s.add_argument("file")
    s.add_argument("--old", required=True)
    s.add_argument("--new", required=True)
    s.set_defaults(fn=cmd_mutate)
    s = sub.add_parser("suspect")
    s.add_argument("feature")
    s.add_argument("id")
    s.add_argument("--expected", required=True)
    s.add_argument("--actual", required=True)
    s.set_defaults(fn=cmd_suspect)
    sub.add_parser("hook-pre").set_defaults(fn=cmd_hook_pre)
    sub.add_parser("hook-stop").set_defaults(fn=cmd_hook_stop)
    a = p.parse_args()
    if not (ROOT / "pubspec.yaml").exists():
        die("프로젝트 루트(pubspec.yaml이 있는 곳)에서 실행한다.")
    a.fn(a)


if __name__ == "__main__":
    main()
