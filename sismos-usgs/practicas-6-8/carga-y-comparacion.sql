-- Secciones 1.7.1 y 1.7.2 · Carga y comparación con el artículo
--
-- Solo lectura: todo lo que escribe va en tablas TEMP dentro de BEGIN ... ROLLBACK.
-- La salida real de cada parte está en evidencia/resultados-carga.txt (partes A, B y C)
-- y evidencia/resultados-comparacion.txt (parte D). Desde sismos-usgs/:
--
--   sed -n '/^-- PARTE A/,/^-- PARTE D/p' practicas-6-8/carga-y-comparacion.sql \
--     | docker compose exec -T db psql -X -q --pset pager=off -U sismos -d sismos_dw
--   sed -n '/^-- PARTE D/,$p' practicas-6-8/carga-y-comparacion.sql \
--     | docker compose exec -T db psql -X -q --pset pager=off -U sismos -d sismos_dw
--
-- Las partes B y C usan archivos temporales en /tmp del contenedor de la base.

\pset pager off

-- PARTE A · Conteos actuales y bitácora de cargas -------------------------------

\echo '== A1. Staging (renglones reales con count) =='
SELECT 'staging.ssn_evento' AS tabla, count(*) AS renglones FROM staging.ssn_evento
UNION ALL SELECT 'staging.usgs_evento', count(*) FROM staging.usgs_evento
UNION ALL SELECT 'staging.usgs_norteamerica', count(*) FROM staging.usgs_norteamerica;

\echo '== A2. Esquema dw =='
SELECT 'dw.dim_fuente' AS tabla, count(*) AS renglones FROM dw.dim_fuente
UNION ALL SELECT 'dw.dim_rango_magnitud', count(*) FROM dw.dim_rango_magnitud
UNION ALL SELECT 'dw.dim_tiempo', count(*) FROM dw.dim_tiempo
UNION ALL SELECT 'dw.dim_sismo', count(*) FROM dw.dim_sismo
UNION ALL SELECT 'dw.fact_cruce_sismo', count(*) FROM dw.fact_cruce_sismo;

\echo '== A3. Esquema public (DW original y extensión) =='
SELECT 'public.dim_zonas' AS tabla, count(*) AS renglones FROM public.dim_zonas
UNION ALL SELECT 'public.dim_economia', count(*) FROM public.dim_economia
UNION ALL SELECT 'public.dim_tiempo', count(*) FROM public.dim_tiempo
UNION ALL SELECT 'public.dim_sismos', count(*) FROM public.dim_sismos
UNION ALL SELECT 'public.fact_impacto_sismos_imputed', count(*) FROM public.fact_impacto_sismos_imputed
UNION ALL SELECT 'public.dim_fuente_sismo', count(*) FROM public.dim_fuente_sismo
UNION ALL SELECT 'public.fact_cruce_usgs', count(*) FROM public.fact_cruce_usgs;

\echo '== A4. Bitácora: etl.ejecucion (una fila por corrida) =='
SELECT id_ejecucion, inicio::timestamp(0) AS inicio, fin::timestamp(0) AS fin,
       fin - inicio AS duracion, estado, mensaje
FROM etl.ejecucion ORDER BY id_ejecucion;

\echo '== A5. Bitácora: etl.bitacora de la última corrida ok =='
SELECT fase, paso, registros, detalle
FROM etl.bitacora
WHERE id_ejecucion = (SELECT max(id_ejecucion) FROM etl.ejecucion WHERE estado = 'ok')
ORDER BY id_bitacora;

-- PARTE B · COPY contra INSERT (10,000 filas de staging.ssn_evento) -------------

\echo '== B. COPY contra INSERT por renglón, dentro de BEGIN ... ROLLBACK =='
-- Archivos de entrada: el COPY de la muestra y el script de INSERT, uno por renglón.
\copy (SELECT * FROM staging.ssn_evento ORDER BY id_sismo LIMIT 10000) TO '/tmp/muestra_ssn.copy'
\t on
\pset format unaligned
\o /tmp/muestra_ssn_inserts.sql
SELECT format('INSERT INTO prueba_carga VALUES (%L,%L,%L,%L,%L,%L,%L,%L,%L,%L,%L,%L);',
              id_sismo, fecha_local, hora_utc, fecha_hora_dw, fecha_hora_utc, magnitud,
              latitud, longitud, profundidad, referencia, estado, nombre_estado)
FROM staging.ssn_evento ORDER BY id_sismo LIMIT 10000;
\o
\t off
\pset format aligned

BEGIN;
CREATE TEMP TABLE prueba_carga (LIKE staging.ssn_evento INCLUDING ALL) ON COMMIT DROP;

\echo '-- (a) COPY FROM STDIN de 10,000 filas (\\timing de psql y reloj del servidor)'
SELECT clock_timestamp() AS t0 \gset
\timing on
\copy prueba_carga FROM '/tmp/muestra_ssn.copy'
\timing off
SELECT clock_timestamp() AS t1 \gset
SELECT count(*) AS filas_tras_copy, round(extract(epoch FROM :'t1'::timestamptz - :'t0'::timestamptz) * 1000, 1) AS copy_ms
FROM prueba_carga;
TRUNCATE prueba_carga;

\echo '-- (b) 10,000 INSERT, uno por renglón (un solo reloj para todo el script)'
SELECT clock_timestamp() AS t0 \gset
\i /tmp/muestra_ssn_inserts.sql
SELECT clock_timestamp() AS t1 \gset
SELECT count(*) AS filas_tras_insert, round(extract(epoch FROM :'t1'::timestamptz - :'t0'::timestamptz) * 1000, 1) AS insert_ms
FROM prueba_carga;
ROLLBACK;
SELECT to_regclass('pg_temp.prueba_carga') AS tabla_temporal_despues_del_rollback;
\! rm -f /tmp/muestra_ssn.copy /tmp/muestra_ssn_inserts.sql

-- PARTE C · Todo o nada --------------------------------------------------------

\echo '== C. COPY con una fila inválida (la tercera) a una tabla TEMP =='
BEGIN;
CREATE TEMP TABLE prueba_todo_o_nada (LIKE staging.ssn_evento INCLUDING ALL) ON COMMIT DROP;
SAVEPOINT antes_del_copy;
COPY prueba_todo_o_nada (id_sismo, fecha_local, hora_utc, fecha_hora_dw, fecha_hora_utc, magnitud,
                         latitud, longitud, profundidad, referencia, estado, nombre_estado) FROM STDIN;
1	2020-01-01	10:00:00	2020-01-01 10:00:00+00	2020-01-01 10:00:00+00	4.5	17.0	-99.0	10	prueba	GRO	Guerrero
2	2020-01-02	11:00:00	2020-01-02 11:00:00+00	2020-01-02 11:00:00+00	4.6	17.1	-99.1	12	prueba	GRO	Guerrero
3	2020-01-03	12:00:00	2020-01-03 12:00:00+00	2020-01-03 12:00:00+00	abc	17.2	-99.2	14	prueba	GRO	Guerrero
\.
ROLLBACK TO SAVEPOINT antes_del_copy;
SELECT count(*) AS filas_en_la_tabla_despues_del_error FROM prueba_todo_o_nada;
ROLLBACK;
SELECT to_regclass('pg_temp.prueba_todo_o_nada') AS tabla_temporal_despues_del_rollback;

-- PARTE D · Comparación con lo que reporta el artículo -------------------------

\echo '== D1. Periodo y tamaño del DW original (artículo: más de 300,000 sismos desde 1900) =='
SELECT count(*) AS sismos, min(t.fecha) AS primera_fecha, max(t.fecha) AS ultima_fecha
FROM public.dim_sismos s JOIN public.dim_tiempo t ON t.id_tiempo = s.id_sismo;

\echo '== D2. Magnitudes del DW original =='
SELECT min(magnitud) AS minima, max(magnitud) AS maxima, round(avg(magnitud)::numeric, 2) AS promedio,
       count(*) FILTER (WHERE magnitud >= 4) AS con_m4_o_mas
FROM public.dim_sismos;

\echo '== D3. Ejemplo del artículo: Jalisco en 2017 (artículo: 47 sismos, magnitud máxima 5.6) =='
SELECT count(*) AS sismos, max(s.magnitud) AS magnitud_maxima
FROM public.dim_sismos s JOIN public.dim_tiempo t ON t.id_tiempo = s.id_sismo
WHERE s.nombre_estado = 'Jalisco' AND t.anio = 2017;

\echo '== D3b. Mismo ejemplo con umbrales de magnitud (búsqueda del 47) =='
SELECT m AS magnitud_minima, count(*) AS sismos
FROM public.dim_sismos s JOIN public.dim_tiempo t ON t.id_tiempo = s.id_sismo,
     unnest(ARRAY[3.5, 4, 4.5, 5]) AS m
WHERE s.nombre_estado = 'Jalisco' AND t.anio = 2017 AND s.magnitud >= m
GROUP BY m ORDER BY m;

\echo '== D4. Población afectada que asocia el DW a esos sismos (artículo: alrededor de 5.5 millones) =='
SELECT max(f.poblacion_afectada) AS poblacion_afectada_por_sismo, z.nom_ent, z.pobtot
FROM public.fact_impacto_sismos_imputed f
JOIN public.dim_sismos s ON s.id_sismo = f.id_sismo
JOIN public.dim_tiempo t ON t.id_tiempo = f.id_tiempo
JOIN public.dim_zonas z ON z.id_zonas = f.id_zonas
WHERE s.nombre_estado = 'Jalisco' AND t.anio = 2017
GROUP BY z.nom_ent, z.pobtot;

\echo '== D5. Fechas con un día de menos (fecha local del SSN unida con hora UTC) =='
SELECT count(*) AS sismos_validados,
       count(*) FILTER (WHERE fecha_hora_utc <> fecha_hora_dw) AS con_un_dia_de_menos,
       round(100.0 * count(*) FILTER (WHERE fecha_hora_utc <> fecha_hora_dw) / count(*), 1) AS porcentaje
FROM staging.ssn_evento;

\echo '== D5b. La misma cifra desde dw.dim_sismo (fuente SSN, fecha_corregida) =='
SELECT count(*) FILTER (WHERE fecha_corregida) AS fecha_corregida
FROM dw.dim_sismo WHERE id_fuente = 1;

\echo '== D5c. Ejemplo: Tehuantepec 2017 (el DW lo fecha el 7 de septiembre) =='
SELECT t.fecha AS fecha_en_el_dw, t.hora_utc, s.magnitud, e.fecha_hora_utc AS instante_utc_real
FROM public.dim_sismos s
JOIN public.dim_tiempo t ON t.id_tiempo = s.id_sismo
JOIN staging.ssn_evento e ON e.id_sismo = s.id_sismo
WHERE s.magnitud >= 8 AND t.anio = 2017;

\echo '== D6. Sismos que el DW trae y que el pipeline descartó por quedar fuera del rectángulo de México =='
SELECT (SELECT count(*) FROM public.dim_sismos) AS en_el_dw,
       (SELECT count(*) FROM staging.ssn_evento) AS en_staging,
       (SELECT count(*) FROM public.dim_sismos) - (SELECT count(*) FROM staging.ssn_evento) AS descartados;
