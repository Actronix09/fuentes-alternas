# Prácticas 9–12 · Aportación de Sismos

Esta carpeta reúne la parte del proyecto asignado que corresponde al DW de Sismos (SSN ↔ USGS). No incluye las entregas de `universidad_avanzada` ni las secciones de otros dominios del equipo.

## Base de trabajo

La rama `practica9-12` se creó desde `main` en `8e740b1`, como indica la guía, y ya está publicada en origin. El esquema poblado de Sismos está en `../db`; el contenedor conserva el comando único:

```sh
cd sismos-usgs
docker compose up -d --build
```

La carpeta de prácticas 6–8 sigue en su rama hasta que termine la validación de tu compañero y se integre su PR. Esta rama usa el esquema Sismos que ya está en `main`; no copia ni duplica los archivos de 6–8.

## Avance de Sismos

- [x] Rama `practica9-12` creada desde `main` y publicada en origin.
- [x] Borrador de cinco consultas TRC, incluyendo `EXISTS`, `NOT EXISTS`, DRC y división.
- [ ] Capturas de RelaX y comparación de filas con PostgreSQL.
- [ ] Tres consultas analíticas con ventanas y comparación con el tablero.
- [ ] Migraciones numeradas para disparadores y procedimientos de Sismos.
- [ ] Evidencia de procedimientos, disparadores e integración.

## Archivos

- `calculo.md`: cinco preguntas Sismos, fórmulas TRC, SQL y traducciones requeridas.
- `relax/README.md`: relaciones y columnas para preparar el grupo de RelaX.
- `evidencia/`: salidas y capturas cuando se validen contra una instancia reproducible.

Los conteos de `calculo.md` son una primera lectura de la base local cargada; las salidas completas y las capturas quedan pendientes de guardar.
