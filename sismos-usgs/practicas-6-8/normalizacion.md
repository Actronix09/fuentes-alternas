# Práctica 6 · Formas normales del DW de Sismos

## Modelo evaluado

El análisis se hace sobre el esquema original definido en `sismos-usgs/original/sql/00-datawarehouse_tables.sql`, no sobre el modelo nuevo `dw` del cruce SSN–USGS. La estrella original contiene `dim_sismos`, `dim_tiempo`, `dim_zonas`, `dim_economia` y `fact_impacto_sismos_imputed`.

Las conclusiones sobre dependencias se separan entre lo que impone el DDL y las reglas de negocio que se deben confirmar. Una muestra de filas no basta para demostrar una dependencia funcional.

## Dependencias funcionales

| Relación | Dependencia conocida o supuesta | Base y límite |
|---|---|---|
| `dim_tiempo` | `id_tiempo → hora_utc, fecha, anio, mes, dia, trimestre` | Impuesta por la PK. |
| `dim_tiempo` | `fecha → anio, mes, dia, trimestre` | Regla del calendario: una fecha determina sus componentes. Como una fecha puede repetirse para distintos sismos, `fecha` no es superclave en esta tabla. |
| `dim_zonas` | `id_zonas → entidad, nom_ent, pobtot, pobfem, pobmas` | Impuesta por la PK. |
| `dim_zonas` | `entidad → nom_ent, pobtot, pobfem, pobmas` | Válida bajo la regla de una fila por entidad y un solo corte censal. El DDL no declara `UNIQUE(entidad)` ni guarda el año de referencia. |
| `dim_economia` | `id_economia → nombre_entidad, entidad, indicadores...` | Impuesta por la PK. |
| `dim_economia` | `nombre_entidad → entidad, indicadores...` | Dependencia de negocio condicional a que exista una sola fila por entidad y periodo, con nombre canónico. El DDL no declara esa unicidad ni almacena el periodo. |
| `dim_sismos` | `id_sismo → magnitud, latitud, longitud, profundidad, referencia_de_localizacion, estado, nombre_estado` | Impuesta por la PK. |
| `dim_sismos` | `estado → nombre_estado` | Solo si `estado` es un código o identificador estatal estable y `nombre_estado` su etiqueta canónica. El DDL no documenta esa semántica; debe confirmarse antes de tratarla como dependencia. |

En `dim_economia`, el atributo llamado `entidad` no debe interpretarse como clave estatal: las filas de carga muestran, por ejemplo, `5797` para Aguascalientes, mientras `nombre_entidad` contiene el nombre del estado. La clave INEGI estatal aparece en `dim_zonas.entidad` (01 a 32). El origen y significado exacto de `dim_economia.entidad` requieren un diccionario de datos.

## Evaluación por forma normal

### Primera forma normal (1FN)

El DDL declara atributos escalares (`INT`, `DATE`, `TIME`, `VARCHAR`, numéricos), por lo que el diseño cumple 1FN bajo la interpretación de que cada columna contiene un solo valor atómico para su uso. Conviene verificar en los datos que los textos de localización no empaqueten varias entidades o valores separados en una sola cadena.

### Segunda forma normal (2FN)

Las tablas tienen claves primarias de una sola columna. Si la relación está en 1FN, no puede haber una dependencia parcial de una clave compuesta; por ello, las dimensiones y la tabla de hechos cumplen 2FN respecto de las claves declaradas. Esto no prueba 3FN.

### Tercera forma normal (3FN)

- **`dim_tiempo`:** bajo la dependencia de calendario `fecha → anio, mes, dia, trimestre`, existe la cadena `id_tiempo → fecha → (anio, mes, dia, trimestre)`. Como `fecha` no es superclave de la tabla y las partes del calendario no son atributos primos, el diseño no cumple 3FN. El README del sistema además documenta que en el DW original `id_tiempo = id_sismo`, de modo que la fecha y sus partes se repiten por evento.
- **`dim_zonas`:** si `entidad` es única para el corte censal cargado, es una clave candidata y los atributos dependen directamente de ella; bajo esa regla, la dimensión satisface 3FN. La restricción no está declarada y el año censal está implícito, así que la conclusión depende de confirmar el grano.
- **`dim_economia`:** si `nombre_entidad` identifica una sola fila por estado y periodo, es una clave candidata alternativa y los indicadores dependen directamente de ella. Sin un periodo o clave de estado canónica y sin unicidad declarada, el DDL por sí solo no permite certificar 3FN.
- **`dim_sismos`:** la PK garantiza la dependencia de sus atributos, pero la posible dependencia `estado → nombre_estado` haría que no cumpliera 3FN si `estado` no es superclave. La semántica de esos dos atributos debe verificarse con la fuente.
- **`fact_impacto_sismos_imputed`:** el DDL no declara PK ni una clave de grano. Las FKs no bastan para establecer 2FN/3FN. Primero debe definirse si el grano es un sismo, o una combinación como sismo–zona–economía–tiempo, y declarar la clave correspondiente.

## Desnormalización deliberada y alternativa

En un esquema estrella se suelen mantener etiquetas y jerarquías de calendario o geografía dentro de dimensiones para hacer directas las consultas analíticas. La tabla de calendario puede guardar año, mes, día y trimestre aunque esos valores se deriven de la fecha. La estrella también evita encadenar muchas tablas pequeñas en cada reporte.

Una alternativa más normalizada sería:

1. Crear `dim_fecha` con una fila por fecha y `fecha UNIQUE`; mantener `hora_utc` en el evento o separar la hora solo si el modelo necesita analizarla como dimensión.
2. Crear `dim_entidad` con clave INEGI canónica, nombre normalizado y alias; referenciarla desde zonas y economía.
3. Guardar en economía y población el periodo o año de referencia, para que las medidas históricas no se sobrescriban.
4. Definir y documentar la clave de grano de `fact_impacto_sismos_imputed` antes de agregar constraints.

Esta alternativa reduciría inconsistencias de nombres, códigos y fechas en el DW de Sismos, aunque agregaría joins a las consultas analíticas. Antes de aplicarla habría que acordar el grano y el periodo de cada dimensión, en particular el año censal y económico, y confirmar la semántica de `estado`.

## Conclusión

La dependencia transitiva mejor sustentada por el modelo es la de `dim_tiempo`. En `dim_zonas` y `dim_economia`, la normalización depende del grano y la unicidad de entidad/periodo; en `dim_sismos`, depende de la semántica de `estado`. En el sistema de comandas convendría desnormalizar solo si los reportes de ventas por evento o cuenta se consultan con suficiente frecuencia para justificar una proyección agregada de lectura; las tablas transaccionales seguirían como fuente de verdad. Vigilaríamos que los totales excluyan comandas canceladas, respeten los cobros de paquete y de anfitrión, y no se inflen al combinar comandas con pagos; también comprobaríamos que el resumen se actualice después de altas, cambios y cancelaciones y que siempre coincida con las tablas base. La vista `v_cuenta` ya evita multiplicar sumas al calcular por separado los agregados de comandas y pagos.