# Practice 7 · Three additional Sismos questions

These questions are separate from the three existing system queries in `consultas-sistema.md`. They use the corrected cross-match variant and independent USGS solutions where applicable. Full-database SQL is in `consultas-individuales.sql`.

## I1 · Depth discrepancy by decade and magnitude range

**Question.** Among independent USGS/SSN pairs, how does the mean absolute depth difference vary by decade and magnitude range?

**Extended algebra:**

```text
P1 = σ variante='corregida' ∧ independiente=TRUE (dw.v_pares)
Q1 = γ (anio/10)*10 → decada, rango_magnitud;
       COUNT(*) → pares_independientes,
       AVG(ABS(delta_profundidad_km)) → dif_abs_prof_media_km (P1)
     with HAVING COUNT(*) ≥ 20
Q1 = τ decada ASC, rango_magnitud ASC (Q1)
```

## I2 · Absolute magnitude difference by network and magnitude type

**Question.** For independent pairs, which USGS location networks and magnitude types have the largest mean absolute magnitude difference from SSN?

**Extended algebra:**

```text
P2 = σ variante='corregida' ∧ independiente=TRUE (dw.v_pares)
Q2 = γ COALESCE(red_localizacion,'(sin red)'),
       COALESCE(tipo_mag_usgs,'(sin tipo)');
       COUNT(*) → pares,
       AVG(ABS(delta_magnitud)) → delta_abs_mag_media (P2)
     with HAVING COUNT(*) ≥ 20
Q2 = τ pares DESC, red_localizacion ASC, tipo_mag_usgs ASC (Q2)
```

## I3 · USGS M≥6 events with cross-match status

**Question.** Which USGS events of magnitude 6 or greater have an SSN counterpart in the warehouse, and what status does the corrected cross-match report?

**Extended algebra:**

```text
U3 = σ id_fuente=2 ∧ magnitud≥6.0 (dw.dim_sismo)
J3 = U3 ⟕ id_sismo=id_sismo_usgs ∧ variante='corregida'
       (dw.fact_cruce_sismo)
Q3 = π id_externo, fecha_hora_utc, magnitud, tipo_magnitud, lugar, resultado (J3)
Q3 = τ magnitud DESC, fecha_hora_utc ASC (Q3)
```

The left outer join preserves a USGS event when no corresponding corrected cross-match row exists.

## Execution and evidence

The full SQL statements in `consultas-individuales.sql` were run against the local `sismos_dw`; the complete output is in `evidencia/resultados-individuales.txt` (27 rows for I1, 11 for I2, 464 for I3). The scripts in `relax/i1.relax`, `relax/i2.relax`, and `relax/i3.relax` use small real samples selected by `id_cruce` or event ID to keep the RelaX trees readable. Their outputs are in `evidencia/resultados-relax.txt` and are intentionally labeled as sample results; they are not the full SQL result sets.

The RelaX expressions have been executed. The three PNG captures requested by the assignment are included in `evidencia/` as `i1-relax.png`, `i2-relax.png`, and `i3-relax.png`. Their sample outputs are transcribed in `evidencia/resultados-relax.txt`; the complete SQL result sets are preserved separately in `evidencia/resultados-individuales.txt`.
