# Práctica 9 · Cálculo relacional para Sismos

Las consultas usan la variante `corregida`; `independiente = true` excluye soluciones USGS aportadas por el SSN. Los nombres cortos de las relaciones de RelaX se explican en `relax/README.md`.

Los conteos son de consultas de solo lectura ejecutadas en la base local `sismos_dw` el 7 de diciembre de 2026. Falta guardar las salidas completas y tomar las capturas de RelaX.

## C1 · Pares con gran diferencia de magnitud

**Pregunta.** ¿Qué pares independientes tienen una diferencia absoluta de magnitud de al menos 0.5 y qué red USGS calculó la localización?

**TRC:**

```text
{ p.id_cruce, p.id_ssn, p.id_usgs, p.red_localizacion,
  p.tipo_mag_usgs, p.delta_magnitud |
  Pares(p) and p.variante = 'corregida' and
  p.independiente = true and
  (p.delta_magnitud >= 0.5 or p.delta_magnitud <= -0.5)
}
```

**SQL equivalente:**

```sql
SELECT p.id_cruce, p.id_ssn, p.id_usgs,
       p.red_localizacion, p.tipo_mag_usgs, p.delta_magnitud
FROM dw.v_pares AS p
WHERE p.variante = 'corregida'
  AND p.independiente IS TRUE
  AND (p.delta_magnitud >= 0.5 OR p.delta_magnitud <= -0.5)
ORDER BY abs(p.delta_magnitud) DESC, p.id_cruce;
```

**Resultado observado:** 1,066 filas.

### Cálculo de dominios (DRC) para C1

Se define `ParesCalc(id_cruce, variante, id_ssn, id_usgs, red_localizacion, tipo_mag_usgs, independiente, delta_magnitud)) como la proyección de la relación de pares.

```text
{ (id_cruce, id_ssn, id_usgs, red, tipo, delta) |
  ∃ variante ∃ independiente (
    ParesCalc(id_cruce, variante, id_ssn, id_usgs, red, tipo, independiente, delta)
    ∧ variante = 'corregida'
    ∧ independiente = true
    ∧ (delta ≥ 0.5 ∨ delta ≤ -0.5)
  )
}
```

DRC nombra los dominios individuales y los relaciona en el orden de los atributos; TRC usa una variable de tupla `p` y accede a sus atributos. RelaX admite TRC; el cálculo de dominios se entrega escrito y razonado.

## C2 · Sismos SSN M6+ sin pareja corregida

**Pregunta.** ¿Qué sismos SSN de magnitud 6 o mayor no tienen contraparte USGS en el cruce corregido?

**TRC:**

```text
{ s.id_sismo, s.id_externo, s.fecha_hora_utc, s.magnitud, s.estado |
  Sismos(s) and s.id_fuente = 1 and s.magnitud >= 6 and
  not exists c (
    Cruces(c) and c.variante = 'corregida' and
    c.resultado = 'ambas' and c.id_sismo_ssn = s.id_sismo
  )
}
```

**SQL equivalente:**

```sql
SELECT s.id_sismo, s.id_externo, s.fecha_hora_utc, s.magnitud, s.estado
FROM dw.dim_sismo AS s
WHERE s.id_fuente = 1
  AND s.magnitud >= 6
  AND NOT EXISTS (
      SELECT 1
      FROM dw.fact_cruce_sismo AS c
      WHERE c.variante = 'corregida'
        AND c.resultado = 'ambas'
        AND c.id_sismo_ssn = s.id_sismo
  )
ORDER BY s.fecha_hora_utc;
```

**Resultado observado:** 41 filas.

## C3 · Sismos SSN M6+ con pareja independiente cercana

**Pregunta.** ¿Qué sismos SSN M6+ tienen una pareja USGS independiente a no más de 25 km y con diferencia de magnitud entre −0.2 y 0.2?

**TRC:**

```text
{ s.id_sismo, s.id_externo, s.fecha_hora_utc, s.magnitud, s.estado |
  Sismos(s) and s.id_fuente = 1 and s.magnitud >= 6 and
  exists c (
    Cruces(c) and c.variante = 'corregida' and
    c.resultado = 'ambas' and c.independiente = true and
    c.id_sismo_ssn = s.id_sismo and c.distancia_km <= 25 and
    c.delta_magnitud >= -0.2 and c.delta_magnitud <= 0.2
  )
}
```

**SQL equivalente:**

```sql
SELECT s.id_sismo, s.id_externo, s.fecha_hora_utc, s.magnitud, s.estado
FROM dw.dim_sismo AS s
WHERE s.id_fuente = 1
  AND s.magnitud >= 6
  AND EXISTS (
      SELECT 1
      FROM dw.fact_cruce_sismo AS c
      WHERE c.variante = 'corregida'
        AND c.resultado = 'ambas'
        AND c.independiente IS TRUE
        AND c.id_sismo_ssn = s.id_sismo
        AND c.distancia_km <= 25
        AND c.delta_magnitud BETWEEN -0.2 AND 0.2
  )
ORDER BY s.fecha_hora_utc;
```

**Resultado observado:** 99 filas.

## C4 · Redes USGS presentes en cada año 2023–2025 (división)

**Pregunta.** ¿Qué redes de localización USGS registraron al menos un par corregido e independiente en cada año de 2023, 2024 y 2025?

La rama 6–8 disponible no contiene una consulta de división. Esta pregunta construye una división sobre el mismo almacén Sismos para cubrir la equivalencia solicitada.

**Álgebra relacional:**

```text
A = π anio (σ anio >= 2023 and anio <= 2025 (dw.dim_tiempo))
C = π red_localizacion, anio
    (σ variante = 'corregida' and independiente = true
       and anio >= 2023 and anio <= 2025
       and red_localizacion is not null (dw.v_pares))
Q4 = C ÷ A
```

**TRC:**

```text
{ p.red_localizacion |
  Pares(p) and p.variante = 'corregida' and
  p.independiente = true and
  p.anio >= 2023 and p.anio <= 2025 and
  not exists a (
    Anios(a) and
    not exists q (
      Pares(q) and q.variante = 'corregida' and
      q.independiente = true and
      q.red_localizacion = p.red_localizacion and q.anio = a.anio
    )
  )
}
```

**SQL equivalente:**

```sql
WITH anios_requeridos AS (
    SELECT DISTINCT t.anio
    FROM dw.dim_tiempo AS t
    WHERE t.anio BETWEEN 2023 AND 2025
),
redes AS (
    SELECT DISTINCT p.red_localizacion
    FROM dw.v_pares AS p
    WHERE p.variante = 'corregida'
      AND p.independiente IS TRUE
      AND p.red_localizacion IS NOT NULL
      AND p.anio BETWEEN 2023 AND 2025
)
SELECT r.red_localizacion
FROM redes AS r
WHERE NOT EXISTS (
    SELECT 1
    FROM anios_requeridos AS a
    WHERE NOT EXISTS (
        SELECT 1
        FROM dw.v_pares AS p
        WHERE p.variante = 'corregida'
          AND p.independiente IS TRUE
          AND p.red_localizacion = r.red_localizacion
          AND p.anio = a.anio
    )
)
ORDER BY r.red_localizacion;
```

**Resultado observado:** 2 redes, `ci` y `us`.

## C5 · Gran diferencia de profundidad con magnitudes similares

**Pregunta.** ¿Qué pares corregidos e independientes difieren al menos 50 km en profundidad aunque sus magnitudes difieran como máximo 0.2?

**TRC:**

```text
{ p.id_cruce, p.id_ssn, p.id_usgs, p.rango_magnitud,
  p.delta_profundidad_km, p.delta_magnitud |
  Pares(p) and p.variante = 'corregida' and
  p.independiente = true and
  (p.delta_profundidad_km >= 50 or p.delta_profundidad_km <= -50) and
  p.delta_magnitud >= -0.2 and p.delta_magnitud <= 0.2
}
```

**SQL equivalente:**

```sql
SELECT p.id_cruce, p.id_ssn, p.id_usgs,
       p.rango_magnitud, p.delta_profundidad_km, p.delta_magnitud
FROM dw.v_pares AS p
WHERE p.variante = 'corregida'
  AND p.independiente IS TRUE
  AND abs(p.delta_profundidad_km) >= 50
  AND p.delta_magnitud BETWEEN -0.2 AND 0.2
ORDER BY abs(p.delta_profundidad_km) DESC, p.id_cruce;
```

**Resultado observado:** 168 filas.

## Evidencia pendiente

Falta ejecutar las cinco expresiones en RelaX con el grupo Sismos, tomar una captura por consulta y guardar la salida SQL completa para comparar las filas.
