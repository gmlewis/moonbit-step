#!/bin/bash -ex
moon fmt
moon info
moon test -j 12 --deny-warn

# Public `///` docs feed `moon doc` / IDE hover. Scope the gate to files that
# are fully documented; widen as coverage improves (see ../moonbit-19-cad/
# perfect-dev-ux-plans.md, item P1.2).
moon check
moon doc
python3 scripts/check_doc_coverage.py cad/assembly.mbt cad/assembly-instancing.mbt cad/analysis-mesh.mbt
