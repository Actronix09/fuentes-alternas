# Scripts de RelaX · Sismos

Los tres archivos `.relax` usan sintaxis compatible con [RelaX](https://dbis-uibk.github.io/relax/calc). Sus relaciones en línea contienen subconjuntos extraídos del DW local: I1 e I2 usan 20 filas reales de `id_cruce` en `dw.v_pares`; I3 usa tres sismos del USGS y sus filas de cruce corregidas. Las marcas de tiempo se representan como cadenas para conservar el valor UTC completo.

Abre RelaX, pega uno de los archivos y ejecútalo con `Ctrl+Enter`. Los conteos y promedios describen solo la muestra. Las consultas SQL completas y la salida de la base local están en `../consultas-individuales.sql` y `../evidencia/resultados-individuales.txt`; no compares el resultado de muestra como si fuera el resultado de toda la consulta.