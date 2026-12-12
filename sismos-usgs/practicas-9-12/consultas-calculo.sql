-- Práctica 9 · Consultas SQL equivalentes a las expresiones TRC de calculo.md
-- Ejecutar desde sismos-usgs:
-- docker compose exec -T db psql -X -U sismos -d sismos_dw

\echo 'C1 · pares independientes con diferencia de magnitud >= 0.5'
SELECT p.id_cruce, p.id_ssn, p.id_usgs,
       p.red_localizacion, p.tipo_mag_usgs, p.delta_magnitud
FROM dw.v_pares AS p
WHERE p.variante = 'corregida'
  AND p.independiente IS TRUE
  AND (p.delta_magnitud >= 0.5 OR p.delta_magnitud <= -0.5)
ORDER BY abs(p.delta_magnitud) DESC, p.id_cruce;

\echo 'C2 · sismos SSN M6+ sin pareja corregida'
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

\echo 'C3 · sismos SSN M6+ con pareja independiente cercana'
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

\echo 'C4 · redes presentes en cada año 2023–2025'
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

\echo 'C5 · diferencias de profundidad >= 50 km con magnitudes similares'
SELECT p.id_cruce, p.id_ssn, p.id_usgs,
       p.rango_magnitud, p.delta_profundidad_km, p.delta_magnitud
FROM dw.v_pares AS p
WHERE p.variante = 'corregida'
  AND p.independiente IS TRUE
  AND abs(p.delta_profundidad_km) >= 50
  AND p.delta_magnitud BETWEEN -0.2 AND 0.2
ORDER BY abs(p.delta_profundidad_km) DESC, p.id_cruce;
