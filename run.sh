#!/usr/bin/env bash
# Build and run the namelist record-count test (nmlrec.F90) with nvfortran at
# -O0 and -O2, and with gfortran for comparison.
#
#   ./run.sh                 # nvfortran from PATH
#   ./run.sh /path/to/nvfortran
#
# Expected with nvfortran 24.7 and 26.11, at -O0 and -O2: the assumed-shape
# read fails (iostat -1) for stack values 0 and 2 and works for 100; the
# explicit-shape read always works (iostat 0, a 1.5, k 7). gfortran: both
# always work.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
NV=${1:-nvfortran}
w=$(mktemp -d)
cd "$w"
gcc -O2 -c "$here/fill_stack.c" -o fill_stack.o
for o in -O0 -O2; do
  "$NV" $o "$here/nmlrec.F90" fill_stack.o -o t_nv
  echo "== $("$NV" --version | awk 'NF {print $1, $2; exit}') $o"
  for v in 0 2 100; do ./t_nv $v; done
done
if command -v gfortran >/dev/null; then
  gfortran -O2 "$here/nmlrec.F90" fill_stack.o -o t_gf
  echo "== gfortran $(gfortran -dumpversion) -O2"
  for v in 0 2 100; do ./t_gf $v; done
fi
cd / && rm -rf "$w"
