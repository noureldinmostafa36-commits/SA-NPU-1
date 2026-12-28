#!/usr/bin/env python3
"""Mechanical consistency check of IC-01..IC-12 (v0.3).

Parses the port tables (section 3) of every contract and the netlist (section 7b)
of IC-12, then checks every connection and every section-7 table.
Width is compared both as a number AND as the symbolic name (e.g. C_IDX_AW),
because a numeric-only check cannot see a latent mismatch such as C_IN_AW vs C_HID_AW.

Usage: python3 check_contracts.py [directory]   (default: current directory)
Exit code 0 = all checks pass, 1 = at least one failure.
"""
import re, sys, os, collections

D = sys.argv[1] if len(sys.argv) > 1 else "."
CONST = {"G_DATA_W": 8, "G_ACC_W": 32, "G_BIAS_W": 32,
         "C_IN_AW": 2, "C_HID_AW": 2, "C_WADDR_W": 4, "C_BADDR_W": 3}
CONST["C_IDX_AW"] = max(CONST["C_IN_AW"], CONST["C_HID_AW"])

n_pass = 0
fails = []

def ok(cond, msg):
    global n_pass
    if cond:
        n_pass += 1
    else:
        fails.append(msg)

def read(n):
    return open(os.path.join(D, f"IC-{n:02d}.md"), encoding="utf-8").read()

def cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]

def unt(x):
    return x.strip().strip("`")

def width_parse(w):
    """'G_DATA_W (8)' -> ('G_DATA_W', 8) ; '1' -> ('1', 1)"""
    m = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*) \((\d+)\)", w)
    if m:
        return m.group(1), int(m.group(2))
    if re.fullmatch(r"\d+", w):
        return w, int(w)
    return w, None

def section(text, num):
    m = re.search(rf"^## {num}\. .*?$(.*?)(?=^## \d+\. |\Z)", text, re.S | re.M)
    return m.group(1) if m else ""

ports = {}      # (mod, port) -> dict
mods = {}       # mod -> name
texts = {}
for n in range(1, 13):
    t = read(n); texts[n] = t
    mod = f"M{n:02d}"
    title = re.match(r"# IC-(\d\d) - M-(\d\d) (.*)", t)
    ok(title and int(title.group(1)) == n and int(title.group(2)) == n, f"IC-{n:02d}: title/module mismatch")
    mods[mod] = title.group(3) if title else "?"
    for k in range(1, 11):
        ok(re.search(rf"^## {k}\. ", t, re.M) is not None, f"IC-{n:02d}: section {k} missing")
    ok("v0.3 / Draft" in t, f"IC-{n:02d}: version line not v0.3")
    names_seen = set()
    for line in section(t, 3).splitlines():
        if not line.startswith("| `"):
            continue
        c = cells(line)
        ok(len(c) == 7, f"IC-{n:02d}: port row without 7 columns: {line[:60]}")
        name, d, w, sign, vt, meaning, rule = c[0].strip("`"), c[1], c[2], c[3], unt(c[4]), c[5], c[6]
        ok(name not in names_seen, f"IC-{n:02d}: duplicate port {name}")
        names_seen.add(name)
        sym, num = width_parse(w)
        ok(num is not None, f"IC-{n:02d}.{name}: unreadable width '{w}'")
        if sym in CONST:
            ok(CONST[sym] == num, f"IC-{n:02d}.{name}: {sym} is {CONST[sym]} but table says {num}")
        # direction suffix
        ok((d == "in" and name.endswith("_i")) or (d == "out" and name.endswith("_o")),
           f"IC-{n:02d}.{name}: direction '{d}' does not match name suffix")
        # VHDL type vs width/sign
        if vt == "std_logic":
            ok(num == 1 and sign == "unsigned", f"IC-{n:02d}.{name}: std_logic must be 1 bit unsigned")
        else:
            m = re.fullmatch(r"(signed|unsigned)\((\d+) downto 0\)", vt)
            ok(m is not None, f"IC-{n:02d}.{name}: unknown VHDL type {vt}")
            if m:
                ok(m.group(1) == sign and int(m.group(2)) + 1 == num,
                   f"IC-{n:02d}.{name}: VHDL type {vt} disagrees with sign/width")
        ports[(mod, name)] = dict(dir=d, sym=sym, num=num, sign=sign, vt=vt, n=n)
    ok(any(p[0] == mod and p[1] == "clk_i" for p in ports), f"IC-{n:02d}: no clk_i")
    ok((mod, "rst_n_i") in ports, f"IC-{n:02d}: no rst_n_i")

# ---- sa_top ports (IC-12 section 3 is parsed as module M12)
TOP = "M12"

# ---- netlist (IC-12 section 7b)
t12 = texts[12]
net_sec = re.search(r"## 7b\. .*?\n(.*?)(?=\nClock `clk_i`)", t12, re.S).group(1)
nets = []
for line in net_sec.splitlines():
    if line.startswith("| `"):
        c = cells(line)
        nets.append(dict(src=c[0].strip("`"), dst=c[1].strip("`"), w=c[2], sign=c[3], note=c[4]))

def ep(s):
    mod, port = s.split(".")
    return ("M12" if mod == "sa_top" else mod, port)

drivers = collections.defaultdict(list)
loads = collections.defaultdict(list)
for i, nn in enumerate(nets, 1):
    s, d = ep(nn["src"]), ep(nn["dst"])
    ok(s in ports, f"net {i}: unknown source {nn['src']}")
    ok(d in ports, f"net {i}: unknown sink {nn['dst']}")
    if s not in ports or d not in ports:
        continue
    ps, pd = ports[s], ports[d]
    # direction: normal module outputs drive; for sa_top the roles invert
    src_ok = (ps["dir"] == "out") if s[0] != TOP else (ps["dir"] == "in")
    dst_ok = (pd["dir"] == "in") if d[0] != TOP else (pd["dir"] == "out")
    ok(src_ok, f"net {i}: source {nn['src']} is not a driving port")
    ok(dst_ok, f"net {i}: sink {nn['dst']} is not a receiving port")
    ok(ps["num"] == pd["num"], f"net {i}: width {nn['src']}={ps['num']} vs {nn['dst']}={pd['num']}")
    ok(ps["sym"] == pd["sym"], f"net {i}: SYMBOLIC width {nn['src']}={ps['sym']} vs {nn['dst']}={pd['sym']}")
    ok(ps["sign"] == pd["sign"], f"net {i}: sign {nn['src']}={ps['sign']} vs {nn['dst']}={pd['sign']}")
    ok(ps["vt"] == pd["vt"], f"net {i}: VHDL type {nn['src']}={ps['vt']} vs {nn['dst']}={pd['vt']}")
    wsym, wnum = width_parse(nn["w"])
    ok(wnum == ps["num"] and wsym == ps["sym"], f"net {i}: netlist width '{nn['w']}' vs port '{ps['sym']} ({ps['num']})'")
    ok(nn["sign"] == ps["sign"], f"net {i}: netlist sign '{nn['sign']}' vs port '{ps['sign']}'")
    drivers[d].append(s); loads[s].append(d)

# every module input has exactly one driver (a_i: two, through the layer mux); clk/rst are global
for (mod, name), p in sorted(ports.items()):
    if mod == TOP or p["dir"] != "in" or name in ("clk_i", "rst_n_i"):
        continue
    nd = len(drivers[(mod, name)])
    if (mod, name) == ("M07", "a_i"):
        ok(nd == 2, "M07.a_i must have exactly 2 sources (layer mux), has %d" % nd)
    else:
        ok(nd == 1, f"{mod}.{name}: {nd} drivers (must be 1)")
# top outputs driven once, top inputs used
for (mod, name), p in sorted(ports.items()):
    if mod != TOP or name in ("clk_i", "rst_n_i"):
        continue
    if p["dir"] == "out":
        ok(len(drivers[(mod, name)]) == 1, f"sa_top.{name}: {len(drivers[(mod, name)])} drivers")
    else:
        ok(len(loads[(mod, name)]) >= 1, f"sa_top.{name}: unused input")

# outputs: used or listed as intentionally open
unc = re.search(r"\*\*Unconnected outputs \(intentional\)\*\*(.*?)(?=\n## )", t12, re.S).group(1)
open_list = set()
for line in unc.splitlines():
    if line.startswith("| `"):
        a, b = cells(line)[0].strip("`").split(".")
        open_list.add((a, b))
for (mod, name), p in sorted(ports.items()):
    if mod == TOP or p["dir"] != "out":
        continue
    used = len(loads[(mod, name)]) > 0
    ok(used or (mod, name) in open_list, f"{mod}.{name}: output neither used nor listed as open")
    ok(not (used and (mod, name) in open_list), f"{mod}.{name}: both used and listed as open")
for a in open_list:
    ok(a in ports, f"open list names unknown port {a}")

# ---- section 7 of every contract must agree with the netlist
for n in range(1, 13):
    mod = f"M{n:02d}"
    s7 = section(texts[n], 7) if n != 12 else texts[12].split("## 7b.")[0]
    s7 = re.split(r"^## 7b\.", s7, flags=re.M)[0]
    blocks = re.split(r"\*\*(.*?)\*\*", s7)
    # blocks: ['', title1, body1, title2, body2 ...]
    tbl = {}
    for i in range(1, len(blocks), 2):
        tbl[blocks[i]] = blocks[i + 1]
    if n != 12:
        ins = tbl.get("Inputs (driver)", ""); outs = tbl.get("Outputs (loads)", "")
    else:
        ins = tbl.get("Inputs of sa_top (where they go)", ""); outs = tbl.get("Outputs of sa_top (driver)", "")
    def rows(b):
        r = {}
        for line in b.splitlines():
            if line.startswith("| `"):
                c = cells(line); r[c[0].strip("`")] = c[1]
        return r
    rin, rout = rows(ins), rows(outs)
    modports = {k[1]: v for k, v in ports.items() if k[0] == mod}
    for pn, p in modports.items():
        if p["dir"] == "in" and n != 12:
            ok(pn in rin, f"IC-{n:02d} sec7: input {pn} missing")
        if p["dir"] == "out" and n != 12:
            ok(pn in rout, f"IC-{n:02d} sec7: output {pn} missing")
    for pn in list(rin) + list(rout):
        ok(pn in modports, f"IC-{n:02d} sec7: lists unknown port {pn}")
    if n != 12:
        for pn, drv in rin.items():
            if pn in ("clk_i", "rst_n_i"):
                continue
            want = sorted(f"{a[0]}.{a[1]}".replace("M12.", "sa_top.") for a in drivers[(mod, pn)])
            got = sorted(re.findall(r"`((?:M\d\d|sa_top)\.[a-z0-9_]+)`", drv))
            ok(want == got, f"IC-{n:02d} sec7: {pn} driven by {got}, netlist says {want}")
        for pn, ld in rout.items():
            want = sorted(f"{a[0]}.{a[1]}".replace("M12.", "TOP.") for a in loads[(mod, pn)])
            got = sorted(re.findall(r"`((?:M\d\d|TOP)\.[a-z0-9_]+)`", ld))
            if (mod, pn) in open_list:
                ok(ld.startswith("OPEN"), f"IC-{n:02d} sec7: {pn} must say OPEN")
            else:
                ok(want == got, f"IC-{n:02d} sec7: {pn} goes to {got}, netlist says {want}")
    else:
        # sa_top: inputs -> goes to ; outputs <- driven by
        for pn, goes in rin.items():
            if pn in ("clk_i", "rst_n_i"):
                continue
            want = sorted(f"{a[0]}.{a[1]}" for a in loads[(TOP, pn)])
            got = sorted(re.findall(r"`(M\d\d\.[a-z0-9_]+)`", goes))
            ok(want == got, f"IC-12 sec7: input {pn} goes to {got}, netlist says {want}")
        for pn, drv in rout.items():
            want = sorted(f"{a[0]}.{a[1]}" for a in drivers[(TOP, pn)])
            got = sorted(re.findall(r"`(M\d\d\.[a-z0-9_]+)`", drv))
            ok(want == got, f"IC-12 sec7: output {pn} driven by {got}, netlist says {want}")

# ---- clk/rst reach all modules; the statement exists in IC-12
ok("Clock `clk_i` goes to every module" in t12, "IC-12: clock sentence missing")

# ---- naming rules
retired = {
    "IC-02": [r"`x0_i`", r"`x1_i`"],           # must now be x0_data_i / x1_data_i
    "ALL": [r"`rd_idx_i`", r"`wr_idx_i`", r"\bM0 \(Q0", r"\bSHIFT\b(?!`)"],
}
for n in range(1, 13):
    t = texts[n]
    # strip rename-annotation lines (they intentionally quote the old names)
    keep = [l for l in t.splitlines() if "Renamed from" not in l and "OI-10 |" not in l]
    body = "\n".join(keep)
    for pat in retired["ALL"]:
        ok(re.search(pat, body) is None, f"IC-{n:02d}: retired name still present: {pat}")
    if n == 2:
        for pat in retired["IC-02"]:
            ok(re.search(pat, body) is None, f"IC-02: retired name still present: {pat}")

# in_vld_i must exist only in M-08 as a port; elsewhere only inside explicit annotations
for n in range(1, 13):
    for ln in texts[n].splitlines():
        if "`in_vld_i`" in ln or "in_vld_i" in ln:
            allowed = (n == 8) or ("M-08" in ln) or ("M08.in_vld_i" in ln) or ("workbook" in ln.lower()) or ("renamed" in ln.lower()) \
                      or ("OI-10" in ln) or ("(v0.2)" in ln) or ("From v0.3" in ln) or ("OI-01" in ln)
            ok(allowed, f"IC-{n:02d}: stray in_vld_i: {ln[:90]}")

# prefix rule: any ALL_CAPS identifier used as a constant must start with G_ or C_ (except TC/ST/OI/IC ids etc.)
for n in range(1, 13):
    for ln in texts[n].splitlines():
        if "unprefixed" in ln:      # rename annotation that quotes the old names on purpose
            continue
        for m in re.finditer(r"`(M0|SHIFT|THRESHOLD)`", ln):
            ok(False, f"IC-{n:02d}: unprefixed constant {m.group(0)}")

# test-case IDs of the workbook must all still be present in each contract
orig_dir = os.path.join(D, "orig")
if os.path.isdir(orig_dir):
    for n in range(1, 13):
        o = open(os.path.join(orig_dir, f"IC-{n:02d}.md"), encoding="utf-8").read()
        for tc in sorted(set(re.findall(r"TC-[A-Z]+-\d\d", o))):
            ok(tc in texts[n], f"IC-{n:02d}: test id {tc} lost")
        for st in sorted(set(re.findall(r"ST-\d\d", o))):
            ok(st in texts[n], f"IC-{n:02d}: system test {st} lost")

# ---- informational: same port name with different width/type in different modules
by = collections.defaultdict(set)
for (mod, name), p in ports.items():
    if name in ("clk_i", "rst_n_i"):
        continue
    by[name].add((p["sym"], p["sign"], p["vt"]))
info = {k: sorted(v) for k, v in by.items() if len({(a, b) for a, b, c in v}) > 1 or len({c for a, b, c in v}) > 1}

print(f"nets parsed: {len(nets)}   ports parsed: {len(ports)}")
print(f"CHECKS PASSED: {n_pass}   FAILED: {len(fails)}")
for f in fails:
    print("FAIL:", f)
print("\nINFO - same port name, different width/type in different modules (module-local, not a wiring error):")
for k, v in sorted(info.items()):
    where = sorted(m for (m, nm) in ports if nm == k)
    print(f"  {k:14s} {v}  in {where}")
sys.exit(1 if fails else 0)
