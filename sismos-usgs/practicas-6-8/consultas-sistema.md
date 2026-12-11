# Práctica 7 · Álgebra de las consultas existentes del sistema de Sismos

Las tres consultas se toman de `sismos-usgs/sql/consultas.sql` y de las vistas en `sismos-usgs/db/03_vistas.sql`. El álgebra se amplía donde SQL usa agregados, conteos condicionales, `ORDER BY` o `LIMIT`.

`σ` es selección, `π` proyección, `⋈` reunión, `⟕` reunión externa izquierda, `γ` agrupación/agregación y `τ` ordenamiento. Los resultados provienen de sentencias `SELECT` de solo lectura ejecutadas contra la base local `sismos_dw` el 4 de diciembre de 2026. La salida completa está en `evidencia/resultados-sistema.txt`.

## Consulta S1 · Conteo por resultado del cruce

**Pregunta.** ¿Cuántos eventos aparecen en ambos catálogos y cuántos aparecen en una sola fuente?

**SQL del sistema:** `SELECT * FROM dw.v_resumen_resultado ORDER BY eventos DESC;`

**Álgebra relacional:**

```text
F_c = σ variante = 'corregida' (dw.fact_cruce_sismo)
R1  = γ resultado; COUNT(id_cruce) → eventos (F_c)
Q1  = τ eventos DESC (R1)
```

**Resultado:**

| resultado | eventos |
|---|---:|
| solo_ssn | 30,783 |
| ambas | 18,489 |
| solo_usgs | 5,851 |
| fuera_de_cobertura | 654 |

**Árbol:**

```text
τ eventos DESC
└── γ resultado; COUNT(id_cruce) → eventos
    └── σ variante = 'corregida'
        └── dw.fact_cruce_sismo
```

**Operador de mayor costo esperado.** `γ` sobre las filas corregidas de `fact_cruce_sismo`, porque debe leer y agrupar los registros del hecho. Es una estimación estructural, no una medición.

## Consulta S2 · Cobertura de los catálogos por rango de magnitud

**Pregunta.** ¿Cuántos pares y eventos de una sola fuente hay en cada rango de magnitud, y qué fracción de cada catálogo tiene una contraparte?

**SQL del sistema:** consulta 3 de `sismos-usgs/sql/consultas.sql`; lee `dw.v_cobertura_rango` ordenada por `id_rango`.

**Álgebra relacional:**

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
     con pct_ssn_confirmado_por_usgs = NULL cuando mag_min < mínimo del SSN
Q2  = τ id_rango ASC (Q2)
```

La reunión externa izquierda conserva los seis rangos de magnitud. Los conteos condicionales y `NULLIF` resumen el comportamiento equivalente de SQL.

**Resultado:**

| Rango | Pares | Solo SSN | Solo USGS | SSN confirmado por USGS (%) | USGS encontrado en SSN (%) |
|---|---:|---:|---:|---:|---:|
| M < 4.0 | 4,617 | 0 | 2,002 | NULL | 69.8 |
| M 4.0–4.4 | 8,554 | 29,732 | 1,957 | 22.3 | 81.4 |
| M 4.5–4.9 | 3,829 | 916 | 1,078 | 80.7 | 78.0 |
| M 5.0–5.9 | 1,230 | 94 | 632 | 92.9 | 66.1 |
| M 6.0–6.9 | 183 | 31 | 178 | 85.5 | 50.7 |
| M ≥ 7.0 | 76 | 10 | 4 | 88.4 | 95.0 |

**Árbol:**

```text
τ id_rango
└── π rangos, conteos y tasas
    └── γ id_rango, etiqueta, mag_min; conteos condicionales
        └── ⟕ dim_rango_magnitud.id_rango = fact.id_rango
            ├── dw.dim_rango_magnitud
            └── σ variante = 'corregida'
                └── dw.fact_cruce_sismo
```

**Operador de mayor costo esperado.** La reunión externa y la agregación condicional sobre la tabla de hechos. La dimensión de rangos tiene solo seis filas; el recorrido y agrupamiento del hecho deberían dominar, sujeto al plan real de ejecución.

## Consulta S3 · Confirmación del SSN por estado

**Pregunta.** Para los sismos del SSN con magnitud 4.5 o mayor, ¿qué estados tienen más eventos confirmados por el USGS?

**SQL del sistema:** `SELECT * FROM dw.v_concordancia_estado ORDER BY sismos_ssn DESC LIMIT 15;`

**Álgebra relacional:**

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

**Resultado:**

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

**Árbol:**

```text
TOP 15 · τ sismos_ssn DESC
└── γ estado; conteos, porcentaje y promedios
    └── σ variante, resultado y magnitud
        └── ⋈ fact.id_sismo_ssn = sismo.id_sismo
            ├── dw.fact_cruce_sismo
            └── dw.dim_sismo
```

**Operador de mayor costo esperado.** Leer los registros del hecho, unirlos con `dim_sismo` y agrupar por estado. El ordenamiento final trabaja con las filas ya agrupadas, así que debería costar menos que el recorrido, la reunión y la agregación anteriores. Esta estimación no es una medición con `EXPLAIN ANALYZE`.

## Límite de la estimación de costo

Las expresiones y los árboles se derivan del SQL y las vistas del repositorio. No se afirma haber medido el plan de ejecución; para hacerlo se necesitaría `EXPLAIN (ANALYZE, BUFFERS)` sobre los mismos datos cargados.