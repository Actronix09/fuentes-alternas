# Integridad del almacén original de Sismos

## Alcance y método

Se revisó el DW original del artículo *Cuando México tiembla*, cargado en el esquema `public`; no se mezclaron las tablas nuevas de cruce SSN–USGS del esquema `dw`. La definición está en [`../original/sql/00-datawarehouse_tables.sql`](../original/sql/00-datawarehouse_tables.sql).

Las consultas y la prueba se ejecutaron el **11 de diciembre de 2026** contra la base local `sismos_dw`, en el contenedor `fa-sismos-db`.
Para repetir la auditoría desde `sismos-usgs/`:

```sh
# Linux o macOS
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 --pset pager=off -U sismos -d sismos_dw < practicas-6-8/integridad-almacen.sql
```

```powershell
# Windows PowerShell
Get-Content -Raw .\practicas-6-8\integridad-almacen.sql | docker compose exec -T db psql -X -v ON_ERROR_STOP=1 --pset pager=off -U sismos -d sismos_dw
``` El SQL reproducible está en [`integridad-almacen.sql`](integridad-almacen.sql) y la salida real de PostgreSQL en [`evidencia/resultados-integridad.txt`](evidencia/resultados-integridad.txt). La auditoría es de solo lectura. Para las restricciones se copió `dim_tiempo` a una tabla temporal dentro de una transacción y al final se hizo `ROLLBACK`; no se alteraron las tablas originales ni el volumen persistente.

## 1.7.1 · Carga repetible, ordenada y todo o nada

La carga completa es un solo comando desde `sismos-usgs/`: `docker compose up -d --build` (el servicio `etl` corre `python etl.py`, [`compose.yml`](../compose.yml) línea 65). Los números de línea de la tabla corresponden a esta revisión. El SQL de las pruebas está en [`carga-y-comparacion.sql`](carga-y-comparacion.sql) (partes A a C) y la salida real en [`evidencia/resultados-carga.txt`](evidencia/resultados-carga.txt).

| Requisito | Cómo se cumple | Estado |
|---|---|:-:|
| 1. Repetible | Se argumenta abajo: `ya_cargado` (`etl.py:330`, `comun.py:88`), `TRUNCATE` del staging (`etl.py:294`), `TRUNCATE` de `dw` (`app/sql/10_dimensiones.sql:6`), `DELETE` por variante en `dw.fn_emparejar` (`db/02_funciones.sql:67`) y `DELETE`/`ON CONFLICT` al integrar (`integrar_original.py:48,74`). | ✔ |
| 2. Ordenada | Extracción, validación, staging, dimensiones y hechos en ese orden (`etl.py:342-348`). Dentro de la transformación, `dw.dim_tiempo` y `dw.dim_sismo` antes de `fn_emparejar` (`etl.py:308-325`). En `public`, los scripts del DW original corren con dimensiones antes del hecho (`integrar_original.py:16-25`) y `fact_cruce_usgs` se crea después, con llaves foráneas a dimensiones que ya existen (`integrar_original.py:51-56`). Los servicios que leen esperan a que el ETL termine bien (`compose.yml:83,103`). | ✔ |
| 3. Todo o nada | Staging, dimensiones y hechos de `dw` van en una sola transacción: `with conectar()` y un único `commit` al final (`etl.py:292,324`). La integración a `public` es otra transacción (`integrar_original.py:29`), con DDL transaccional de PostgreSQL. Ante cualquier excepción se revierte la transacción en curso, se registra `estado = 'error'` con `TipoDeError: mensaje` (`etl.py:352-354`) y el proceso sale con código 1. El mensaje identifica el tipo y el motivo, pero no el renglón (ver nota). | ◐ |
| 4. Con cuentas | Cada paso escribe en `etl.bitacora` el número de registros (`comun.py:68-77`), en una conexión propia con autocommit para que el rastro sobreviva a un rollback (`comun.py:57-60`). Hay conteos de leídos, descartados por regla y válidos por fuente, de renglones copiados a cada tabla de staging (`etl.py:299,306`) y de lo poblado en `dw`. No hay una columna «rechazados» por tabla: el rechazo ocurre antes del `COPY`, en la validación, y se cuenta por fuente y por regla (nota). | ◐ |
| 5. Sin credenciales en el código | La conexión sale de la variable `DATABASE_URL` (`comun.py:18`). Los parámetros del ETL salen de variables de entorno (`etl.py:35-58`). `compose.yml:21,44` toma usuario y contraseña de `${POSTGRES_USER}` y `${POSTGRES_PASSWORD}`, con un valor por defecto de desarrollo (`sismos_local`). El frontend original lee las suyas del entorno (`original/src/config_local.php`). | ✔ |
| 6. Eficiente | La carga a staging usa `COPY ... FROM STDIN` (`etl.py:296,301`), no un `INSERT` por renglón. La comparación medida está más abajo: 10,000 filas, 20.7 ms con `COPY` contra 249.7 ms con un `INSERT` por renglón. | ✔ |

**Nota sobre el requisito 3 y el requisito 4.** El ETL no rechaza renglones durante la carga: aborta. Lo que hace en su lugar:

- La validación (`validar_usgs`, `validar_ssn`) descarta antes del `COPY` los renglones que incumplen una regla y cuenta cuántos por regla. En la última corrida, 2 registros de USGS que no eran sismos y 4,095 del SSN fuera del rectángulo de México (`evidencia/resultados-carga.txt`, parte A5). Esos descartes no dicen cuál renglón fue, solo cuántos.
- Si un renglón que sí pasó la validación hace fallar el `COPY` (tipo inválido, llave duplicada), PostgreSQL aborta toda la sentencia y el ETL revierte la transacción completa. El detalle `COPY tabla, line N, column c` lo produce PostgreSQL (prueba abajo), pero `etl.py:354` guarda solo `TipoDeError: str(e)` y no consulta `e.diag.context`, donde psycopg expone ese contexto. No se comprobó qué texto exacto queda en `etl.ejecucion.mensaje` ante un error de `COPY`; el traceback completo sí sale en el log del contenedor (`log.exception`, `etl.py:353`).
- Por eso el requisito 3 queda en ◐: se cumple lo de revertir y avisar el porqué, pero no se garantiza que el mensaje guardado en `etl.ejecucion.mensaje` indique el renglón. El requisito 4 queda en ◐ porque se cuentan insertados y descartados, pero por fuente y regla, no «rechazados por tabla».

### Repetibilidad

| Situación | Qué ocurre | Dónde |
|---|---|---|
| Segunda corrida con los mismos parámetros | No hace nada, informa «La base ya tiene una carga exitosa con estos parámetros» y sale con código 0. | `etl.py:330-338`, `comun.py:88-95` |
| Recarga forzada (`FORZAR_ETL=1`) | `TRUNCATE` de las dos tablas de staging y de `dw.fact_cruce_sismo`, `dw.dim_sismo` y `dw.dim_tiempo`; después se vuelven a poblar. No se acumula nada. | `etl.py:294`, `10_dimensiones.sql:6` |
| Emparejamiento | Borra los resultados de su variante antes de insertarlos. | `db/02_funciones.sql:67` |
| DW original en `public` | Se carga solo si `fact_impacto_sismos_imputed` no existe, así que una segunda corrida no duplica sus 319,592 sismos. | `integrar_original.py:31-34` |
| Extensión del cruce | `CREATE TABLE/INDEX IF NOT EXISTS`, `DELETE FROM public.fact_cruce_usgs` y reinserción; `dim_fuente_sismo` con `ON CONFLICT ... DO UPDATE`. | `integrar_original.py:38-74` |

El hecho comprobado: el 11 de diciembre de 2026 la carga completa corrió desde cero en un clon limpio (commit [`06598a1`](https://github.com/Actronix09/fuentes-alternas/commit/06598a149045cd55f4646e0d8db941201ca7a41f), ver el README de esta carpeta) y terminó con código 0, con «ETL terminado: ambas: 18,489, fuera_de_cobertura: 706, solo_ssn: 30,783, solo_usgs: 5,851»; `public.dim_sismos` quedó en 319,592 y `public.fact_impacto_sismos_imputed` en 196,576. La base de este equipo se cargó antes (corrida 4 de `etl.ejecucion`, el mismo día a las 08:46 UTC) y tiene los mismos conteos, con una diferencia: `ambas` 18,489, `solo_ssn` 30,783, `solo_usgs` 5,851, `public.dim_sismos` 319,592 y `public.fact_impacto_sismos_imputed` 196,576, pero `fuera_de_cobertura` 705 y no 706. Esa categoría depende de sismos recientes de USGS, que la API sigue publicando; el resto no depende de ella. La bitácora conserva cuatro corridas exitosas (22-oct, 23-oct, 27-oct y 11-dic) y se ve la misma deriva: 654, 654, 658 y 705.

No se volvió a correr el ETL para esta sección. No se comprobó en esta base una segunda corrida ni una falla real del ETL; lo que se probó se hizo con tablas temporales.

### Conteos actuales

| Esquema | Tabla | Renglones |
|---|---|---:|
| `staging` | `ssn_evento` | 315,497 |
| `staging` | `usgs_evento` | 25,045 |
| `dw` | `dim_tiempo` | 17,096 |
| `dw` | `dim_sismo` | 340,542 |
| `dw` | `fact_cruce_sismo` | 114,948 |
| `public` | `dim_sismos` / `dim_tiempo` | 319,592 / 319,592 |
| `public` | `fact_impacto_sismos_imputed` | 196,576 |
| `public` | `fact_cruce_usgs` | 97,431 |

Los conteos de las demás tablas y la bitácora completa de la última corrida (27 pasos) están en la evidencia. La base también contiene `staging.usgs_norteamerica` (14,041 renglones), que ningún script del repositorio crea ni llena; no la usa el ETL.

### COPY contra INSERT

La prueba usa las primeras 10,000 filas de `staging.ssn_evento` (la tabla de staging más grande: 315,497 renglones y 50 MB) en una tabla `TEMP` con la misma estructura, dentro de `BEGIN ... ROLLBACK`. La muestra se exportó con `\copy ... TO` y se volvió a cargar con `\copy ... FROM` (que usa `COPY FROM STDIN`); el otro script se generó con `SELECT format('INSERT ...', ...)`.

| Método | Filas | Tiempo |
|---|---:|---:|
| `COPY FROM STDIN` | 10,000 | 20.5 ms (`\timing`) |
| `INSERT` por renglón (10,000 sentencias) | 10,000 | 249.7 ms |

La carga con `COPY` fue unas 12 veces más rápida. Los números salen de una sola corrida, sin repeticiones; en una corrida previa de la misma prueba dieron 22.1 ms y 280.2 ms. Se hicieron desde `psql` dentro del contenedor, sin pasar por la red de Compose. El ETL llega a la base por la red de Compose, donde cada `INSERT` suma un viaje de ida y vuelta, así que la diferencia en el uso real sería mayor.

### Todo o nada

Se copiaron tres filas a una tabla `TEMP`, las dos primeras válidas y la tercera con `abc` en `magnitud`. PostgreSQL abortó la sentencia completa y nombró el renglón y la columna:

```text
ERROR:  invalid input syntax for type double precision: "abc"
CONTEXT:  COPY prueba_todo_o_nada, line 3, column magnitud: "abc"
```

Después de volver al punto de guardado, la tabla tenía 0 filas: las dos válidas anteriores no se conservaron. Al final del `ROLLBACK` la tabla temporal ya no existía.

## 1.7.2 · Comparación con lo que reporta el artículo

Las cifras del artículo salen de su resumen en [`articulos/resumenes.pdf`](../../../Proyecto-Asig-Sismos/articulos/resumenes.pdf) del repositorio de la asignación (Villa Vargas et al., 2026). El README del repositorio ([`../README.md`](../README.md)) aporta la cifra de las fechas. El artículo da pocas cifras: no publica conteos por magnitud ni por periodo más allá de las de la tabla, y no se agregó ninguna que no aparezca ahí. Las consultas están en [`carga-y-comparacion.sql`](carga-y-comparacion.sql) (parte D) y las salidas en [`evidencia/resultados-comparacion.txt`](evidencia/resultados-comparacion.txt).

| Dato | Artículo | Nuestra base | Por qué difiere |
|---|---|---|---|
| Tamaño del catálogo SSN | Más de 300,000 sismos | 319,592 en `public.dim_sismos` | Coincide. Es el mismo DW, tomado del commit `8569667`. |
| Inicio del periodo | Desde 1900 | Primera fecha `1900-01-20` | Coincide. |
| Fin del periodo | No lo indica | Última fecha `2025-04-03` | El DW del artículo llega a abril de 2025, no al catálogo vigente del SSN (limitación del README). |
| Magnitudes | No da un rango | De 0.3 a 8.2; 47,259 con M ≥ 4 | No hay cifra del artículo con la cual comparar. |
| Jalisco en 2017, magnitud máxima | 5.6 | 5.6 | Coincide. |
| Jalisco en 2017, número de sismos | 47 | 670 | No coincide y no se reprodujo: con M ≥ 3.5 son 416, con M ≥ 4 son 74, con M ≥ 4.5 son 4. Ningún umbral da 47, así que el artículo debió usar otro filtro que no describe. |
| Jalisco en 2017, población potencialmente afectada | Alrededor de 5.5 millones | `poblacion_afectada` = 8,348,151 por sismo, igual a `pobtot` de Jalisco | No coincide ni se reprodujo: el DW asigna toda la población del estado a cada sismo y no calcula un alcance por epicentro. Falta saber cómo obtuvo el artículo la cifra. |
| Fechas con un día de menos | No lo menciona | 74,927 de 315,497 (23.7 %) | Problema de la carga original: el DW une la fecha local del SSN con la hora UTC, y los sismos entre las 18:00 y las 23:59 hora del centro quedan con un día menos. |
| Sismos descartados por el pipeline | No lo menciona | 4,095 de 319,592 (los que quedan fuera del rectángulo de México) | Recorte propio de este proyecto; el DW original conserva los 319,592. |

### Las 74,927 fechas con un día de menos

```sql
SELECT count(*) AS sismos_validados,
       count(*) FILTER (WHERE fecha_hora_utc <> fecha_hora_dw) AS con_un_dia_de_menos,
       round(100.0 * count(*) FILTER (WHERE fecha_hora_utc <> fecha_hora_dw) / count(*), 1) AS porcentaje
FROM staging.ssn_evento;
```

| sismos_validados | con_un_dia_de_menos | porcentaje |
|---:|---:|---:|
| 315,497 | 74,927 | 23.7 |

La cifra se comprobó dos veces: contra `staging.ssn_evento` (arriba) y contra `dw.dim_sismo` con `fecha_corregida` en la fuente SSN, que también da 74,927. La bitácora la registra igual (paso 94). Ejemplo: el terremoto de Tehuantepec de magnitud 8.2 aparece en el DW con fecha `2017-09-07` y hora UTC `04:49:17`, pero ocurrió el `2017-09-08` a esa hora UTC. El conteo se hizo sobre los 315,497 sismos validados y no sobre los 319,592 del DW, porque la corrección solo se calculó para los primeros.

**Qué no se pudo comprobar.** El resumen del artículo es lo único que se encontró del texto original; no se revisó el artículo completo, así que la diferencia en Jalisco 2017 podría explicarse por un filtro o un cálculo que el resumen omite.

## 1.7.3 · Restricciones de dominio probadas en una copia

El DDL original define los tipos de `dim_tiempo`, pero no limita los valores de `mes`, `dia` y `trimestre`. En la copia se probaron estas tres restricciones:

| Columna | Restricción | Valor fuera del dominio probado | Resultado |
|---|---|---:|---|
| `mes` | `CHECK (mes BETWEEN 1 AND 12)` | 13 | Rechazado |
| `dia` | `CHECK (dia BETWEEN 1 AND 31)` | 32 | Rechazado |
| `trimestre` | `CHECK (trimestre BETWEEN 1 AND 4)` | 5 | Rechazado |

El siguiente bloque reproduce la prueba. La tabla temporal parte de la estructura y de las filas reales de `public.dim_tiempo`. Los bloques internos atrapan el error esperado; si alguna inserción inválida se aceptara, el `RAISE EXCEPTION` haría fallar la prueba.

```sql
BEGIN;
CREATE TEMP TABLE dim_tiempo_copia (LIKE public.dim_tiempo INCLUDING ALL);
INSERT INTO dim_tiempo_copia SELECT * FROM public.dim_tiempo;
ALTER TABLE dim_tiempo_copia
  ADD CONSTRAINT ck_prueba_mes CHECK (mes BETWEEN 1 AND 12),
  ADD CONSTRAINT ck_prueba_dia CHECK (dia BETWEEN 1 AND 31),
  ADD CONSTRAINT ck_prueba_trimestre CHECK (trimestre BETWEEN 1 AND 4);

DO $$
BEGIN
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES
      (-900001, TIME '00:00:00', DATE '2024-01-01', 2024, 13, 1, 1);
    RAISE EXCEPTION 'FALLO: se aceptó mes 13';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: mes 13 rechazado por ck_prueba_mes';
  END;
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES
      (-900002, TIME '00:00:00', DATE '2024-01-01', 2024, 1, 32, 1);
    RAISE EXCEPTION 'FALLO: se aceptó día 32';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: día 32 rechazado por ck_prueba_dia';
  END;
  BEGIN
    INSERT INTO dim_tiempo_copia VALUES
      (-900003, TIME '00:00:00', DATE '2024-01-01', 2024, 1, 1, 5);
    RAISE EXCEPTION 'FALLO: se aceptó trimestre 5';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'OK: trimestre 5 rechazado por ck_prueba_trimestre';
  END;
END $$;
ROLLBACK;
```

La copia recibió **319,592 filas** y la creación de los tres `CHECK` validó esos registros existentes. Las tres inserciones inválidas produjeron `check_violation`. La transacción terminó con `ROLLBACK`, así que la prueba no deja restricciones ni filas de prueba en el almacén original.

## 2.3.4 · Auditoría de huérfanas, duplicados y nulos

El volumen auditado contiene estas filas:

| Relación original | Filas |
|---|---:|
| `dim_sismos` | 319,592 |
| `dim_tiempo` | 319,592 |
| `dim_zonas` | 32 |
| `dim_economia` | 32 |
| `fact_impacto_sismos_imputed` | 196,576 |

### Referencias huérfanas y llaves nulas

Se recorrieron las cuatro llaves foráneas de la tabla de hechos con una reunión externa izquierda. En las 196,576 filas, cada referencia tiene **0 valores nulos y 0 huérfanas**:

| Llave del hecho | Tabla referenciada | Nulas | Huérfanas |
|---|---|---:|---:|
| `id_sismo` | `dim_sismos.id_sismo` | 0 | 0 |
| `id_zonas` | `dim_zonas.id_zonas` | 0 | 0 |
| `id_economia` | `dim_economia.id_economia` | 0 | 0 |
| `id_tiempo` | `dim_tiempo.id_tiempo` | 0 | 0 |

### Duplicados

La tabla de hechos no declara una PK ni una restricción `UNIQUE` sobre su grano. Por eso se verificó la combinación `(id_sismo, id_zonas, id_economia, id_tiempo)`: resultó en **0 grupos duplicados**. También hay **196,576 valores distintos** de `id_sismo` y otros tantos de `id_tiempo`; en todas las filas auditadas `id_sismo = id_tiempo`.

Como claves de negocio candidatas, `dim_zonas.entidad` y `dim_economia.nombre_entidad` tuvieron **0 grupos repetidos**. `dim_tiempo.fecha` sí aparece repetida en 11,832 fechas (305,051 filas adicionales), pero esto es parte del diseño cargado: la dimensión mantiene un registro de tiempo por sismo. No se cuenta como duplicado de la llave primaria `id_tiempo`.

Las dimensiones tienen PK declaradas en sus identificadores. En consecuencia, PostgreSQL impide insertar IDs duplicados; la revisión adicional de claves candidatas y del grano de hechos no encontró repeticiones.

### Nulos

Se contaron los nulos de todos los atributos de las cinco relaciones originales, no solo de las llaves foráneas. El resultado fue **cero nulos en los datos cargados**. Esto describe esta carga: el DDL permite nulos en varios atributos y métricas, así que no asegura que futuras cargas mantengan el mismo resultado.

## 2.5 · Hechos, dimensiones, grano y llaves foráneas

El almacén original es una estrella de una tabla de hechos y cuatro dimensiones. No se describe aquí el hecho nuevo del cruce SSN–USGS.

| Relación | Papel y atributos principales | Grano / llave |
|---|---|---|
| `fact_impacto_sismos_imputed` | **Hecho**. Medidas: `poblacion_afectada`, `impacto_economico`, `determinante_de_riesgo`, `riesgo_proporcional`, `indice_zscore`. | Una fila de impacto imputado por sismo, asociada a una fila de cada dimensión. La carga tiene 196,576 filas y una fila por `id_sismo`; el mismo número de `id_tiempo`. El DDL no declara PK ni `UNIQUE` para fijar este grano. |
| `dim_sismos` | **Dimensión**. Magnitud, latitud, longitud, profundidad, referencia de localización y estado. | Una fila por sismo; PK `id_sismo`. |
| `dim_tiempo` | **Dimensión**. Hora UTC, fecha, año, mes, día y trimestre. | Una fila por registro de tiempo del sismo; PK `id_tiempo`. En la carga original, `id_tiempo = id_sismo`; el DDL no declara esa igualdad como restricción. |
| `dim_zonas` | **Dimensión**. Entidad, nombre y población total, femenina y masculina. | Una fila por zona/entidad cargada; PK `id_zonas`. Hay 32 filas. |
| `dim_economia` | **Dimensión**. Nombre de entidad y medidas económicas, como producción, insumos, consumo intermedio, valor agregado y activos. | Una fila por registro económico cargado; PK `id_economia`. Hay 32 filas. El DDL no incluye periodo de referencia. |

Las llaves foráneas declaradas en `fact_impacto_sismos_imputed` son:

- `id_sismo → dim_sismos(id_sismo)`
- `id_zonas → dim_zonas(id_zonas)`
- `id_economia → dim_economia(id_economia)`
- `id_tiempo → dim_tiempo(id_tiempo)`

El hecho depende de esas dimensiones para describir cada medida. Aunque la carga actual tiene una fila por sismo y no repite combinaciones de sus cuatro FKs, esa regla de grano no queda protegida por una PK o `UNIQUE` en el DDL. Si se quisiera garantizarla, primero habría que confirmar la regla de negocio y después declarar la clave correspondiente.