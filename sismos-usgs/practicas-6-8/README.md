# Practice 6–8 · Sismos assigned project

Run from `sismos-usgs/`:

```sh
docker compose up -d --build
```

Follow the ETL with `docker compose logs -f etl`. The isolated Compose stack starts PostgreSQL, the ETL, the validation page, and the original paper interface. It does not start Comandas, Agua CDMX, or Obras.

## Sismos deliverables

- `normalizacion.md`: normal-form assessment of the original Sismos dimensional warehouse, its retained transitive dependencies, and the tradeoffs.
- `consultas-sistema.md`: three queries already used by the assigned Sismos system, each with its question, relational algebra, result, tree, and the operator expected to dominate the work.
- `consultas-individuales.md` and `consultas-individuales.sql`: three additional questions, algebra, and full SQL against the loaded local DW.
- `relax/`: executable RelaX expressions. Their inline relations use real local DW sample rows; sample results are separate from full-database SQL results.
- `evidencia/resultados-sistema.txt`: the actual output of the three system-query SELECTs.
- `evidencia/resultados-individuales.txt`: the full results for I1, I2, and I3 from the local database.
- `evidencia/resultados-relax.txt`: results from executing the sample expressions in RelaX.
- `evidencia/estado-compose.txt`: observed local service status and ETL log.

## Current evidence status

The local database was already loaded. On 2026-12-04, the database was healthy, the web and original services were up, and the ETL container had exited with code 0. The existing volume was preserved; no forced ETL reload was run.

The three system queries returned 4, 6, and 15 rows. The full additional SQL queries returned 27, 11, and 464 rows. The RelaX expressions execute on subsets of 20, 20, and 3 real rows; their sample outputs are not the complete query outputs.

The three RelaX screenshots are included in `evidencia/` as `i1-relax.png`, `i2-relax.png`, and `i3-relax.png`. Their sample outputs are also recorded in `evidencia/resultados-relax.txt`.

Still required before the team hand-in:

- Have a different team member clone a clean copy, run the repository command, and record the actual test date and tested commit SHA in this README. This peer verification has not been performed or claimed here.

This task branch contains only Sismos practice material. No changes were made to Comandas, Agua CDMX, or Obras.
