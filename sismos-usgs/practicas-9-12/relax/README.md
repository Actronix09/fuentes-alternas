# Grupo para cálculo relacional en RelaX

Las expresiones de `calculo.md` usan estos nombres cortos:

| RelaX | Relación PostgreSQL | Atributos usados |
|---|---|---|
| `Pares` | `dw.v_pares` | `id_cruce, variante, anio, rango_magnitud, id_ssn, id_usgs, independiente, red_localizacion, tipo_mag_usgs, delta_magnitud, delta_profundidad_km` |
| `ParesCalc` | proyección de `dw.v_pares` | `id_cruce, variante, id_ssn, id_usgs, red_localizacion, tipo_mag_usgs, independiente, delta_magnitud` |
| `Sismos` | `dw.dim_sismo` | `id_sismo, id_fuente, id_externo, fecha_hora_utc, magnitud, estado` |
| `Cruces` | `dw.fact_cruce_sismo` | `variante, resultado, id_sismo_ssn, independiente, distancia_km, delta_magnitud` |
| `Anios` | años distintos 2023–2025 de `dw.dim_tiempo` | `anio` |

Cada variable debe quedar ligada a su relación, por ejemplo `Pares(p)`, `Sismos(s)`, `Cruces(c)` o `Anios(a)`. Para RelaX se usará un conjunto pequeño de filas reales; los SQL se ejecutan en PostgreSQL sobre el DW completo. Las capturas y la comparación de filas siguen pendientes.
