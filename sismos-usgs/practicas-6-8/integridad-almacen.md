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