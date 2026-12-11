# Prácticas 6–8 · Proyecto asignado: Sismos

Ejecuta desde `sismos-usgs/`:

```sh
docker compose up -d --build
```

Sigue el ETL con `docker compose logs -f etl`. El stack aislado de Compose inicia PostgreSQL, el ETL, la página de validación y la interfaz original del artículo. No inicia Comandas, Agua CDMX ni Obras.

## Entregables de Sismos

- [`normalizacion.md`](normalizacion.md): evaluación de formas normales del almacén dimensional original de Sismos, dependencias transitivas y decisiones de desnormalización.
- [`integridad-almacen.md`](integridad-almacen.md) y [`integridad-almacen.sql`](integridad-almacen.sql): restricciones de dominio probadas en una copia temporal, auditorías de integridad y descripción del hecho, dimensiones, grano y llaves foráneas del DW original. La salida real está en [`evidencia/resultados-integridad.txt`](evidencia/resultados-integridad.txt).
- [`consultas-sistema.md`](consultas-sistema.md): tres consultas existentes del sistema de Sismos, cada una con pregunta, álgebra relacional, resultado, árbol y operador que se espera que concentre el mayor costo.
- [`consultas-individuales.md`](consultas-individuales.md) y [`consultas-individuales.sql`](consultas-individuales.sql): tres preguntas adicionales, su álgebra y el SQL completo contra el DW cargado.
- [`relax/`](relax/): expresiones ejecutables en RelaX. Sus relaciones en línea usan muestras reales del DW; los resultados de muestra se separan de los resultados SQL de toda la base.
- [`evidencia/resultados-sistema.txt`](evidencia/resultados-sistema.txt): salida real de los `SELECT` de las tres consultas del sistema.
- [`evidencia/resultados-individuales.txt`](evidencia/resultados-individuales.txt): resultados completos de I1, I2 e I3 en la base local.
- [`evidencia/resultados-relax.txt`](evidencia/resultados-relax.txt): resultados de ejecutar las expresiones de muestra en RelaX.
- [`evidencia/estado-compose.txt`](evidencia/estado-compose.txt): estado observado de los servicios locales y log del ETL.

## Estado de la evidencia

La base local ya estaba cargada. El 4 de diciembre de 2026, la base estaba saludable, los servicios web y original estaban activos y el contenedor ETL había terminado con código 0. Se conservó el volumen existente; no se forzó una recarga del ETL.

Las tres consultas del sistema devolvieron 4, 6 y 15 filas. Las consultas SQL adicionales devolvieron 27, 11 y 464 filas. Las expresiones de RelaX se ejecutan sobre subconjuntos de 20, 20 y 3 filas reales; sus salidas de muestra no son los resultados completos de SQL.

Las tres capturas de RelaX están en `evidencia/` como `i1-relax.png`, `i2-relax.png` e `i3-relax.png`. Sus salidas de muestra también están transcritas en `evidencia/resultados-relax.txt`.

Aún falta que otro integrante clone una copia limpia, ejecute el comando del repositorio y registre en este README la fecha real de la prueba y el SHA del commit probado. Esa verificación entre compañeros no se ha realizado ni se afirma aquí.

Esta rama contiene solo material de Sismos. No se hicieron cambios a Comandas, Agua CDMX ni Obras.