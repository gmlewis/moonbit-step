#!/usr/bin/env python3
"""Self-tests for scripts/csg_eval.py (stdlib unittest)."""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent
sys.path.insert(0, str(SCRIPTS))

import csg_eval as c  # noqa: E402

HAVE_DRAW = bool(shutil.which("DRAWEXE") or shutil.which("occt-draw"))


def ocp_available() -> bool:
    """Probe Python OCP in a subprocess.

    Importing OCP in-process can abort the interpreter when the bindings are
    only partially installed (the scheduled deep CI job installs DRAWEXE but
    not Python OCP). A subprocess keeps that failure isolated to a return code.
    """
    try:
        probe = subprocess.run(
            [sys.executable, "-I", "-c", "import OCP"],
            capture_output=True,
            text=True,
            timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return probe.returncode == 0


HAVE_OCP = ocp_available()


def wrap(data: str) -> str:
    return (
        "ISO-10303-21;\n"
        "HEADER;\n"
        "FILE_DESCRIPTION((''),'2;1');\n"
        "ENDSEC;\n"
        "DATA;\n"
        f"{data}\n"
        "ENDSEC;\n"
        "END-ISO-10303-21;\n"
    )


# A left-folded union ((a UNION b) UNION c), then a difference with d.
NESTED = wrap(
    "\n".join(
        [
            "#10=MANIFOLD_SOLID_BREP('a',#11);",
            "#20=MANIFOLD_SOLID_BREP('b',#21);",
            "#30=MANIFOLD_SOLID_BREP('c',#31);",
            "#40=MANIFOLD_SOLID_BREP('d',#41);",
            "#50=BOOLEAN_RESULT('ab',.UNION.,#10,#20);",
            "#51=BOOLEAN_RESULT('abc',.UNION.,#50,#30);",
            "#52=BOOLEAN_RESULT('root',.DIFFERENCE.,#51,#40);",
            "#60=CSG_SOLID('root',#52);",
        ]
    )
)


class ParsingTests(unittest.TestCase):
    def test_parses_booleans_and_roots(self):
        records = c.parse_records(NESTED)
        self.assertEqual(records[50].type, "BOOLEAN_RESULT")
        self.assertEqual(records[10].type, "MANIFOLD_SOLID_BREP")
        self.assertEqual(c.csg_roots(records), [52])
        self.assertEqual(c.boolean_operands(records[52]), (".DIFFERENCE.", 51, 40))

    def test_plan_is_post_order_left_fold(self):
        records = c.parse_records(NESTED)
        plan = c.evaluation_plan(records, 52)
        self.assertEqual(
            [(s.kind, s.ref, s.op) for s in plan],
            [
                ("leaf", 10, ""),
                ("leaf", 20, ""),
                ("boolean", 50, ".UNION."),
                ("leaf", 30, ""),
                ("boolean", 51, ".UNION."),
                ("leaf", 40, ""),
                ("boolean", 52, ".DIFFERENCE."),
            ],
        )

    def test_rejects_unknown_operator(self):
        text = wrap(
            "#10=MANIFOLD_SOLID_BREP('a',#11);\n"
            "#20=MANIFOLD_SOLID_BREP('b',#21);\n"
            "#30=BOOLEAN_RESULT('bad',.XOR.,#10,#20);\n"
        )
        records = c.parse_records(text)
        with self.assertRaises(c.CsgEvalError):
            c.evaluation_plan(records, 30)

    def test_rejects_missing_entity(self):
        records = c.parse_records(NESTED)
        with self.assertRaises(c.CsgEvalError):
            c.evaluation_plan(records, 999)

    def test_requires_a_root(self):
        text = wrap("#10=MANIFOLD_SOLID_BREP('a',#11);")
        with self.assertRaises(c.CsgEvalError):
            c.require_single_root(c.parse_records(text))

    def test_split_top_level_args(self):
        self.assertEqual(
            c.split_top_level("'a,b',.UNION.,#1,#2"),
            ["'a,b'", ".UNION.", "#1", "#2"],
        )

    def test_file_schema_is_reemitted_as_one_list(self):
        text = (
            "ISO-10303-21;\n"
            "HEADER;\n"
            "FILE_SCHEMA(('AP242'));\n"
            "ENDSEC;\n"
            "DATA;\n"
            "ENDSEC;\n"
            "END-ISO-10303-21;\n"
        )
        self.assertEqual(c.file_schema(text), "('AP242')")

    def test_header_section_is_extracted(self):
        header = c.header_section(NESTED)
        self.assertIsNotNone(header)
        self.assertTrue(header.startswith("HEADER;"))
        self.assertTrue(header.endswith("ENDSEC;"))
        self.assertNotIn("DATA;", header)
        self.assertIsNone(c.header_section("ISO-10303-21;\n"))

    def test_preserve_input_header_keeps_design_description(self):
        source = wrap("")
        output = wrap("").replace(
            "FILE_DESCRIPTION((''),'2;1');",
            "FILE_DESCRIPTION(('OCCT translator'),'2;1');",
        )
        with tempfile.TemporaryDirectory(prefix="csg-header-") as tmp:
            path = Path(tmp) / "evaluated.step"
            path.write_text(output)
            c.preserve_input_header(source, path)
            text = path.read_text()
        self.assertIn("FILE_DESCRIPTION((''),'2;1');", text)
        self.assertNotIn("OCCT translator", text)
        self.assertIn("DATA;", text)


@unittest.skipUnless(
    HAVE_DRAW and HAVE_OCP,
    "OCCT DRAWEXE/occt-draw and the Python OCP bindings are both required",
)
class IntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory(prefix="csg-eval-test-")
        cls.tmpdir = Path(cls.tmp.name)
        cls.fixture = cls.tmpdir / "fixture.step"
        cls.output = cls.tmpdir / "evaluated.step"
        gen = subprocess.run(
            [
                "moon",
                "run",
                "scripts/csg-fixture",
                "--",
                str(cls.fixture),
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=900,
        )
        if gen.returncode != 0 or not cls.fixture.exists():
            raise unittest.SkipTest(
                "could not generate the CSG fixture: " + (gen.stderr or gen.stdout)
            )
        cls.proc = subprocess.run(
            [
                sys.executable,
                str(SCRIPTS / "csg_eval.py"),
                str(cls.fixture),
                "-o",
                str(cls.output),
            ],
            capture_output=True,
            text=True,
            timeout=1800,
        )

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_evaluates_to_a_flat_brep(self):
        self.assertEqual(
            self.proc.returncode, 0, self.proc.stdout + self.proc.stderr
        )
        text = self.output.read_text()
        self.assertIn("MANIFOLD_SOLID_BREP", text)
        self.assertNotIn("CSG_SOLID", text)
        self.assertNotIn("BOOLEAN_RESULT", text)

    def test_result_passes_the_full_validator(self):
        self.assertEqual(
            self.proc.returncode, 0, self.proc.stdout + self.proc.stderr
        )
        proc = subprocess.run(
            [
                "moon",
                "run",
                "--quiet",
                str(SCRIPTS / "validate-step"),
                "--",
                str(self.output),
            ],
            capture_output=True,
            text=True,
            timeout=1800,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("[PASS] occt checkshape", proc.stdout)
        self.assertIn("[PASS] occt mesh", proc.stdout)

    def test_chamfer_bottom_breaks_z0_edges(self):
        self.assertEqual(
            self.proc.returncode, 0, self.proc.stdout + self.proc.stderr
        )
        chamfered = Path(self.tmp.name) / "chamfered.step"
        proc = subprocess.run(
            [
                sys.executable,
                str(SCRIPTS / "csg_eval.py"),
                str(self.output),
                "-o",
                str(chamfered),
                "--chamfer-bottom",
                "0.35",
            ],
            capture_output=True,
            text=True,
            timeout=1800,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("bottom chamfer 0.35 mm:", proc.stdout)
        val = subprocess.run(
            [
                "moon",
                "run",
                "--quiet",
                str(SCRIPTS / "validate-step"),
                "--",
                "--no-mesh",
                str(chamfered),
            ],
            capture_output=True,
            text=True,
            timeout=1800,
        )
        self.assertEqual(val.returncode, 0, val.stdout + val.stderr)


class StandaloneLeafTest(unittest.TestCase):
    def test_preserves_top_level_non_csg_solids(self):
        doc = """
        ISO-10303-21;
        DATA;
        #10=MANIFOLD_SOLID_BREP('bool_base',#11);
        #12=MANIFOLD_SOLID_BREP('bool_tool',#13);
        #14=BOOLEAN_RESULT('cut',.DIFFERENCE.,#10,#12);
        #15=CSG_SOLID('cut',#14);
        #20=MANIFOLD_SOLID_BREP('sun',#21);
        #22=ADVANCED_BREP_SHAPE_REPRESENTATION('sun',(#20),#1);
        ENDSEC;
        END-ISO-10303-21;
        """
        records = c.parse_records(doc)
        roots = c.csg_roots(records)
        self.assertEqual(roots, [14])
        extra = c.standalone_solid_roots(records, roots)
        self.assertEqual(extra, [20])


class NoBooleanPassthroughTest(unittest.TestCase):
    """A design without booleans has no CSG tree to fold; --eval must still
    produce a usable STEP file instead of panicking on 'no CSG_SOLID found'."""

    def test_evaluate_without_csg_solid_passes_through(self):
        doc = wrap(
            "\n".join(
                [
                    "#10=MANIFOLD_SOLID_BREP('cube',#11);",
                    "#12=ADVANCED_BREP_SHAPE_REPRESENTATION('cube',(#10),#1);",
                ]
            )
        )
        with tempfile.TemporaryDirectory() as td:
            inp = Path(td) / "input.step"
            out = Path(td) / "evaluated.step"
            inp.write_text(doc)
            msg = c.evaluate(inp, out)
            self.assertIn("no CSG_SOLID", msg)
            self.assertEqual(out.read_text(), doc)

    def test_cli_without_csg_solid_exits_zero(self):
        doc = wrap("#10=MANIFOLD_SOLID_BREP('cube',#11);")
        with tempfile.TemporaryDirectory() as td:
            inp = Path(td) / "input.step"
            out = Path(td) / "evaluated.step"
            inp.write_text(doc)
            proc = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPTS / "csg_eval.py"),
                    str(inp),
                    "-o",
                    str(out),
                ],
                capture_output=True,
                text=True,
                timeout=120,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertEqual(out.read_text(), doc)


if __name__ == "__main__":
    sys.exit(unittest.main())
