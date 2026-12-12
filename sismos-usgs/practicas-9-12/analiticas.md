# Prácticas 10–11 · Consultas analíticas del DW Sismos

Las tres consultas se ejecutan sobre la variante `corregida` del cruce SSN–USGS. Cada consulta agrupa por una dimensión y usa funciones de ventana. El SQL está en `consultas/analiticas.sql`; la salida completa de la base local está en `evidencia/resultados-analiticas.txt`.

Para ejecutarlo desde `sismos-usgs/`:

```sh
docker compose exec -T db psql -X -U sismos -d sismos_dw -f /consultas-practicas/analiticas.sql
```

## A1 · Confirmación anual y cambio interanual

**Pregunta.** ¿Cuántos sismos SSN son confirmados por el USGS en cada año y cómo cambia la tasa frente al año calendario anterior?

Agrupa por año. `LAG` obtiene la tasa del año calendario anterior; se genera el rango completo de años para que los años sin eventos no desplacen la comparación. El resultado tiene 127 filas entre 1900 y 2026. En los 126 años con eventos, los conteos coinciden exactamente con `dw.v_serie_anual`. La fila 1904 se muestra con ceros; 2026 muestra 423 eventos USGS y ningún evento SSN, por lo que su tasa queda `NULL`.

## A2 · Redes USGS ordenadas por tipo de magnitud

**Pregunta.** Dentro de cada tipo de magnitud, ¿qué redes independientes tienen menor y mayor diferencia absoluta media respecto del SSN?

Agrupa por red de localización y tipo de magnitud, conserva grupos con al menos 20 pares y calcula dos clasificaciones con `RANK`.

| Tipo | Red | Pares independientes | Diferencia absoluta media | Rango menor | Rango mayor |
|---|---|---:|---:|---:|---:|
| mb | us | 6,686 | 0.201 | 1 | 1 |
| ml | ci | 674 | 0.213 | 1 | 2 |
| ml | us | 34 | 0.332 | 2 | 1 |
| ms | us | 79 | 0.108 | 1 | 1 |
| mw | iscgem | 92 | 0.181 | 1 | 3 |
| mw | ci | 92 | 0.221 | 2 | 2 |
| mw | us | 157 | 0.238 | 3 | 1 |
| mwb | us | 73 | 0.195 | 1 | 1 |
| mwc | us | 318 | 0.243 | 1 | 1 |
| mwr | us | 84 | 0.252 | 1 | 1 |
| mww | us | 310 | 0.125 | 1 | 1 |

El tablero agrupa `dw.v_delta_magnitud_tipo` por tipo, usa todos los pares corregidos y muestra media con signo, desviación estándar y mediana. A2 separa por red, conserva soluciones independientes y usa diferencia absoluta; por eso responde una pregunta distinta. Por ejemplo, para `mb`, el tablero resume 8,029 pares con media con signo −0.12, desviación 0.26 y mediana −0.10; A2 muestra 6,686 pares independientes de la red `us` y diferencia absoluta media 0.201. A2 también omite grupos por red/tipo con menos de 20 filas.

## A3 · Cobertura por rango de magnitud y acumulado

**Pregunta.** ¿Cómo cambia la confirmación del catálogo SSN según el rango de magnitud y qué porcentaje acumulado se obtiene desde el umbral mínimo analizado por el SSN?

Agrupa por rango de magnitud y usa sumas de ventana para el acumulado. Las seis filas coinciden con `dw.v_cobertura_rango` en conteos y tasa individual. El rango `M < 4.0` conserva la tasa como `NULL`, porque no es una tasa válida para el universo de magnitudes que el SSN incluye. Las columnas acumuladas omiten ese rango del denominador:

| Rango | Pares | Solo SSN | Solo USGS | Confirmación SSN (%) | Pares acumulados válidos | SSN acumulados | Confirmación acumulada (%) |
|---|---:|---:|---:|---:|---:|---:|---:|
| M < 4.0 | 4,617 | 0 | 2,002 | NULL | 0 | 0 | NULL |
| M 4.0–4.4 | 8,554 | 29,732 | 1,957 | 22.3 | 8,554 | 38,286 | 22.3 |
| M 4.5–4.9 | 3,829 | 916 | 1,078 | 80.7 | 12,383 | 43,031 | 28.8 |
| M 5.0–5.9 | 1,230 | 94 | 632 | 92.9 | 13,613 | 44,355 | 30.7 |
| M 6.0–6.9 | 183 | 31 | 178 | 85.5 | 13,796 | 44,569 | 31.0 |
| M ≥ 7.0 | 76 | 10 | 4 | 88.4 | 13,872 | 44,655 | 31.1 |

La salida contiene 126 años con registros en A1, 11 grupos red/tipo en A2 y seis rangos en A3. Las tres consultas son SELECT y no modifican el DW.
