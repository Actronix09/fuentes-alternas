\pset pager off
\echo 'Conteos del almacen original'
SELECT 'dim_sismos' AS tabla, COUNT(*) AS filas FROM public.dim_sismos
UNION ALL SELECT 'dim_tiempo', COUNT(*) FROM public.dim_tiempo
UNION ALL SELECT 'dim_zonas', COUNT(*) FROM public.dim_zonas
UNION ALL SELECT 'dim_economia', COUNT(*) FROM public.dim_economia
UNION ALL SELECT 'fact_impacto_sismos_imputed', COUNT(*) FROM public.fact_impacto_sismos_imputed
ORDER BY tabla;

\echo 'Referencias nulas y huerfanas'
SELECT relacion,
       COUNT(*) FILTER (WHERE fk IS NULL) AS referencias_nulas,
       COUNT(*) FILTER (WHERE fk IS NOT NULL AND padre IS NULL) AS huerfanas
FROM (
  SELECT 'fact.id_sismo -> dim_sismos' AS relacion, f.id_sismo::text AS fk, d.id_sismo::text AS padre FROM public.fact_impacto_sismos_imputed f LEFT JOIN public.dim_sismos d ON d.id_sismo=f.id_sismo
  UNION ALL SELECT 'fact.id_zonas -> dim_zonas', f.id_zonas::text, d.id_zonas::text FROM public.fact_impacto_sismos_imputed f LEFT JOIN public.dim_zonas d ON d.id_zonas=f.id_zonas
  UNION ALL SELECT 'fact.id_economia -> dim_economia', f.id_economia::text, d.id_economia::text FROM public.fact_impacto_sismos_imputed f LEFT JOIN public.dim_economia d ON d.id_economia=f.id_economia
  UNION ALL SELECT 'fact.id_tiempo -> dim_tiempo', f.id_tiempo::text, d.id_tiempo::text FROM public.fact_impacto_sismos_imputed f LEFT JOIN public.dim_tiempo d ON d.id_tiempo=f.id_tiempo
) a GROUP BY relacion ORDER BY relacion;

\echo 'Grupos con valores repetidos en claves candidatas y grano del hecho'
WITH dup AS (
  SELECT 'dim_zonas.entidad' AS clave, COUNT(*) AS grupos, COALESCE(SUM(n-1),0) AS filas_extra FROM (SELECT entidad, COUNT(*) n FROM public.dim_zonas GROUP BY entidad HAVING COUNT(*)>1) x
  UNION ALL SELECT 'dim_economia.nombre_entidad', COUNT(*), COALESCE(SUM(n-1),0) FROM (SELECT nombre_entidad, COUNT(*) n FROM public.dim_economia GROUP BY nombre_entidad HAVING COUNT(*)>1) x
  UNION ALL SELECT 'dim_tiempo.fecha (repeticion esperada por evento)', COUNT(*), COALESCE(SUM(n-1),0) FROM (SELECT fecha, COUNT(*) n FROM public.dim_tiempo GROUP BY fecha HAVING COUNT(*)>1) x
  UNION ALL SELECT 'fact: combinacion de cuatro FK', COUNT(*), COALESCE(SUM(n-1),0) FROM (SELECT id_sismo,id_zonas,id_economia,id_tiempo,COUNT(*) n FROM public.fact_impacto_sismos_imputed GROUP BY id_sismo,id_zonas,id_economia,id_tiempo HAVING COUNT(*)>1) x
)
SELECT * FROM dup ORDER BY clave;

\echo 'Grano observado del hecho'
SELECT COUNT(*) AS hechos,
       COUNT(*) FILTER (WHERE id_sismo=id_tiempo) AS id_sismo_igual_id_tiempo,
       COUNT(DISTINCT id_sismo) AS sismos_distintos,
       COUNT(DISTINCT id_tiempo) AS tiempos_distintos,
       COUNT(DISTINCT (id_sismo,id_zonas,id_economia,id_tiempo)) AS combinaciones_distintas
FROM public.fact_impacto_sismos_imputed;

\echo 'Atributos con nulos: si no aparecen filas, todos tienen cero'
SELECT tabla, campo, nulos FROM (
  SELECT 'dim_sismos' AS tabla, v.campo, COUNT(*) FILTER (WHERE v.valor IS NULL) AS nulos
  FROM public.dim_sismos d CROSS JOIN LATERAL (VALUES
    ('id_sismo',d.id_sismo::text),('magnitud',d.magnitud::text),('latitud',d.latitud::text),('longitud',d.longitud::text),('profundidad',d.profundidad::text),('referencia_de_localizacion',d.referencia_de_localizacion),('estado',d.estado),('nombre_estado',d.nombre_estado)
  ) v(campo,valor) GROUP BY v.campo
  UNION ALL
  SELECT 'dim_tiempo',v.campo,COUNT(*) FILTER (WHERE v.valor IS NULL)
  FROM public.dim_tiempo d CROSS JOIN LATERAL (VALUES
    ('id_tiempo',d.id_tiempo::text),('hora_utc',d.hora_utc::text),('fecha',d.fecha::text),('anio',d.anio::text),('mes',d.mes::text),('dia',d.dia::text),('trimestre',d.trimestre::text)
  ) v(campo,valor) GROUP BY v.campo
  UNION ALL
  SELECT 'dim_zonas',v.campo,COUNT(*) FILTER (WHERE v.valor IS NULL)
  FROM public.dim_zonas d CROSS JOIN LATERAL (VALUES
    ('id_zonas',d.id_zonas::text),('entidad',d.entidad::text),('nom_ent',d.nom_ent),('pobtot',d.pobtot::text),('pobfem',d.pobfem::text),('pobmas',d.pobmas::text)
  ) v(campo,valor) GROUP BY v.campo
  UNION ALL
  SELECT 'dim_economia',v.campo,COUNT(*) FILTER (WHERE v.valor IS NULL)
  FROM public.dim_economia d CROSS JOIN LATERAL (VALUES
    ('id_economia',d.id_economia::text),('nombre_entidad',d.nombre_entidad),('entidad',d.entidad::text),('produccion_bruta_total',d.produccion_bruta_total::text),('insumos_utilizados',d.insumos_utilizados::text),('consumo_intermedio',d.consumo_intermedio::text),('valor_agregado',d.valor_agregado::text),('formacion_capital',d.formacion_capital::text),('activos_fijos_adquiridos',d.activos_fijos_adquiridos::text)
  ) v(campo,valor) GROUP BY v.campo
  UNION ALL
  SELECT 'fact_impacto_sismos_imputed',v.campo,COUNT(*) FILTER (WHERE v.valor IS NULL)
  FROM public.fact_impacto_sismos_imputed d CROSS JOIN LATERAL (VALUES
    ('id_sismo',d.id_sismo::text),('id_zonas',d.id_zonas::text),('id_economia',d.id_economia::text),('id_tiempo',d.id_tiempo::text),('poblacion_afectada',d.poblacion_afectada::text),('impacto_economico',d.impacto_economico::text),('determinante_de_riesgo',d.determinante_de_riesgo::text),('riesgo_proporcional',d.riesgo_proporcional::text),('indice_zscore',d.indice_zscore::text)
  ) v(campo,valor) GROUP BY v.campo
) x WHERE nulos>0 ORDER BY tabla,campo;

\echo 'Pruebas de dominio sobre una copia temporal; se revierte al terminar'
BEGIN;
CREATE TEMP TABLE dim_tiempo_copia (LIKE public.dim_tiempo INCLUDING ALL);
INSERT INTO dim_tiempo_copia SELECT * FROM public.dim_tiempo;
ALTER TABLE dim_tiempo_copia
  ADD CONSTRAINT ck_prueba_mes CHECK (mes BETWEEN 1 AND 12),
  ADD CONSTRAINT ck_prueba_dia CHECK (dia BETWEEN 1 AND 31),
  ADD CONSTRAINT ck_prueba_trimestre CHECK (trimestre BETWEEN 1 AND 4);
SELECT 'filas copiadas' AS prueba, COUNT(*) AS resultado FROM dim_tiempo_copia;
DO $$
BEGIN
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES (-900001, TIME '00:00:00', DATE '2024-01-01', 2024, 13, 1, 1);
    RAISE EXCEPTION 'FALLO: se acepto mes 13';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: mes 13 rechazado por ck_prueba_mes';
  END;
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES (-900002, TIME '00:00:00', DATE '2024-01-01', 2024, 1, 32, 1);
    RAISE EXCEPTION 'FALLO: se acepto dia 32';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: dia 32 rechazado por ck_prueba_dia';
  END;
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES (-900003, TIME '00:00:00', DATE '2024-01-01', 2024, 1, 1, 5);
    RAISE EXCEPTION 'FALLO: se acepto trimestre 5';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: trimestre 5 rechazado por ck_prueba_trimestre';
  END;
END $$;
ROLLBACK;