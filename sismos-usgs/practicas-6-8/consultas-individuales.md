# Práctica 7 · Tres preguntas adicionales sobre Sismos

Estas preguntas son independientes de las tres consultas existentes del sistema descritas en `consultas-sistema.md`. Cuando corresponde, usan la variante corregida del cruce y soluciones independientes del USGS. El SQL sobre toda la base está en `consultas-individuales.sql`.

## I1 · Diferencia de profundidad por década y rango de magnitud

**Pregunta.** Entre los pares independientes USGS/SSN, ¿cómo varía por década y rango de magnitud la diferencia absoluta media de profundidad?

**Álgebra extendida:**

```text
P1 = σ variante='corregida' ∧ independiente=TRUE (dw.v_pares)
Q1 = γ (anio/10)*10 → decada, rango_magnitud;
       COUNT(*) → pares_independientes,
       AVG(ABS(delta_profundidad_km)) → dif_abs_prof_media_km (P1)
     con HAVING COUNT(*) ≥ 20
Q1 = τ decada ASC, rango_magnitud ASC (Q1)
```

## I2 · Diferencia absoluta de magnitud por red y tipo de magnitud

**Pregunta.** En los pares independientes, ¿qué redes de localización del USGS y tipos de magnitud tienen la mayor diferencia absoluta media respecto del SSN?

**Álgebra extendida:**

```text
P2 = σ variante='corregida' ∧ independiente=TRUE (dw.v_pares)
Q2 = γ COALESCE(red_localizacion,'(sin red)'),
       COALESCE(tipo_mag_usgs,'(sin tipo)');
       COUNT(*) → pares,
       AVG(ABS(delta_magnitud)) → delta_abs_mag_media (P2)
     con HAVING COUNT(*) ≥ 20
Q2 = τ pares DESC, red_localizacion ASC, tipo_mag_usgs ASC (Q2)
```

## I3 · Sismos USGS M ≥ 6 con estado del cruce

**Pregunta.** ¿Qué sismos del USGS con magnitud 6 o mayor tienen una contraparte del SSN en el almacén y qué estado reporta el cruce corregido?

**Álgebra extendida:**

```text
U3 = σ id_fuente=2 ∧ magnitud≥6.0 (dw.dim_sismo)
J3 = U3 ⟕ id_sismo=id_sismo_usgs ∧ variante='corregida'
       (dw.fact_cruce_sismo)
Q3 = π id_externo, fecha_hora_utc, magnitud, tipo_magnitud, lugar, resultado (J3)
Q3 = τ magnitud DESC, fecha_hora_utc ASC (Q3)
```

La reunión externa izquierda conserva un sismo USGS aunque no tenga una fila de cruce corregida correspondiente.

## Ejecución y evidencia

Las sentencias SQL completas de `consultas-individuales.sql` se ejecutaron contra la base local `sismos_dw`; la salida completa está en `evidencia/resultados-individuales.txt` (27 filas para I1, 11 para I2 y 464 para I3). Los archivos `relax/i1.relax`, `relax/i2.relax` y `relax/i3.relax` usan muestras pequeñas de filas reales, seleccionadas por `id_cruce` o ID del evento, para que los árboles de RelaX sean legibles. Sus salidas están en `evidencia/resultados-relax.txt` y se identifican como resultados de muestra; no son los resultados completos de SQL.

Las tres expresiones de RelaX ya se ejecutaron y sus capturas están en `evidencia/` como `i1-relax.png`, `i2-relax.png` e `i3-relax.png`. Los resultados de muestra se transcriben en `evidencia/resultados-relax.txt`; los resultados completos de SQL se conservan por separado en `evidencia/resultados-individuales.txt`.