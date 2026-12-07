# RelaX scripts - Sismos

The three `.relax` files use syntax accepted by [RelaX](https://dbis-uibk.github.io/relax/calc). Their inline relations contain subsets extracted from the local DW: I1 and I2 use 20 real `id_cruce` rows from `dw.v_pares`; I3 uses three USGS events and their corrected cross-match rows. Timestamps are strings so the full UTC value is preserved.

Open RelaX, paste one file, and run it with `Ctrl+Enter`. These counts and averages describe only the sample. The full SQL queries and local database output remain in `../consultas-individuales.sql` and `../evidencia/resultados-individuales.txt`; do not compare the sample result as if it were the full query result.
