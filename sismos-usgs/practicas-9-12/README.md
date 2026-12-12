# Prácticas 9–12 · Aportación de Sismos

Esta carpeta reúne la parte del proyecto asignado que corresponde al DW de Sismos (SSN ↔ USGS). No incluye las entregas de `universidad_avanzada` ni las secciones de otros dominios del equipo.

## Base de trabajo

La rama `practica9-12` se creó desde `main` en `8e740b1`, como indica la guía, y ya está publicada en origin. El esquema poblado de Sismos está en `../db`; el contenedor conserva el comando único:

```sh
cd sismos-usgs
docker compose up -d --build
```

Las Prácticas 6–8 ya están en `main` (PR #3), igual que esta carpeta (PR #4).

## Avance de Sismos

Sobre el proyecto asignado, el enunciado de las Prácticas 9 a 12 solo pide el **ejercicio 3.4**. Lo demás (cálculo, disparadores y procedimientos) se pide sobre el proyecto propio, el Sistema de Comandas, y está en [BD-Sistema-de-Comandas](https://github.com/Actronix09/BD-Sistema-de-Comandas).

- [x] Ejercicio 3.4: tres consultas analíticas agrupadas por dimensión, con funciones de ventana y comparación con el tablero ([`analiticas.md`](analiticas.md), [`consultas/analiticas.sql`](consultas/analiticas.sql), [`evidencia/resultados-analiticas.txt`](evidencia/resultados-analiticas.txt)).
- [x] Extra: cinco consultas en cálculo relacional de tuplas sobre Sismos, con `EXISTS`, `NOT EXISTS`, DRC y división ([`calculo.md`](calculo.md)). No las pide el enunciado sobre el proyecto asignado, así que no llevan capturas de RelaX.

## Archivos

- `calculo.md`: cinco preguntas Sismos, fórmulas TRC, SQL y traducciones requeridas.
- `analiticas.md` y `consultas/analiticas.sql`: el ejercicio 3.4.
- `relax/README.md`: relaciones y columnas para preparar el grupo de RelaX.
- `evidencia/`: salidas y capturas cuando se validen contra una instancia reproducible.

Los conteos de `calculo.md` son una lectura de la base local cargada, con su salida en `evidencia/resultados-calculo.txt`.
