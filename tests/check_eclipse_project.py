#!/usr/bin/env python3
"""V1/V2 checks for a generated Eclipse CDT project.

V1 (structure):
  - .project linked resources match the source root's top-level entries
  - .cproject source entries match linked directories (or physical dirs)
  - every include path exists (project/build paths are errors; system paths warn)
  - no duplicate link names / macro names; required natures/build commands

V2 (flag fidelity):
  - every -I/-isystem/-iquote from compile_commands.json appears in .cproject
  - every -D from compile_commands.json appears as a macro with the same value
  - every compiled source file under the source root is covered by a source entry
"""

import argparse
import json
import os
import shlex
import sys
import xml.etree.ElementTree as ET

errors = []
warnings = []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def real(p):
    return os.path.realpath(os.path.normpath(p))


def is_under(path, root):
    path = real(path)
    root = real(root)
    return path == root or path.startswith(root + os.sep)


def expected_top_entries(source, project):
    project = real(project)
    out = []
    for name in sorted(os.listdir(source)):
        if name.startswith("."):
            continue
        if name == "build" or name.startswith("build-"):
            continue
        if real(os.path.join(source, name)) == project:
            continue
        out.append(name)
    return out


def expected_source_entries(source, project):
    """Source entries for the generator's project modes.

    A project located exactly at SOURCE_DIR/<top> (e.g. SOURCE_DIR/ft) uses
    "." as its own source entry because the project root is that source dir.
    Nested projects (SOURCE_DIR/ft/eclipse) keep their top-level entry and
    exclude the project subtree there.
    """
    top = expected_top_entries(source, project)
    project = real(project)
    source = real(source)
    top_dirs = [n for n in top if os.path.isdir(os.path.join(source, n))]
    if project != source:
        parent = os.path.dirname(project)
        name = os.path.basename(project)
        if (parent == source and not name.startswith(".") and
                name != "build" and not name.startswith("build-")):
            return sorted(top_dirs + ["."])
    return sorted(top_dirs)


def parse_project(path):
    tree = ET.parse(path)
    root = tree.getroot()
    natures = [n.text for n in root.findall("./natures/nature")]
    commands = [c.text for c in root.findall("./buildSpec/buildCommand/name")]
    links = {}
    for link in root.findall("./linkedResources/link"):
        name = link.findtext("name")
        typ = link.findtext("type")
        loc = link.findtext("location")
        uri = link.findtext("locationURI")
        links[name] = {"type": int(typ), "location": loc, "locationURI": uri}
    return root, natures, commands, links


def parse_cproject(path):
    tree = ET.parse(path)
    root = tree.getroot()
    src = []
    src_excl = {}
    incs = []
    macros = {}
    for p in root.findall(".//storageModule[@moduleId='org.eclipse.cdt.core.pathentry']/pathentry"):
        kind = p.get("kind")
        if kind == "src":
            path_val = p.get("path")
            src.append(path_val)
            src_excl[path_val] = p.get("excluding", "")
        elif kind == "inc":
            incs.append((p.get("include"), p.get("system") == "true"))
        elif kind == "mac":
            name = p.get("name")
            val = p.get("value")
            if name in macros:
                err(f"duplicate macro '{name}'")
            macros[name] = val
    return root, src, src_excl, incs, macros


def parse_compile_command(cmd, cwd):
    toks = shlex.split(cmd)
    incs = set()
    defs = []
    i = 0
    while i < len(toks):
        t = toks[i]
        nxt = toks[i + 1] if i + 1 < len(toks) else None
        if t in ("-I", "-isystem", "-iquote") and nxt is not None:
            incs.add(real(os.path.join(cwd, nxt) if not os.path.isabs(nxt) else nxt))
            i += 2
            continue
        if t in ("-D",) and nxt is not None:
            defs.append(nxt)
            i += 2
            continue
        if t.startswith("-I") and len(t) > 2:
            incs.add(real(os.path.join(cwd, t[2:]) if not os.path.isabs(t[2:]) else t[2:]))
        elif t.startswith("-isystem") and len(t) > len("-isystem"):
            p = t[len("-isystem"):]
            incs.add(real(os.path.join(cwd, p) if not os.path.isabs(p) else p))
        elif t.startswith("-iquote") and len(t) > len("-iquote"):
            p = t[len("-iquote"):]
            incs.add(real(os.path.join(cwd, p) if not os.path.isabs(p) else p))
        elif t.startswith("-D") and len(t) > 2:
            defs.append(t[2:])
        i += 1
    return incs, defs


def split_define(d):
    if "=" in d:
        n, v = d.split("=", 1)
        return n, v
    return d, "1"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--project-dir", required=True)
    ap.add_argument("--source-dir", required=True)
    ap.add_argument("--build-dir", required=True)
    ap.add_argument("--compile-db", required=True)
    ap.add_argument("--name", default="")
    args = ap.parse_args()

    source = real(args.source_dir)
    build = real(args.build_dir)
    project = real(args.project_dir)

    pj_path = os.path.join(project, ".project")
    cp_path = os.path.join(project, ".cproject")
    for p in (pj_path, cp_path):
        if not os.path.isfile(p):
            err(f"missing {p}")
    if errors:
        return fail()

    try:
        _, natures, commands, links = parse_project(pj_path)
        _, src_entries, src_excl, inc_entries, macros = parse_cproject(cp_path)
    except ET.ParseError as e:
        err(f"XML parse error: {e}")
        return fail()

    # ---- V1: project structure -------------------------------------------
    if args.name and os.path.basename(pj_path) and args.name not in ET.parse(pj_path).getroot().findtext("name", ""):
        err(f".project name does not contain '{args.name}'")

    for required in ("org.eclipse.cdt.core.cnature", "org.eclipse.cdt.core.ccnature"):
        if required not in natures:
            err(f"missing nature {required}")
    if "org.eclipse.cdt.make.core.makeBuilder" not in commands:
        err("missing makeBuilder build command")

    top = expected_top_entries(source, project)
    expected_src = expected_source_entries(source, project)
    root_mode = (project == source)
    if root_mode:
        if links:
            err(f"root-mode project should have no linked resources, found {len(links)}")
    else:
        if set(links) != set(top):
            missing = sorted(set(top) - set(links))
            extra = sorted(set(links) - set(top))
            if missing:
                err(f"missing linked resources: {missing}")
            if extra:
                err(f"unexpected linked resources: {extra}")
        for name, meta in links.items():
            p = os.path.join(source, name)
            want = 2 if os.path.isdir(p) else 1
            if meta["type"] != want:
                err(f"link '{name}' type {meta['type']} != {want}")
            if meta["location"] and real(meta["location"]) != real(p):
                err(f"link '{name}' location {meta['location']} != {p}")

    if set(src_entries) != set(expected_src):
        err(f"source entries {sorted(src_entries)} != expected entries {sorted(expected_src)}")

    for p in src_entries:
        full = os.path.join(source, p) if not os.path.isabs(p) else p
        if not os.path.isdir(full):
            err(f"source entry does not exist as a directory: {p}")

    # A nested project (SOURCE_DIR/ft/eclipse) must be excluded from its
    # containing source entry; otherwise Eclipse indexes generated project files.
    project_rel = os.path.relpath(project, source)
    if project_rel != "." and not project_rel.startswith(".." + os.sep) and not os.path.isabs(project_rel):
        top_name = project_rel.split(os.sep)[0]
        if top_name in src_entries and top_name != project_rel:
            expected_exclude = f"{project_rel}/**"
            if expected_exclude not in src_excl.get(top_name, ""):
                err(f"source entry '{top_name}' does not exclude project subtree '{expected_exclude}'")

    for inc, system in inc_entries:
        full = real(inc)
        if not os.path.exists(full):
            if is_under(full, source) or is_under(full, build):
                err(f"include path missing: {inc}")
            else:
                warn(f"system include path missing: {inc}")
    if not inc_entries:
        err("no include entries in .cproject")
    if not macros:
        err("no macros in .cproject")

    # ---- V2: flag fidelity ----------------------------------------------
    try:
        with open(args.compile_db, encoding="utf-8") as f:
            cc = json.load(f)
    except Exception as e:
        err(f"cannot read compile database: {e}")
        return fail()

    c_incs = {real(i) for i, _ in inc_entries}
    all_compile_incs = set()
    all_compile_defs = {}
    source_files = 0
    for entry in cc:
        cwd = entry["directory"]
        cmd = entry.get("command")
        if not cmd and entry.get("arguments"):
            cmd = " ".join(shlex.quote(a) for a in entry["arguments"])
        if not cmd:
            continue
        incs, defs = parse_compile_command(cmd, cwd)
        all_compile_incs |= incs
        for d in defs:
            n, v = split_define(d)
            all_compile_defs[n] = v
        f = real(entry["file"])
        if is_under(f, source):
            source_files += 1
            rel = os.path.relpath(f, source)
            top_name = rel.split(os.sep)[0]
            if top_name not in src_entries:
                project_rel = os.path.relpath(project, source)
                covered_by_root_entry = (
                    "." in src_entries and
                    (project_rel == top_name or project_rel.startswith(top_name + os.sep)))
                if not covered_by_root_entry:
                    err(f"compiled source not covered by a source entry: {rel}")

    if not all_compile_incs:
        err("no include flags found in compile database")
    for inc in sorted(all_compile_incs):
        if inc not in c_incs:
            err(f"compile include missing from .cproject: {inc}")

    for name, val in sorted(all_compile_defs.items()):
        if name not in macros:
            err(f"compile define missing from .cproject: {name}={val}")
        elif macros[name] != val:
            err(f"define value mismatch for {name}: .cproject={macros[name]!r} compile={val!r}")

    if source_files == 0:
        err("no compiled source files under the source root")

    for w in warnings:
        print(f"WARN: {w}")
    if errors:
        print(f"FAIL: {len(errors)} problem(s)")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(
        f"OK: links={len(links)} sourceEntries={len(src_entries)} "
        f"includes={len(inc_entries)} macros={len(macros)} "
        f"compileFiles={source_files} compileIncludes={len(all_compile_incs)} "
        f"compileDefines={len(all_compile_defs)}"
    )
    return 0


def fail():
    for e in errors:
        print(f"FAIL: {e}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
