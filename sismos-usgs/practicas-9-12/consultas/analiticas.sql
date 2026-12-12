-- Práctica 10/11 · Consultas analíticas sobre el DW asignado de Sismos
-- Ejecutar desde sismos-usgs:
-- docker compose exec -T db psql -X -U sismos -d sismos_dw

\echo 'A1 · Confirmación anual SSN por USGS y cambio interanual'
WITH limites AS (
    SELECT min(t.anio)::integer AS anio_inicial,
           max(t.anio)::integer AS anio_final
    FROM dw.dim_tiempo AS t
),
anios AS (
    SELECT generate_series(l.anio_inicial, l.anio_final)::smallint AS anio
    FROM limites AS l
),
resumen_observado AS (
    SELECT t.anio,
           count(*) FILTER (WHERE f.resultado = 'ambas') AS pares,
           count(*) FILTER (WHERE f.resultado IN ('ambas', 'solo_ssn')) AS eventos_ssn,
           count(*) FILTER (WHERE f.resultado IN ('ambas', 'solo_usgs', 'fuera_de_cobertura')) AS eventos_usgs
    FROM dw.fact_cruce_sismo AS f
    JOIN dw.dim_tiempo AS t ON t.id_tiempo = f.id_tiempo
    WHERE f.variante = 'corregida'
    GROUP BY t.anio
),
anual AS (
    SELECT a.anio,
           coalesce(r.pares, 0) AS pares,
           coalesce(r.eventos_ssn, 0) AS eventos_ssn,
           coalesce(r.eventos_usgs, 0) AS eventos_usgs,
           CASE WHEN coalesce(r.eventos_ssn, 0) = 0 THEN NULL
                ELSE round(100.0 * r.pares / r.eventos_ssn, 1)
           END AS pct_ssn_confirmado
    FROM anios AS a
    LEFT JOIN resumen_observado AS r USING (anio)
)
SELECT a.anio,
       a.pares,
       a.eventos_ssn,
       a.eventos_usgs,
       a.pct_ssn_confirmado,
       lag(a.pct_ssn_confirmado) OVER (ORDER BY a.anio) AS pct_anio_previo,
       round(
           a.pct_ssn_confirmado
           - lag(a.pct_ssn_confirmado) OVER (ORDER BY a.anio),
           1
       ) AS cambio_interanual_pp
FROM anual AS a
ORDER BY a.anio;

\echo 'A2 · Redes y tipos de magnitud ordenados dentro de cada tipo'
WITH red_tipo AS (
    SELECT coalesce(p.red_localizacion, '(sin red)') AS red_localizacion,
           coalesce(p.tipo_mag_usgs, '(sin tipo)') AS tipo_mag_usgs,
           count(*) AS pares_independientes,
           avg(abs(p.delta_magnitud)) AS dif_abs_media_raw
    FROM dw.v_pares AS p
    WHERE p.variante = 'corregida'
      AND p.independiente IS TRUE
    GROUP BY 1, 2
    HAVING count(*) >= 20
)
SELECT r.tipo_mag_usgs,
       r.red_localizacion,
       r.pares_independientes,
       round(r.dif_abs_media_raw::numeric, 3) AS dif_abs_mag_media,
       rank() OVER (
           PARTITION BY r.tipo_mag_usgs
           ORDER BY r.dif_abs_media_raw ASC
       ) AS rango_menor_diferencia,
       rank() OVER (
           PARTITION BY r.tipo_mag_usgs
           ORDER BY r.dif_abs_media_raw DESC
       ) AS rango_mayor_diferencia
FROM red_tipo AS r
ORDER BY r.tipo_mag_usgs, rango_menor_diferencia, r.red_localizacion;

\echo 'A3 · Cobertura por magnitud y tasa acumulada desde el umbral SSN'
WITH por_rango AS (
    SELECT r.id_rango,
           r.etiqueta,
           r.mag_min,
           count(f.id_cruce) FILTER (WHERE f.resultado = 'ambas') AS pares,
           count(f.id_cruce) FILTER (WHERE f.resultado = 'solo_ssn') AS solo_ssn,
           count(f.id_cruce) FILTER (WHERE f.resultado = 'solo_usgs') AS solo_usgs,
           count(f.id_cruce) FILTER (WHERE f.resultado IN ('ambas', 'solo_ssn')) AS total_ssn
    FROM dw.dim_rango_magnitud AS r
    LEFT JOIN dw.fact_cruce_sismo AS f
           ON f.id_rango = r.id_rango
          AND f.variante = 'corregida'
    GROUP BY r.id_rango, r.etiqueta, r.mag_min
),
acumulados AS (
    SELECT p.*,
           sum(CASE
                   WHEN p.mag_min >= coalesce(etl.parametro('ssn_mag_min')::numeric, 4.0)
                   THEN p.pares ELSE 0
               END) OVER (ORDER BY p.id_rango ROWS UNBOUNDED PRECEDING) AS pares_acumulados_ssn,
           sum(CASE
                   WHEN p.mag_min >= coalesce(etl.parametro('ssn_mag_min')::numeric, 4.0)
                   THEN p.total_ssn ELSE 0
               END) OVER (ORDER BY p.id_rango ROWS UNBOUNDED PRECEDING) AS total_ssn_acumulado
    FROM por_rango AS p
)
SELECT a.id_rango,
       a.etiqueta,
       a.pares,
       a.solo_ssn,
       a.solo_usgs,
       CASE
           WHEN a.mag_min >= coalesce(etl.parametro('ssn_mag_min')::numeric, 4.0)
           THEN round(100.0 * a.pares / nullif(a.total_ssn, 0), 1)
       END AS pct_ssn_confirmado,
       a.pares_acumulados_ssn,
       a.total_ssn_acumulado,
       round(
           100.0 * a.pares_acumulados_ssn / nullif(a.total_ssn_acumulado, 0),
           1
       ) AS pct_acumulado_ssn_confirmado
FROM acumulados AS a
ORDER BY a.id_rango;
