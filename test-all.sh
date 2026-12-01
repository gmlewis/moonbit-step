#!/bin/bash -ex
moon fmt
moon info
moon test -j 12 --deny-warn

# Public `///` docs feed `moon doc` / IDE hover; the coverage gate below
# must stay at zero problems repo-wide.
moon check
moon doc
python3 scripts/check_doc_coverage.py --all
