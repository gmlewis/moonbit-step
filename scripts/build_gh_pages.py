#!/usr/bin/env python3
"""Build the static GitHub Pages catalog site for moonbit-step (`_site/`).

Discovers every top-level example (`examples/<NN>-*`) AND every component
example from `./run-example.sh --list`, generates each example's detailed STEP
model via `./run-example.sh` (with smart two-tier caching via `--cache-from`),
converts it to an OCCT-tessellated `assembly.glb` via `./scripts/step_to_glb.py`,
renders an isometric PNG thumbnail via `solidcraft-cli snapshot` (falling back
to `./scripts/render_step.py`), writes `_site/manifest.json`, and generates:
  - `_site/index.html` — searchable catalog grid (Examples + Component Library)
  - `_site/examples/<dir>/index.html` — interactive 3D glTF viewer (+ Full Screen)
  - `_site/components/<name>/index.html` — interactive 3D glTF viewer (+ Full Screen)

Existing `_site/api/` (or `<cache-from>/api/`) is always preserved across builds.
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path


MANIFEST_SCHEMA = 1
SKIP_DIRS = {"_build", ".mooncakes", ".git", "__pycache__"}

CATALOG_CSS = """\
:root {
  --bg: #f6f8fa;
  --surface: #ffffff;
  --fg: #1f2328;
  --muted: #59636e;
  --border: #d0d7de;
  --accent: #0969da;
  --shadow: 0 2px 10px rgba(31, 35, 40, 0.06);
  --shadow-hover: 0 10px 28px rgba(9, 105, 218, 0.14);
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #0d1117;
    --surface: #161b22;
    --fg: #e6edf3;
    --muted: #8b949e;
    --border: #30363d;
    --accent: #58a6ff;
    --shadow: 0 2px 12px rgba(0, 0, 0, 0.35);
    --shadow-hover: 0 12px 30px rgba(88, 166, 255, 0.18);
  }
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: var(--bg);
  color: var(--fg);
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  line-height: 1.55;
}
header.hero {
  max-width: 1240px;
  margin: 0 auto;
  padding: 2.5rem 1.5rem 1.25rem;
}
.hero-top {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 1rem;
}
.hero h1 { margin: 0; font-size: 2.1rem; font-weight: 700; letter-spacing: -0.02em; }
.hero-links { display: flex; gap: 0.75rem; align-items: center; }
.pill {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  padding: 0.32rem 0.75rem;
  border: 1px solid var(--border);
  border-radius: 999px;
  background: var(--surface);
  color: var(--fg);
  font-size: 0.85rem;
  font-weight: 550;
  text-decoration: none;
}
.pill:hover { border-color: var(--accent); color: var(--accent); }
.hero p.subtitle { margin: 0.55rem 0 1.2rem; color: var(--muted); max-width: 760px; font-size: 1.02rem; }
.search-bar {
  width: 100%;
  max-width: 440px;
  padding: 0.55rem 0.9rem;
  border: 1px solid var(--border);
  border-radius: 9px;
  background: var(--surface);
  color: var(--fg);
  font: inherit;
  font-size: 0.95rem;
}
.search-bar:focus { outline: 2px solid var(--accent); border-color: var(--accent); }
main { max-width: 1240px; margin: 0 auto; padding: 0.5rem 1.5rem 4rem; }
h2.section-heading {
  margin: 2rem 0 1rem;
  font-size: 1.35rem;
  font-weight: 650;
  padding-bottom: 0.35rem;
  border-bottom: 1px solid var(--border);
}
h2.section-heading:first-of-type { margin-top: 0.75rem; }
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
  gap: 1.15rem;
}
.card {
  display: flex;
  flex-direction: column;
  border: 1px solid var(--border);
  border-radius: 12px;
  overflow: hidden;
  background: var(--surface);
  color: inherit;
  text-decoration: none;
  box-shadow: var(--shadow);
  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
}
.card:hover { transform: translateY(-3px); border-color: var(--accent); box-shadow: var(--shadow-hover); }
.thumb-wrap {
  aspect-ratio: 4 / 3;
  background: radial-gradient(circle at 50% 45%, rgba(100, 145, 210, 0.14), transparent 75%);
  display: flex;
  align-items: center;
  justify-content: center;
  overflow: hidden;
  border-bottom: 1px solid var(--border);
}
.thumb-wrap img { width: 100%; height: 100%; object-fit: contain; display: block; }
.thumb-placeholder { color: var(--muted); font-size: 0.88rem; }
.card-body { padding: 0.9rem 1rem 1rem; display: flex; flex-direction: column; gap: 0.3rem; flex: 1; }
.card-tag {
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  font-size: 0.76rem;
  color: var(--accent);
  font-weight: 600;
}
.card-title { margin: 0; font-size: 1.04rem; font-weight: 650; }
.card-desc {
  margin: 0;
  font-size: 0.86rem;
  color: var(--muted);
  display: -webkit-box;
  -webkit-line-clamp: 3;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
footer {
  max-width: 1240px;
  margin: 0 auto;
  padding: 1.5rem;
  border-top: 1px solid var(--border);
  color: var(--muted);
  font-size: 0.85rem;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 0.75rem;
}
footer a { color: var(--accent); text-decoration: none; }
footer a:hover { text-decoration: underline; }
"""

DETAIL_PAGE_CSS = """\
:root {
  --bg: #ffffff;
  --fg: #1f2328;
  --muted: #59636e;
  --border: #d0d7de;
  --accent: #0969da;
  --code-bg: #f6f8fa;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #0d1117;
    --fg: #e6edf3;
    --muted: #8b949e;
    --border: #30363d;
    --accent: #58a6ff;
    --code-bg: #161b22;
  }
}
* { box-sizing: border-box; }
body {
  max-width: 1040px;
  margin: 0 auto;
  padding: 1.75rem 1.5rem 3.5rem;
  background: var(--bg);
  color: var(--fg);
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  line-height: 1.6;
}
nav.gh-pages-nav {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  margin-bottom: 1.25rem;
  padding-bottom: 0.7rem;
  border-bottom: 1px solid var(--border);
  font-size: 0.9rem;
}
nav.gh-pages-nav a { color: var(--accent); text-decoration: none; font-weight: 600; }
nav.gh-pages-nav a:hover { text-decoration: underline; }
h1 { margin: 0 0 0.4rem; font-size: 1.9rem; font-weight: 700; }
p.desc { margin: 0 0 1rem; color: var(--muted); font-size: 1rem; }
pre.cmd {
  margin: 0 0 1.25rem;
  padding: 0.7rem 1rem;
  border: 1px solid var(--border);
  border-radius: 8px;
  background: var(--code-bg);
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  font-size: 0.88rem;
  overflow-x: auto;
}
.model-panel {
  position: relative;
  margin: 1rem 0 1.5rem;
  min-height: 540px;
  border: 1px solid var(--border);
  border-radius: 10px;
  overflow: hidden;
  background: radial-gradient(circle at 50% 35%, rgba(100, 145, 210, 0.22), var(--bg) 72%);
}
.model-panel [hidden] { display: none !important; }
.model-panel canvas { display: block; width: 100%; height: 540px; touch-action: none; }
.model-panel:fullscreen, .model-panel:-webkit-full-screen {
  width: 100vw; height: 100vh; margin: 0; border: 0; border-radius: 0;
  background: radial-gradient(circle at 50% 35%, #1e293b, #0b0f17 75%);
}
.model-panel:fullscreen canvas, .model-panel:-webkit-full-screen canvas { width: 100vw; height: 100vh; }
.model-panel .model-fallback { display: block; width: 100%; height: auto; }
.model-hint {
  position: absolute; left: 0.75rem; top: 0.75rem;
  padding: 0.28rem 0.68rem; border: 1px solid var(--border); border-radius: 999px;
  background: color-mix(in srgb, var(--bg) 88%, transparent);
  backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px);
  color: var(--fg); font-size: 0.8rem; font-weight: 500; pointer-events: none; z-index: 5;
}
.viewer-toolbar {
  position: absolute; top: 0.75rem; right: 0.75rem;
  display: flex; flex-wrap: wrap; align-items: center; gap: 0.45rem;
  padding: 0.4rem 0.55rem; border: 1px solid var(--border); border-radius: 10px;
  background: color-mix(in srgb, var(--bg) 84%, transparent);
  backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px); z-index: 5;
}
.viewer-btn {
  display: inline-flex; align-items: center; gap: 0.35rem;
  padding: 0.32rem 0.68rem; border: 1px solid var(--border); border-radius: 7px;
  background: color-mix(in srgb, var(--bg) 70%, var(--fg) 6%);
  color: var(--fg); font: inherit; font-size: 0.82rem; font-weight: 550; cursor: pointer;
}
.viewer-btn:hover { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--bg)); }
.viewer-btn.is-active { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 24%, var(--bg)); }
.viewer-part-tooltip {
  position: absolute; right: 0.75rem; bottom: 0.65rem;
  padding: 0.28rem 0.68rem; border: 1px solid var(--accent); border-radius: 999px;
  background: color-mix(in srgb, var(--bg) 88%, transparent);
  color: var(--fg); font-size: 0.8rem; font-weight: 550; pointer-events: none; z-index: 5;
}
.viewer-context-menu {
  position: absolute; min-width: 210px; max-width: 320px; padding: 0.35rem;
  border: 1px solid var(--border); border-radius: 9px;
  background: color-mix(in srgb, var(--bg) 94%, #000 6%);
  box-shadow: 0 10px 28px rgba(0, 0, 0, 0.42); z-index: 20;
}
.viewer-context-header {
  padding: 0.3rem 0.55rem 0.4rem; margin-bottom: 0.25rem;
  border-bottom: 1px solid var(--border); color: var(--muted); font-size: 0.76rem; font-weight: 600;
}
.viewer-context-item {
  display: flex; align-items: center; gap: 0.45rem; width: 100%;
  padding: 0.42rem 0.55rem; border: 0; border-radius: 6px;
  background: transparent; color: var(--fg); font: inherit; font-size: 0.84rem; text-align: left; cursor: pointer;
}
.viewer-context-item:hover { background: color-mix(in srgb, var(--accent) 22%, transparent); }
.viewer-focus-badge {
  position: absolute; left: 0.75rem; top: 2.95rem;
  display: inline-flex; align-items: center; gap: 0.45rem; max-width: 55%;
  padding: 0.32rem 0.6rem 0.32rem 0.75rem; border: 1px solid var(--accent); border-radius: 999px;
  background: color-mix(in srgb, var(--bg) 90%, var(--accent) 10%);
  color: var(--fg); font-size: 0.8rem; font-weight: 600; z-index: 6;
}
.viewer-focus-clear {
  border: 0; border-radius: 999px; padding: 0.1rem 0.45rem;
  background: color-mix(in srgb, var(--accent) 22%, transparent); color: var(--fg); cursor: pointer;
}
.viewer-toast {
  position: absolute; left: 50%; bottom: 0.75rem; transform: translateX(-50%);
  padding: 0.35rem 0.85rem; border: 1px solid var(--accent); border-radius: 999px;
  background: color-mix(in srgb, var(--bg) 92%, transparent);
  color: var(--fg); font-size: 0.82rem; font-weight: 550; pointer-events: none; z-index: 25;
}
"""


def get_repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def item_key(item: dict[str, str]) -> str:
    return f"{item['kind']}/{item['slug']}"


def read_module_info(repo_root: Path) -> tuple[str, str]:
    text = (repo_root / "moon.mod").read_text(encoding="utf-8")
    name_m = re.search(r'(?m)^name\s*=\s*"([^"]+)"', text)
    ver_m = re.search(r'(?m)^version\s*=\s*"([^"]+)"', text)
    return (
        name_m.group(1) if name_m else "gmlewis/step",
        ver_m.group(1) if ver_m else "0.0.0",
    )


def find_solidcraft() -> str | None:
    home_bin = Path.home() / "tools" / "bin" / "solidcraft-cli"
    if home_bin.is_file() and os.access(home_bin, os.X_OK):
        return str(home_bin)
    return shutil.which("solidcraft-cli")


def hash_step_data(path: Path) -> str:
    """Stream-hash a STEP file starting at the `DATA;` line (skipping `HEADER;`).

    If no `DATA;` line is found, hash the entire file.
    """
    h_data = hashlib.sha256()
    h_all = hashlib.sha256()
    in_data = False
    with path.open("rb") as f:
        for line in f:
            if not in_data:
                h_all.update(line)
                if line.strip() == b"DATA;":
                    in_data = True
                    h_data.update(line)
            else:
                h_data.update(line)
    return h_data.hexdigest() if in_data else h_all.hexdigest()


def parse_moon_pkg_imports(pkg_path: Path) -> list[str]:
    """Extract non-test imported package paths from a `moon.pkg` file."""
    if not pkg_path.is_file():
        return []
    text = pkg_path.read_text(encoding="utf-8")
    imports: list[str] = []
    for m in re.finditer(
        r'import\s*\{([^}]*)\}(?:\s*for\s*"([^"]+)")?',
        text,
        flags=re.DOTALL,
    ):
        for_target = m.group(2)
        if for_target in ("test", "wbtest"):
            continue
        body = re.sub(r"//[^\n]*", "", m.group(1))
        for pkg in re.findall(r'"([^"]+)"', body):
            imports.append(pkg)
    return imports


def _is_pkg_source_file(path: Path) -> bool:
    name = path.name
    if name.startswith(".") or name == ".DS_Store":
        return False
    if name.endswith("_test.mbt") or name.endswith("_wbtest.mbt"):
        return False
    if name.endswith(".md") or name == "pkg.generated.mbti":
        return False
    if name in ("moon.pkg", "moon.pkg.json"):
        return True
    return name.endswith((".mbt", ".c", ".h", ".json", ".py"))


def collect_item_source_files(repo_root: Path, pkg_rel: str) -> list[Path]:
    """Collect transitive local MoonBit source files and pipeline scripts for an item."""
    repo_root_res = repo_root.resolve()
    module_name, _ = read_module_info(repo_root_res)
    start_dir = (repo_root_res / pkg_rel).resolve()

    queue: list[Path] = [start_dir]
    cmd_dir = start_dir / "cmd"
    if (cmd_dir / "moon.pkg").is_file():
        queue.append(cmd_dir.resolve())

    visited: set[Path] = set()
    collected: set[Path] = set()

    while queue:
        pkg_dir = queue.pop(0)
        if pkg_dir in visited or not pkg_dir.is_dir():
            continue
        if any(part in SKIP_DIRS for part in pkg_dir.parts):
            continue
        visited.add(pkg_dir)

        for child in sorted(pkg_dir.iterdir()):
            if child.is_file() and _is_pkg_source_file(child):
                collected.add(child.resolve())

        for imp in parse_moon_pkg_imports(pkg_dir / "moon.pkg"):
            target: Path | None = None
            if imp == module_name:
                target = repo_root_res
            elif imp.startswith(module_name + "/"):
                sub = imp[len(module_name) + 1 :]
                cand = (repo_root_res / sub).resolve()
                if cand.is_dir():
                    target = cand
            if target is not None and target not in visited:
                queue.append(target)

    for rel in (
        "moon.mod",
        "run-example.sh",
        "scripts/step_to_glb.py",
        "scripts/render_step.py",
    ):
        p = repo_root_res / rel
        if p.is_file():
            collected.add(p.resolve())

    return sorted(collected, key=lambda p: str(p))


def get_tool_versions() -> dict[str, str]:
    """Record external CAD/rendering tool versions for cache invalidation."""
    solidcraft_ver = "missing"
    sc = find_solidcraft()
    if sc:
        try:
            res = subprocess.run(
                [sc, "--version"],
                capture_output=True,
                text=True,
                timeout=10,
                check=False,
            )
            if res.returncode == 0:
                out = (res.stdout or res.stderr).strip()
                solidcraft_ver = out or "present"
        except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
            solidcraft_ver = "missing"

    occt_path = shutil.which("occt-draw") or shutil.which("DRAWEXE") or "missing"
    return {
        "solidcraft-cli": solidcraft_ver,
        "occt": occt_path,
    }


def _hash_file_into(h: "hashlib._Hash", label: str, path: Path) -> None:
    h.update(label.encode("utf-8"))
    h.update(b"\0")
    with path.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    h.update(b"\0")


def _rel_label(repo_root: Path, path: Path) -> str:
    try:
        return os.path.relpath(path.resolve(), repo_root.resolve()).replace(os.sep, "/")
    except ValueError:
        return path.resolve().as_posix()


def compute_source_hash(
    repo_root: Path,
    item: dict[str, str],
    tool_versions: dict[str, str],
) -> str:
    """Compute SHA-256 over all transitive source files, pipeline scripts, and tool versions."""
    h = hashlib.sha256()
    files = collect_item_source_files(repo_root, item["pkg_path"])
    for p in files:
        _hash_file_into(h, _rel_label(repo_root, p), p)
    for k, v in sorted(tool_versions.items()):
        h.update(f"tool:{k}={v}\0".encode("utf-8"))
    return h.hexdigest()


def compute_geometry_hash(
    repo_root: Path,
    step_path: Path,
    tool_versions: dict[str, str],
) -> str:
    """Compute SHA-256 over STEP DATA section, conversion/render scripts, and tool versions."""
    h = hashlib.sha256()
    step_hash = hash_step_data(step_path) if step_path.is_file() else "missing"
    h.update(f"step_data:{step_hash}\0".encode("utf-8"))
    repo_root_res = repo_root.resolve()
    for rel in ("scripts/step_to_glb.py", "scripts/render_step.py"):
        p = repo_root_res / rel
        if p.is_file():
            _hash_file_into(h, rel, p.resolve())
        else:
            h.update(f"{rel}:none\0".encode("utf-8"))
    for k, v in sorted(tool_versions.items()):
        h.update(f"tool:{k}={v}\0".encode("utf-8"))
    return h.hexdigest()


def compute_template_hash(repo_root: Path, item: dict[str, str], repo_url: str) -> str:
    """Compute SHA-256 over viewer.js, build_gh_pages.py, item metadata, and repo URL."""
    h = hashlib.sha256()
    for label, p in (
        ("scripts/viewer.js", repo_root / "scripts" / "viewer.js"),
        ("scripts/build_gh_pages.py", repo_root / "scripts" / "build_gh_pages.py"),
    ):
        if p.is_file():
            _hash_file_into(h, label, p)
        else:
            h.update(f"{label}:none\0".encode("utf-8"))
    for field in ("title", "desc", "cmd", "src_path"):
        h.update(f"item:{field}={item.get(field, '')}\0".encode("utf-8"))
    h.update(f"repo_url:{repo_url}\0".encode("utf-8"))
    return h.hexdigest()


def load_manifest(cache_dir: Path | None) -> dict[str, dict[str, str]]:
    if cache_dir is None:
        return {}
    mpath = cache_dir / "manifest.json"
    if not mpath.is_file():
        return {}
    try:
        data = json.loads(mpath.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    if not isinstance(data, dict) or data.get("schema") != MANIFEST_SCHEMA:
        return {}
    items = data.get("items")
    if not isinstance(items, dict):
        return {}
    out: dict[str, dict[str, str]] = {}
    for key, entry in items.items():
        if isinstance(key, str) and isinstance(entry, dict):
            out[key] = {str(k): str(v) for k, v in entry.items()}
    return out


def save_manifest(site_dir: Path, entries: dict[str, dict[str, str]]) -> None:
    payload = {
        "schema": MANIFEST_SCHEMA,
        "items": {k: entries[k] for k in sorted(entries)},
    }
    (site_dir / "manifest.json").write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


def precompile_moonbit(repo_root: Path, pkg_paths: list[str]) -> None:
    """Pre-compile only the needed MoonBit targets once before parallel fan-out."""
    targets = sorted(set(pkg_paths))
    if not targets:
        return
    cmd = ["moon", "build", *targets]
    print(f"==> Pre-compiling MoonBit targets ({len(targets)}) ...", flush=True)
    subprocess.run(
        cmd,
        cwd=str(repo_root),
        check=True,
    )


def _extract_full_desc(ex_dir: Path, slug: str, fallback: str) -> str:
    """Read the full first prose paragraph from README.md or main.mbt doc comments
    so multi-line wrapped descriptions are never truncated mid-sentence."""
    readme = ex_dir / "README.md"
    if readme.is_file():
        para: list[str] = []
        for raw in readme.read_text(encoding="utf-8").splitlines():
            ln = raw.strip()
            if not ln:
                if para:
                    break
                continue
            if ln.startswith(("#", "```", "|", "![", "---")):
                if para:
                    break
                continue
            para.append(ln)
        if para:
            return " ".join(para)
    mbt_files = (
        [ex_dir / "main.mbt"]
        if (ex_dir / "main.mbt").is_file()
        else sorted(p for p in ex_dir.glob("*.mbt") if not p.name.endswith("_test.mbt"))
    )
    for mbt in mbt_files:
        para = []
        for raw in mbt.read_text(encoding="utf-8").splitlines()[:40]:
            s = raw.strip()
            if s.startswith("///|"):
                if para:
                    break
                continue
            if s.startswith("///"):
                body = s[3:].strip()
                if not body:
                    if para:
                        break
                    continue
                if not para and (body == slug or body.startswith(slug + " ") or body.startswith("#")):
                    continue
                para.append(body)
            elif para:
                break
        if para:
            return " ".join(para)
    return fallback


def _format_inline_code(text: str) -> str:
    escaped = html.escape(text)
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)


def discover_all_examples(repo_root: Path, include_components: bool) -> list[dict[str, str]]:
    """Parse `./run-example.sh --list` to discover every top-level & component example."""
    proc = subprocess.run(
        ["./run-example.sh", "--list"],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
        check=True,
    )
    items: list[dict[str, str]] = []
    section = ""
    for line in proc.stdout.splitlines():
        if line.startswith("Examples ("):
            section = "examples"
            continue
        if line.startswith("Component examples ("):
            section = "components"
            continue
        if not line.startswith("  "):
            continue
        if section == "examples":
            m = re.match(r"^\s+(\d+)\s+(\S+)\s+(.*)$", line)
            if m:
                num, name, desc = m.group(1), m.group(2), m.group(3).strip()
                dir_name = f"{num}-{name}"
                full_desc = _extract_full_desc(repo_root / "examples" / dir_name, dir_name, desc)
                items.append({
                    "kind": "examples",
                    "cli_arg": dir_name,
                    "slug": dir_name,
                    "rel_url": f"examples/{dir_name}/",
                    "title": name.replace("-", " ").replace("_", " ").title(),
                    "desc": full_desc,
                    "cmd": f"./run-example.sh {num} --view",
                    "pkg_path": f"examples/{dir_name}",
                    "src_path": f"examples/{dir_name}",
                })
        elif section == "components" and include_components:
            m = re.match(r"^\s+(\S+)\s+(.*)$", line)
            if m:
                name, desc = m.group(1), m.group(2).strip()
                comp_dir = repo_root / "components" / "examples" / name
                src_path = f"components/examples/{name}" if comp_dir.is_dir() else "components"
                items.append({
                    "kind": "components",
                    "cli_arg": f"components/{name}",
                    "slug": name,
                    "rel_url": f"components/{name}/",
                    "title": name.replace("_", " ").replace("-", " ").title(),
                    "desc": desc,
                    "cmd": f"./run-example.sh {name} --view",
                    "pkg_path": f"components/examples/{name}",
                    "src_path": src_path,
                })
    return items


def generate_step(repo_root: Path, item: dict[str, str], step_out: Path) -> bool:
    """Run `./run-example.sh` trying `--detail detailed` first, then default flags."""
    for extra in (["--detail", "detailed"], []):
        cmd = ["./run-example.sh", item["cli_arg"], "--headless", "-o", str(step_out), *extra]
        proc = subprocess.run(cmd, cwd=str(repo_root), capture_output=True, text=True)
        if proc.returncode == 0 and step_out.is_file() and step_out.stat().st_size > 100:
            return True
    print(f"warning: failed to generate STEP for {item['cli_arg']}", file=sys.stderr)
    return False


def render_iso_png(repo_root: Path, sc: str | None, step_path: Path, png_path: Path) -> bool:
    tmp_png = png_path.with_name(f"{png_path.stem}.tmp{png_path.suffix}")
    try:
        if sc:
            proc = subprocess.run(
                [
                    sc,
                    "snapshot",
                    "--in",
                    str(step_path.resolve()),
                    "--out",
                    str(tmp_png.resolve()),
                    "--view",
                    "iso",
                    "--no-grid",
                    "--no-axes",
                    "--width",
                    "800",
                    "--height",
                    "600",
                ],
                capture_output=True,
                text=True,
            )
            if proc.returncode == 0 and tmp_png.is_file() and tmp_png.stat().st_size > 100:
                os.replace(tmp_png, png_path)
                return True
            if tmp_png.exists():
                tmp_png.unlink()
        # Fallback to render_step.py
        proc = subprocess.run(
            [sys.executable, str(repo_root / "scripts" / "render_step.py"), str(step_path), str(tmp_png)],
            cwd=str(repo_root),
            capture_output=True,
            text=True,
        )
        if proc.returncode == 0 and tmp_png.is_file() and tmp_png.stat().st_size > 100:
            os.replace(tmp_png, png_path)
            return True
        return False
    finally:
        if tmp_png.exists():
            try:
                tmp_png.unlink()
            except OSError:
                pass


def render_detail_page(
    repo_root: Path,
    item: dict[str, str],
    out_dir: Path,
    repo_url: str,
    has_thumb: bool,
) -> None:
    shutil.copy2(repo_root / "scripts" / "viewer.js", out_dir / "viewer.js")
    fallback_img = (
        f'<img class="model-fallback" src="preview.png" alt="{html.escape(item["title"])}">'
        if has_thumb
        else ""
    )
    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(item["slug"])} — {html.escape(item["title"])}</title>
  <style>{DETAIL_PAGE_CSS}</style>
</head>
<body>
  <nav class="gh-pages-nav">
    <a href="../../">← All Examples</a>
    <a href="{html.escape(repo_url)}/tree/master/{html.escape(item["src_path"])}" target="_blank" rel="noopener">View Source on GitHub ↗</a>
  </nav>
  <h1>{html.escape(item["title"])}</h1>
  <p class="desc">{_format_inline_code(item["desc"])}</p>
  <pre class="cmd">{html.escape(item["cmd"])}</pre>
  <div class="model-panel" id="model-panel">
    {fallback_img}
    <canvas hidden aria-label="Interactive 3D model view"></canvas>
    <div class="model-hint" hidden></div>
  </div>
  <script type="importmap">{{"imports":{{"three":"https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js","three/addons/":"https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/"}}}}</script>
  <script type="module" src="viewer.js"></script>
</body>
</html>
"""
    (out_dir / "index.html").write_text(doc, encoding="utf-8")


def _make_card(item: dict[str, str], has_thumb: bool) -> dict[str, str]:
    return {
        "kind": item["kind"],
        "slug": item["slug"],
        "tag": f"{item['kind']}/{item['slug']}",
        "title": item["title"],
        "desc": item["desc"],
        "href": item["rel_url"],
        "thumb": f"{item['rel_url']}preview.png" if has_thumb else "",
    }


def _run_step_to_glb(repo_root: Path, step_path: Path, glb_path: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(repo_root / "scripts" / "step_to_glb.py"), str(step_path), "-o", str(glb_path)],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
    )


def _convert_and_render_concurrently(
    repo_root: Path,
    sc: str | None,
    step_path: Path,
    glb_path: Path,
    png_path: Path,
) -> tuple[subprocess.CompletedProcess[str], bool]:
    with ThreadPoolExecutor(max_workers=2) as subpool:
        glb_fut = subpool.submit(_run_step_to_glb, repo_root, step_path, glb_path)
        png_fut = subpool.submit(render_iso_png, repo_root, sc, step_path, png_path)
        glb_proc = glb_fut.result()
        has_thumb = png_fut.result()
    return glb_proc, has_thumb


def _process_item_worker(
    repo_root: Path,
    item: dict[str, str],
    site_dir: Path,
    cache_dir: Path | None,
    cached_entry: dict[str, str],
    source_hash: str,
    template_hash: str,
    tool_versions: dict[str, str],
    sc: str | None,
    repo_url: str,
    no_cache: bool,
) -> tuple[str, dict[str, str], dict[str, str], str] | None:
    """Build or Tier-2-reuse a single item. Returns (key, card, manifest_entry, tier) or None on failure."""
    key = item_key(item)
    page_dir = site_dir / item["kind"] / item["slug"]
    cached_page_dir = (cache_dir / item["kind"] / item["slug"]) if cache_dir is not None else None
    has_cached_geom = (
        not no_cache
        and cached_page_dir is not None
        and (cached_page_dir / "assembly.glb").is_file()
        and bool(cached_entry.get("geometry_hash"))
    )

    with tempfile.TemporaryDirectory(prefix=f"gh-pages-step-{item['slug']}-") as td:
        tmp_step = Path(td) / f"{item['slug']}.step"
        if has_cached_geom and cached_page_dir is not None:
            print(f"==> [Tier 2 check] Generating STEP for {key} ...", flush=True)
            if not generate_step(repo_root, item, tmp_step):
                return None
            geometry_hash = compute_geometry_hash(repo_root, tmp_step, tool_versions)
            if geometry_hash == cached_entry["geometry_hash"]:
                print(f"==> [Tier 2 HIT] Geometry unchanged for {key}; reusing cached GLB & preview", flush=True)
                page_dir.mkdir(parents=True, exist_ok=True)
                for fname in ("assembly.glb", "preview.png"):
                    src = cached_page_dir / fname
                    dst = page_dir / fname
                    if src.is_file() and src.resolve() != dst.resolve():
                        shutil.copy2(src, dst)
                has_thumb = (page_dir / "preview.png").is_file()
                render_detail_page(repo_root, item, page_dir, repo_url, has_thumb)
                entry = {
                    "source_hash": source_hash,
                    "geometry_hash": geometry_hash,
                    "template_hash": template_hash,
                }
                return key, _make_card(item, has_thumb), entry, "tier2"

            print(f"==> [Tier 3] Geometry changed for {key}; converting GLB & rendering preview ...", flush=True)
            page_dir.mkdir(parents=True, exist_ok=True)
            glb_path = page_dir / "assembly.glb"
            png_path = page_dir / "preview.png"
            glb_proc, has_thumb = _convert_and_render_concurrently(repo_root, sc, tmp_step, glb_path, png_path)
            if glb_proc.returncode != 0 or not glb_path.is_file():
                print(
                    f"warning: step_to_glb.py failed for {item['slug']}: {glb_proc.stderr.strip()}",
                    file=sys.stderr,
                )
                return None
            render_detail_page(repo_root, item, page_dir, repo_url, has_thumb)
            entry = {
                "source_hash": source_hash,
                "geometry_hash": geometry_hash,
                "template_hash": template_hash,
            }
            return key, _make_card(item, has_thumb), entry, "tier3"

        # Cold miss / --no-cache -> Tier 3 full build
        print(f"==> [Tier 3] Building {key} ...", flush=True)
        if not generate_step(repo_root, item, tmp_step):
            return None
        geometry_hash = compute_geometry_hash(repo_root, tmp_step, tool_versions)
        page_dir.mkdir(parents=True, exist_ok=True)
        glb_path = page_dir / "assembly.glb"
        png_path = page_dir / "preview.png"
        glb_proc, has_thumb = _convert_and_render_concurrently(repo_root, sc, tmp_step, glb_path, png_path)
        if glb_proc.returncode != 0 or not glb_path.is_file():
            print(
                f"warning: step_to_glb.py failed for {item['slug']}: {glb_proc.stderr.strip()}",
                file=sys.stderr,
            )
            return None
        render_detail_page(repo_root, item, page_dir, repo_url, has_thumb)
        entry = {
            "source_hash": source_hash,
            "geometry_hash": geometry_hash,
            "template_hash": template_hash,
        }
        return key, _make_card(item, has_thumb), entry, "tier3"


def write_catalog_index(
    site_dir: Path,
    module_name: str,
    version: str,
    repo_url: str,
    cards: list[dict[str, str]],
) -> None:
    def render_cards(subset: list[dict[str, str]]) -> str:
        out: list[str] = []
        for c in subset:
            thumb = (
                f'<img src="{html.escape(c["thumb"])}" alt="{html.escape(c["title"])}" loading="lazy">'
                if c["thumb"]
                else '<span class="thumb-placeholder">Interactive 3D Model</span>'
            )
            search_text = html.escape(f'{c["slug"]} {c["title"]} {c["desc"]}'.lower())
            out.append(
                f'<a class="card" href="{html.escape(c["href"])}" data-search="{search_text}">\n'
                f'  <div class="thumb-wrap">{thumb}</div>\n'
                f'  <div class="card-body">\n'
                f'    <div class="card-tag">{html.escape(c["tag"])}</div>\n'
                f'    <h3 class="card-title">{html.escape(c["title"])}</h3>\n'
                f'    <p class="card-desc">{html.escape(c["desc"])}</p>\n'
                f'  </div>\n'
                f'</a>'
            )
        return "\n".join(out)

    ex_cards = [c for c in cards if c["kind"] == "examples"]
    comp_cards = [c for c in cards if c["kind"] == "components"]
    sections = []
    if ex_cards:
        sections.append(
            f'<h2 class="section-heading">Examples ({len(ex_cards)})</h2>\n<div class="grid">{render_cards(ex_cards)}</div>'
        )
    if comp_cards:
        sections.append(
            f'<h2 class="section-heading">Component Library ({len(comp_cards)})</h2>\n<div class="grid">{render_cards(comp_cards)}</div>'
        )

    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(module_name)} — Interactive STEP Catalog</title>
  <style>{CATALOG_CSS}</style>
</head>
<body>
  <header class="hero">
    <div class="hero-top">
      <h1>{html.escape(module_name)}</h1>
      <div class="hero-links">
        <span class="pill">v{html.escape(version)}</span>
        <a class="pill" href="{html.escape(repo_url)}" target="_blank" rel="noopener">GitHub Repo ↗</a>
      </div>
    </div>
    <p class="subtitle">
      Interactive 3D STEP geometry catalog generated from MoonBit source code.
      Click any card below to inspect the detailed 3D model in full screen.
    </p>
    <input type="search" id="filter" class="search-bar" placeholder="Filter {len(cards)} examples & components…" aria-label="Filter examples">
  </header>
  <main id="catalog-main">
    {"".join(sections)}
  </main>
  <footer>
    <span>Generated locally by <code>./publish-gh-pages.sh</code> ({len(cards)} models)</span>
    <a href="{html.escape(repo_url)}" target="_blank" rel="noopener">{html.escape(repo_url)}</a>
  </footer>
  <script>
    const input = document.getElementById("filter");
    const cards = Array.from(document.querySelectorAll("#catalog-main .card"));
    input.addEventListener("input", () => {{
      const q = input.value.trim().toLowerCase();
      for (const c of cards) {{
        const hay = c.getAttribute("data-search") || "";
        c.style.display = !q || hay.includes(q) ? "" : "none";
      }}
    }});
  </script>
</body>
</html>
"""
    (site_dir / "index.html").write_text(doc, encoding="utf-8")
    (site_dir / ".nojekyll").write_text("", encoding="utf-8")


def main(argv: list[str] | None = None) -> int:
    start_time = time.monotonic()
    default_jobs = min(6, os.cpu_count() or 1)
    parser = argparse.ArgumentParser(description="Build GitHub Pages catalog for moonbit-step.")
    parser.add_argument("--out", default="_site", help="Output directory (default: _site)")
    parser.add_argument("--only", default="", help="Comma-separated example/component names or numbers (e.g. 38,bearing)")
    parser.add_argument("--skip-components", action="store_true", help="Only build top-level examples/")
    parser.add_argument("--style-only", action="store_true", help="Refresh HTML/CSS/JS only without rebuilding any models")
    parser.add_argument(
        "--cache-from",
        default="",
        help="Existing site dir (with manifest.json & examples/ + components/) to reuse",
    )
    parser.add_argument(
        "--no-cache",
        "--force",
        dest="no_cache",
        action="store_true",
        help="Ignore cache and rebuild all selected models",
    )
    parser.add_argument(
        "--jobs",
        type=int,
        default=default_jobs,
        help=f"Number of models to build in parallel (default: {default_jobs})",
    )
    parser.add_argument("--repo-url", default="https://github.com/gmlewis/moonbit-step", help="GitHub repository URL")
    args = parser.parse_args(argv)

    jobs = max(1, args.jobs)
    repo_root = get_repo_root()
    site_dir = Path(args.out)
    if not site_dir.is_absolute():
        site_dir = repo_root / site_dir

    cache_dir: Path | None = None
    if args.cache_from and not args.no_cache:
        cd = Path(args.cache_from)
        if not cd.is_absolute():
            cd = repo_root / cd
        if cd.is_dir():
            cache_dir = cd

    only_tokens = {t.strip().lower() for t in args.only.split(",") if t.strip()}
    all_items = discover_all_examples(repo_root, include_components=not args.skip_components)
    items = all_items
    if only_tokens:
        items = [
            it for it in all_items
            if it["slug"].lower() in only_tokens
            or it["cli_arg"].lower() in only_tokens
            or re.split(r"[-_]", it["slug"], maxsplit=1)[0].lower() in only_tokens
        ]
        if not items:
            print(f"error: no examples matched --only {args.only}", file=sys.stderr)
            return 2

    if args.style_only:
        if not site_dir.exists():
            print(f"error: --style-only requires an existing {site_dir} directory", file=sys.stderr)
            return 2

    site_dir.mkdir(parents=True, exist_ok=True)
    (site_dir / "examples").mkdir(parents=True, exist_ok=True)
    if not args.skip_components:
        (site_dir / "components").mkdir(parents=True, exist_ok=True)

    # Preserve api/ from cache if site_dir/api does not already exist.
    if cache_dir is not None and (cache_dir / "api").is_dir() and not (site_dir / "api").exists():
        shutil.copytree(cache_dir / "api", site_dir / "api")

    module_name, version = read_module_info(repo_root)

    if args.style_only:
        cards: list[dict[str, str]] = []
        for it in items:
            page_dir = site_dir / it["kind"] / it["slug"]
            if not page_dir.is_dir() or not (page_dir / "assembly.glb").is_file():
                continue
            has_thumb = (page_dir / "preview.png").is_file()
            render_detail_page(repo_root, it, page_dir, args.repo_url, has_thumb)
            cards.append(_make_card(it, has_thumb))
        write_catalog_index(site_dir, module_name, version, args.repo_url, cards)
        elapsed = time.monotonic() - start_time
        print(f"==> Built {len(cards)} model page(s) into {site_dir} in {elapsed:.1f}s")
        return 0

    sc = find_solidcraft()
    tool_versions = get_tool_versions()
    cached_manifest = load_manifest(cache_dir) if (cache_dir is not None and not args.no_cache) else {}
    existing_site_manifest = load_manifest(site_dir) if only_tokens else {}

    cards_by_key: dict[str, dict[str, str]] = {}
    manifest_entries: dict[str, dict[str, str]] = dict(existing_site_manifest)
    tier_counts = {"tier1": 0, "tier2": 0, "tier3": 0}

    # Phase 1: classify items into Tier 1 hits vs builds needing execution.
    pending_work: list[tuple[dict[str, str], str, str, dict[str, str]]] = []
    use_cache = cache_dir is not None and not args.no_cache

    for it in items:
        key = item_key(it)
        source_hash = compute_source_hash(repo_root, it, tool_versions)
        template_hash = compute_template_hash(repo_root, it, args.repo_url)
        cached_entry = cached_manifest.get(key, {})
        cached_page_dir = (cache_dir / it["kind"] / it["slug"]) if cache_dir is not None else None
        page_dir = site_dir / it["kind"] / it["slug"]

        if (
            use_cache
            and cached_page_dir is not None
            and (cached_page_dir / "index.html").is_file()
            and (cached_page_dir / "assembly.glb").is_file()
            and cached_entry.get("source_hash") == source_hash
            and cached_entry.get("template_hash") == template_hash
        ):
            print(f"==> [Tier 1 HIT] Reusing cached {key}/ verbatim", flush=True)
            if cached_page_dir.resolve() != page_dir.resolve():
                if page_dir.exists():
                    shutil.rmtree(page_dir)
                shutil.copytree(cached_page_dir, page_dir)
            has_thumb = (page_dir / "preview.png").is_file()
            cards_by_key[key] = _make_card(it, has_thumb)
            manifest_entries[key] = {
                "source_hash": source_hash,
                "geometry_hash": cached_entry.get("geometry_hash", ""),
                "template_hash": template_hash,
            }
            tier_counts["tier1"] += 1
        else:
            pending_work.append((it, source_hash, template_hash, cached_entry))

    # Phase 2: pre-compile only needed MoonBit packages once before parallel fan-out.
    if pending_work:
        precompile_moonbit(repo_root, [it["pkg_path"] for it, _, _, _ in pending_work])

    # Phase 3: process non-Tier-1 items in parallel.
    if pending_work:
        effective_jobs = min(jobs, len(pending_work))
        with ThreadPoolExecutor(max_workers=effective_jobs) as pool:
            futures = [
                pool.submit(
                    _process_item_worker,
                    repo_root,
                    it,
                    site_dir,
                    cache_dir,
                    cached_entry,
                    source_hash,
                    template_hash,
                    tool_versions,
                    sc,
                    args.repo_url,
                    args.no_cache,
                )
                for it, source_hash, template_hash, cached_entry in pending_work
            ]
            for fut in as_completed(futures):
                res = fut.result()
                if res is None:
                    continue
                key, card, entry, tier = res
                cards_by_key[key] = card
                manifest_entries[key] = entry
                tier_counts[tier] += 1

    # Prune stale subdirectories on full builds (preserving site_dir/api/).
    if not only_tokens:
        valid_examples = {it["slug"] for it in all_items if it["kind"] == "examples"}
        examples_out_dir = site_dir / "examples"
        if examples_out_dir.is_dir():
            for child in list(examples_out_dir.iterdir()):
                if child.is_dir() and child.name not in valid_examples:
                    shutil.rmtree(child)
        if not args.skip_components:
            valid_components = {it["slug"] for it in all_items if it["kind"] == "components"}
            components_out_dir = site_dir / "components"
            if components_out_dir.is_dir():
                for child in list(components_out_dir.iterdir()):
                    if child.is_dir() and child.name not in valid_components:
                        shutil.rmtree(child)
        valid_keys = {item_key(it) for it in all_items}
        manifest_entries = {k: v for k, v in manifest_entries.items() if k in valid_keys}

    # Emit cards and manifest in canonical discovery order.
    ordered_cards = [cards_by_key[item_key(it)] for it in items if item_key(it) in cards_by_key]
    write_catalog_index(site_dir, module_name, version, args.repo_url, ordered_cards)
    save_manifest(site_dir, manifest_entries)

    elapsed = time.monotonic() - start_time
    print(f"==> Built {len(ordered_cards)} model page(s) into {site_dir}")
    print(
        f"==> Summary: {tier_counts['tier1']} reused (Tier 1), "
        f"{tier_counts['tier2']} geometry-reused (Tier 2), "
        f"{tier_counts['tier3']} rebuilt (Tier 3) in {elapsed:.1f}s"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
