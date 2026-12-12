-- Práctica 7 · Consultas adicionales del integrante de Sismos
-- Ejecutar desde sismos-usgs, con PostgreSQL disponible y ETL terminado:
-- docker compose exec db psql -U sismos -d sismos_dw

-- I1. Discrepancia absoluta media de profundidad por década y rango,
--     solo en pares independientes del SSN.
SELECT (anio / 10) * 10 AS decada,
       rango_magnitud,
       count(*) AS pares_independientes,
       round(avg(abs(delta_profundidad_km))::numeric, 1)
           AS dif_abs_prof_media_km
FROM dw.v_pares
WHERE variante = 'corregida'
  AND independiente IS TRUE
GROUP BY 1, 2
HAVING count(*) >= 20
ORDER BY decada, rango_magnitud;

-- I2. Diferencia absoluta de magnitud por red que localizó el evento
--     y por tipo de magnitud del USGS, en pares independientes.
SELECT coalesce(red_localizacion, '(sin red)') AS red_localizacion,
       coalesce(tipo_mag_usgs, '(sin tipo)') AS tipo_mag_usgs,
       count(*) AS pares,
       round(avg(abs(delta_magnitud))::numeric, 2)
           AS delta_abs_mag_media
FROM dw.v_pares
WHERE variante = 'corregida'
  AND independiente IS TRUE
GROUP BY 1, 2
HAVING count(*) >= 20
ORDER BY pares DESC, red_localizacion, tipo_mag_usgs;

-- I3. Todos los sismos USGS M>=6 y su estado de cruce. El LEFT JOIN
--     preserva el evento USGS si falta una fila en el cruce corregido.
SELECT u.id_externo AS id_usgs,
       u.fecha_hora_utc,
       u.magnitud,
       u.tipo_magnitud,
       u.lugar,
       CASE f.resultado
           WHEN 'ambas' THEN 'Con contraparte SSN'
           WHEN 'solo_usgs' THEN 'Solo USGS'
           WHEN 'fuera_de_cobertura' THEN 'Fuera de cobertura SSN'
           ELSE 'Sin fila de cruce'
       END AS estado_cruce
FROM dw.dim_sismo AS u
LEFT JOIN dw.fact_cruce_sismo AS f
       ON f.id_sismo_usgs = u.id_sismo
      AND f.variante = 'corregida'
WHERE u.id_fuente = 2
  AND u.magnitud >= 6.0
ORDER BY u.magnitud DESC, u.fecha_hora_utc;
