#!/usr/bin/env python3
"""Unit tests for scripts/build_gh_pages.py two-tier caching and hashing."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import build_gh_pages as bgp  # noqa: E402


STEP_TEMPLATE = """\
ISO-10303-21;
HEADER;
FILE_DESCRIPTION(('MoonBit STEP'),'2;1');
FILE_NAME('model.step','{timestamp}',('author'),('org'),'{version}','{cmd}','');
FILE_SCHEMA(('AP214'));
ENDSEC;
DATA;
#1 = CARTESIAN_POINT('',({coords}));
#2 = DIRECTION('',(0.0,0.0,1.0));
ENDSEC;
END-ISO-10303-21;
"""

FAKE_LIST_OUTPUT = """\
Examples (./run-example.sh <number> [options]):
  01  demo-box                       A simple demo box

Component examples (./run-example.sh components/<name> [options], or just <name>):
  bearing                        Deep-groove ball bearing
"""


def _write(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


def _make_fake_repo(root: Path) -> Path:
    """Create a minimal fake moonbit-step repo with a top-level example and a component example."""
    repo = root / "moonbit-step"

    _write(
        repo / "moon.mod",
        'name = "gmlewis/step"\nversion = "0.2.28"\n',
    )
    _write(
        repo / "cad" / "moon.pkg",
        'import {\n}\n\nimport {\n  "gmlewis/step/testonly",\n} for "test"\n\nimport {\n  "gmlewis/step/wbtestonly",\n} for "wbtest"\n',
    )
    _write(repo / "cad" / "solid.mbt", "pub fn box() -> Int { 42 }\n")
    _write(repo / "cad" / "solid_test.mbt", "test { assert_eq(42, 42) }\n")
    _write(repo / "cad" / "solid_wbtest.mbt", "test { assert_eq(42, 42) }\n")
    _write(repo / "cad" / "pkg.generated.mbti", 'package "gmlewis/step/cad"\n')
    _write(repo / "cad" / "README.md", "# cad\n")

    _write(repo / "testonly" / "moon.pkg", "import {\n}\n")
    _write(repo / "testonly" / "helper.mbt", "pub fn unused() -> Int { 0 }\n")
    _write(repo / "wbtestonly" / "moon.pkg", "import {\n}\n")
    _write(repo / "wbtestonly" / "helper.mbt", "pub fn wb_unused() -> Int { 0 }\n")

    _write(repo / "components" / "motion" / "moon.pkg", 'import {\n  "gmlewis/step/cad",\n}\n')
    _write(repo / "components" / "motion" / "bearing.mbt", "pub fn make_bearing() -> Int { 7 }\n")

    # Pipeline & viewer scripts
    _write(repo / "run-example.sh", "#!/usr/bin/env bash\nexit 0\n")
    _write(repo / "scripts" / "step_to_glb.py", "# step_to_glb\n")
    _write(repo / "scripts" / "render_step.py", "# render_step\n")
    _write(repo / "scripts" / "viewer.js", "// viewer\n")
    _write(repo / "scripts" / "build_gh_pages.py", "# build_gh_pages\n")

    # Top-level example 01-demo-box (with cmd/ subpackage)
    ex1 = repo / "examples" / "01-demo-box"
    _write(ex1 / "moon.pkg", 'import {\n  "gmlewis/step/cad",\n}\n')
    _write(ex1 / "main.mbt", "pub fn run() -> Int { 1 }\n")
    _write(ex1 / "main_test.mbt", "test { assert_eq(1, 1) }\n")
    _write(ex1 / "README.md", "# Demo Box\n\nA simple demo box.\n")
    _write(ex1 / "cmd" / "moon.pkg", 'import {\n  "gmlewis/step/examples/01-demo-box",\n}\n')
    _write(ex1 / "cmd" / "main.mbt", "fn main { () }\n")

    # Component example bearing
    comp = repo / "components" / "examples" / "bearing"
    _write(comp / "moon.pkg", 'import {\n  "gmlewis/step/components/motion",\n}\n')
    _write(comp / "main.mbt", "fn main { () }\n")
    _write(comp / "main_test.mbt", "test { () }\n")

    return repo


class TestHashStepData(unittest.TestCase):
    def test_ignores_header_and_detects_data_change(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            p1 = Path(td) / "a.step"
            p2 = Path(td) / "b.step"
            p3 = Path(td) / "c.step"
            p1.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-01-01T00:00:00",
                    version="0.1.0",
                    cmd="MOONBIT_STEP_COMMAND=foo",
                    coords="0.0,0.0,0.0",
                ),
                encoding="utf-8",
            )
            p2.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-12-02T12:34:56",
                    version="0.2.28",
                    cmd="MOONBIT_STEP_COMMAND=bar",
                    coords="0.0,0.0,0.0",
                ),
                encoding="utf-8",
            )
            p3.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-12-02T12:34:56",
                    version="0.2.28",
                    cmd="MOONBIT_STEP_COMMAND=bar",
                    coords="1.0,2.0,3.0",
                ),
                encoding="utf-8",
            )

            self.assertEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p2))
            self.assertNotEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p3))

    def test_fallback_when_no_data_line(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            p1 = Path(td) / "plain1.step"
            p2 = Path(td) / "plain2.step"
            p1.write_text("no data marker here A\n", encoding="utf-8")
            p2.write_text("no data marker here B\n", encoding="utf-8")
            self.assertNotEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p2))


class TestCollectItemSourceFiles(unittest.TestCase):
    def test_resolves_transitive_imports_and_excludes_tests(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            repo = _make_fake_repo(Path(td))
            ex_files = set(bgp.collect_item_source_files(repo, "examples/01-demo-box"))

            self.assertIn((repo / "examples" / "01-demo-box" / "main.mbt").resolve(), ex_files)
            self.assertIn((repo / "examples" / "01-demo-box" / "cmd" / "main.mbt").resolve(), ex_files)
            self.assertIn((repo / "cad" / "solid.mbt").resolve(), ex_files)
            self.assertIn((repo / "moon.mod").resolve(), ex_files)
            self.assertIn((repo / "run-example.sh").resolve(), ex_files)
            self.assertIn((repo / "scripts" / "step_to_glb.py").resolve(), ex_files)
            self.assertIn((repo / "scripts" / "render_step.py").resolve(), ex_files)

            # Excluded: tests, wbtests, markdown, .mbti, test-only imports
            self.assertNotIn((repo / "examples" / "01-demo-box" / "main_test.mbt").resolve(), ex_files)
            self.assertNotIn((repo / "cad" / "solid_test.mbt").resolve(), ex_files)
            self.assertNotIn((repo / "cad" / "solid_wbtest.mbt").resolve(), ex_files)
            self.assertNotIn((repo / "cad" / "pkg.generated.mbti").resolve(), ex_files)
            self.assertNotIn((repo / "cad" / "README.md").resolve(), ex_files)
            self.assertNotIn((repo / "testonly" / "helper.mbt").resolve(), ex_files)
            self.assertNotIn((repo / "wbtestonly" / "helper.mbt").resolve(), ex_files)
            # Unrelated component package not imported by example
            self.assertNotIn((repo / "components" / "motion" / "bearing.mbt").resolve(), ex_files)

            # Component example resolves transitive components/motion -> cad
            comp_files = set(bgp.collect_item_source_files(repo, "components/examples/bearing"))
            self.assertIn((repo / "components" / "examples" / "bearing" / "main.mbt").resolve(), comp_files)
            self.assertIn((repo / "components" / "motion" / "bearing.mbt").resolve(), comp_files)
            self.assertIn((repo / "cad" / "solid.mbt").resolve(), comp_files)
            self.assertNotIn((repo / "components" / "examples" / "bearing" / "main_test.mbt").resolve(), comp_files)


class TestTwoTierCaching(unittest.TestCase):
    def _make_fake_subprocess(
        self,
        step_coords: dict[str, str],
        recorded_cmds: list[list[str]],
    ):
        def _fake_run(cmd, cwd=None, check=False, capture_output=False, text=False, **kwargs):
            recorded_cmds.append(list(cmd))
            if cmd[:2] == ["./run-example.sh", "--list"]:
                return mock.Mock(returncode=0, stdout=FAKE_LIST_OUTPUT, stderr="")
            if cmd[0] == "moon":
                return mock.Mock(returncode=0, stdout="", stderr="")
            if cmd[0] == "./run-example.sh":
                cli_arg = cmd[1]
                out_idx = cmd.index("-o") + 1
                step_out = Path(cmd[out_idx])
                step_out.parent.mkdir(parents=True, exist_ok=True)
                coords = step_coords[cli_arg]
                step_out.write_text(
                    STEP_TEMPLATE.format(
                        timestamp="2026-12-02T00:00:00",
                        version="0.2.28",
                        cmd="test",
                        coords=coords,
                    ),
                    encoding="utf-8",
                )
                return mock.Mock(returncode=0, stdout="", stderr="")
            if len(cmd) >= 2 and str(cmd[1]).endswith("step_to_glb.py"):
                step_in = Path(cmd[2])
                out_idx = cmd.index("-o") + 1
                glb_out = Path(cmd[out_idx])
                glb_out.parent.mkdir(parents=True, exist_ok=True)
                data_hash = bgp.hash_step_data(step_in)
                glb_out.write_text(f"GLB:{data_hash}", encoding="utf-8")
                return mock.Mock(returncode=0, stdout="", stderr="")
            if cmd[0] == "/fake/solidcraft-cli" and len(cmd) >= 2 and cmd[1] == "snapshot":
                self.assertIn("--in", cmd)
                self.assertIn("--out", cmd)
                self.assertIn("--no-grid", cmd)
                self.assertIn("--no-axes", cmd)
                out_idx = cmd.index("--out") + 1
                png_out = Path(cmd[out_idx])
                png_out.parent.mkdir(parents=True, exist_ok=True)
                png_out.write_bytes(b"\x89PNG\r\n\x1a\n" + b"X" * 120)
                return mock.Mock(returncode=0, stdout="", stderr="")
            raise AssertionError(f"Unexpected subprocess command: {cmd}")

        return _fake_run

    def test_tier1_tier2_tier3_pruning_and_api_preservation(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            repo = _make_fake_repo(root)
            site_dir = repo / "_site"
            cache_dir = root / "remote-cache"
            tool_versions = {"solidcraft-cli": "1.2.3", "occt": "/usr/bin/DRAWEXE"}

            # Pre-populate cache_dir/api to verify api/ preservation.
            _write(cache_dir / "api" / "step" / "index.html", "<html>step api docs</html>")

            coords = {
                "01-demo-box": "0.0,0.0,0.0",
                "components/bearing": "1.0,1.0,1.0",
            }
            cmds: list[list[str]] = []

            # 1) Cold build (Tier 3) into cache_dir
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=repo),
                mock.patch.object(bgp, "find_solidcraft", return_value="/fake/solidcraft-cli"),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(coords, cmds)),
            ):
                rc = bgp.main(["--out", str(cache_dir), "--jobs", "2"])
            self.assertEqual(rc, 0)
            self.assertTrue((cache_dir / "manifest.json").is_file())
            self.assertTrue((cache_dir / "examples" / "01-demo-box" / "index.html").is_file())
            self.assertTrue((cache_dir / "examples" / "01-demo-box" / "assembly.glb").is_file())
            self.assertTrue((cache_dir / "examples" / "01-demo-box" / "preview.png").is_file())
            self.assertTrue((cache_dir / "components" / "bearing" / "index.html").is_file())
            self.assertTrue((cache_dir / "components" / "bearing" / "assembly.glb").is_file())
            self.assertTrue((cache_dir / "components" / "bearing" / "preview.png").is_file())
            self.assertTrue((cache_dir / "api" / "step" / "index.html").is_file())

            # Targeted moon build (debug mode, no --release)
            moon_cmds = [c for c in cmds if c[0] == "moon"]
            self.assertEqual(len(moon_cmds), 1)
            self.assertEqual(
                moon_cmds[0],
                ["moon", "build", "components/examples/bearing", "examples/01-demo-box"],
            )

            # 2) Tier 1 cache hit: nothing changed -> skips moon build & all generation/render!
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=repo),
                mock.patch.object(bgp, "find_solidcraft", return_value="/fake/solidcraft-cli"),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(cache_dir), "--jobs", "2"])
            self.assertEqual(rc, 0)
            non_list_cmds = [c for c in cmds if c[:2] != ["./run-example.sh", "--list"]]
            self.assertEqual(non_list_cmds, [], f"Tier 1 should not run build commands, ran: {non_list_cmds}")
            self.assertTrue((site_dir / "examples" / "01-demo-box" / "index.html").is_file())
            self.assertTrue((site_dir / "components" / "bearing" / "index.html").is_file())
            self.assertTrue((site_dir / "api" / "step" / "index.html").is_file())

            # Add stale directories under examples/ and components/ to verify pruning
            _write(site_dir / "examples" / "99-stale" / "index.html", "stale")
            _write(site_dir / "components" / "stale_comp" / "index.html", "stale")

            # 3) Tier 2 geometry reuse (same-dir cache): edit example source, STEP DATA unchanged
            _write(
                repo / "examples" / "01-demo-box" / "main.mbt",
                "// comment-only edit\npub fn run() -> Int { 1 }\n",
            )
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=repo),
                mock.patch.object(bgp, "find_solidcraft", return_value="/fake/solidcraft-cli"),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(site_dir), "--jobs", "2"])
            self.assertEqual(rc, 0)
            # Targeted moon build only builds examples/01-demo-box (bearing was Tier 1 hit)
            moon_cmds = [c for c in cmds if c[0] == "moon"]
            self.assertEqual(moon_cmds, [["moon", "build", "examples/01-demo-box"]])
            # generate_step ran for 01-demo-box, NOT for bearing
            gen_cmds = [c for c in cmds if c[0] == "./run-example.sh" and c[1] != "--list"]
            self.assertEqual(len(gen_cmds), 1)
            self.assertEqual(gen_cmds[0][1], "01-demo-box")
            # step_to_glb.py and solidcraft-cli snapshot were skipped completely!
            self.assertFalse(any(len(c) >= 2 and str(c[1]).endswith("step_to_glb.py") for c in cmds))
            self.assertFalse(any(c[0] == "/fake/solidcraft-cli" for c in cmds))
            # Stale dirs removed, api/ preserved!
            self.assertFalse((site_dir / "examples" / "99-stale").exists())
            self.assertFalse((site_dir / "components" / "stale_comp").exists())
            self.assertTrue((site_dir / "api" / "step" / "index.html").is_file())

            manifest_after_t2 = json.loads((site_dir / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(manifest_after_t2["schema"], 1)
            old_geom_hash = manifest_after_t2["items"]["examples/01-demo-box"]["geometry_hash"]

            # 4) Tier 3 geometry change: edit source AND change STEP DATA coordinates
            _write(
                repo / "examples" / "01-demo-box" / "main.mbt",
                "// geometry changed\npub fn run() -> Int { 2 }\n",
            )
            coords["01-demo-box"] = "9.0,8.0,7.0"
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=repo),
                mock.patch.object(bgp, "find_solidcraft", return_value="/fake/solidcraft-cli"),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(site_dir), "--jobs", "2"])
            self.assertEqual(rc, 0)
            self.assertTrue(any(len(c) >= 2 and str(c[1]).endswith("step_to_glb.py") for c in cmds))
            self.assertTrue(any(c[0] == "/fake/solidcraft-cli" and c[1] == "snapshot" for c in cmds))
            manifest_after_t3 = json.loads((site_dir / "manifest.json").read_text(encoding="utf-8"))
            new_geom_hash = manifest_after_t3["items"]["examples/01-demo-box"]["geometry_hash"]
            self.assertNotEqual(old_geom_hash, new_geom_hash)
            self.assertTrue((site_dir / "api" / "step" / "index.html").is_file())


if __name__ == "__main__":
    unittest.main()
