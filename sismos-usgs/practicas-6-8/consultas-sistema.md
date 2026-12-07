# Practice 7 · Algebra for existing Sismos system queries

The three queries are taken from `sismos-usgs/sql/consultas.sql` and the views in `sismos-usgs/db/03_vistas.sql`. The algebra is extended where SQL uses aggregates, conditional counts, `ORDER BY`, or `LIMIT`.

`σ` is selection, `π` projection, `⋈` join, `⟕` left outer join, `γ` grouping/aggregation, and `τ` ordering. The output sections below are from read-only `SELECT` statements against the existing local `sismos_dw` database on 2026-12-04. Full terminal output is preserved in `evidencia/resultados-sistema.txt`.

## Query S1 · Counts by cross-match result

**Question.** How many events appear in both catalogs, and how many appear in only one source?

**System SQL:** `SELECT * FROM dw.v_resumen_resultado ORDER BY eventos DESC;`

**Relational algebra:**

```text
F_c = σ variante = 'corregida' (dw.fact_cruce_sismo)
R1  = γ resultado; COUNT(id_cruce) → eventos (F_c)
Q1  = τ eventos DESC (R1)
```

**Result:**

| resultado | eventos |
|---|---:|
| solo_ssn | 30,783 |
| ambas | 18,489 |
| solo_usgs | 5,851 |
| fuera_de_cobertura | 654 |

**Tree:**

```text
τ eventos DESC
└── γ resultado; COUNT(id_cruce) → eventos
    └── σ variante = 'corregida'
        └── dw.fact_cruce_sismo
```

**Expected high-cost operator.** `γ` over the corrected rows of `fact_cruce_sismo`, because it must read and group the fact records. This is a structural estimate, not an `EXPLAIN ANALYZE` measurement.

## Query S2 · Catalog coverage by magnitude range

**Question.** How many matched pairs and single-source events are in each magnitude range, and what fraction of each catalog has a counterpart?

**System SQL:** query 3 in `sismos-usgs/sql/consultas.sql`; it reads `dw.v_cobertura_rango` ordered by `id_rango`.

**Relational algebra:**

```text
F_c = σ variante = 'corregida' (dw.fact_cruce_sismo)
J2  = dw.dim_rango_magnitud ⟕ id_rango=id_rango (F_c)
R2  = γ id_rango, etiqueta, mag_min;
        COUNT(id_cruce) FILTER resultado='ambas'     → pares,
        COUNT(id_cruce) FILTER resultado='solo_ssn'  → solo_ssn,
        COUNT(id_cruce) FILTER resultado='solo_usgs' → solo_usgs (J2)
Q2  = π etiqueta, pares, solo_ssn, solo_usgs,
        100·pares / NULLIF(pares+solo_ssn,0)  → pct_ssn_confirmado_por_usgs,
        100·pares / NULLIF(pares+solo_usgs,0) → pct_usgs_encontrado_en_ssn (R2)
     with pct_ssn_confirmado_por_usgs = NULL when mag_min < SSN minimum
Q2  = τ id_rango ASC (Q2)
```

The outer join preserves all six magnitude ranges. Conditional counts and `NULLIF` summarize the equivalent SQL behavior.

**Result:**

| Rango | Pares | Solo SSN | Solo USGS | SSN confirmado por USGS (%) | USGS encontrado en SSN (%) |
|---|---:|---:|---:|---:|---:|
| M < 4.0 | 4,617 | 0 | 2,002 | NULL | 69.8 |
| M 4.0–4.4 | 8,554 | 29,732 | 1,957 | 22.3 | 81.4 |
| M 4.5–4.9 | 3,829 | 916 | 1,078 | 80.7 | 78.0 |
| M 5.0–5.9 | 1,230 | 94 | 632 | 92.9 | 66.1 |
| M 6.0–6.9 | 183 | 31 | 178 | 85.5 | 50.7 |
| M ≥ 7.0 | 76 | 10 | 4 | 88.4 | 95.0 |

**Tree:**

```text
τ id_rango
└── π rangos, conteos y tasas
    └── γ id_rango, etiqueta, mag_min; conteos condicionales
        └── ⟕ dim_rango_magnitud.id_rango = fact.id_rango
            ├── dw.dim_rango_magnitud
            └── σ variante = 'corregida'
                └── dw.fact_cruce_sismo
```

**Expected high-cost operator.** The left join and conditional aggregation over the fact table. The range dimension has only six rows; the fact scan/grouping should dominate, subject to the real execution plan.

## Query S3 · SSN confirmation by state

**Question.** For SSN events of magnitude 4.5 or greater, which states have the most events confirmed by USGS?

**System SQL:** `SELECT * FROM dw.v_concordancia_estado ORDER BY sismos_ssn DESC LIMIT 15;`

**Relational algebra:**

```text
J3 = dw.fact_cruce_sismo ⋈ id_sismo_ssn=id_sismo (dw.dim_sismo)
S3 = σ variante='corregida'
       ∧ resultado∈{'ambas','solo_ssn'}
       ∧ magnitud≥4.5 (J3)
R3 = γ COALESCE(estado,'(sin estado / mar)');
       COUNT(*) → sismos_ssn,
       COUNT(*) FILTER resultado='ambas' → confirmados_usgs,
       100·confirmados_usgs/sismos_ssn → pct_confirmado,
       AVG(distancia_km) → distancia_media_km,
       AVG(delta_magnitud) → delta_mag_media (S3)
Q3 = τ sismos_ssn DESC (TOP 15 (R3))
```

**Result:**

| Estado | Sismos SSN | Confirmados | Confirmados (%) | Distancia media (km) | Δ magnitud media |
|---|---:|---:|---:|---:|---:|
| (sin estado / mar) | 2,482 | 2,103 | 84.7 | 25.2 | -0.13 |
| Oaxaca | 1,573 | 1,274 | 81.0 | 27.7 | -0.18 |
| Guerrero | 940 | 749 | 79.7 | 26.0 | -0.18 |
| Baja California Sur | 390 | 348 | 89.2 | 19.0 | 0.02 |
| Jalisco | 343 | 288 | 84.0 | 29.9 | -0.08 |
| Sinaloa | 175 | 159 | 90.9 | 16.9 | 0.04 |
| Veracruz | 159 | 131 | 82.4 | 16.7 | -0.20 |
| Colima | 121 | 104 | 86.0 | 27.2 | -0.14 |
| Sonora | 112 | 103 | 92.0 | 12.4 | -0.01 |
| Puebla | 22 | 18 | 81.8 | 17.3 | -0.05 |
| Tabasco | 17 | 15 | 88.2 | 22.6 | -0.25 |
| Nayarit | 16 | 14 | 87.5 | 27.8 | -0.15 |
| San Luis Potosi | 5 | 5 | 100.0 | 32.9 | -0.34 |
| Durango | 3 | 1 | 33.3 | 51.8 | 0.00 |
| Mexico | 3 | 1 | 33.3 | 41.4 | -0.17 |

**Tree:**

```text
TOP 15 · τ sismos_ssn DESC
└── γ estado; conteos, porcentaje y promedios
    └── σ variante, resultado y magnitud
        └── ⋈ fact.id_sismo_ssn = sismo.id_sismo
            ├── dw.fact_cruce_sismo
            └── dw.dim_sismo
```

**Expected high-cost operator.** Reading the fact records, joining `dim_sismo`, and grouping by state. The final sort sees only the grouped state rows, so it should be cheaper than the earlier scan/join/grouping. This estimate is not an `EXPLAIN ANALYZE` measurement.

## Cost-estimate limitation

The expressions and trees are derived from the SQL and view definitions in the repository. No measured query plan is claimed; that would require `EXPLAIN (ANALYZE, BUFFERS)` against the same loaded data.
